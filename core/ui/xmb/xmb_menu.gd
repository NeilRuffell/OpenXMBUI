extends RefCounted
class_name XmbMenu

## Provides the entries of the XMB and connects them to the services of the session

## Emitted when the user selects the game that is running already
signal resume_requested
## Emitted when an action should only run after the user has confirmed it
signal confirmation_requested(question: String, action: Callable)
## Emitted when the user wants to see the titles and values of the given entries
signal information_requested(entries: Array[XmbEntry])
## Emitted when the user has changed an option of a game
signal options_changed

## Position of the "Game" category
const GAME_CATEGORY := 6
const QUIT_TITLE := "Quit Game"
const STEAM_INPUT_TITLE := "Steam Input Settings"
const NO_CONTENT := "No content available."
## Longest side of the artwork of games in pixels. Focused icons have this size in 4K.
const ARTWORK_SIZE := 512
## Smaller images are too blurry to fill the screen, unless the user has chosen them
const MIN_BACKGROUND_WIDTH := 1280

var audio_manager := load("res://core/global/audio_manager.tres") as AudioManager
var boxart_manager := load("res://core/global/boxart_manager.tres") as BoxArtManager
var display_manager := load("res://core/global/display_manager.tres") as DisplayManager
var hardware_manager := load("res://core/systems/hardware/hardware_manager.tres") as HardwareManager
var controllers := load("res://core/systems/input/controllers.tres") as ControllerInstance
var launch_manager := load("res://core/global/launch_manager.tres") as LaunchManager
var library_manager := load("res://core/global/library_manager.tres") as LibraryManager
var platform := load("res://core/global/platform.tres") as Platform
var settings_manager := load("res://core/global/settings_manager.tres") as SettingsManager
var version := load("res://core/global/version.tres") as Version
var logger := Log.get_logger("XmbMenu", Log.LEVEL.INFO)

var _navigator: XmbNavigator
var _session: SessionHost
# ID of the game that was launched or resumed last
var _launched_id := ""
var _games := XmbEntry.create("Game", &"game")
var _visible_games := _create_setting("Visible Games", "Selects the games that are shown in the Game category.")
var _controllers := _create_setting("Controllers", "Selects the controllers that are used here instead of the desktop.")
var _steam: SteamLibrary
var _volume := _create_setting("Volume", "Sets the volume of the current output device.")
var _output_device := _create_setting("Output Device", "Sets the device that plays the sound.")


func _init(navigator: XmbNavigator, session: SessionHost) -> void:
	_navigator = navigator
	_session = session
	_games.empty_text = "There are no games."
	_visible_games.empty_text = "There are no games."
	_controllers.empty_text = "No controllers are connected."
	navigator.set_categories(_create_categories(), GAME_CATEGORY)

	library_manager.library_loaded.connect(_on_library_changed.unbind(1))
	library_manager.library_item_removed.connect(_on_library_changed.unbind(1))
	launch_manager.app_launched.connect(_on_app_launched)
	for library in library_manager.get_libraries():
		if library is SteamLibrary:
			_steam = library as SteamLibrary
			_steam.notice_received.connect(_show_steam_notice)
	launch_manager.launch_refused.connect(_on_launch_refused)
	launch_manager.app_stopped.connect(_on_app_stopped.unbind(1))
	controllers.controllers_changed.connect(_update_controllers)
	controllers.readers_changed.connect(_update_controllers)
	audio_manager.volume_changed.connect(_update_volume.unbind(1))
	_on_library_changed()
	_update_controllers()
	_update_audio()


func _create_categories() -> Array[XmbEntry]:
	return [
		_create_category("Users", &"users", _create_power_entries(), 1),
		_create_category("Settings", &"settings", _create_settings()),
		_create_category("Photo", &"photo"),
		_create_category("Music", &"music"),
		_create_category("Video", &"video"),
		_create_category("TV/Video Services", &"tv"),
		_games,
		_create_category("Network", &"network"),
		_create_category("Online", &"online"),
		_create_category("Friends", &"friends"),
	]


