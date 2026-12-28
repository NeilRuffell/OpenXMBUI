extends Node
class_name SessionHost

## Hosts everything that does not depend on the user interface
##
## The [SessionHost] owns the nodes that drive Gamescope, controllers, the
## library, plugins and system services, and decides whether the launcher or the
## running app has input. The user interface is a separate scene, called a shell,
## that is mounted with [method mount_shell].[br][br]
##
## A shell is a [Control] in the "main" node group. It uses the manager resources
## directly, follows the states of the global state machine, and opens its menus in
## response to the request signals of the [InputManager]:[br]
## - It pushes the "menu" state when it is ready to be used.[br]
## - It pushes the "popup" state to open an overlay over a running app, and removes
## the state to close it.[br]
## - It calls [method shutdown] to exit.

## Emitted when the window of an app appears on the screen or disappears from it
signal app_visible_changed(is_visible: bool)

## How long apps have to exit during a shutdown before they are killed
const SHUTDOWN_TIMEOUT_MSEC := 10000
## Seconds until Steam Input and the game have reacted to a change
const MAPPED_INPUT_DELAY := 0.1
const CONTROLLER_PROGRAM := "controller-broker"

var platform := load("res://core/global/platform.tres") as Platform
var gamescope := load("res://core/systems/gamescope/gamescope.tres") as GamescopeInstance
var library_manager := load("res://core/global/library_manager.tres") as LibraryManager
var settings_manager := load("res://core/global/settings_manager.tres") as SettingsManager
var controllers := load("res://core/systems/input/controllers.tres") as ControllerInstance
var launch_manager := load("res://core/global/launch_manager.tres") as LaunchManager

# These are active for as long as they are loaded
var _performance_manager := load("res://core/systems/performance/performance_manager.tres") as PerformanceManager
var _install_manager := load("res://core/global/install_manager.tres") as InstallManager

var state_machine := preload("res://assets/state/state_machines/global_state_machine.tres") as StateMachine
var popup_state_machine := preload("res://assets/state/state_machines/popup_state_machine.tres") as StateMachine
var menu_state := preload("res://assets/state/states/menu.tres") as State
var popup_state := preload("res://assets/state/states/popup.tres") as State
var in_game_state := preload("res://assets/state/states/in_game.tres") as State
var osk_state := preload("res://assets/state/states/osk.tres") as State

## The window of this application, or zero if it was not found
var window_id := 0
## Emits the requests to open menus
var input_manager: InputManager
## Whether Gamescope is showing the window of an app
var is_app_visible := false

var _pid := OS.get_process_id()
var _xwayland_primary := gamescope.get_xwayland(gamescope.XWAYLAND_TYPE_PRIMARY)
var _xwayland_ogui := gamescope.get_xwayland(gamescope.XWAYLAND_TYPE_OGUI)
var _xwayland_game := gamescope.get_xwayland(gamescope.XWAYLAND_TYPE_GAME)
var _backdrop: SessionBackdrop
var _is_shutting_down := false
var _steam: SteamLibrary
var logger := Log.get_logger("SessionHost", Log.LEVEL.INFO)


func _init() -> void:
	# Discover the window id of the application
	if _xwayland_ogui:
		var windows := _xwayland_ogui.get_windows_for_pid(_pid)
		if not windows.is_empty():
			window_id = windows[0]
	if window_id <= 0:
		logger.error("Unable to detect Window ID. Overlay is not going to work!")
	logger.debug("Found primary window id: {0}".format([window_id]))
	_setup_gamescope()

	# Configure the locale before any user interface is created
	var locale := settings_manager.get_value("general", "locale", "en_US") as String
	TranslationServer.set_locale(locale)

	# Always push the menu state if we end up with an empty stack.
	var on_states_emptied := func():
		state_machine.push_state.call_deferred(menu_state)
	state_machine.emptied.connect(on_states_emptied)

	# Give input to the running app while in the in-game state. This is connected
	# before any shell exists, so shells can rely on it being done.
	in_game_state.state_entered.connect(_on_game_state_entered)
	in_game_state.state_exited.connect(_on_game_state_exited)
	in_game_state.state_removed.connect(_on_game_state_removed)


func _notification(what: int) -> void:
	if what != NOTIFICATION_SCENE_INSTANTIATED:
		return
	input_manager = $InputManager as InputManager
	_backdrop = $SessionBackdrop as SessionBackdrop
	if SteamLibrary.is_enabled():
		_steam = SteamLibrary.new()
		add_child(_steam)
		# The shell looks for libraries when it is ready
		move_child(_steam, 0)
	if not settings_manager.get_value("general", "enable_local_library", true) as bool:
		$DesktopLibrary.free()


