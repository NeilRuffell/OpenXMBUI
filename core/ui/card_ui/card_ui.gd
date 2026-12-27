extends Control

var settings_manager := load("res://core/global/settings_manager.tres") as SettingsManager
var state_machine := (
	preload("res://assets/state/state_machines/global_state_machine.tres") as StateMachine
)
var menu_state_machine := preload("res://assets/state/state_machines/menu_state_machine.tres") as StateMachine
var popup_state_machine := preload("res://assets/state/state_machines/popup_state_machine.tres") as StateMachine
var menu_state := preload("res://assets/state/states/menu.tres") as State
var popup_state := preload("res://assets/state/states/popup.tres") as State
var first_boot_state := preload("res://assets/state/states/first_boot_menu.tres") as State
var home_state := preload("res://assets/state/states/home.tres") as State
var in_game_state := preload("res://assets/state/states/in_game.tres") as State
var osk_state := preload("res://assets/state/states/osk.tres") as State
var power_state := preload("res://assets/state/states/power_menu.tres") as State
var main_menu_state := preload("res://assets/state/states/main_menu.tres") as State
var quick_bar_state := preload("res://assets/state/states/quick_bar_menu.tres") as State
var in_game_menu_state := preload("res://assets/state/states/in_game_menu.tres") as State

## The on-screen keyboard to open when it is requested
var osk := load("res://core/global/keyboard_instance.tres") as KeyboardInstance

@onready var panel := $%Panel as Panel
@onready var ui_container := $%MenuContent as MarginContainer
@onready var boot_video := $%BootVideoPlayer as VideoStreamPlayer
@onready var fade_transition := $%FadeTransitionPlayer as AnimationPlayer
@onready var fade_texture := $%FadeTexture as TextureRect
@onready var power_timer := $%PowerTimer as Timer
@onready var input_manager := get_tree().get_first_node_in_group("input_manager") as InputManager

var logger = Log.get_logger("Main", Log.LEVEL.INFO)

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	fade_texture.visible = true
	boot_video.finished.connect(_on_boot_video_player_finished)

	# Whenever the menu state is refreshed, refresh the menu state machine to
	# re-grab focus.
	var on_menu_refreshed := func():
		menu_state_machine.refresh()
	menu_state.refreshed.connect(on_menu_refreshed)

	# Whenever the menu state is entered, refresh the menu state machine to
	# re-grab focus
	var on_menu_state_entered := func(_from: State):
		menu_state_machine.refresh()
	menu_state.state_entered.connect(on_menu_state_entered)
	var on_menu_state_removed := func():
		menu_state_machine.clear_states()
	menu_state.state_removed.connect(on_menu_state_removed)
	var on_menu_states_empty := func():
		state_machine.remove_state(menu_state)
	menu_state_machine.emptied.connect(on_menu_states_empty)

	# Whenever an popup state is pushed, update the global state
	var on_popup_state_changed := func(_from: State, to: State):
		if to:
			state_machine.push_state(popup_state)
		else:
			state_machine.remove_state(popup_state)
	popup_state_machine.state_changed.connect(on_popup_state_changed)

	# Show/hide the overlay when we enter/exit the in-game state
	in_game_state.state_entered.connect(_on_game_state_entered)
	in_game_state.state_exited.connect(_on_game_state_exited)
	in_game_state.state_removed.connect(_on_game_state_removed)

	get_viewport().gui_focus_changed.connect(_on_focus_changed)

	# Open and close menus when requested
	if input_manager:
		input_manager.menu_requested.connect(_on_menu_requested)
		input_manager.quick_bar_requested.connect(_on_quick_bar_requested)
		input_manager.osk_requested.connect(_on_osk_requested)

	# Set the theme if one was set
	var theme_path := settings_manager.get_value("general", "theme", "res://assets/themes/card_ui-darksoul.tres") as String
	logger.debug("Setting theme to: " + theme_path)
	var loaded_theme = load(theme_path)
	if loaded_theme != null:
		@warning_ignore("unsafe_call_argument")
		set_theme(loaded_theme)
	else:
		logger.debug("Unable to load theme")