func _create_category(title: String, icon: StringName, children: Array[XmbEntry] = [], default_index := 0) -> XmbEntry:
	var entry := XmbEntry.create(title, icon, "", children)
	entry.empty_text = NO_CONTENT
	entry.default_index = default_index
	return entry


func _create_power_entries() -> Array[XmbEntry]:
	return [
		_create_action("Exit OpenXMBUI", &"power", _session.shutdown),
		XmbEntry.create("Power Options", &"power_save", "Suspends, restarts or turns off this system.", [
			_create_action("Suspend System", &"power_save", _run_systemctl.bind("suspend")),
			_create_action("Restart System", &"update", _confirm_systemctl.bind("Do you want to restart the system?", "reboot")),
			_create_action("Turn Off System", &"power", turn_off),
		]),
	]


func _create_settings() -> Array[XmbEntry]:
	var reload := _create_setting("Reload Library", "Searches for newly installed games.")
	reload.action = library_manager.reload_library
	var settings: Array[XmbEntry] = [
		_create_settings_group("Library Settings", &"gamepad_item", "Adjusts which games are shown.", [_visible_games, reload]),
		_create_settings_group("Display Settings", &"display", "Adjusts settings for the display.", _create_display_settings()),
	]
	if audio_manager.supports_audio():
		settings.append(_create_settings_group("Sound Settings", &"sound", "Adjusts settings for audio output.", [_volume, _output_device]))
	settings.append(_create_settings_group("Accessory Settings", &"accessory", "Shows controllers and accessories.", [_controllers]))
	settings.append(_create_settings_group("System Information", &"system", "Shows information about this system.", _create_system_information()))
	return settings


func _create_settings_group(title: String, icon: StringName, subtitle: String, children: Array[XmbEntry]) -> XmbEntry:
	var entry := XmbEntry.create(title, icon, subtitle, children)
	entry.badge = &"setting"
	return entry


func _create_display_settings() -> Array[XmbEntry]:
	var settings: Array[XmbEntry] = []
	if display_manager.supports_brightness():
		var brightness := _create_setting("Brightness", "Sets the brightness of the display.")
		var set_brightness := func(percent: int) -> void:
			if display_manager.set_brightness(percent / 100.0) != OK:
				logger.warn("Unable to set the display brightness")
		var current := display_manager.get_brightness(display_manager.get_backlight_paths()[0])
		_set_percentages(brightness, 10, current, set_brightness)
		settings.append(brightness)

	var blur := _create_setting("Blur Games Behind the Menu", "Blurs a running game while the menu is open.")
	var is_enabled := settings_manager.get_value("display", "enable_overlay_blur", false) as bool
	var set_blur := func(index: int) -> void:
		settings_manager.set_value("display", "enable_overlay_blur", index == 1)
	_set_choices(blur, ["Off", "On"], int(is_enabled), set_blur)
	settings.append(blur)
	return settings


func _create_system_information() -> Array[XmbEntry]:
	var entries: Array[XmbEntry] = [
		_create_information("OpenXMBUI Version", version.core),
		_create_information("Operating System", platform.os_info.pretty_name if platform.os_info else ""),
		_create_information("Kernel", hardware_manager.kernel),
		_create_information("Vendor", hardware_manager.vendor_name),
		_create_information("Model", hardware_manager.product_name),
		_create_information("BIOS Version", hardware_manager.bios),
	]
	if hardware_manager.cpu:
		entries.append(_create_information("Processor", hardware_manager.cpu.model))
	if hardware_manager.gpu:
		entries.append(_create_information("Graphics", hardware_manager.gpu.model))
	return entries


func _create_information(title: String, value: String) -> XmbEntry:
	var entry := XmbEntry.create(title, &"info")
	entry.value = value.strip_edges()
	return entry


func _create_action(title: String, icon: StringName, action: Callable) -> XmbEntry:
	var entry := XmbEntry.create(title, icon)
	entry.action = action
	return entry


func _create_setting(title: String, subtitle: String) -> XmbEntry:
	return XmbEntry.create(title, &"setting", subtitle)


