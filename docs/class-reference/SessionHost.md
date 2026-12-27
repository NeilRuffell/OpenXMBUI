# SessionHost

**Inherits:** [Node](https://docs.godotengine.org/en/stable/classes/class_node.html)

Hosts everything that does not depend on the user interface
## Description

The [SessionHost](../SessionHost) owns the nodes that drive Gamescope, InputPlumber, the library, plugins and system services, and decides whether the launcher or the running app has input. The user interface is a separate scene, called a shell, that is mounted with [method mount_shell](https://docs.godotengine.org/en/stable/classes/class_method mount_shell.html).
A shell is a [Control](https://docs.godotengine.org/en/stable/classes/class_control.html) in the "main" node group. It uses the manager resources directly, follows the states of the global state machine, and opens its menus in response to the request signals of the [InputManager](../InputManager):
- It pushes the "menu" state when it is ready to be used.
- It pushes the "popup" state to open an overlay over a running app, and removes the state to close it.
- It calls [method shutdown](https://docs.godotengine.org/en/stable/classes/class_method shutdown.html) to exit.
## Properties

| Type | Name | Default |
| ---- | ---- | ------- |
| [Platform](../Platform) | [platform](./#platform) | <unknown> |
| [GamescopeInstance](../GamescopeInstance) | [gamescope](./#gamescope) | <unknown> |
| [LibraryManager](../LibraryManager) | [library_manager](./#library_manager) | <unknown> |
| [SettingsManager](../SettingsManager) | [settings_manager](./#settings_manager) | <unknown> |
| [InputPlumberInstance](../InputPlumberInstance) | [input_plumber](./#input_plumber) | <unknown> |
| [LaunchManager](../LaunchManager) | [launch_manager](./#launch_manager) | <unknown> |
| [StateMachine](../StateMachine) | [state_machine](./#state_machine) | <Object> |
| [StateMachine](../StateMachine) | [popup_state_machine](./#popup_state_machine) | <Object> |
| [State](../State) | [menu_state](./#menu_state) | <Object> |
| [State](../State) | [popup_state](./#popup_state) | <Object> |
| [State](../State) | [in_game_state](./#in_game_state) | <Object> |
| [State](../State) | [osk_state](./#osk_state) | <Object> |
| [int](https://docs.godotengine.org/en/stable/classes/class_int.html) | [window_id](./#window_id) | 0 |
| [InputManager](../InputManager) | [input_manager](./#input_manager) |  |
| [bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) | [is_app_visible](./#is_app_visible) | false |
| [CustomLogger](../CustomLogger) | [logger](./#logger) | <unknown> |

## Methods

| Returns | Signature |
| ------- | --------- |
| void | [mount_shell](./#mount_shell)(shell: [Control](https://docs.godotengine.org/en/stable/classes/class_control.html)) |
| void | [shutdown](./#shutdown)() |


------------------

## Property Descriptions

### `platform`


[Platform](../Platform) platform


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `gamescope`


[GamescopeInstance](../GamescopeInstance) gamescope


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `library_manager`


[LibraryManager](../LibraryManager) library_manager


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `settings_manager`


[SettingsManager](../SettingsManager) settings_manager


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `input_plumber`


[InputPlumberInstance](../InputPlumberInstance) input_plumber


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `launch_manager`


[LaunchManager](../LaunchManager) launch_manager


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `state_machine`


[StateMachine](../StateMachine) state_machine


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `popup_state_machine`


[StateMachine](../StateMachine) popup_state_machine


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `menu_state`


[State](../State) menu_state


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `popup_state`


[State](../State) popup_state


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `in_game_state`


[State](../State) in_game_state


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `osk_state`


[State](../State) osk_state


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `window_id`


[int](https://docs.godotengine.org/en/stable/classes/class_int.html) window_id = <span style="color: red;">0</span>


The window of this application, or zero if it was not found
### `input_manager`


[InputManager](../InputManager) input_manager


Emits the requests to open menus
### `is_app_visible`


[bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) is_app_visible = <span style="color: red;">false</span>


Whether Gamescope is showing the window of an app
### `logger`


[CustomLogger](../CustomLogger) logger


!!! note
    There is currently no description for this property. Please help us by contributing one!




------------------

## Method Descriptions

### `mount_shell()`


void **mount_shell**(shell: [Control](https://docs.godotengine.org/en/stable/classes/class_control.html))


Add the given user interface to the session. This should be called before the session enters the scene tree, so plugins can find the shell when they start.
### `shutdown()`


void **shutdown**()


Stop all apps that were launched by this session and exit