func _on_focus_changed(control: Control) -> void:
	if control != null:
		logger.debug("Focus changed to: " + control.get_parent().name + " | " + control.name)


## Invoked when the in-game state was entered
func _on_game_state_entered(_from: State) -> void:
	# Ensure panel is invisible
	panel.visible = false
	for child in ui_container.get_children():
		if not child is Control:
			continue
		(child as Control).visible = false

	# Clear all menu states
	menu_state_machine.clear_states()


## Invoked when the in-game state is exited
func _on_game_state_exited(to: State) -> void:
	# Keep the UI hidden when the keyboard is opened over a running app
	if to == popup_state and popup_state_machine.current_state() == osk_state:
		return

	# If the in-game state still exists in the stack, keep showing the game.
	if state_machine.has_state(in_game_state):
		panel.visible = false
	else:
		_on_game_state_removed()

	# Un-hide all UI elements
	for child in ui_container.get_children():
		if not child is Control:
			continue
		(child as Control).visible = true


## Invoked when the in-game state is removed
func _on_game_state_removed() -> void:
	# Un-hide the background panel
	panel.visible = true

	# Close any menu that was open over the game, otherwise it would stay visible
	# without being in the state stack.
	if popup_state_machine.stack_length() > 0:
		popup_state_machine.clear_states()

	if not menu_state_machine.has_state(home_state):
		menu_state_machine.set_state([home_state])


## Invoked when the user wants to open or close the main menu
func _on_menu_requested() -> void:
	var state := popup_state_machine.current_state()

	if state == main_menu_state:
		popup_state_machine.pop_state()
	elif state in [quick_bar_state, osk_state]:
		popup_state_machine.replace_state(main_menu_state)
	else:
		popup_state_machine.push_state(main_menu_state)


## Invoked when the user wants to open or close the quick bar
func _on_quick_bar_requested() -> void:
	var state := popup_state_machine.current_state()
	if state == quick_bar_state:
		popup_state_machine.pop_state()
	elif state in [main_menu_state, in_game_menu_state, osk_state]:
		popup_state_machine.replace_state(quick_bar_state)
	else:
		popup_state_machine.push_state(quick_bar_state)


## Invoked when the user wants to open or close the on-screen keyboard
func _on_osk_requested() -> void:
	var state := popup_state_machine.current_state()
	if state == osk_state:
		osk.close()
		popup_state_machine.pop_state()
		return

	if state in [main_menu_state, in_game_menu_state, quick_bar_state]:
		popup_state_machine.replace_state(osk_state)
	else:
		popup_state_machine.push_state(osk_state)
	state_machine.push_state(popup_state)

	var context := KeyboardContext.new()
	context.type = KeyboardContext.TYPE.X11
	osk.open(context)


## Invoked when the boot video finishes playing
func _on_boot_video_player_finished() -> void:
	fade_transition.play("fade")
	boot_video.visible = false

	# Set the initial global state
	state_machine.push_state(menu_state)

	# If this is the first boot, enter the first-boot menu state. Otherwise,
	# go to the home state.
	if settings_manager.get_value("general", "first_boot", true):
		menu_state_machine.push_state(first_boot_state)
	else:
		# Initialize the state machine with its initial state
		menu_state_machine.push_state(home_state)


## Called when any unhandled input reaches the main node
func _input(event: InputEvent) -> void:
	if not event.is_action("ogui_power"):
		return

	# Handle power events
	if event.is_action_pressed("ogui_power"):
		var open_power_menu := func():
			logger.info("Power menu requested")
			popup_state_machine.push_state(power_state)
		power_timer.timeout.connect(open_power_menu, CONNECT_ONE_SHOT)
		power_timer.start()
		return

	# Handle suspend events
	if not power_timer.is_stopped():
		logger.info("Received suspend signal")
		for connection in power_timer.timeout.get_connections():
			power_timer.timeout.disconnect(connection["callable"] as Callable)
		power_timer.stop()
		var output: Array = []
		if OS.execute("systemctl", ["suspend"], output) != OK:
			logger.warn("Failed to suspend: '" + output[0] + "'")
