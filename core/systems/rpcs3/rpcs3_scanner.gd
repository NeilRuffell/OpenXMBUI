extends RefCounted
class_name Rpcs3Scanner

## Finds the games of an RPCS3 installation
##
## Follows the game list of RPCS3: folders on the virtual hard disk, and the paths in games.yml.
## A folder with metadata is not always a game. Updates and game data have a category of their
## own, and many of them use the title ID of their game.[br][br]
##
## This only reads files, so it can run in another thread. Artwork inside of disc images is
## copied to the cache.

## Paths of images, best first
const METADATA_ICONS := "rpcs3_icons"
const METADATA_BACKGROUNDS := "rpcs3_backgrounds"
const METADATA_FOREGROUNDS := "rpcs3_foregrounds"
const CATEGORY_DISC_GAME := "DG"
const CATEGORY_HDD_GAME := "HG"
## Updates have this category, but also other data that games install
const CATEGORY_GAME_DATA := "GD"
const PROGRAM_PATH := "USRDIR/EBOOT.BIN"
const DISC_FOLDER := "PS3_GAME"
const EMBLEM_SIZE := 256
# RPCS3 replaces this with the path of the game, like in the shortcuts that it creates
const BOOT_PREFIX := "%RPCS3_GAMEID%:"

## Folders with the desktop entries and the icons of applications
var data_folders := IconTheme.get_data_folders()
var items: Array[LibraryLaunchItem] = []
## Reasons why something in the library of RPCS3 is not a game by its path
var skipped: Dictionary[String, String] = {}
## The icon of the program, or null
var emblem: Image

var _program: String
var _cache_dir: String
var _installation: Rpcs3Installation
var _hdd_game_dir: String
var _language: int
var _ids: Dictionary[String, bool] = {}
var _cached_files: Dictionary[String, bool] = {}


## A program is only needed if RPCS3 can not be found without it
func _init(cache_dir: String, program := "") -> void:
	_cache_dir = cache_dir
	_program = program


## Fills the properties of this object. Nothing is found if RPCS3 is not installed.
func run() -> void:
	_installation = Rpcs3Installation.find(_program, data_folders)
	if not _installation:
		return
	emblem = _load_emblem()
	_language = _installation.get_language()
	_hdd_game_dir = _installation.get_hdd_game_dir()
	if DirAccess.dir_exists_absolute(_hdd_game_dir):
		for folder in DirAccess.get_directories_at(_hdd_game_dir):
			_add_installed_game(folder)
	var games := _installation.get_registered_games()
	for title_id in games:
		_add_registered_game(title_id, games[title_id])
	_remove_unused_artwork()


# The original icon instead of the one of the current theme
func _load_emblem() -> Image:
	var icons := IconTheme.new(data_folders, "")
	for name: String in [_installation.icon, Rpcs3Installation.PROGRAM, Rpcs3Installation.FLATPAK_ID]:
		var path := icons.find_icon(name)
		var image := ArtworkCache.read_image(path, EMBLEM_SIZE) if FileAccess.file_exists(path) else null
		if image:
			return image
	return null


func _add_installed_game(folder_name: String) -> void:
	var folder := _hdd_game_dir.path_join(folder_name)
	var metadata := _read_metadata(null, folder)
	var title_id := metadata.get("TITLE_ID", "") as String
	var reason := _get_skip_reason(null, folder, metadata, [CATEGORY_HDD_GAME])
	if not reason.is_empty():
		skipped[folder] = reason
		return
	# The title ID only selects the folder with the same name
	if folder_name == title_id:
		_add_item(title_id, BOOT_PREFIX + title_id, null, folder, metadata)
		return
	_add_item(title_id.path_join(folder_name), folder.path_join(PROGRAM_PATH), null, folder, metadata)


func _add_registered_game(title_id: String, path: String) -> void:
	path = path.rstrip("/")
	if (path + "/").begins_with(_hdd_game_dir + "/"):
		return
	if title_id in _ids:
		skipped[path] = "is another copy of an installed game"
		return
	var image := DiscImage.open(path)
	var folder := _find_game_folder(path) if not image else DISC_FOLDER
	if folder.is_empty():
		skipped[path] = "does not exist or is not a game"
		return
	var metadata := _read_metadata(image, folder)
	var reason := _get_skip_reason(image, folder, metadata, [CATEGORY_DISC_GAME, CATEGORY_HDD_GAME])
	if reason.is_empty() and metadata["TITLE_ID"] != title_id:
		reason = "is registered with another title ID"
	if not reason.is_empty():
		skipped[path] = reason
		return
	_add_item(title_id, BOOT_PREFIX + title_id, image, folder, metadata)


# Games on a hard disk have their files directly in the folder, unlike discs
func _find_game_folder(path: String) -> String:
	if FileAccess.file_exists(path.path_join("PARAM.SFO")):
		return path
	return path.path_join(DISC_FOLDER) if FileAccess.file_exists(path.path_join("PS3_DISC.SFB")) else ""


