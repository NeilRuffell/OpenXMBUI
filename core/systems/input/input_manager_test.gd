extends GutTest

const PAD := "event1"

var controllers := load("res://core/systems/input/controllers.tres") as ControllerInstance
var state_machine := load("res://assets/state/state_machines/global_state_machine.tres") as StateMachine

var input_manager: InputManager
var received: Array[String]


func before_each() -> void:
	assert_eq(controllers.start_mock(), OK)
	received = []
	var listener := Listener.new()
	listener.received = received
	add_child_autofree(listener)
	input_manager = (load("res://core/systems/input/input_manager.tscn") as PackedScene).instantiate()
	add_child_autofree(input_manager)
	watch_signals(input_manager)


func after_each() -> void:
	controllers.stop()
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


func test_cancelled_guide_does_not_request_the_menu() -> void:
	controllers.button_changed.emit("ogui_guide", true, false, PAD)
	controllers.button_changed.emit("ogui_guide", false, true, PAD)
	await wait_frames(3)
	assert_signal_not_emitted(input_manager, "menu_requested")
	assert_false(input_manager.is_action_pressed("ogui_guide"))

	await _send("ogui_guide", true)
	await _send("ogui_guide", false)
	assert_signal_emit_count(input_manager, "menu_requested", 1, "the next press should work")


func test_controller_input_is_not_duplicated() -> void:
	const BTN_SOUTH := 0x130
	controllers.mock_connect(PAD, "Controller")
	await wait_seconds(0.2)
	watch_signals(controllers)
	controllers.mock_button(PAD, BTN_SOUTH, true)
	_send_godot_button(true)
	await wait_seconds(0.2)
	controllers.mock_button(PAD, BTN_SOUTH, false)
	_send_godot_button(false)
	await wait_seconds(0.2)
	assert_signal_emit_count(controllers, "button_changed", 2)
	assert_eq(received, ["ogui_south", "ui_accept"] as Array[String])


func test_godot_input_is_only_used_without_the_broker() -> void:
	_send_godot_button(true)
	_send_godot_button(false)
	await wait_seconds(0.1)
	assert_eq(received, [] as Array[String])

	controllers.stop()
	_send_godot_button(true)
	_send_godot_button(false)
	await wait_seconds(0.1)
	assert_eq(received, ["ogui_south", "ui_accept"] as Array[String])


func test_released_controllers_have_no_input() -> void:
	const BTN_SOUTH := 0x130
	controllers.mock_connect(PAD, "Controller")
	controllers.set_released(PAD, true)
	controllers.mock_button(PAD, BTN_SOUTH, true)
	controllers.mock_button(PAD, BTN_SOUTH, false)
	_send_godot_button(true)
	_send_godot_button(false)
	await wait_seconds(0.1)
	assert_eq(received, [] as Array[String])

	controllers.set_released(PAD, false)
	controllers.mock_button(PAD, BTN_SOUTH, true)
	await wait_seconds(0.1)
	assert_eq(received, ["ogui_south", "ui_accept"] as Array[String])


# Only exists in this process
func _send_godot_button(is_pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = JOY_BUTTON_A
	event.pressed = is_pressed
	Input.parse_input_event(event)


# Listens like a menu does, after the input manager
class Listener extends Node:
	var received: Array[String]

	func _input(event: InputEvent) -> void:
		for action: String in ["ogui_south", "ui_accept"]:
			if event.is_action_pressed(action) and (event is InputEventAction or action == "ogui_south"):
				received.append(action)