# Fill a setting with the given choices. The callable receives the selected index.
func _set_choices(setting: XmbEntry, choices: PackedStringArray, current: int, apply: Callable) -> void:
	var children: Array[XmbEntry] = []
	for i in choices.size():
		var select := func() -> void:
			setting.value = choices[i]
			_navigator.back()
			apply.call(i)
		children.append(_create_action(choices[i], &"", select))
	setting.default_index = maxi(current, 0)
	setting.value = choices[current] if current >= 0 else ""
	_navigator.set_children(setting, children)


# Fill a setting with percentages in steps of ten. The callable receives the percentage.
func _set_percentages(setting: XmbEntry, minimum: int, current: float, apply: Callable) -> void:
	var percentages := range(minimum, 101, 10)
	var choices := PackedStringArray()
	for percentage: int in percentages:
		choices.append("%d%%" % percentage)
	var select := func(index: int) -> void:
		apply.call(percentages[index])
	_set_choices(setting, choices, clampi(roundi((current * 100.0 - minimum) / 10.0), 0, choices.size() - 1), select)
	setting.value = "%d%%" % roundi(current * 100.0)


## Focus the entry that quits the running game
func focus_quit() -> void:
	var app := launch_manager.get_current_app()
	var running := launch_manager.get_running()
	if not app in running and not running.is_empty():
		app = running[-1]
	if app:
		_navigator.focus_item(GAME_CATEGORY, _get_quit_id(app))


func _get_quit_id(app: RunningApp) -> String:
	return "quit:" + app.launch_item.get_library_item_id()


## Focus the game that was launched or resumed last
func focus_launched() -> void:
	_navigator.focus_item(GAME_CATEGORY, _launched_id)


func _show_steam_notice(text: String) -> void:
	var information: Array[XmbEntry] = [_create_information("Steam", text)]
	information_requested.emit(information)


func _on_app_launched(app: RunningApp) -> void:
	_launched_id = app.launch_item.get_library_item_id()
	_update_games()


# Return to the game that was launched, unless the user is somewhere else in the menu
func _on_app_stopped() -> void:
	var focused := _navigator.get_focused()
	var was_quit_focused := focused and focused.title == QUIT_TITLE
	_update_games()
	if was_quit_focused:
		focus_launched()


func _on_library_changed() -> void:
	_update_games()
	var entries: Array[XmbEntry] = []
	for item in library_manager.get_library_items():
		var entry := XmbEntry.create(item.name, &"gamepad_item")
		entry.id = item._id
		entry.value = _get_visibility(item)
		entry.action = _toggle_visibility.bind(item)
		entries.append(entry)
	_navigator.set_children(_visible_games, entries)


func _update_games() -> void:
	var entries: Array[XmbEntry] = []
	for app in launch_manager.get_running():
		var quit := _create_action(QUIT_TITLE, &"power", launch_manager.stop.bind(app))
		quit.id = _get_quit_id(app)
		quit.subtitle = _get_running_name(app)
		entries.append(quit)
	for item in library_manager.get_library_items():
		if item.is_hidden or item.launch_items.is_empty():
			continue
		var game := _create_action(item.name, &"gamepad_item", _launch.bind(item))
		game.id = item._id
		game.hides_unfocused_title = true
		game.request_artwork = _request_artwork.bind(item)
		game.request_background = _request_background.bind(item)
		game.request_foreground = _request_foreground.bind(item)
		game.get_options = _create_game_options.bind(item)
		entries.append(game)
	_navigator.set_children(_games, entries)


# Games without an icon use the emblem instead, so they do not have another one
func _request_artwork(show_artwork: Callable, item: LibraryItem) -> ArtworkRequest:
	var emblem := boxart_manager.get_emblem(item)
	var on_loaded := func(artwork: Texture2D) -> void:
		show_artwork.call(artwork, null if artwork == emblem else emblem)
	return boxart_manager.request_artwork(item, BoxArtProvider.LAYOUT.ICON, on_loaded, ARTWORK_SIZE)


func _request_background(show_artwork: Callable, item: LibraryItem) -> ArtworkRequest:
	return boxart_manager.request_artwork(item, BoxArtProvider.LAYOUT.BACKGROUND, show_artwork, 0, MIN_BACKGROUND_WIDTH)


