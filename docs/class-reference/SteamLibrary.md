# SteamLibrary

**Inherits:** [Library](../Library)

Runs Steam in the background of the session and launches its games
## Description

Can be turned off with [code](https://docs.godotengine.org/en/stable/classes/class_code.html)OPENXMBUI_STEAM=0[/code](https://docs.godotengine.org/en/stable/classes/class_/code.html). The [code](https://docs.godotengine.org/en/stable/classes/class_code.html)steam-session[/code](https://docs.godotengine.org/en/stable/classes/class_/code.html) program does everything that involves processes and files of Steam. This keeps the windows of the client out of the way and passes its notices on.
Steam only runs once for each user. A client that was started on the desktop is not touched until the user agrees, see [method take_over](https://docs.godotengine.org/en/stable/classes/class_method take_over.html).
## Properties

| Type | Name | Default |
| ---- | ---- | ------- |
| [ControllerInstance](../ControllerInstance) | [controllers](./#controllers) | <unknown> |
| [GamescopeInstance](../GamescopeInstance) | [gamescope](./#gamescope) | <unknown> |
| [LaunchManager](../LaunchManager) | [launch_manager](./#launch_manager) | <unknown> |

## Methods

| Returns | Signature |
| ------- | --------- |
| [bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) | [is_enabled](./#is_enabled)() |
| [String](https://docs.godotengine.org/en/stable/classes/class_string.html) | [get_program](./#get_program)() |
| [PackedInt64Array](https://docs.godotengine.org/en/stable/classes/class_packedint64array.html) | [get_pids](./#get_pids)(app_id: [int](https://docs.godotengine.org/en/stable/classes/class_int.html) = 0) |
| [bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) | [is_on_desktop](./#is_on_desktop)() |
| [int](https://docs.godotengine.org/en/stable/classes/class_int.html) | [take_over](./#take_over)() |
| [int](https://docs.godotengine.org/en/stable/classes/class_int.html) | [start_client](./#start_client)() |
| [LibraryLaunchItem[]](../LibraryLaunchItem) | [get_library_launch_items](./#get_library_launch_items)() |
| [PackedStringArray](https://docs.godotengine.org/en/stable/classes/class_packedstringarray.html) | [get_artwork_paths](./#get_artwork_paths)(item: [LibraryLaunchItem](../LibraryLaunchItem), kind: [int](https://docs.godotengine.org/en/stable/classes/class_int.html)) |
| [bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) | [has_input_settings](./#has_input_settings)(item: [LibraryLaunchItem](../LibraryLaunchItem)) |
| void | [kill_game](./#kill_game)(item: [LibraryLaunchItem](../LibraryLaunchItem)) |
| [LibraryLaunchItem](../LibraryLaunchItem) | [create_input_settings_item](./#create_input_settings_item)(game: [LibraryLaunchItem](../LibraryLaunchItem)) |
| [bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) | [is_input_settings_item](./#is_input_settings_item)(item: [LibraryLaunchItem](../LibraryLaunchItem)) |
| void | [stop](./#stop)() |


------------------

## Property Descriptions

### `controllers`


[ControllerInstance](../ControllerInstance) controllers


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `gamescope`


[GamescopeInstance](../GamescopeInstance) gamescope


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `launch_manager`


[LaunchManager](../LaunchManager) launch_manager


!!! note
    There is currently no description for this property. Please help us by contributing one!




------------------

## Method Descriptions

### `is_enabled()`


[bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) **is_enabled**()


!!! note
    There is currently no description for this method. Please help us by contributing one!

### `get_program()`


[String](https://docs.godotengine.org/en/stable/classes/class_string.html) **get_program**()


Returns the path of the program, or an empty string if it was not built
### `get_pids()`


[PackedInt64Array](https://docs.godotengine.org/en/stable/classes/class_packedint64array.html) **get_pids**(app_id: [int](https://docs.godotengine.org/en/stable/classes/class_int.html) = 0)


Returns the processes of a running game, or of the client if there is no app ID
### `is_on_desktop()`


[bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) **is_on_desktop**()


Returns true if the client was started on the desktop instead of this session
### `take_over()`


[int](https://docs.godotengine.org/en/stable/classes/class_int.html) **take_over**()


Close the client of the desktop and start it in this session. Only call this if the user has agreed to it. Returns an error if a game is running there, or if it does not exit.
### `start_client()`


[int](https://docs.godotengine.org/en/stable/classes/class_int.html) **start_client**()


Start the client if it is not running, and wait until it accepts commands
### `get_library_launch_items()`


[LibraryLaunchItem[]](../LibraryLaunchItem) **get_library_launch_items**()


!!! note
    There is currently no description for this method. Please help us by contributing one!

### `get_artwork_paths()`


[PackedStringArray](https://docs.godotengine.org/en/stable/classes/class_packedstringarray.html) **get_artwork_paths**(item: [LibraryLaunchItem](../LibraryLaunchItem), kind: [int](https://docs.godotengine.org/en/stable/classes/class_int.html))


!!! note
    There is currently no description for this method. Please help us by contributing one!

### `has_input_settings()`


[bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) **has_input_settings**(item: [LibraryLaunchItem](../LibraryLaunchItem))


Returns true if Steam has controller settings for the given game, which can be one that the user has added to Steam
### `kill_game()`


void **kill_game**(item: [LibraryLaunchItem](../LibraryLaunchItem))


End all processes of the given game at once, but not the client
### `create_input_settings_item()`


[LibraryLaunchItem](../LibraryLaunchItem) **create_input_settings_item**(game: [LibraryLaunchItem](../LibraryLaunchItem))


Create an item that opens the controller settings of the given game in Steam. It belongs to the game, so the menu returns to the game afterwards.
### `is_input_settings_item()`


[bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) **is_input_settings_item**(item: [LibraryLaunchItem](../LibraryLaunchItem))


Returns true if the given item opens the controller settings of a game
### `stop()`


void **stop**()


Ask Steam to exit, and wait until it has
