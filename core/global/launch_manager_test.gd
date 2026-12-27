extends GutTest

var launch_manager := load("res://core/global/launch_manager.tres") as LaunchManager
var state_machine := load("res://assets/state/state_machines/global_state_machine.tres") as StateMachine
var in_game_state := load("res://assets/state/states/in_game.tres") as State
var popup_state := load("res://assets/state/states/popup.tres") as State
var menu_state := load("res://assets/state/states/menu.tres") as State

var xwayland: GamescopeXWayland
var window_id: int


func before_each() -> void:
	xwayland = launch_manager._xwayland_ogui
	window_id = launch_manager._ogui_window_id
	if xwayland and window_id > 0:
		xwayland.set_overlay(window_id, 0)


func after_each() -> void:
	launch_manager.should_manage_overlay = true
	state_machine.clear_states()


func _is_missing_gamescope() -> bool:
	if xwayland and window_id > 0:
		return false
	pending("Gamescope is required to run this test")
	return true


func test_overlay_disabled_after_app_exits() -> void:
	if _is_missing_gamescope():
		return
	state_machine.set_state([in_game_state])
	assert_eq(xwayland.get_overlay(window_id), 1, "should be an overlay in-game")

	state_machine.remove_state(in_game_state)
	assert_eq(xwayland.get_overlay(window_id), 0, "should not be an overlay in the launcher")


func test_overlay_kept_while_menu_is_open_in_game() -> void:
	if _is_missing_gamescope():
		return
	state_machine.set_state([in_game_state])
	state_machine.push_state(popup_state)
	assert_eq(xwayland.get_overlay(window_id), 1, "should be an overlay with a popup open")

	state_machine.remove_state(popup_state)
	state_machine.push_state(menu_state)
	assert_eq(xwayland.get_overlay(window_id), 1, "should be an overlay with a menu open")


func test_overlay_disabled_when_app_exits_with_menu_open() -> void:
	if _is_missing_gamescope():
		return
	state_machine.set_state([in_game_state])
	state_machine.push_state(popup_state)
	state_machine.remove_state(in_game_state)
	assert_eq(xwayland.get_overlay(window_id), 0, "should not be an overlay in the launcher")


func test_overlay_untouched_when_not_managed() -> void:
	if _is_missing_gamescope():
		return
	launch_manager.should_manage_overlay = false
	xwayland.set_overlay(window_id, 1)
	state_machine.set_state([in_game_state])
	state_machine.remove_state(in_game_state)
	assert_eq(xwayland.get_overlay(window_id), 1, "should not change the overlay")
