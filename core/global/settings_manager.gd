extends Resource
class_name SettingsManager

## Get and set user settings
##
## The SettingsManager is a simple class responsible for getting and setting 
## user-specific settings. These settings are stored in a single file at 
## user://settings.cfg.[br][br]
##
## Settings of a game are saved in a section with its ID. They used to be saved by name. These
## old settings are still used, unless several games have that name. They are copied when a
## setting of the game is changed for the first time, and are never changed or removed.

signal setting_changed(section: String, key: String, value: Variant)

@export var settings_file := "user://settings.cfg"

var _config: ConfigFile = ConfigFile.new()
var logger := Log.get_logger("SettingsManager")


func _init() -> void:
	if not FileAccess.file_exists(settings_file):
		logger.info("No settings found. Creating settings file.")
		save()
		return
	logger.info("Loaded settings")
	reload()


func save() -> void:
	if _config.save(settings_file) != OK:
		logger.error("Unable to save settings!")


func reload() -> void:
	if _config.load(settings_file) != OK:
		logger.error("Unable to load settings!")


func get_value(section: String, key: String, default: Variant = null) -> Variant:
	return _config.get_value(section, key, default)


## Returns the setting of the given game
func get_library_value(item: LibraryItem, key: String, default: Variant = null) -> Variant:
	if not item:
		return null
	return _get_game_value(item._id, item.name, key, default)


## Returns the setting of the game that the given launch item belongs to
func get_launch_item_value(item: LibraryLaunchItem, key: String, default: Variant = null) -> Variant:
	return _get_game_value(item.get_library_item_id(), item.name, key, default)


func _get_game_value(id: String, name: String, key: String, default: Variant) -> Variant:
	var section := _get_section(id, name)
	if _config.has_section(section):
		return get_value(section, key, default)
	if not _can_use_old_value(id, name, key):
		return default
	return get_value(_get_old_section(name), key, default)


func _get_section(id: String, name: String) -> String:
	return "game." + id if not id.is_empty() else _get_old_section(name)


func _get_old_section(name: String) -> String:
	return "game." + name.to_lower()


# Keys like "command.steam" only belong to games of that provider
func _can_use_old_value(id: String, name: String, key: String) -> bool:
	if not _config.has_section_key(_get_old_section(name), key):
		return false
	var library_manager := load("res://core/global/library_manager.tres") as LibraryManager
	var library_id := key.substr(key.find(".") + 1) if key.contains(".") else ""
	if library_manager.is_name_unique(id, name, library_id):
		return true
	logger.warn("Not using the old setting", key, "of", name, "because several games have this name")
	return false


# Returns the section to write to. The name keeps it from being removed when it is empty.
func _create_section(id: String, name: String) -> String:
	var section := _get_section(id, name)
	if _config.has_section(section):
		return section
	_config.set_value(section, "name", name)
	var old_section := _get_old_section(name)
	if not _config.has_section(old_section):
		return section
	for key in _config.get_section_keys(old_section):
		if _can_use_old_value(id, name, key):
			_config.set_value(section, key, _config.get_value(old_section, key))
	return section


func set_value(section: String, key: String, value: Variant, persist: bool = true) -> void:
	_config.set_value(section, key, value)
	if persist:
		save()
	setting_changed.emit(section, key, value)


## Change the setting of the given game
func set_library_value(item: LibraryItem, key: String, value: Variant, persist: bool = true) -> void:
	set_value(_create_section(item._id, item.name), key, value, persist)


## Change the setting of the game that the given launch item belongs to
func set_launch_item_value(item: LibraryLaunchItem, key: String, value: Variant, persist: bool = true) -> void:
	set_value(_create_section(item.get_library_item_id(), item.name), key, value, persist)


func erase_section_key(section: String, key: String, persist: bool = true) -> void:
	_config.erase_section_key(section, key)
	if persist:
		save()
	setting_changed.emit(section, key, null)


## Remove the setting of the given game
func erase_library_key(item: LibraryItem, key: String, persist: bool = true) -> void:
	var section := _create_section(item._id, item.name)
	if _config.has_section_key(section, key):
		erase_section_key(section, key, persist)
