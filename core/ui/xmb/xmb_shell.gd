extends Control
class_name XmbShell

## User interface with categories on a horizontal and items on a vertical axis

const DIRECTIONS: Array[StringName] = [&"ui_left", &"ui_right", &"ui_up", &"ui_down"]
const DEFAULT_MAX_FPS := 60
const XMB_THEME := preload("res://core/ui/xmb/xmb_theme.tres")

var state_machine := load("res://assets/state/state_machines/global_state_machine.tres") as StateMachine
var menu_state := load("res://assets/state/states/menu.tres") as State
var popup_state := load("res://assets/state/states/popup.tres") as State
var settings_manager := load("res://core/global/settings_manager.tres") as SettingsManager
var in_game_state := load("res://assets/state/states/in_game.tres") as State

@onready var session := get_tree().get_first_node_in_group("session_host") as SessionHost
@onready var background := $%Background as XmbBackground
@onready var dimmer := $%Dimmer as ColorRect
@onready var stage := $%Stage as XmbStage
@onready var menu_view := $%MenuView as XmbMenuView
@onready var dialog := $%Dialog as XmbDialog
@onready var options_menu := $%OptionsMenu as XmbOptionsMenu
@onready var status_panel := $%StatusPanel as XmbStatusPanel

var navigator := XmbNavigator.new()
var menu: XmbMenu
var logger := Log.get_logger("XmbShell", Log.LEVEL.INFO)
# The direction that is being held, or empty
var _held_direction: StringName
var _held_time := 0.0
var _repeat_time := 0.0
# The value that applies while nothing is animated
var _idle_sleep_usec := 0


func _ready() -> void:
	set_process(false)
	if not session:
		logger.error("No session host found. This shell can only be used as part of a session.")
		return
	_idle_sleep_usec = OS.low_processor_usage_mode_sleep_usec
	dimmer.color.a = XMB_THEME.overlay_dim
	# Allows screenshots to be compared with each other
	status_panel.fixed_time = OS.get_environment("OPENXMBUI_XMB_CLOCK")

	stage.top_offset_changed.connect(_on_top_offset_changed)
	_on_top_offset_changed(stage.top_offset)
	session.input_manager.menu_requested.connect(_on_menu_requested)
	state_machine.state_changed.connect(_on_state_changed)
	session.app_visible_changed.connect(_update_visibility.unbind(1))
	dialog.closed.connect(_on_dialog_closed)
	options_menu.closed.connect(_update_blur)
	menu_view.moving_changed.connect(_update_frame_rate.unbind(1))
	options_menu.moving_changed.connect(_update_frame_rate.unbind(1))
	for changed: Signal in [navigator.submenu_opened, navigator.submenu_closed, navigator.reset]:
		changed.connect(_update_blur)

	menu = XmbMenu.new(navigator, session)
	menu.resume_requested.connect(_close_overlay)
	menu.confirmation_requested.connect(_on_confirmation_requested)
	menu.options_changed.connect(options_menu.refresh)
	menu_view.bind(navigator)
	state_machine.push_state.call_deferred(menu_state)


# Repeats the held direction. The release is polled, because the release of an
# analog stick is not always delivered as an event.
func _process(delta: float) -> void:
	if not has_focus() or not Input.is_action_pressed(_held_direction):
		_held_direction = &""
		set_process(false)
		return
	_held_time += delta
	_repeat_time -= delta
	if _repeat_time > 0.0:
		return
	# Steps that were missed during a long frame are not made up for
	_repeat_time = maxf(_repeat_time + _get_repeat_interval(), 0.0)
	_move(_held_direction)


func _get_repeat_interval() -> float:
	if _held_direction in [&"ui_left", &"ui_right"]:
		return XMB_THEME.repeat_interval_categories
	var progress := (_held_time - XMB_THEME.repeat_acceleration_delay) / XMB_THEME.repeat_acceleration_duration
	return lerpf(XMB_THEME.repeat_interval_items, XMB_THEME.repeat_interval_items_fast, clampf(progress, 0.0, 1.0))


# Animate at the refresh rate of the display, unless the user has set a limit
func _update_frame_rate() -> void:
	var refresh_rate := ceili(DisplayServer.screen_get_refresh_rate())
	var max_fps := settings_manager.get_value("general", "max_fps", 0) as int
	var is_animated := background.is_visible_in_tree() or menu_view.is_processing() or options_menu.is_processing()
	if not is_animated or max_fps > 0 or refresh_rate <= DEFAULT_MAX_FPS:
		Engine.max_fps = max_fps if max_fps > 0 else DEFAULT_MAX_FPS
		OS.low_processor_usage_mode_sleep_usec = _idle_sleep_usec
		return
	Engine.max_fps = refresh_rate
	OS.low_processor_usage_mode_sleep_usec = mini(_idle_sleep_usec, floori(1000000.0 / refresh_rate))


# The menu and dialogs are easier to read in front of a blurred background
func _update_blur() -> void:
	background.is_blurred = navigator.get_depth() > 0 or dialog.visible or options_menu.is_open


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
		return
	if _is_options_event(event):
		accept_event()
		_toggle_options()


# InputPlumber sends the upper button as "north" or "west", depending on the controller
func _is_options_event(event: InputEvent) -> bool:
	if event.is_action_pressed("ogui_options"):
		return true
	return event is InputEventAction and event.is_pressed() and event.action in [&"ogui_north", &"ogui_west"]


# Open the options of the focused game, or close them
func _toggle_options() -> void:
	if options_menu.is_open:
		options_menu.close()
		return
	var focused := navigator.get_focused()
	if dialog.visible or not focused or not focused.get_options.is_valid():
		return
	options_menu.open(focused)
	_update_blur()


func _hold(direction: StringName) -> void:
	_held_direction = direction
	_held_time = 0.0
	_repeat_time = XMB_THEME.repeat_delay
	set_process(true)
	_move(direction)


func _move(direction: StringName) -> void:
	if dialog.visible:
		dialog.move_selection()
		return
	if options_menu.is_open:
		_move_options(direction)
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


func _move_options(direction: StringName) -> void:
	if direction == &"ui_up":
		options_menu.move_selection(-1)
	elif direction == &"ui_down":
		options_menu.move_selection(1)


func _confirm() -> void:
	if dialog.visible:
		dialog.confirm()
		return
	if options_menu.is_open:
		options_menu.confirm()
		return
	navigator.confirm()


func _on_confirmation_requested(question: String, confirm_label: String, action: Callable) -> void:
	menu_view.hide()
	dialog.open(question, confirm_label, action)
	_update_blur()


func _on_dialog_closed() -> void:
	menu_view.show()
	_update_blur()


func _back() -> void:
	if dialog.visible:
		dialog.close()
		return
	if options_menu.is_open:
		options_menu.back()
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
	options_menu.close()
	menu.focus_launched()
	state_machine.remove_state(popup_state)


func _on_state_changed(_from: State, to: State) -> void:
	_update_visibility()
	if to == in_game_state:
		options_menu.close()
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
	_update_frame_rate()
