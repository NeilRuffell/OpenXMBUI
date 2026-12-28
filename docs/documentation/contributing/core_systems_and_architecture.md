# Core systems & architecture

This section describes the organization of OpenGamepadUI's source code,
and provides an overview of the architecture and systems that it uses.

## Project Layout

```bash
OpenGamepadUI
├── addons                  # 3rd party libraries & Compiled rust extensions
├── assets                  # Images, sound, state, themes, shaders, etc.
├── core
│   ├── global              # (Deprecated) Global systems
│   ├── main.{gd,tscn}      # Loads the appropriate UI (e.g. Card UI)
│   ├── platform            # Platform-specific logic
│   ├── systems             # Core application logic and systems
│   └── ui                  # Menus and menu components
├── CREDITS.md              # Attributions for contributors
├── docs
├── entrypoint.{gd,tscn}    # Application entrypoint script/scene
├── extensions              # Rust GDExtension source code
├── export_presets.cfg
├── icon.svg
├── LICENSE                 # License file
├── Makefile                # Makefile
├── plugins                 # Used for plugin development
├── project.godot
├── README.md               # Project README
└── rootfs                  # Filesystem and scripts for final package
```

### Addons

The `addons` directory contains 3rd party libraries used by OpenGamepadUI
as well as compiled [GDExtension](https://docs.godotengine.org/en/stable/tutorials/scripting/gdextension/index.html)
code from the `extensions` folder. Some 3rd party libraries include the
[GUT testing framework ](https://github.com/bitwes/Gut) and more.

### Session and shells

The user interface is separate from everything else in the application:

- `core/systems/session/session_host.tscn` is the `SessionHost`. It owns the
  nodes that drive Gamescope, controllers, the library, plugins and system
  services. It also decides whether the launcher or the running app has input,
  and stops launched apps on exit. It does not use any scene of a user interface.
- A *shell* is a user interface that is mounted in the session. `core/main.gd`
  lists the available shells in `SHELLS`, and `--shell <name>` selects one.

| Shell     | Scene                                 | Description                    |
| --------- | ------------------------------------- | ------------------------------ |
| `card`    | `core/ui/card_ui/card_ui.tscn`        | The default user interface     |
| `minimal` | `core/ui/minimal/minimal_shell.tscn`  | Diagnostic interface           |
| `xmb`     | `core/ui/xmb/xmb_shell.tscn`          | Category and item axes         |

To add a shell, create a scene and add it to `SHELLS`. The scene has to follow
these rules:

- Its root is a `Control` in the `main` node group.
- It pushes the `menu` state to the global state machine when it can be used.
- It shows its launcher while the `in_game` state is not in the stack, and hides
  everything while `in_game` is the current state.
- It connects to `menu_requested`, `quick_bar_requested` and `osk_requested` of
  the session's `input_manager` for each menu that it has. It can also connect to
  `guide_held`. The menu then does not open after a long press of the guide button.
- It pushes the `popup` state to open something over a running app, and removes
  it to close it. The session handles window focus and controller input.
- It uses the manager resources directly to list, launch and stop apps, e.g.
  `library_manager.tres` and `launch_manager.tres`.
- It calls `SessionHost.shutdown()` to exit.

Plugins can add to a shell that has an `OverlayContainer`, or a node in the
`quick-bar` group with an `add_child_menu` method. `minimal_shell.gd` is a small
example of a complete shell.

`launch_manager.game_resolution` holds the resolution for each game. The launch
manager applies it before it starts a game and restores the previous one when no game
is left. It writes `GAMESCOPE_XWAYLAND_MODE_CONTROL` (server, width, height, allow
super resolution) to the root window of the primary XWayland. Gamescope removes the
property when it is done, and the size of the root window of the game server is then
compared with the request. If this fails, the game starts at the previous resolution.

### Controllers

A desktop application can not prevent other programs from reading a controller. Launched
apps therefore run in a sandbox, which only contains filtered controllers. No part of
this needs privileges. `ControllerInstance` starts `controller-broker supervise`
(`extensions/controller`), which consists of three processes:

- The *holder* has a private mount namespace. Its `/dev` is a mirror of the real one, but
  `hidraw*` and `input/event*` are files of the broker. Interfaces that can not be
  filtered are missing: raw USB, `js*` and `uhid`.
- The *broker* takes the controllers from the desktop and answers the requests of apps
  with its own implementation of the FUSE protocol. The rules for who gets which input are
  in `router.rs`, and those for the raw reports of controllers in `report.rs`.
- The *supervisor* owns the connection to the apps. It replaces a broker that has crashed
  or does not respond, without interrupting apps. When the user interface ends, even if it
  has crashed, the supervisor stops the remaining apps and releases the controllers.

The launch manager starts apps with `controller-broker run <holder> -- <command>`. If
controllers can not be isolated, it does not launch anything and emits `launch_refused`.
The distribution has to allow unprivileged user namespaces, and Linux 6.9 or newer is
required. Steam also runs in the sandbox, so that all of its games do.

Steam and its games share the display of the games. `steam-session` removes
`STEAM_MULTIPLE_XWAYLANDS`, which Gamescope sets, from the environment of Steam. With it,
Steam starts games on the display after its own, which does not exist here.

Windows of the client are hidden with an app ID of their own. Before a game starts, the
client may need an answer, for example about saves. `steam-session run` follows the launch in
the log of the client. Only while Steam waits for the user, the first window that appears is
assigned to the game, which shows it. Progress windows, menus and notifications stay hidden.

Steam can not cancel a launch, and preparing shaders can take minutes. If the user quits a game
before it exists, `steam-session run` ends at once. The library then starts `steam-session
cancel`, which follows this launch in the log and asks the game to exit if it still starts. It
ends when the launch does, or with the client. If the user launches the game again before that,
`run` takes the launch back. Files in the runtime directory say who is responsible, and only
one process can rename them (`pending.rs`).

Quitting a game asks its processes to exit. Quitting a second time runs `steam-session kill`,
which ends everything below the process that Steam started for the game, but not the client.
There is no time limit after which a game is ended by force.

This has some limits. A cancelled game can appear for a moment before it exits. If it ignores
the request, it keeps running until the user selects it again and quits it twice. A launch that
waits for an answer stays pending until the game is launched again or the client ends. Processes
that a game starts outside of its own process tree are not ended.

Games that the user has added to Steam are read from `shortcuts.vdf`. Their app IDs use all
32 bits, and the game ID for `steam://rungameid/` is `app ID << 32 | 0x02000000`. The library
identifies games by name, so further games with the same name in Steam get a number. If the
file is damaged, the shortcuts before the damage are kept and the log says so. A path to
Gamescope in launch options, like `/usr/bin/gamescope`, is not replaced and starts a second one.

#### Wayland

Gamescope removes `WAYLAND_DISPLAY`, but Wayland libraries then look for `wayland-0`, which is
the compositor of the desktop. In the sandbox, the sockets with such names lead to Gamescope
instead. Apps with support for X11 still use that, and all others run in the session as well.

On a desktop, Gamescope has to run with `--force-composition`. Without it, Gamescope 3.16
passes the position of each window to the desktop. A window below or beside the screen, such
as a notification of Steam that slides in, then ends Gamescope with everything in it.

Steam controls Gamescope too as soon as it notices it, and turns this off when it starts. It
also gives its windows the app ID 769 right before they appear, which is the one of the menu.
The window for updates of Steam has the property `STEAM_BIGPICTURE` as well. Gamescope then uses
769 whatever the app ID says. `GamescopeXWayland.force_composition()` and `replace_app_id()`
revert all of this at once, in threads that do not depend on the main loop.

Steam also sets a frame rate limit when it starts, which is the refresh rate at that time, and
allows HDR. It repeats the latter from time to time. The session does not change either. The
limit is sent over Wayland, so there is no property that shows or removes it. It only has an
effect if the session moves to a screen with a higher refresh rate later. HDR is only used if the
desktop offers it for the screen.

#### Steam overlay

The overlay is a library that Steam loads into games. It draws in the picture of the game and
reads its keys there, so hiding windows does not affect it. `steam-session start` therefore sets
`SUPPRESS_STEAM_OVERLAY=1` for the client of the session, which then does not load the library.
Neither the settings of Steam nor a client on the desktop are changed. With
`OPENXMBUI_STEAM_OVERLAY=1` the variable is removed instead. The guide button never opens the
overlay in either case, because Steam does not receive that button.

#### Deferred work

- Steam owns the frame rate limit and HDR, as described above.
- The touchpad of a controller is not taken from the desktop, so it can move the pointer there.
- Native games only see one of several virtual controllers, see below.

Raw reports can only be filtered if their format is known. To support another controller,
add its format to `report.rs`. Other controllers only have their evdev device.

#### Steam Input

Steam creates a virtual controller for games with `/dev/uinput`. In the sandbox this is
also a file of the broker (`uinput.rs`), so the controller exists only there and no other
program of the system can see it. It never controls the user interface, and it is neutral
while a menu is open.

- Some commands of `uinput` have a number where FUSE expects an address. A seccomp filter
  passes only these commands to the holder, which sends them to the broker in another form
  (`requests.rs`).
- Proton finds controllers with sysfs. The holder mounts a copy of `/sys/class/input`
  that also contains the virtual controllers (`sysfs.rs`).
- There are no udev notifications. Apps have to watch `/dev/input`, like SDL and Proton do.
- SDL can not tell several evdev-only controllers apart, because all files of FUSE have
  the device number 0. A native game sees only the first one.

Mapped keys and mouse buttons are sent to the Xwayland instance of the games, so they
never reach the desktop. While a menu is open over a Steam game, `SessionHost` releases
what is held there and blocks further input with `GamescopeXWayland`.

The entry *Steam Input Settings* launches `steam-session configure`. It asks the client to
open its own editor, shows only that window, and ends when the window is closed.

Steam only accepts a controller in its editor while that is the active window. Gamescope
does not say which window is active, so `steam-session` sets `_NET_ACTIVE_WINDOW` on the
display of the games while the editor is open.

### Button hints

Screens of the `xmb` shell describe their buttons with an instance of
`xmb_button_hints.tscn`, which fits its size to any number of hints. The screen handles
the input itself and calls `show_hints()` or `clear()` when its context changes:

```gdscript
hints.show_hints([
    XmbButtonHint.create(XmbButtonGlyph.Type.CROSS, "Enter"),
    XmbButtonHint.create(XmbButtonGlyph.Type.CIRCLE, "Back"),
])
```

`XmbButtonGlyph` draws only the symbol and can be used on its own. Colors, sizes and
timing are in `xmb_theme.gd`.

Overlay mode (`--overlay-mode`) is not a shell. It runs over another launcher and
has its own scene.

### Extensions

Godot Engine provides a lot of functionality, but not everything that OpenGamepadUI
needs.

The `extensions` directory contains the Rust source code used to extend the
functionality of the engine using [GDExtension](https://docs.godotengine.org/en/stable/tutorials/scripting/gdextension/index.html).
This is typically done to add performance-sensitive code as well as add
support for interacting with systems like Gamescope and DBus.
When OpenGamepadUI is built, these extensions are compiled to the `addons`
directory.

### Assets

The `assets` directory contains all of the images, icons, sounds,
shaders, themes, state, etc.

```bash
assets/
├── animations
├── audio
├── crypto
├── editor-icons
├── gamepad
├── icons
├── images
├── keyboard
├── label
├── shaders
├── state
├── styles
├── themes
├── ui
└── videos
```

### Global Systems

The `core/global` directory contains "global" systems that can be used
from any script in the project. This directory has been deprecated in
favor of just putting these systems in the `systems` directory instead.

OpenGamepadUI has several global systems that are typically implemented
as a [custom
resource](https://docs.godotengine.org/en/latest/tutorials/scripting/resources.html#creating-your-own-resources).
Resources in Godot are unique in that they are only ever loaded once by
the engine. This allows nodes to access their functionality regardless
of where they are in the scene tree.

### Platform

The `core/platform` directory contains platform-specific logic, such as
modifying the behavior, look, or feel of OpenGamepadUI when running on
different hardware or OS platforms.

Examples of this might be using custom gamepad icons for a handheld, or
running specific logic to start a driver.

### Systems

The `core/systems` directory contains all the core application logic of
OpenGamepadUI. These systems should not contain any UI-specific logic.
An example of a core system is
`BluetoothManager`, which provides methods for interacting with bluetooth.

Systems are usually implemented as a
[Node](https://docs.godotengine.org/en/stable/classes/class_node.html)
that can be added to the scene tree or implemented as a [custom
resource](https://docs.godotengine.org/en/latest/tutorials/scripting/resources.html#creating-your-own-resources)
that can be loaded and referenced regardless of where it is called from
the scene tree.

### UI

The `core/ui` directory contains all of the user interface scenes and
scripts of OpenGamepadUI. That includes things like menus as well as UI
components like buttons and text boxes. Each menu scene provides the
glue between the various UI components and backend systems.

### Root Filesystem

The `rootfs` directory contains additional system configuration and
supplemental scripts that should be part of the OpenGamepadUI package
when installed. It includes things like polkit policies for executing
certain commands with elevated privileges and helper scripts to interact
with the system.

```bash
rootfs
├── Makefile
└── usr
    ├── bin
    │   └── openxmbui
    ├── lib
    │   └── systemd
    │       └── user
    │           ├── openxmbui-overlay-mode.service
    │           └── openxmbui-sysext-updater.service
    └── share
        ├── applications
        │   └── io.github.NeilRuffell.OpenXMBUI.desktop
        ├── icons
        │   └── hicolor
        │       └── scalable
        │           └── apps
        │               └── io.github.NeilRuffell.OpenXMBUI.svg
        ├── openxmbui
        │   └── scripts
        │       ├── manage_input
        │       └── update_systemd_ext.sh
        └── polkit-1
            └── actions
                ├── io.github.NeilRuffell.OpenXMBUI.manage_input.policy
                └── io.github.NeilRuffell.OpenXMBUI.nixos_updater.policy
```
