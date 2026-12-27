extends GutTest

var input_plumber := load("res://core/systems/input/input_plumber.tres") as InputPlumberInstance
var state_machine := load("res://assets/state/state_machines/global_state_machine.tres") as StateMachine
var in_game_state := load("res://assets/state/states/in_game.tres") as State

var input_manager: InputManager


func before_each() -> void:
	input_manager = (load("res://core/systems/input/input_manager.tscn") as PackedScene).instantiate()
	add_child_autofree(input_manager)
	watch_signals(input_manager)


func after_each() -> void:
	state_machine.clear_states()


func _send(action: String, pressed: bool) -> void:
	if pressed:
		input_manager.action_press("test", action)
	else:
		input_manager.action_release("test", action)
	Input.flush_buffered_events()
	await wait_frames(2)


func test_guide_requests_the_menu() -> void:
	await _send("ogui_guide", true)
	assert_signal_not_emitted(input_manager, "menu_requested")
	await _send("ogui_guide", false)
	assert_signal_emit_count(input_manager, "menu_requested", 1)


func test_unhandled_guide_gives_input_back_to_the_app() -> void:
	state_machine.set_state([in_game_state])
	input_plumber.set_intercept_mode(InputPlumberInstance.INTERCEPT_MODE_ALL)
	await _send("ogui_guide", true)
	await _send("ogui_guide", false)
	assert_eq(input_plumber.intercept_mode, InputPlumberInstance.INTERCEPT_MODE_PASS)
