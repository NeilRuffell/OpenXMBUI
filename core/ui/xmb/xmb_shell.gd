extends Control
class_name XmbShell

## User interface with categories on a horizontal and items on a vertical axis

const DIRECTIONS: Array[StringName] = [&"ui_left", &"ui_right", &"ui_up", &"ui_down"]
const XMB_THEME := preload("res://core/ui/xmb/xmb_theme.tres")

var state_machine := load("res://assets/state/state_machines/global_state_machine.tres") as StateMachine
var menu_state := load("res://assets/state/states/menu.tres") as State
var popup_state := load("res://assets/state/states/popup.tres") as State
var in_game_state := load("res://assets/state/states/in_game.tres") as State

@onready var session := get_tree().get_first_node_in_group("session_host") as SessionHost
@onready var background := $%Background as Control
@onready var dimmer := $%Dimmer as ColorRect
@onready var stage := $%Stage as XmbStage
@onready var menu_view := $%MenuView as XmbMenuView
@onready var dialog := $%Dialog as XmbDialog
@onready var status_panel := $%StatusPanel as XmbStatusPanel

var navigator := XmbNavigator.new()
var menu: XmbMenu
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
	session.app_visible_changed.connect(_update_visibility.unbind(1))
	dialog.closed.connect(menu_view.show)

	menu = XmbMenu.new(navigator, session)
	menu.resume_requested.connect(_close_overlay)
	menu.confirmation_requested.connect(_on_confirmation_requested)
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
	# The menu stays on the screen until the window of the app appears
	if state_machine.current_state() == in_game_state:
		return

	for direction in DIRECTIONS:
		if event.is_action(direction):
			accept_event()
		if event.is_action_pressed(direction) and direction != _held_direction:
			_hold(direction)
			return

	# InputManager sends a separate "ui_accept" event for every "ogui_south" event
	if event.is_action_pressed("ui_accept") and not event.is_action("ogui_south"):
		accept_event()
		_confirm()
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
	if dialog.visible:
		dialog.move_selection()
		return
	match direction:
		&"ui_left":
			navigator.move_category(-1)
		&"ui_right":
			navigator.move_category(1)
		&"ui_up":
			navigator.move_item(-1)
		&"ui_down":
			navigator.move_item(1)


func _confirm() -> void:
	if dialog.visible:
		dialog.confirm()
		return
	navigator.confirm()


func _on_confirmation_requested(question: String, confirm_label: String, action: Callable) -> void:
	menu_view.hide()
	dialog.open(question, confirm_label, action)


func _back() -> void:
	if dialog.visible:
		dialog.close()
		return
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
		menu.focus_quit()
		state_machine.push_state(popup_state)
	elif state == popup_state:
		_close_overlay()


func _close_overlay() -> void:
	dialog.close()
	menu.focus_launched()
	state_machine.remove_state(popup_state)


func _on_state_changed(_from: State, to: State) -> void:
	_update_visibility()
	if to == in_game_state:
		release_focus()
		return
	if visible:
		grab_focus()


# Show the menu whenever it would not cover the window of a running app
func _update_visibility() -> void:
	var is_app_visible := session.is_app_visible and state_machine.has_state(in_game_state)
	visible = not is_app_visible or state_machine.current_state() == popup_state
	background.visible = not is_app_visible
	dimmer.visible = is_app_visible
