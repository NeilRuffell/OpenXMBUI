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
@onready var game_background := $%GameBackground as XmbGameBackground
@onready var dimmer := $%Dimmer as ColorRect
@onready var stage := $%Stage as XmbStage
@onready var menu_view := $%MenuView as XmbMenuView
@onready var dialog := $%Dialog as XmbDialog
@onready var options_menu := $%OptionsMenu as XmbOptionsMenu
@onready var item_hints := $%ItemHints as XmbButtonHints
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
	session.input_manager.guide_held.connect(_on_guide_held)
	dialog.closed.connect(_on_dialog_closed)
	options_menu.depth_changed.connect(_on_options_depth_changed)
	menu_view.moving_changed.connect(_update_frame_rate.unbind(1))
	options_menu.moving_changed.connect(_update_frame_rate.unbind(1))
	for changed: Signal in [navigator.submenu_opened, navigator.submenu_closed, navigator.reset]:
		changed.connect(_update_blur)
		changed.connect(_update_hints)
		changed.connect(_update_game_background)
	# The artwork must not be visible in another category, not even for a moment
	navigator.category_changed.connect(game_background.clear.unbind(2))
	navigator.category_changed.connect(_update_game_background.unbind(2))
	navigator.item_changed.connect(_update_game_background.unbind(2))
	navigator.category_changed.connect(_update_hints.unbind(2))
	navigator.item_changed.connect(_update_hints.unbind(2))
	item_hints.delay = XMB_THEME.indicator_delay
	item_hints.duration = XMB_THEME.indicator_duration

	menu = XmbMenu.new(navigator, session)
	menu.resume_requested.connect(_close_overlay)
	menu.confirmation_requested.connect(_on_confirmation_requested)
	menu.information_requested.connect(_on_information_requested)
	menu.options_changed.connect(_on_options_changed)
	menu_view.bind(navigator)
	game_background.foreground_changed.connect(_on_foreground_changed)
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
	if options_menu.is_open:
		return XMB_THEME.options_repeat_interval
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


# The menu and dialogs are easier to read in front of a blurred background. Dialogs and
# the options menu also hide the status panel.
func _update_blur() -> void:
	var is_covered := dialog.visible or options_menu.is_open
	background.is_blurred = navigator.get_depth() > 0 or is_covered
	status_panel.set_faded(is_covered)


# There is no artwork while a running app is behind the menu
func _update_game_background() -> void:
	game_background.visible = background.visible
	if not background.visible:
		game_background.clear()
		return
	game_background.select(navigator.get_focused())


func _on_foreground_changed(has_foreground: bool) -> void:
	menu_view.is_title_replaced = has_foreground


# Show what the buttons do with the focused item. The hints disappear on their own.
func _update_hints() -> void:
	var hints: Array[XmbButtonHint] = []
	if _has_options():
		hints.append(XmbButtonHint.create(XmbButtonGlyph.Type.TRIANGLE, "Options"))
	item_hints.show_hints(hints)


# Follows the buttons of the PS3. "ogui_north" is Square, which groups the content on the
# PS3. L1, R1, L2, R2, L3, R3, Start, Select and the right stick have no function here.
func _gui_input(event: InputEvent) -> void:
	# The menu stays on the screen until the window of the app appears
	if state_machine.current_state() == in_game_state:
		return
	# Buttons without a function must not move the focus to other controls
	if event is InputEventJoypadButton or event is InputEventJoypadMotion or event is InputEventAction:
		accept_event()

	for direction in DIRECTIONS:
		if event.is_action(direction):
			accept_event()
		if event.is_action_released(direction) and direction == _held_direction:
			_held_direction = &""
		if event.is_action_pressed(direction) and not _is_held():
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
	if event.is_action_pressed("ogui_west") or event.is_action_pressed("ogui_options"):
		accept_event()
		_toggle_options()


# Another direction has no effect while one is held
func _is_held() -> bool:
	return not _held_direction.is_empty() and Input.is_action_pressed(_held_direction)


func _has_options() -> bool:
	var focused := navigator.get_focused()
	return focused and focused.get_options.is_valid()


# Open the options of the focused item, or close them. This does nothing while the list
# of an option is open.
func _toggle_options() -> void:
	if options_menu.is_open:
		if options_menu.get_depth() == 1:
			options_menu.close()
		return
	if dialog.visible or not _has_options():
		return
	options_menu.open(navigator.get_focused())


func _on_options_depth_changed(depth: int) -> void:
	menu_view.options_depth = depth
	if depth > 0:
		item_hints.clear()
	_update_blur()


# The user has selected a choice
func _on_options_changed() -> void:
	options_menu.close()
	_update_hints()


func _hold(direction: StringName) -> void:
	_held_direction = direction
	_held_time = 0.0
	_repeat_time = XMB_THEME.repeat_delay
	set_process(true)
	_move(direction)


func _move(direction: StringName) -> void:
	if dialog.visible:
		dialog.move_selection(direction)
		return
	if options_menu.is_open:
		_move_options(direction)
		return
	match direction:
		&"ui_left":
			if not navigator.back():
				navigator.move_category(-1)
		&"ui_right":
			navigator.move_category(1)
		&"ui_up":
			navigator.move_item(-1)
		&"ui_down":
			navigator.move_item(1)


func _move_options(direction: StringName) -> void:
	match direction:
		&"ui_left":
			options_menu.back()
		&"ui_right":
			options_menu.enter()
		&"ui_up":
			options_menu.move_selection(-1)
		&"ui_down":
			options_menu.move_selection(1)


func _confirm() -> void:
	if dialog.visible:
		dialog.confirm()
		return
	if options_menu.is_open:
		options_menu.confirm()
		return
	navigator.confirm()


func _on_confirmation_requested(question: String, action: Callable) -> void:
	dialog.ask(question, action)
	_on_dialog_opened()


func _on_information_requested(entries: Array[XmbEntry]) -> void:
	dialog.inform(entries)
	_on_dialog_opened()


func _on_dialog_opened() -> void:
	options_menu.close()
	item_hints.clear()
	menu_view.hide()
	game_background.is_covered = true
	_update_blur()


func _on_dialog_closed() -> void:
	menu_view.show()
	game_background.is_covered = false
	_update_blur()


# Offer to turn off the system while the PS button is held
func _on_guide_held() -> void:
	if state_machine.current_state() == in_game_state:
		menu.focus_quit()
		state_machine.push_state(popup_state)
	dialog.choose(menu.create_quick_actions())
	_on_dialog_opened()


func _back() -> void:
	if dialog.visible:
		dialog.close()
		return
	if options_menu.is_open:
		if not options_menu.back():
			options_menu.close()
		return
	if navigator.back():
		return
	if state_machine.current_state() == popup_state:
		_close_overlay()


# The status panel follows the top edge of the screen and the hints the bottom edge
func _on_top_offset_changed(offset: float) -> void:
	status_panel.position.y = -offset
	item_hints.anchor_point = XmbTheme.to_canvas(XMB_THEME.indicator_position - Vector2(0, offset))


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
		item_hints.clear()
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
	_update_game_background()
	_update_frame_rate()
