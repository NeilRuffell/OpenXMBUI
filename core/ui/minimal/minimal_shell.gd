extends Control
class_name MinimalShell

## Diagnostic user interface
##
## Shows the least that is needed to use a [SessionHost]: the state of the session,
## a list of apps to launch, and an overlay for the running app.

var gamescope := load("res://core/systems/gamescope/gamescope.tres") as GamescopeInstance
var input_plumber := load("res://core/systems/input/input_plumber.tres") as InputPlumberInstance
var launch_manager := load("res://core/global/launch_manager.tres") as LaunchManager
var library_manager := load("res://core/global/library_manager.tres") as LibraryManager
var state_machine := load("res://assets/state/state_machines/global_state_machine.tres") as StateMachine
var menu_state := load("res://assets/state/states/menu.tres") as State
var popup_state := load("res://assets/state/states/popup.tres") as State
var in_game_state := load("res://assets/state/states/in_game.tres") as State

@onready var session := get_tree().get_first_node_in_group("session_host") as SessionHost
@onready var launcher := $%Launcher as Control
@onready var status := $%Status as Label
@onready var app_list := $%AppList as VBoxContainer
@onready var exit_button := $%ExitButton as Button
@onready var overlay := $%Overlay as Control
@onready var resume_button := $%ResumeButton as Button
@onready var stop_button := $%StopButton as Button

var logger := Log.get_logger("MinimalShell", Log.LEVEL.INFO)


func _ready() -> void:
	if not session:
		logger.error("No session host found. This shell can only be used as part of a session.")
		return
	session.input_manager.menu_requested.connect(_on_menu_requested)
	state_machine.state_changed.connect(_on_state_changed)
	library_manager.library_loaded.connect(_on_library_loaded)
	exit_button.pressed.connect(session.shutdown)
	resume_button.pressed.connect(_close_overlay)
	stop_button.pressed.connect(_on_stop_pressed)

	state_machine.push_state.call_deferred(menu_state)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ogui_east") and overlay.visible:
		_close_overlay()
		get_viewport().set_input_as_handled()


func _on_menu_requested() -> void:
	var state := state_machine.current_state()
	if state == in_game_state:
		state_machine.push_state(popup_state)
	elif state == popup_state:
		_close_overlay()


func _close_overlay() -> void:
	state_machine.remove_state(popup_state)


func _on_stop_pressed() -> void:
	for app in launch_manager.get_running():
		launch_manager.stop(app)


func _on_state_changed(_from: State, to: State) -> void:
	var is_in_game := state_machine.has_state(in_game_state)
	launcher.visible = not is_in_game
	overlay.visible = is_in_game and to == popup_state
	_update_status()
	if overlay.visible:
		resume_button.grab_focus()
	elif launcher.visible:
		_focus_launcher()


func _focus_launcher() -> void:
	var button := app_list.get_child(0) as Button if app_list.get_child_count() > 0 else exit_button
	button.grab_focus()


func _on_library_loaded(_library_id: String) -> void:
	for child in app_list.get_children():
		app_list.remove_child(child)
		child.queue_free()
	for item in library_manager.get_library_items():
		if item.launch_items.is_empty():
			continue
		var button := Button.new()
		button.text = item.name
		button.pressed.connect(launch_manager.launch.bind(item.launch_items[0]))
		app_list.add_child(button)
	_update_status()
	if launcher.visible:
		_focus_launcher()


func _update_status() -> void:
	var displays := PackedStringArray()
	for xwayland in gamescope.get_xwaylands():
		displays.append(xwayland.name)
	status.text = "Gamescope: {0}\nInputPlumber: {1}\nLibrary: {2} apps\nRunning: {3}".format([
		", ".join(displays),
		"running" if input_plumber.is_running() else "not running",
		app_list.get_child_count(),
		launch_manager.get_running().size(),
	])