func _request_foreground(show_artwork: Callable, item: LibraryItem) -> ArtworkRequest:
	return boxart_manager.request_artwork(item, BoxArtProvider.LAYOUT.FOREGROUND, show_artwork)


func _get_running_name(app: RunningApp) -> String:
	if not app.launch_item:
		return ""
	return STEAM_INPUT_TITLE if SteamLibrary.is_input_settings_item(app.launch_item) else app.launch_item.name


func _create_game_options(item: LibraryItem) -> Array[XmbEntry]:
	var launch_item := item.launch_items[0] as LibraryLaunchItem
	var command := PackedStringArray([launch_item.command]) + launch_item.args
	var library := library_manager.get_library_by_id(launch_item._provider_id)
	var information: Array[XmbEntry] = [
		_create_information("Title", item.name),
		_create_information("Source", library.get_library_name() if library else ""),
		_create_information("Resolution", _get_resolution_name(launch_manager.game_resolution.get_choice(launch_item))),
		_create_information("Controller Mode", launch_manager.controller_mode.get_choice(launch_item).capitalize()),
		_create_information("Command", " ".join(command)),
		_create_information("Identifier", launch_item.provider_app_id),
	]
	var options: Array[XmbEntry] = [
		_create_action("Start", &"", _launch.bind(item)),
		_create_resolution_option(launch_item),
		_create_controller_mode_option(launch_item),
	]
	if _steam and SteamLibrary.has_input_settings(launch_item):
		options.append(_create_action(STEAM_INPUT_TITLE, &"", _open_input_settings.bind(launch_item)))
	options.append(_create_action("Information", &"", information_requested.emit.bind(information)))
	return options


func _create_resolution_option(launch_item: LibraryLaunchItem) -> XmbEntry:
	var option := XmbEntry.create("Resolution", &"")
	var game_resolution := launch_manager.game_resolution
	if not game_resolution.is_supported():
		option.children = [XmbEntry.create("Unavailable", &"")]
		return option
	option.default_index = game_resolution.CHOICES.find(game_resolution.get_choice(launch_item))
	for choice in game_resolution.CHOICES:
		var select := func() -> void:
			game_resolution.set_choice(launch_item, choice)
			options_changed.emit()
		option.children.append(_create_action(_get_resolution_name(choice), &"", select))
	return option


func _create_controller_mode_option(launch_item: LibraryLaunchItem) -> XmbEntry:
	var is_shared := ControllerMode.is_steam_game(launch_item)
	var option := XmbEntry.create("Controller Mode", &"")
	var controller_mode := launch_manager.controller_mode
	option.default_index = controller_mode.CHOICES.find(controller_mode.get_choice(launch_item))
	for choice in controller_mode.CHOICES:
		var select := func() -> void:
			controller_mode.set_choice(launch_item, choice)
			options_changed.emit()
		var title := choice.capitalize() + (" (All Steam Games)" if is_shared else "")
		option.children.append(_create_action(title, &"", select))
	return option


func _get_resolution_name(choice: String) -> String:
	return choice if choice.contains("x") else choice.capitalize()


# Launch the given game, or return to it if it is running already
func _launch(item: LibraryItem) -> void:
	var running := launch_manager.find_running(item._id)
	if running:
		_launched_id = item._id
		launch_manager.select_running(running)
		resume_requested.emit()
		return
	var launch_item := item.launch_items[0] as LibraryLaunchItem
	if launch_manager.has_name_conflict(launch_item):
		_on_launch_refused(launch_item)
		return
	if not _steam or not SteamLibrary.METADATA_APP_ID in launch_item.metadata:
		launch_manager.launch(launch_item)
		return
	_request_steam(launch_item)


# Steam shows the settings of a running game on top of it, where the game would get input too
func _open_input_settings(launch_item: LibraryLaunchItem) -> void:
	if not launch_manager.get_running().is_empty():
		_show_steam_notice("Quit the running game before you change the controller settings.")
		return
	_request_steam(_steam.create_input_settings_item(launch_item))


