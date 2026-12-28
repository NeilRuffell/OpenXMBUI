# GameResolution

**Inherits:** [RefCounted](https://docs.godotengine.org/en/stable/classes/class_refcounted.html)

Runs games at a resolution that differs from that of the user interface
## Description

Gamescope has separate XWayland instances for the user interface and for games. This changes the size of the one for games and lets Gamescope scale the picture. The choice of the user is saved for every game. All running games share one XWayland instance, so only a game that is started alone can change its size.
## Properties

| Type | Name | Default |
| ---- | ---- | ------- |
| [GamescopeInstance](../GamescopeInstance) | [gamescope](./#gamescope) | <unknown> |
| [SettingsManager](../SettingsManager) | [settings_manager](./#settings_manager) | <unknown> |
| [CustomLogger](../CustomLogger) | [logger](./#logger) | <unknown> |

## Methods

| Returns | Signature |
| ------- | --------- |
| [bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) | [is_supported](./#is_supported)() |
| [String](https://docs.godotengine.org/en/stable/classes/class_string.html) | [get_choice](./#get_choice)(item: [LibraryLaunchItem](../LibraryLaunchItem)) |
| void | [set_choice](./#set_choice)(item: [LibraryLaunchItem](../LibraryLaunchItem), choice: [String](https://docs.godotengine.org/en/stable/classes/class_string.html)) |
| [int](https://docs.godotengine.org/en/stable/classes/class_int.html) | [apply](./#apply)(item: [LibraryLaunchItem](../LibraryLaunchItem)) |
| void | [restore](./#restore)() |


------------------

## Property Descriptions

### `gamescope`


[GamescopeInstance](../GamescopeInstance) gamescope


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `settings_manager`


[SettingsManager](../SettingsManager) settings_manager


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `logger`


[CustomLogger](../CustomLogger) logger


!!! note
    There is currently no description for this property. Please help us by contributing one!




------------------

## Method Descriptions

### `is_supported()`


[bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) **is_supported**()


Returns whether the resolution of games can be changed without affecting the user interface
### `get_choice()`


[String](https://docs.godotengine.org/en/stable/classes/class_string.html) **get_choice**(item: [LibraryLaunchItem](../LibraryLaunchItem))


Returns the choice of the user for the given game, which is one of [constant CHOICES](https://docs.godotengine.org/en/stable/classes/class_constant choices.html)
### `set_choice()`


void **set_choice**(item: [LibraryLaunchItem](../LibraryLaunchItem), choice: [String](https://docs.godotengine.org/en/stable/classes/class_string.html))


Save the choice of the user. It is used the next time the game is launched.
### `apply()`


[int](https://docs.godotengine.org/en/stable/classes/class_int.html) **apply**(item: [LibraryLaunchItem](../LibraryLaunchItem))


Change to the resolution that was chosen for the given game. Returns after the change was verified. The resolution is not changed if this fails.
### `restore()`


void **restore**()


Return to the resolution from before [method apply](https://docs.godotengine.org/en/stable/classes/class_method apply.html)
