# XmbMenu

**Inherits:** [RefCounted](https://docs.godotengine.org/en/stable/classes/class_refcounted.html)

Provides the entries of the XMB and connects them to the services of the session
## Properties

| Type | Name | Default |
| ---- | ---- | ------- |
| [AudioManager](../AudioManager) | [audio_manager](./#audio_manager) | <unknown> |
| [BoxArtManager](../BoxArtManager) | [boxart_manager](./#boxart_manager) | <unknown> |
| [DisplayManager](../DisplayManager) | [display_manager](./#display_manager) | <unknown> |
| [HardwareManager](../HardwareManager) | [hardware_manager](./#hardware_manager) | <unknown> |
| [ControllerInstance](../ControllerInstance) | [controllers](./#controllers) | <unknown> |
| [LaunchManager](../LaunchManager) | [launch_manager](./#launch_manager) | <unknown> |
| [LibraryManager](../LibraryManager) | [library_manager](./#library_manager) | <unknown> |
| [Platform](../Platform) | [platform](./#platform) | <unknown> |
| [SettingsManager](../SettingsManager) | [settings_manager](./#settings_manager) | <unknown> |
| [Version](../Version) | [version](./#version) | <unknown> |
| [CustomLogger](../CustomLogger) | [logger](./#logger) | <unknown> |

## Methods

| Returns | Signature |
| ------- | --------- |
| void | [focus_quit](./#focus_quit)() |
| void | [focus_launched](./#focus_launched)() |
| void | [turn_off](./#turn_off)() |
| [XmbEntry[]](../XmbEntry) | [create_quick_actions](./#create_quick_actions)() |


------------------

## Property Descriptions

### `audio_manager`


[AudioManager](../AudioManager) audio_manager


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `boxart_manager`


[BoxArtManager](../BoxArtManager) boxart_manager


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `display_manager`


[DisplayManager](../DisplayManager) display_manager


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `hardware_manager`


[HardwareManager](../HardwareManager) hardware_manager


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `controllers`


[ControllerInstance](../ControllerInstance) controllers


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `launch_manager`


[LaunchManager](../LaunchManager) launch_manager


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `library_manager`


[LibraryManager](../LibraryManager) library_manager


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `platform`


[Platform](../Platform) platform


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `settings_manager`


[SettingsManager](../SettingsManager) settings_manager


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `version`


[Version](../Version) version


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `logger`


[CustomLogger](../CustomLogger) logger


!!! note
    There is currently no description for this property. Please help us by contributing one!




------------------

## Method Descriptions

### `focus_quit()`


void **focus_quit**()


Focus the entry that quits the running game
### `focus_launched()`


void **focus_launched**()


Focus the game that was launched or resumed last
### `turn_off()`


void **turn_off**()


Turn off the system after the user has confirmed it
### `create_quick_actions()`


[XmbEntry[]](../XmbEntry) **create_quick_actions**()


Returns the actions that are shown while the PS button is held
