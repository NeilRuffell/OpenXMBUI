extends Library
class_name SteamLibrary

## Runs Steam in the background of the session and launches its games
##
## Can be turned off with [code]OPENXMBUI_STEAM=0[/code]. The [code]steam-session[/code]
## program does everything that involves processes and files of Steam. This keeps the
## windows of the client out of the way and passes its notices on.[br][br]
##
## Steam only runs once for each user. A client that was started on the desktop is not
## touched until the user agrees, see [method take_over].

## Emitted when the user should know about something
signal notice_received(text: String)

const PROGRAM := "steam-session"
## Assigned to windows of the client, so that Gamescope does not show them by itself
const CLIENT_APP_ID := 7770
const CLIENT_NAME := "Steam"
const CONFIGURATOR_ID := "input_settings"
const METADATA_APP_ID := "steam_app_id"
## The name in Steam, which can differ from the one in the library
const METADATA_NAME := "steam_name"
## Paths of icons, best first
const METADATA_ICONS := "steam_icons"
## Paths of images that fill the screen, best first
const METADATA_BACKGROUNDS := "steam_backgrounds"
const EMBLEM_SIZE := 256
## Icons that Steam installs, depending on the package
const EMBLEM_NAMES: Array[String] = ["steam", "com.valvesoftware.Steam"]
## Steam contains this icon as well
const EMBLEM_FILE := ".steam/steam/public/steam_tray.ico"

## Seconds until the client has to accept commands
const START_TIMEOUT := 20.0

var controllers := load("res://core/systems/input/controllers.tres") as ControllerInstance
var gamescope := load("res://core/systems/gamescope/gamescope.tres") as GamescopeInstance
var launch_manager := load("res://core/global/launch_manager.tres") as LaunchManager

var _program := get_program()
var _xwayland := gamescope.get_xwayland(gamescope.XWAYLAND_TYPE_GAME)
# Items that were returned last
var _items: Array[LibraryLaunchItem] = []
# The window of the controller settings belongs to this app
var _configurator_app_id := 0
var _notices_path := OS.get_environment("XDG_RUNTIME_DIR").path_join("openxmbui/steam-notices")


static func is_enabled() -> bool:
	if OS.has_environment("OPENXMBUI_TEST") or OS.get_environment("OPENXMBUI_STEAM") == "0":
		return false
	return DirAccess.dir_exists_absolute(OS.get_environment("HOME").path_join(".steam/steam"))


## Returns the path of the program, or an empty string if it was not built
static func get_program() -> String:
	return Reaper.get_program(PROGRAM)


## Returns the processes of a running game, or of the client if there is no app ID
static func get_pids(app_id := 0) -> PackedInt64Array:
	var args := PackedStringArray(["pids"])
	if app_id > 0:
		args.append(str(app_id))
	var pids := PackedInt64Array()
	for line in _run(args):
		pids.append(line.to_int())
	return pids


static func _run(args: PackedStringArray) -> PackedStringArray:
	var output := []
	if OS.execute(get_program(), args, output) != OK or output.is_empty():
		return []
	return (output[0] as String).split("\n", false)


func _init() -> void:
	super()
	library_id = "steam"
	logger_name = "SteamLibrary"


func _ready() -> void:
	library_icon = _load_emblem()
	if _program.is_empty() or not _xwayland:
		logger.error("Steam needs the steam-session program and a separate XWayland for games")
		return
	DirAccess.make_dir_recursive_absolute(_notices_path.get_base_dir())
	DirAccess.remove_absolute(_notices_path)
	_start()
	launch_manager.app_stopped.connect(_on_app_stopped)

	var timer := Timer.new()
	timer.timeout.connect(_update)
	timer.autostart = true
	add_child(timer)


# The original icon instead of the one of the current theme. It is not part of this program,
# because it is a trademark.
func _load_emblem() -> Texture2D:
	var icons := IconTheme.new(IconTheme.get_data_folders(), "")
	var paths := EMBLEM_NAMES.map(icons.find_icon)
	paths.append(OS.get_environment("HOME").path_join(EMBLEM_FILE))
	for path: String in paths:
		var image := ArtworkCache.read_image(path, EMBLEM_SIZE) if FileAccess.file_exists(path) else null
		if image:
			return ImageTexture.create_from_image(image)
	return null


