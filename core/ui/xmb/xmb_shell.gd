extends Control
class_name XmbShell

## User interface with categories on a horizontal and items on a vertical axis

const DIRECTIONS: Array[StringName] = [&"ui_left", &"ui_right", &"ui_up", &"ui_down"]
const XMB_THEME := preload("res://core/ui/xmb/xmb_theme.tres")

var launch_manager := load("res://core/global/launch_manager.tres") as LaunchManager
var library_manager := load("res://core/global/library_manager.tres") as LibraryManager
var state_machine := load("res://assets/state/state_machines/global_state_machine.tres") as StateMachine
var menu_state := load("res://assets/state/states/menu.tres") as State
var popup_state := load("res://assets/state/states/popup.tres") as State
var in_game_state := load("res://assets/state/states/in_game.tres") as State

@onready var session := get_tree().get_first_node_in_group("session_host") as SessionHost
@onready var background := $%Background as Control
@onready var dimmer := $%Dimmer as ColorRect
@onready var stage := $%Stage as XmbStage
@onready var menu_view := $%MenuView as XmbMenuView
@onready var status_panel := $%StatusPanel as XmbStatusPanel

var navigator := XmbNavigator.new()
var logger := Log.get_logger("XmbShell", Log.LEVEL.INFO)
# The direction that is being held, or empty
var _held_direction: StringName
var _repeat_time := 0.0


func _ready() -> void:
	set_process(false)
	if not session:
		logger.error("No session host found. This shell can only be used as part of a session.")
		return
	dimmer.color.a = XMB_THEME.overlay_dim
	# Allows screenshots to be compared with each other
	status_panel.fixed_time = OS.get_environment("OPENXMBUI_XMB_CLOCK")

	stage.top_offset_changed.connect(_on_top_offset_changed)
	_on_top_offset_changed(stage.top_offset)
	session.input_manager.menu_requested.connect(_on_menu_requested)
	state_machine.state_changed.connect(_on_state_changed)
	library_manager.library_loaded.connect(_on_games_changed.unbind(1))
	launch_manager.app_launched.connect(_on_games_changed.unbind(1))
	launch_manager.app_stopped.connect(_on_games_changed.unbind(1))

	navigator.set_categories(_create_categories(), XmbMenu.GAME_CATEGORY)
	menu_view.bind(navigator)
	state_machine.push_state.call_deferred(menu_state)


# Repeats the held direction. The release is polled, because the release of an
# analog stick is not always delivered as an event.
func _process(delta: float) -> void:
	if not has_focus() or not Input.is_action_pressed(_held_direction):
		_held_direction = &""
		set_process(false)
		return
	_repeat_time -= delta
	if _repeat_time > 0.0:
		return
	_repeat_time += XMB_THEME.repeat_interval
	_move(_held_direction)


func _gui_input(event: InputEvent) -> void:
	for direction in DIRECTIONS:
		if event.is_action(direction):
			accept_event()
		if event.is_action_pressed(direction) and direction != _held_direction:
			_hold(direction)
			return

	# InputManager sends a separate "ui_accept" event for every "ogui_south" event
	if event.is_action_pressed("ui_accept") and not event.is_action("ogui_south"):
		accept_event()
		navigator.confirm()
		return
	if event.is_action_pressed("ogui_east"):
		accept_event()
		_back()


func _hold(direction: StringName) -> void:
	_held_direction = direction
	_repeat_time = XMB_THEME.repeat_delay
	set_process(true)
	_move(direction)


func _move(direction: StringName) -> void:
	match direction:
		&"ui_left":
			navigator.move_category(-1)
		&"ui_right":
			navigator.move_category(1)
		&"ui_up":
			navigator.move_item(-1)
		&"ui_down":
			navigator.move_item(1)


func _back() -> void:
	if navigator.back():
		return
	if state_machine.current_state() == popup_state:
		_close_overlay()


# The status panel follows the top edge of the screen
func _on_top_offset_changed(offset: float) -> void:
	status_panel.position.y = -offset


func _on_menu_requested() -> void:
	var state := state_machine.current_state()
	if state == in_game_state:
		state_machine.push_state(popup_state)
	elif state == popup_state:
		_close_overlay()


func _close_overlay() -> void:
	state_machine.remove_state(popup_state)


func _on_state_changed(_from: State, to: State) -> void:
	var is_in_game := state_machine.has_state(in_game_state)
	visible = not is_in_game or to == popup_state
	background.visible = not is_in_game
	dimmer.visible = is_in_game
	if visible:
		grab_focus()


# Replaces the entries of the "Game" category
func _on_games_changed() -> void:
	var index := navigator.category_index
	navigator.set_categories(_create_categories(), index)


func _create_categories() -> Array[XmbEntry]:
	var games: Array[XmbEntry] = []
	for app in launch_manager.get_running():
		var quit := XmbEntry.create("Quit Game", &"power", app.launch_item.name if app.launch_item else "")
		quit.action = launch_manager.stop.bind(app)
		games.append(quit)
	for item in library_manager.get_library_items():
		if item.launch_items.is_empty():
			continue
		var game := XmbEntry.create(item.name, &"gamepad_item")
		game.action = launch_manager.launch.bind(item.launch_items[0])
		games.append(game)
	return XmbMenu.create_categories(games, session.shutdown)
