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
  nodes that drive Gamescope, InputPlumber, the library, plugins and system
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