# Games are children of the client, so they inherit its display and its sandbox
func _start() -> void:
	if not controllers.is_available():
		logger.error("Steam is not started, because controllers can not be isolated")
		return
	var command := controllers.get_launch_command()
	command.append_array(["env", "DISPLAY=" + _xwayland.name])
	var env := launch_manager.controller_mode.get_steam_environment()
	for key: String in env:
		if not OS.has_environment(key):
			command.append("{0}={1}".format([key, env[key]]))
	command.append_array([_program, "start"])
	OS.create_process(command[0], command.slice(1))


## Returns true if the client was started on the desktop instead of this session
func is_on_desktop() -> bool:
	return _get_owner() == "other"


## Close the client of the desktop and start it in this session. Only call this if the user
## has agreed to it. Returns an error if a game is running there, or if it does not exit.
func take_over() -> Error:
	var pid := OS.create_process(_program, ["release"])
	while OS.is_process_running(pid):
		await get_tree().process_frame
	if OS.get_process_exit_code(pid) != 0:
		return ERR_BUSY
	return await start_client()


## Start the client if it is not running, and wait until it accepts commands
func start_client() -> Error:
	if _get_owner() == "none":
		_start()
	var deadline := Time.get_ticks_msec() + int(START_TIMEOUT * 1000.0)
	while _get_owner() != "session":
		if Time.get_ticks_msec() > deadline:
			return ERR_TIMEOUT
		await get_tree().create_timer(0.25).timeout
	return OK


func _get_owner() -> String:
	var lines := _run(["owner"])
	return "none" if lines.is_empty() else lines[0].get_slice(" ", 0)


func get_library_launch_items() -> Array[LibraryLaunchItem]:
	var items := _create_items(_run(["list"]))
	for item in _find_outdated(_items, items):
		launch_item_removed.emit(item)
	_items = items
	return items


func get_artwork_paths(item: LibraryLaunchItem, kind: BoxArtProvider.LAYOUT) -> PackedStringArray:
	match kind:
		BoxArtProvider.LAYOUT.ICON:
			return item.metadata.get(METADATA_ICONS, PackedStringArray()) as PackedStringArray
		BoxArtProvider.LAYOUT.BACKGROUND:
			return item.metadata.get(METADATA_BACKGROUNDS, PackedStringArray()) as PackedStringArray
	return []


# Games are identified by their name, but Steam allows several with the same one
func _create_items(lines: PackedStringArray) -> Array[LibraryLaunchItem]:
	var items: Array[LibraryLaunchItem] = [_create_item(CLIENT_NAME, CLIENT_APP_ID, ["show"])]
	var names := {CLIENT_NAME: true}
	for line in lines:
		var fields := line.split("\t")
		if fields.size() < 4:
			continue
		var unique_name := fields[2]
		var count := 1
		while unique_name in names:
			count += 1
			unique_name = "%s (%d)" % [fields[2], count]
		names[unique_name] = true
		var item := _create_item(unique_name, fields[0].to_int(), ["run", fields[0], fields[1]])
		item.metadata[METADATA_NAME] = fields[2]
		# An empty field separates the icons from the backgrounds
		var separator := fields.find("", 4)
		var icons_end := separator if separator >= 0 else fields.size()
		item.metadata[METADATA_ICONS] = fields.slice(4, icons_end)
		item.metadata[METADATA_BACKGROUNDS] = fields.slice(icons_end + 1)
		if not fields[3].is_empty():
			logger.warn(item.name, "-", fields[3])
		items.append(item)
	return items


# Returns the old items that do not exist anymore, or that launch something else now
func _find_outdated(old: Array[LibraryLaunchItem], new: Array[LibraryLaunchItem]) -> Array[LibraryLaunchItem]:
	var args := {}
	for item in new:
		args[item.name] = item.args
	return old.filter(func(item: LibraryLaunchItem) -> bool: return args.get(item.name) != item.args)


