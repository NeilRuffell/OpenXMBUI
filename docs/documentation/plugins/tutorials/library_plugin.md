# Writing a Library plugin

Library plugins allow you to extend the library in OpenGamepadUI,
offering ways to install and launch games and applications. Library
plugins extend and implement the
[Library](https://github.com/ShadowBlip/OpenGamepadUI/blob/main/core/systems/library/library.gd)
class. You can also look at the built-in [Desktop
Library](https://github.com/ShadowBlip/OpenGamepadUI/blob/main/core/systems/library/library_desktop.gd)
implementation for an example of how to write a library plugin.

In this tutorial, we'll be writing a simple library plugin that will add
a new item to our library that will launch the `vkcube` test program.

First, start off by cloning a fork of the [plugin
template](https://github.com/ShadowBlip/OpenGamepadUI-plugin-template)
and filling out `plugin.json`. Then let's create a scene and script for
our new library:

```bash
OpenGamepadUI-vkcube
├── core
│   ├── library.gd
│   └── library.tscn # (1)
├── Makefile
├── plugin.gd
├── plugin.json
└── README.md
```

1. This is the scene file

With our new library scene, edit the script and implement the
`get_library_launch_items` method to return a list of library items:

```gdscript title="core/library.gd" linenums="1"
extends Library

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
        super()
        logger = Log.get_logger("vkCube", Log.LEVEL.INFO)
        logger.info("vkCube Library loaded")


# Return a list of installed steam apps. Called by the LibraryManager.
func get_library_launch_items() -> Array[LibraryLaunchItem]:
        var item: LibraryLaunchItem = LibraryLaunchItem.new()
        item.provider_app_id = "vkcube" # (1)
        item.name = "vkCube"
        item.command = "vkcube"
        item.args = []
        item.tags = ["vkcube"]
        item.installed = true

        return [item]
```

1. Identifies the game. See [Game identity](#game-identity).

Now in our entrypoint script, load our new library scene and add it as a
child of the plugin.

```gdscript title="plugin.gd" linenums="1"
extends Plugin

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
        logger = Log.get_logger("vkCube", Log.LEVEL.INFO)

        # Load the Library implementation
        var library: Library = load(plugin_base + "/core/library.tscn").instantiate()
        add_child(library)
```

That's it! When your plugin gets loaded, your new library will
automatically get registered with the library manager and games that
your library provides will show up in your library!

Run `make install` to install your new plugin and test it out!

## Game identity

A game is identified by the `library_id` of its library and its `provider_app_id`, for example
`steam:620`. Set `provider_app_id` to something that does not change, like the serial number of
a console game or the path of its file. If it is empty, the name is used instead, and the
settings of the game are lost when it is renamed.

- Games with the same name are separate, even if they are from the same library.
- Each `provider_app_id` can only be used once in a library. Further items are ignored.
- If a launch item is only another way to launch a game of another library, set its
  `library_item_id` to the ID of that game. Both are then shown as one.
- When the library is loaded again, items with a known ID are updated. Emit
  `launch_item_removed` for games that do not exist anymore.

Running games are found by this ID as well, with `LaunchManager.find_running`. An app that was
not launched here belongs to the game with the same Steam app ID, or else to the only game with
its name. If there are several, it is not assigned to any of them. Processes and windows are
still assigned by name, so a game is not launched while another one with the same name runs.

## Adding artwork

A library can also provide artwork for its games. All of this is optional, and the user
interface does not have to be changed for it. This is a library for an emulator:

```gdscript title="core/library.gd" linenums="1"
extends Library

const GAMES := "/path/to/games"


func _init() -> void:
        super()
        library_id = "example"
        library_name = "Example Emulator"
        # The emblem that all games of this library share
        library_icon = load("res://plugins/example/assets/emblem.svg")


func get_library_launch_items() -> Array[LibraryLaunchItem]:
        var items: Array[LibraryLaunchItem] = []
        for serial in DirAccess.get_directories_at(GAMES):
                var item := LibraryLaunchItem.new()
                item.provider_app_id = serial
                item.name = _read_title(serial)
                item.command = "example-emulator"
                item.args = [GAMES.path_join(serial)]
                item.installed = true
                items.append(item)
        return items


# Only called when the artwork is needed. The file does not have to exist.
func get_artwork_path(item: LibraryLaunchItem, kind: BoxArtProvider.LAYOUT) -> String:
        var folder := GAMES.path_join(item.provider_app_id)
        match kind:
                BoxArtProvider.LAYOUT.ICON:
                        return folder.path_join("icon.png")
                BoxArtProvider.LAYOUT.BACKGROUND:
                        return folder.path_join("background.png")
        return ""
```

PNG, JPEG, WebP, SVG, BMP, ICO and XPM are supported, and so are the icons of Windows programs.
SVGZ, ICNS and animations are not. The extension of the file does not matter. If there are
several candidates, override `get_artwork_paths` instead. The first image that can be read is
used. `IconTheme` finds the icons that applications have installed.

The XMB shows icons in their original colors and with their original aspect ratio. Images with
320x176 pixels use all of the available width. The emblem is drawn over the bottom right corner,
so it must not be part of the icon. Games without an icon show the emblem alone, or a generic
icon if there is no emblem either.

A `BACKGROUND` fills the screen behind the menu while its game is selected. It is cropped to the
aspect ratio of the screen, and images that are narrower than 1280 pixels are skipped. A
`FOREGROUND` replaces the title of the game. It should be transparent, and it is drawn with up to
1000x560 pixels on a screen with 1920x1080 pixels.

The library is registered when its node is ready, and it is unregistered together with its
games when the node leaves the scene tree. Set `library_id` before that, and call `super()` if
you override `_init`.

`core/systems/rpcs3` is a complete library for an emulator. It only uses what is described here,
and nothing in the user interface knows about it:

- `Rpcs3Installation` finds the program, its folders and its settings.
- `Rpcs3Scanner` creates a launch item for each game. It runs in another thread, because
  `get_library_launch_items` can use `await`. `ParamSfo` and `DiscImage` read its file formats.
- `Rpcs3Library` returns these items, removes games that are gone, and sets the emblem.

To provide artwork for games of other libraries, write a [Box Art plugin](boxart_plugin.md).

## Settings of games

Settings of a game are saved in the section `game.<ID>` of `settings.cfg`. Use
`SettingsManager.get_library_value` and `set_library_value` instead of the name of the section.

Old versions used the name of the game in lower case. These sections are still read, but only
if no other game in the library has that name. Otherwise they are ignored, because it is not
known which game they belong to. Keys that end with a library, like `command.steam`, are only
compared with games of that library. The old values are copied when a setting of the game is
changed for the first time. The old section is never changed.