# Called after all services and the shell are ready
func _ready() -> void:
	get_tree().get_root().transparent_bg = true
	get_window().content_scale_factor = settings_manager.get_value("display", "scale", 1.0) as float

	# Load any platform-specific logic
	platform.load(get_tree().get_root())

	# Set the FPS limit
	Engine.max_fps = settings_manager.get_value("general", "max_fps", 60) as int

	_setup_backdrop()
	if _xwayland_primary:
		_xwayland_primary.focused_window_updated.connect(_update_app_visible.unbind(2))
		_xwayland_primary.focused_app_updated.connect(_update_app_visible.unbind(2))
	library_manager.reload_library()


# Services like Steam already need the controllers when they start
func _enter_tree() -> void:
	if controllers.start(Reaper.get_program(CONTROLLER_PROGRAM)) != OK:
		logger.error("Unable to use controllers. Apps can not be launched.")


# Without this, controllers are only released when the process ends
func _exit_tree() -> void:
	controllers.stop()


## Add the given user interface to the session. This should be called before the
## session enters the scene tree, so plugins can find the shell when they start.
func mount_shell(shell: Control) -> void:
	add_child(shell)
	# Input events reach the last node first. The nodes after the shell need to
	# handle input before the shell does.
	move_child(shell, $PowerSaver.get_index())


## Stop all apps that were launched by this session and exit
func shutdown() -> void:
	if _is_shutting_down:
		return
	_is_shutting_down = true
	logger.info("Shutting down")

	await _stop_apps(Reaper.SIG.TERM)
	await _stop_apps(Reaper.SIG.KILL)
	if _steam:
		await _steam.stop()

	get_tree().quit()


# Sends the given signal to all apps of this session, and waits for them to exit
func _stop_apps(sig: Reaper.SIG) -> void:
	var is_running := func(app: RunningApp) -> bool:
		return app.is_ogui_managed and app.pid > 0 and app.is_running()
	var apps: Array[RunningApp] = launch_manager.get_running() + launch_manager.get_running_background()
	apps = apps.filter(is_running)
	for app in apps:
		app.kill(sig)

	var deadline := Time.get_ticks_msec() + SHUTDOWN_TIMEOUT_MSEC
	while apps.any(is_running) and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame


# Lets us run as an overlay in gamescope
func _setup_gamescope() -> void:
	if window_id <= 0 or not _xwayland_primary:
		logger.error("Unable to configure gamescope atoms")
		return
	# Pretend to be Steam
	# Gamescope is hard-coded to look for appId 769
	if _xwayland_primary.set_main_app(window_id) != OK:
		logger.error("Unable to set STEAM_GAME atom!")
	# Sets ourselves to the input focus
	if _xwayland_primary.set_input_focus(window_id, 1) != OK:
		logger.error("Unable to set STEAM_INPUT_FOCUS atom!")

	# As of Gamescope v3.16.3+, the baselayer atom needs to be set at the start
	_xwayland_primary.baselayer_window = 0
	_xwayland_primary.baselayer_apps = PackedInt64Array([GamescopeInstance.EXTRA_UNKNOWN_GAME_ID, GamescopeInstance.OVERLAY_GAME_ID])

	# Steam turns this off when it starts, even if Gamescope was started with it
	_xwayland_primary.force_composition()
	if not _xwayland_game:
		return
	_xwayland_game.force_composition()

	# Gamescope would show windows of Steam in place of the menu, which has the same app ID
	if SteamLibrary.is_enabled():
		_xwayland_game.replace_app_id(GamescopeInstance.OVERLAY_GAME_ID, SteamLibrary.CLIENT_APP_ID)
		return

	# Override reserved app ids for any newly created windows
	# Listen for window created/destroyed events
	var on_window_created := func(window: int):
		logger.debug("Window created:", window)
		var try := 0
		while try < 10:
			if _xwayland_game.has_app_id(window):
				break
			try += 1
			await get_tree().create_timer(0.2).timeout # wait a beat
		var app_id := _xwayland_game.get_app_id(window)
		if app_id == GamescopeInstance.OVERLAY_GAME_ID:
			# Find the current running app and use that app id
			var running := launch_manager.get_running()
			running.reverse()
			for app in running:
				_xwayland_game.set_app_id(window, app.app_id)
				return
			logger.warn("Unable to find a running app to tie Steam to")
			_xwayland_game.set_app_id(window, 7769)
	_xwayland_game.window_created.connect(on_window_created)