## Returns true if Steam has controller settings for the given game, which can be one that
## the user has added to Steam
static func has_input_settings(item: LibraryLaunchItem) -> bool:
	return not item.metadata.get(METADATA_APP_ID, CLIENT_APP_ID) in [0, CLIENT_APP_ID]


## End all processes of the given game at once, but not the client
static func kill_game(item: LibraryLaunchItem) -> void:
	_run_for_game("kill", item)


# Runs a command for a game in the background, but not for the client or its settings
static func _run_for_game(command: String, item: LibraryLaunchItem) -> void:
	if not has_input_settings(item) or get_program().is_empty():
		return
	OS.create_process(get_program(), [command, str(item.metadata[METADATA_APP_ID])])


# Steam can still start a game after the user has quit it. This ends at once if it does not.
func _on_app_stopped(app: RunningApp) -> void:
	_run_for_game("cancel", app.launch_item)


## Create an item that opens the controller settings of the given game in Steam. It belongs
## to the game, so the menu returns to the game afterwards.
func create_input_settings_item(game: LibraryLaunchItem) -> LibraryLaunchItem:
	var item := LibraryLaunchItem.new()
	item._provider_id = library_id
	item.provider_app_id = CONFIGURATOR_ID
	item.library_item_id = game.get_library_item_id()
	item.name = game.name
	_configurator_app_id = item.get_app_id()
	item.command = _program
	item.args = ["configure", str(game.metadata[METADATA_APP_ID]), str(_configurator_app_id), game.metadata[METADATA_NAME]]
	return item


## Returns true if the given item opens the controller settings of a game
static func is_input_settings_item(item: LibraryLaunchItem) -> bool:
	return item.provider_app_id == CONFIGURATOR_ID


## Ask Steam to exit, and wait until it has
func stop() -> void:
	if _program.is_empty():
		return
	var pid := OS.create_process(_program, ["stop"])
	while OS.is_process_running(pid):
		await get_tree().process_frame


func _create_item(item_name: String, app_id: int, args: PackedStringArray) -> LibraryLaunchItem:
	var item := LibraryLaunchItem.new()
	item.provider_app_id = str(app_id)
	item.name = item_name
	item.command = _program
	item.args = args
	item.categories = ["Game"]
	item.installed = true
	item.metadata = {METADATA_APP_ID: app_id}
	return item


func _update() -> void:
	_read_notices()
	_update_client_windows()


# Notices wait until the user is back in the menu
func _read_notices() -> void:
	if not launch_manager.get_running().is_empty() or not FileAccess.file_exists(_notices_path):
		return
	var lines := FileAccess.get_file_as_string(_notices_path).split("\n", false)
	DirAccess.remove_absolute(_notices_path)
	for line in lines:
		var text := line.get_slice("\t", 1)
		logger.warn(text)
		notice_received.emit(text)


# Windows of the client are not shown, unless the user opened the client. If Steam has a
# question before a game starts, the steam-session program assigns that window to the game.
func _update_client_windows() -> void:
	var client_pids := get_pids()
	if client_pids.is_empty():
		return
	var shown_app_ids := [CLIENT_APP_ID, _get_waiting_app_id(), _configurator_app_id]
	for window in _xwayland.get_all_windows(_xwayland.root_window_id):
		var pids := _xwayland.get_pids_for_window(window)
		if pids.is_empty() or not pids[0] in client_pids:
			continue
		if not _xwayland.has_app_id(window) or not _xwayland.get_app_id(window) in shown_app_ids:
			_xwayland.set_app_id(window, CLIENT_APP_ID)


func _get_waiting_app_id() -> int:
	for app in launch_manager.get_running():
		var app_id := app.launch_item.metadata.get(METADATA_APP_ID, 0) as int
		if app_id != 0 and app_id != CLIENT_APP_ID and get_pids(app_id).is_empty():
			return app_id
	return CLIENT_APP_ID
