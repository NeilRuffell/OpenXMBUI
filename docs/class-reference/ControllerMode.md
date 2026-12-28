# ControllerMode

**Inherits:** [RefCounted](https://docs.godotengine.org/en/stable/classes/class_refcounted.html)

Chooses what kind of controller Windows games get
## Description

Apps always get filtered input, see [ControllerInstance](../ControllerInstance). Other apps are not affected by this, because they can use all features of a controller in both modes.
Proton only offers a DualShock 4 or DualSense in one of two ways. Steam Input is independent of this. The user configures it for each game in Steam.
## Properties

| Type | Name | Default |
| ---- | ---- | ------- |
| [SettingsManager](../SettingsManager) | [settings_manager](./#settings_manager) | <unknown> |

## Methods

| Returns | Signature |
| ------- | --------- |
| [bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) | [is_steam_game](./#is_steam_game)(item: [LibraryLaunchItem](../LibraryLaunchItem)) |
| [String](https://docs.godotengine.org/en/stable/classes/class_string.html) | [get_choice](./#get_choice)(item: [LibraryLaunchItem](../LibraryLaunchItem)) |
| void | [set_choice](./#set_choice)(item: [LibraryLaunchItem](../LibraryLaunchItem), choice: [String](https://docs.godotengine.org/en/stable/classes/class_string.html)) |
| [Dictionary](https://docs.godotengine.org/en/stable/classes/class_dictionary.html) | [get_environment](./#get_environment)(item: [LibraryLaunchItem](../LibraryLaunchItem)) |
| [Dictionary](https://docs.godotengine.org/en/stable/classes/class_dictionary.html) | [get_steam_environment](./#get_steam_environment)() |


------------------

## Property Descriptions

### `settings_manager`


[SettingsManager](../SettingsManager) settings_manager


!!! note
    There is currently no description for this property. Please help us by contributing one!




------------------

## Method Descriptions

### `is_steam_game()`


[bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) **is_steam_game**(item: [LibraryLaunchItem](../LibraryLaunchItem))


!!! note
    There is currently no description for this method. Please help us by contributing one!

### `get_choice()`


[String](https://docs.godotengine.org/en/stable/classes/class_string.html) **get_choice**(item: [LibraryLaunchItem](../LibraryLaunchItem))


Returns the choice of the user for the given game, which is one of [constant CHOICES](https://docs.godotengine.org/en/stable/classes/class_constant choices.html)
### `set_choice()`


void **set_choice**(item: [LibraryLaunchItem](../LibraryLaunchItem), choice: [String](https://docs.godotengine.org/en/stable/classes/class_string.html))


Save the choice of the user. It is used the next time the game is launched, or the next time Steam starts.
### `get_environment()`


[Dictionary](https://docs.godotengine.org/en/stable/classes/class_dictionary.html) **get_environment**(item: [LibraryLaunchItem](../LibraryLaunchItem))


Returns the environment variables to launch the given game with
### `get_steam_environment()`


[Dictionary](https://docs.godotengine.org/en/stable/classes/class_dictionary.html) **get_steam_environment**()


Returns the environment variables to start the Steam client with
