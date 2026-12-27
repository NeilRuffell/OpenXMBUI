extends RefCounted
class_name GameResolution

## Runs games at a resolution that differs from that of the user interface
##
## Gamescope has separate XWayland instances for the user interface and for games.
## This changes the size of the one for games and lets Gamescope scale the picture.
## The choice of the user is saved for every game. All running games share one
## XWayland instance, so only a game that is started alone can change its size.

## Keeps the resolution that Gamescope was started with
const DEFAULT := "default"
## Uses the resolution of the output of Gamescope
const NATIVE := "native"
const CHOICES: Array[String] = [
	DEFAULT, NATIVE, "800x600", "1024x768", "1280x720", "1280x800", "1600x900",
	"1920x1080", "1920x1200", "2560x1440", "2560x1600", "3840x2160",
]

const SETTINGS_SECTION := "game_resolution"
# Gamescope usually needs less than a tenth of this
const TIMEOUT_MSEC := 1500
# Gamescope limits this to the resolution of the output
const LARGEST_SIZE := Vector2i(16384, 16384)

var gamescope := load("res://core/systems/gamescope/gamescope.tres") as GamescopeInstance
var settings_manager := load("res://core/global/settings_manager.tres") as SettingsManager
var logger := Log.get_logger("GameResolution", Log.LEVEL.INFO)

# The resolution to return to, or zero if it was not changed
var _previous_size := Vector2i.ZERO
var _is_changing := false
var _primary := gamescope.get_xwayland(gamescope.XWAYLAND_TYPE_PRIMARY)
var _ogui := gamescope.get_xwayland(gamescope.XWAYLAND_TYPE_OGUI)
var _game := gamescope.get_xwayland(gamescope.XWAYLAND_TYPE_GAME)


## Returns whether the resolution of games can be changed without affecting the
## user interface
func is_supported() -> bool:
	if not _primary or not _ogui or not _game:
		return false
	return _game.get_server_id() > 0 and _game.name != _ogui.name


## Returns the choice of the user for the given game, which is one of [constant CHOICES]
func get_choice(item: LibraryLaunchItem) -> String:
	var choice := settings_manager.get_value(SETTINGS_SECTION, item.get_stable_id(), DEFAULT) as String
	return choice if choice in CHOICES else DEFAULT


## Save the choice of the user. It is used the next time the game is launched.
func set_choice(item: LibraryLaunchItem, choice: String) -> void:
	settings_manager.set_value(SETTINGS_SECTION, item.get_stable_id(), choice)


## Change to the resolution that was chosen for the given game. Returns after the
## change was verified. The resolution is not changed if this fails.
func apply(item: LibraryLaunchItem) -> Error:
	while _is_changing:
		await _get_next_frame()
	var choice := get_choice(item)
	if choice == DEFAULT:
		return OK
	if not is_supported():
		return ERR_UNAVAILABLE

	var size := _get_current_size()
	if size == Vector2i.ZERO:
		return ERR_UNAVAILABLE
	if _previous_size == Vector2i.ZERO:
		_previous_size = size
	var error := await _change(choice)
	if error != OK:
		await restore()
	return error


## Return to the resolution from before [method apply]
func restore() -> void:
	while _is_changing:
		await _get_next_frame()
	if _previous_size == Vector2i.ZERO:
		return
	var size := _previous_size
	_previous_size = Vector2i.ZERO
	if await _change("%dx%d" % [size.x, size.y]) != OK:
		logger.error("Unable to restore the resolution of games to", size)


# Request the resolution and wait until it is in use
func _change(choice: String) -> Error:
	var is_native := choice == NATIVE
	var size := LARGEST_SIZE if is_native else _parse(choice)
	_is_changing = true
	var error := await _request(size, not is_native)
	_is_changing = false
	if error != OK:
		return error

	var current := _get_current_size()
	if not is_native and current != size:
		logger.warn("Gamescope uses", current, "for games instead of", size)
		return ERR_CANT_ACQUIRE_RESOURCE
	logger.info("Resolution of games:", current)
	return OK


func _request(size: Vector2i, allow_super_resolution: bool) -> Error:
	if _primary.set_mode_control(_game.get_server_id(), size.x, size.y, allow_super_resolution) != OK:
		return ERR_CANT_CONNECT
	# Gamescope removes the request after it has changed the resolution
	var deadline := Time.get_ticks_msec() + TIMEOUT_MSEC
	while _primary.is_mode_control_pending():
		if Time.get_ticks_msec() > deadline:
			logger.warn("Gamescope does not respond to the request for", size)
			_primary.remove_mode_control()
			return ERR_TIMEOUT
		await _get_next_frame()
	return OK


# The root window is as large as the screen that games see
func _get_current_size() -> Vector2i:
	return _game.get_window_size(_game.root_window_id)


func _parse(choice: String) -> Vector2i:
	var parts := choice.split("x")
	return Vector2i(parts[0].to_int(), parts[1].to_int())


func _get_next_frame() -> Signal:
	return (Engine.get_main_loop() as SceneTree).process_frame
