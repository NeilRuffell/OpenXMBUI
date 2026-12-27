# InputManager

**Inherits:** [Node](https://docs.godotengine.org/en/stable/classes/class_node.html)

Manages global input
## Description

The InputManager class is responsible for handling global input that should happen everywhere in the application, regardless of the current menu. Examples include opening up the main or quick bar menus.
To include this functionality, add this as a node to the root node in the scene tree.
## Properties

| Type | Name | Default |
| ---- | ---- | ------- |
| [AudioManager](../AudioManager) | [audio_manager](./#audio_manager) | <unknown> |
| [InputPlumberInstance](../InputPlumberInstance) | [input_plumber](./#input_plumber) | <unknown> |
| [LaunchManager](../LaunchManager) | [launch_manager](./#launch_manager) | <unknown> |
| [StateMachine](../StateMachine) | [state_machine](./#state_machine) | <unknown> |
| [State](../State) | [in_game_state](./#in_game_state) | <Object> |
| [Dictionary](https://docs.godotengine.org/en/stable/classes/class_dictionary.html) | [actions_pressed](./#actions_pressed) | {} |
| [int](https://docs.godotengine.org/en/stable/classes/class_int.html) | [current_touches](./#current_touches) | 0 |
| [CustomLogger](../CustomLogger) | [logger](./#logger) | <unknown> |

## Methods

| Returns | Signature |
| ------- | --------- |
| [String](https://docs.godotengine.org/en/stable/classes/class_string.html) | [get_default_global_profile_path](./#get_default_global_profile_path)() |
| [bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) | [is_inputplumber_event](./#is_inputplumber_event)(event: [InputEvent](https://docs.godotengine.org/en/stable/classes/class_inputevent.html)) |
| [bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) | [is_action_pressed](./#is_action_pressed)(action: [String](https://docs.godotengine.org/en/stable/classes/class_string.html)) |
| void | [action_release](./#action_release)(dbus_path: [String](https://docs.godotengine.org/en/stable/classes/class_string.html), action: [String](https://docs.godotengine.org/en/stable/classes/class_string.html), strength: [float](https://docs.godotengine.org/en/stable/classes/class_float.html) = 1.0) |
| void | [action_press](./#action_press)(dbus_path: [String](https://docs.godotengine.org/en/stable/classes/class_string.html), action: [String](https://docs.godotengine.org/en/stable/classes/class_string.html), strength: [float](https://docs.godotengine.org/en/stable/classes/class_float.html) = 1.0) |


------------------

## Property Descriptions

### `audio_manager`


[AudioManager](../AudioManager) audio_manager


The audio manager to use to adjust the audio when audio input events happen.
### `input_plumber`


[InputPlumberInstance](../InputPlumberInstance) input_plumber


InputPlumber receives and sends DBus input events.
### `launch_manager`


[LaunchManager](../LaunchManager) launch_manager


LaunchManager provides context on the currently running app so we can switch profiles
### `state_machine`


[StateMachine](../StateMachine) state_machine


The Global State Machine
### `in_game_state`


[State](../State) in_game_state


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `actions_pressed`


[Dictionary](https://docs.godotengine.org/en/stable/classes/class_dictionary.html) actions_pressed = <span style="color: red;">{}</span>


Map of pressed actions to prevent double inputs
### `current_touches`


[int](https://docs.godotengine.org/en/stable/classes/class_int.html) current_touches = <span style="color: red;">0</span>


Number of currently pressed touches
### `logger`


[CustomLogger](../CustomLogger) logger


Will show logger events with the prefix InputManager



------------------

## Method Descriptions

### `get_default_global_profile_path()`


[String](https://docs.godotengine.org/en/stable/classes/class_string.html) **get_default_global_profile_path**()


!!! note
    There is currently no description for this method. Please help us by contributing one!

### `is_inputplumber_event()`


[bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) **is_inputplumber_event**(event: [InputEvent](https://docs.godotengine.org/en/stable/classes/class_inputevent.html))


Returns true if the given event is an InputPlumber event
### `is_action_pressed()`


[bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) **is_action_pressed**(action: [String](https://docs.godotengine.org/en/stable/classes/class_string.html))


Returns true if the given action is currently pressed. If InputPlumber is not running, then Godot's Input system will be used to check if the action is pressed. Otherwise, the input manager will track the state of the action.
### `action_release()`


void **action_release**(dbus_path: [String](https://docs.godotengine.org/en/stable/classes/class_string.html), action: [String](https://docs.godotengine.org/en/stable/classes/class_string.html), strength: [float](https://docs.godotengine.org/en/stable/classes/class_float.html) = 1.0)


Queue a release event for the given action
### `action_press()`


void **action_press**(dbus_path: [String](https://docs.godotengine.org/en/stable/classes/class_string.html), action: [String](https://docs.godotengine.org/en/stable/classes/class_string.html), strength: [float](https://docs.godotengine.org/en/stable/classes/class_float.html) = 1.0)


Queue a pressed event for the given action