# Launch an item that needs Steam. The user is asked if the client is used on the desktop.
func _request_steam(launch_item: LibraryLaunchItem) -> void:
	if _steam.is_on_desktop():
		var question := "Steam is running on the desktop. Do you want to close it there and continue here?"
		confirmation_requested.emit(question, _launch_with_steam.bind(launch_item, true))
		return
	_launch_with_steam(launch_item, false)


# Steam can only run once, so the client of the desktop has to be closed first
func _launch_with_steam(launch_item: LibraryLaunchItem, is_taking_over: bool) -> void:
	var error := await _steam.take_over() if is_taking_over else await _steam.start_client()
	if error != OK:
		_show_steam_notice("Steam is not available. Close its games on the desktop, and try again.")
		return
	launch_manager.launch(launch_item)


func _on_launch_refused(launch_item: LibraryLaunchItem) -> void:
	if launch_manager.has_name_conflict(launch_item):
		_show_error("Quit the running game with the same title before you start this one.")
		return
	_show_error("The controllers can not be isolated on this system.")


func _show_error(text: String) -> void:
	var information: Array[XmbEntry] = [_create_information("Error", text)]
	information_requested.emit(information)


func _get_visibility(item: LibraryItem) -> String:
	return "Hidden" if item.is_hidden else "Shown"


# Called for the focused entry of the "Visible Games" setting
func _toggle_visibility(item: LibraryItem) -> void:
	item.is_hidden = not item.is_hidden
	settings_manager.set_library_value(item, "hidden", item.is_hidden)
	_navigator.get_focused().value = _get_visibility(item)
	_update_games()
	if item.is_hidden:
		library_manager.library_item_hidden.emit(item)
		return
	library_manager.library_item_unhidden.emit(item)


func _update_controllers() -> void:
	var entries: Array[XmbEntry] = []
	for controller: Dictionary in controllers.get_controllers():
		if controller["is_virtual"]:
			continue
		var entry := XmbEntry.create(controller["name"], &"game", "Hold the PS button to use a released controller again.")
		entry.value = "In Use" if controller["is_acquired"] else "Released"
		entry.action = controllers.set_released.bind(controller["id"], controller["is_acquired"])
		entries.append(entry)
	_controllers.value = str(entries.size())
	# The system does not prevent this, so the user has to close them
	var readers := controllers.get_readers()
	if not readers.is_empty() and not entries.is_empty():
		var shared := _create_information("Also Used on the Desktop By", ", ".join(readers))
		shared.subtitle = "These applications receive the PS button as well."
		entries.append(shared)
	_navigator.set_children(_controllers, entries)


func _update_volume() -> void:
	_volume.value = "%d%%" % roundi(audio_manager.current_volume * 100.0)


# The state of the audio devices is not available immediately
func _update_audio() -> void:
	if not audio_manager.supports_audio():
		return
	var devices := await audio_manager.get_output_devices()
	var current := await audio_manager.get_current_output_device()
	var set_device := func(index: int) -> void:
		if await audio_manager.set_output_device(devices[index]) != OK:
			logger.warn("Unable to set the audio output device")
	_set_choices(_output_device, devices, devices.find(current), set_device)

	var set_volume := func(percent: int) -> void:
		if await audio_manager.set_volume(percent / 100.0) != OK:
			logger.warn("Unable to set the volume")
	_set_percentages(_volume, 0, maxf(audio_manager.current_volume, 0.0), set_volume)


## Turn off the system after the user has confirmed it
func turn_off() -> void:
	_confirm_systemctl("Do you want to turn off the system?", "poweroff")


## Returns the actions that are shown while the PS button is held
func create_quick_actions() -> Array[XmbEntry]:
	return [_create_action("Turn Off the System", &"", turn_off)]


func _confirm_systemctl(question: String, command: String) -> void:
	confirmation_requested.emit(question, _run_systemctl.bind(command))


func _run_systemctl(command: String) -> void:
	if OS.execute("systemctl", [command]) != OK:
		logger.warn("Unable to run systemctl " + command)