# Gives gamescope a window to focus when an app closes while the user interface is an overlay
func _setup_backdrop() -> void:
	if not _xwayland_primary or _backdrop.window_id <= 0:
		return
	if _xwayland_primary.set_app_id(_backdrop.window_id, SessionBackdrop.APP_ID) != OK:
		logger.error("Unable to set the app id of the backdrop")
		return
	var apps := _xwayland_primary.baselayer_apps
	apps.push_back(SessionBackdrop.APP_ID)
	_xwayland_primary.baselayer_apps = apps


func _update_app_visible() -> void:
	var has_app_window := not _xwayland_primary.focused_window in [0, window_id, _backdrop.window_id]
	var has_app := not _xwayland_primary.focused_app in [0, gamescope.OVERLAY_GAME_ID, SessionBackdrop.APP_ID]
	if is_app_visible == (has_app_window or has_app):
		return
	is_app_visible = not is_app_visible
	if state_machine.current_state() == in_game_state:
		_set_input_focus(not is_app_visible)
	app_visible_changed.emit(is_app_visible)


# Invoked when the in-game state was entered
func _on_game_state_entered(_from: State) -> void:
	# Give controller input to the game
	controllers.is_capturing = false
	if _xwayland_game:
		_xwayland_game.restore_input()

	# Turn off gamescope blur effect
	_set_blur(GamescopeXWayland.BLUR_MODE_OFF)

	# Set gamescope input focus to off so the user can interact with the game. Until it has a
	# window, the focus stays here. Otherwise the release of the key that launched it is lost.
	_set_input_focus(not is_app_visible)


# Invoked when the in-game state is exited
func _on_game_state_exited(to: State) -> void:
	# Keep controller input from the game
	controllers.is_capturing = true

	# The on-screen keyboard types into the running app, so the app keeps its focus
	if to == popup_state and popup_state_machine.current_state() == osk_state:
		return

	# Set gamescope input focus to on so the user can interact with the UI
	_set_input_focus(true)
	var is_steam_game := func(app: RunningApp) -> bool: return ControllerMode.is_steam_game(app.launch_item)
	if _xwayland_game and launch_manager.get_running().any(is_steam_game):
		_take_mapped_input()

	# Only blur if the app is still running and is the focused GFX app
	if not state_machine.has_state(in_game_state) or not _xwayland_primary:
		return
	var should_blur := settings_manager.get_value("display", "enable_overlay_blur", false) as bool
	if should_blur and not _xwayland_primary.get_focused_app_gfx() in [gamescope.OVERLAY_GAME_ID, SessionBackdrop.APP_ID]:
		_set_blur(GamescopeXWayland.BLUR_MODE_ALWAYS)


# Steam Input releases mapped keys together with the controller, except those that the user
# has toggled
func _take_mapped_input() -> void:
	for step: Callable in [_xwayland_game.release_input, _xwayland_game.block_input]:
		await get_tree().create_timer(MAPPED_INPUT_DELAY).timeout
		if not controllers.is_capturing or not state_machine.has_state(in_game_state):
			return
		step.call()


# Invoked when the in-game state is removed
func _on_game_state_removed() -> void:
	if _xwayland_game:
		_xwayland_game.forget_input()
	_set_blur(GamescopeXWayland.BLUR_MODE_OFF)

	# Return to the launcher. This also closes any overlay that was open over the app.
	if not state_machine.has_state(menu_state):
		state_machine.set_state([menu_state])


# Lets the user interact with the user interface, or with the running app
func _set_input_focus(is_enabled: bool) -> void:
	if _xwayland_primary and _xwayland_primary.set_input_focus(window_id, int(is_enabled)) != OK:
		logger.error("Unable to set STEAM_INPUT_FOCUS atom!")


# Sets the blur mode in gamescope
func _set_blur(mode: int) -> void:
	if not _xwayland_primary:
		return
	# Sometimes setting this may fail when Steam closes. Retry several times.
	for try in range(10):
		_xwayland_primary.set_blur_mode(mode)
		if mode == _xwayland_primary.get_blur_mode():
			break
		logger.warn("Retrying in " + str(try) + "ms")
		OS.delay_msec(try)