# Returns an empty string if this is a game that can be started
func _get_skip_reason(image: DiscImage, folder: String, metadata: Dictionary, categories: Array[String]) -> String:
	if metadata.is_empty():
		return "has no valid metadata"
	var category := metadata.get("CATEGORY", "") as String
	if not category in categories:
		return "has the category \"%s\"" % category
	if not (metadata.get("TITLE_ID", "") as String).is_valid_ascii_identifier():
		return "has no valid title ID"
	return "" if _has_file(image, folder.path_join(PROGRAM_PATH)) else "has no program"


func _add_item(id: String, target: String, image: DiscImage, folder: String, metadata: Dictionary) -> void:
	_ids[id] = true
	var title_id := metadata["TITLE_ID"] as String
	var title := _get_title(metadata)
	var item := LibraryLaunchItem.new()
	item.provider_app_id = id
	item.name = title if not title.is_empty() else title_id
	item.command = _installation.command
	item.args = _installation.args + PackedStringArray(["--no-gui", target])
	item.env = _installation.env
	item.categories = ["Game"]
	item.installed = true
	item.metadata = {
		METADATA_ICONS: _find_artwork("ICON0", title_id, image, folder),
		METADATA_BACKGROUNDS: _find_artwork("PIC1", title_id, image, folder),
		METADATA_FOREGROUNDS: _find_artwork("PIC0", title_id, image, folder),
	}
	items.append(item)


# Titles can contain line breaks
func _get_title(metadata: Dictionary) -> String:
	for key: String in ["TITLE_%02d" % _language, "TITLE"]:
		var title := str(metadata.get(key, "")).replace("\n", " ").strip_edges()
		if not title.is_empty():
			return title
	return ""


# An image that the user has chosen in RPCS3 is preferred, followed by those of an update
func _find_artwork(name: String, title_id: String, image: DiscImage, folder: String) -> PackedStringArray:
	var file_names := PackedStringArray(["%s_%02d.PNG" % [name, _language], name + ".PNG"])
	var folders := PackedStringArray()
	var update_folder := _hdd_game_dir.path_join(title_id)
	if _is_update(update_folder, title_id):
		folders.append(update_folder)
	if not image:
		folders.append(folder)

	var custom_folder := _installation.config_dir.path_join("Icons/game_icons").path_join(title_id)
	var paths := PackedStringArray([custom_folder.path_join(name + ".PNG")])
	for file_folder in folders:
		for file_name in file_names:
			paths.append(file_folder.path_join(file_name))
	if image:
		for file_name in file_names:
			paths.append(_copy_artwork(image, folder.path_join(file_name)))
	return PackedStringArray(Array(paths).filter(FileAccess.file_exists))


# Other folders can have the title ID of the game as well, for example those with user profiles
func _is_update(folder: String, title_id: String) -> bool:
	var metadata := _read_metadata(null, folder)
	return metadata.get("CATEGORY", "") == CATEGORY_GAME_DATA and metadata.get("TITLE_ID", "") == title_id


# Returns the path of a copy, or an empty string. It has another name if the image was changed.
func _copy_artwork(image: DiscImage, path: String) -> String:
	var file_name := "%s-%s" % [image.get_version().sha256_text(), path.get_file()]
	var copy := _cache_dir.path_join(file_name)
	if FileAccess.file_exists(copy):
		_cached_files[file_name] = true
		return copy
	# Files on an encrypted disc can not be read
	var data := image.read_file(path)
	if data.slice(0, 4).hex_encode() != "89504e47":
		return ""
	DirAccess.make_dir_recursive_absolute(_cache_dir)
	# An incomplete copy must not be used
	var file := FileAccess.open(copy + ".part", FileAccess.WRITE)
	if not file or not file.store_buffer(data):
		return ""
	file.close()
	if DirAccess.rename_absolute(copy + ".part", copy) != OK:
		return ""
	_cached_files[file_name] = true
	return copy


func _remove_unused_artwork() -> void:
	if not DirAccess.dir_exists_absolute(_cache_dir):
		return
	for file_name in DirAccess.get_files_at(_cache_dir):
		if not file_name in _cached_files:
			DirAccess.remove_absolute(_cache_dir.path_join(file_name))


func _read_metadata(image: DiscImage, folder: String) -> Dictionary:
	var path := folder.path_join("PARAM.SFO")
	if image:
		return ParamSfo.parse(image.read_file(path))
	var file := FileAccess.open(path, FileAccess.READ) if FileAccess.file_exists(path) else null
	return ParamSfo.parse(file.get_buffer(mini(file.get_length(), ParamSfo.MAX_SIZE + 1))) if file else {}


func _has_file(image: DiscImage, path: String) -> bool:
	return image.has_file(path) if image else FileAccess.file_exists(path)
