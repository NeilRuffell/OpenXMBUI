extends GutTest

const SESSION_HOST := preload("res://core/systems/session/session_host.tscn")
const MainScript := preload("res://core/main.gd")

var controllers := load("res://core/systems/input/controllers.tres") as ControllerInstance
var state_machine := load("res://assets/state/state_machines/global_state_machine.tres") as StateMachine
var menu_state := load("res://assets/state/states/menu.tres") as State
var popup_state := load("res://assets/state/states/popup.tres") as State
var in_game_state := load("res://assets/state/states/in_game.tres") as State

var session: SessionHost


func before_each() -> void:
	session = SESSION_HOST.instantiate() as SessionHost


func after_each() -> void:
	session.free()
	state_machine.clear_states()


func _get_card_ui_nodes(node: Node) -> Array[String]:
	var found: Array[String] = []
	var script := node.get_script() as Script
	var paths := [node.scene_file_path, script.resource_path if script else ""]
	for path: String in paths:
		if path.begins_with("res://core/ui/card_ui"):
			found.append(path)
	for child in node.get_children():
		found.append_array(_get_card_ui_nodes(child))
	return found


func test_session_does_not_contain_card_ui() -> void:
	assert_eq(_get_card_ui_nodes(session), [] as Array[String])


func test_services_handle_input_before_the_shell() -> void:
	var shell := Control.new()
	session.mount_shell(shell)
	var nodes := session.get_children()
	assert_lt(shell.get_index(), session.input_manager.get_index(), "input reaches the last node first")
	assert_eq(nodes[-1], session.input_manager as Node, "the input manager should be last")
	assert_gt(shell.get_index(), session.get_node("PluginManager").get_index())


func test_shells_are_in_the_main_group() -> void:
	for shell_name: String in MainScript.SHELLS:
		var scene := load(MainScript.SHELLS[shell_name]) as PackedScene
		assert_not_null(scene, shell_name)
		if not scene:
			continue
		var groups := scene.get_state().get_node_groups(0)
		assert_has(groups, "main", shell_name)


func test_minimal_shell_runs_without_card_ui() -> void:
	var shell := (load(MainScript.SHELLS["minimal"]) as PackedScene).instantiate() as MinimalShell
	session.mount_shell(shell)
	get_tree().root.add_child(session)
	await wait_frames(5)

	assert_eq(state_machine.current_state(), menu_state)
	assert_eq(_get_card_ui_nodes(get_tree().root), [] as Array[String])
	assert_true(shell.launcher.visible)

	state_machine.set_state([in_game_state])
	assert_false(shell.launcher.visible, "the launcher should not cover the app")
	assert_false(shell.overlay.visible)

	session.input_manager.menu_requested.emit()
	assert_true(shell.overlay.visible, "the overlay should open")
	session.input_manager.menu_requested.emit()
	assert_false(shell.overlay.visible, "the overlay should close")

	session.input_manager.menu_requested.emit()
	state_machine.remove_state(in_game_state)
	assert_false(shell.overlay.visible, "the overlay should close when the app exits")
	assert_true(shell.launcher.visible)


func test_input_follows_the_in_game_state() -> void:
	state_machine.set_state([in_game_state])
	assert_false(controllers.is_capturing)

	state_machine.push_state(popup_state)
	assert_true(controllers.is_capturing)

	state_machine.remove_state(popup_state)
	assert_false(controllers.is_capturing)


func test_app_exit_with_overlay_open_returns_to_the_menu() -> void:
	state_machine.set_state([in_game_state])
	state_machine.push_state(popup_state)
	state_machine.remove_state(in_game_state)
	assert_eq(state_machine.stack(), [menu_state] as Array[State])
	assert_true(controllers.is_capturing)


func test_controllers_follow_the_session() -> void:
	add_child(session)
	assert_true(controllers.is_running())
	remove_child(session)
	assert_false(controllers.is_running(), "controllers should be released with the session")


func test_guide_opens_and_closes_the_overlay_of_an_app() -> void:
	const BTN_DPAD_UP := 0x220
	const BTN_MODE := 0x13c
	const PAD := "event1"
	var shell := (load(MainScript.SHELLS["minimal"]) as PackedScene).instantiate() as MinimalShell
	session.mount_shell(shell)
	add_child(session)
	await wait_frames(2)
	controllers.mock_connect(PAD, "Controller")
	state_machine.set_state([in_game_state])
	await wait_frames(10)

	await _tap(PAD, BTN_DPAD_UP)
	assert_eq(controllers.mock_get_app_events(PAD), 2, "the app should have input")
	await _tap(PAD, BTN_MODE)
	assert_true(shell.overlay.visible, "the guide button should open the overlay")

	var count := controllers.mock_get_app_events(PAD)
	await _tap(PAD, BTN_DPAD_UP)
	assert_eq(controllers.mock_get_app_events(PAD), count, "the app should not have input")

	await _tap(PAD, BTN_MODE)
	assert_false(shell.overlay.visible, "the guide button should close the overlay")
	assert_eq(controllers.mock_get_app_events(PAD), count)
	await _tap(PAD, BTN_DPAD_UP)
	assert_eq(controllers.mock_get_app_events(PAD), count + 2, "the app should have input again")


func _tap(id: String, code: int) -> void:
	for is_pressed: bool in [true, false]:
		controllers.mock_button(id, code, is_pressed)
		await wait_seconds(0.15)
