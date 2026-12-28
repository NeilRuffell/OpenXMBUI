extends Library

const METADATA_ICON := "icon"
const ICON_FOLDERS: Array[String] = [
	"icons/hicolor/scalable/apps", "icons/hicolor/512x512/apps", "icons/hicolor/256x256/apps",
	"icons/hicolor/192x192/apps", "icons/hicolor/128x128/apps", "icons/hicolor/96x96/apps",
	"icons/hicolor/64x64/apps", "icons/hicolor/48x48/apps", "pixmaps",
]

var settings_manager := load("res://core/global/settings_manager.tres") as SettingsManager
var home := OS.get_environment("HOME")
var desktop_folders := settings_manager.get_value(
			"library.desktop",
			"folders",
			["/".join([home, ".local/share/applications"]), "/usr/share/applications", "/run/current-system/sw/share/applications"]
		) as Array
var blacklist := settings_manager.get_value("library.desktop", "blacklist", ["steam steam://open/friends"]) as Array


func _ready() -> void:
	get_library_launch_items()


func get_library_launch_items() -> Array:
	var launch_items := []
	var names := {}
	for folder in desktop_folders:
		logger.debug("Searching for .desktop files in: " + folder)
		if not DirAccess.dir_exists_absolute(folder):
			logger.debug("Folder does not exist: " + folder)
			continue
		var files := DirAccess.get_files_at(folder)
		for file in files:
			# Files in the folder of the user replace those of the system
			if file in names:
				continue
			var launch_item := _desktop_file_to_launch_item("/".join([folder, file]))
			if launch_item:
				names[file] = true
				launch_items.append(launch_item)
	return launch_items


# The icon is the path of a file, or the name of an icon that the application has installed
func get_artwork_path(item: LibraryLaunchItem, kind: BoxArtProvider.LAYOUT) -> String:
	if kind != BoxArtProvider.LAYOUT.ICON:
		return ""
	var icon := item.metadata.get(METADATA_ICON, "") as String
	if icon.is_empty() or icon.is_absolute_path():
		return icon
	for applications: String in desktop_folders:
		for folder in ICON_FOLDERS:
			var path := applications.get_base_dir().path_join(folder).path_join(icon)
			for extension: String in [".svg", ".png"]:
				if FileAccess.file_exists(path + extension):
					return path + extension
	return ""


func _desktop_file_to_launch_item(file: String) -> LibraryLaunchItem:
	var launch_item := LibraryLaunchItem.new()
	launch_item.provider_app_id = file
	launch_item.installed = true
	launch_item.categories = []

	logger.debug("Parsing desktop file:", file)
	var f := FileAccess.open(file, FileAccess.READ)
	if not f:
		logger.warn("Unable to open desktop file for parsing:", file)
		return null
	var text := f.get_as_text()
	var lines := text.split("\n")
	var in_entry := false
	for line in lines:
		# Other sections describe additional actions with their own name and command
		if line.begins_with("["):
			in_entry = line.strip_edges() == "[Desktop Entry]"
			continue
		if not in_entry:
			continue
		if line.strip_edges() in ["NoDisplay=true", "Hidden=true"]:
			return null
		if line.begins_with("Name="):
			launch_item.name = line.replace("Name=", "")
			continue
		if line.begins_with("Exec="):
			var cmdline := line.replace("Exec=", "").split(" ") as Array
			launch_item.command = cmdline.pop_front()
			launch_item.args = cmdline.filter(_is_not_field_code)
			continue
		if line.begins_with("Icon="):
			launch_item.metadata[METADATA_ICON] = line.trim_prefix("Icon=").strip_edges()
			continue
		if line.begins_with("Categories="):
			launch_item.categories = line.replace("Categories=", "").split(";", false)
			continue
		if line.begins_with("Keywords="):
			launch_item.tags = line.replace("Keywords=", "").split(";", false)
			continue

	if launch_item.name == "" or launch_item.command == "":
		return null

	# Only return items that are in the 'Game' category for now
	# TODO: Return all launch items but default to hidden and give users a
	# way to unhide them so they show up in their library.
	if not "Game" in launch_item.categories:
		return null

	# The Steam library launches its games, and opens the client of this session
	if SteamLibrary.is_enabled() and launch_item.command.get_file() == "steam":
		return null

	# Apply any launch quirks if applicable
	_apply_quirks(launch_item)

	# Check to see if the command exists in the blacklist
	for item in blacklist:
		var cmd := launch_item.command + " ".join(launch_item.args)
		if item != cmd:
			continue
		logger.debug("Desktop item '" + file + "' is blacklisted. Skipping.")
		return null

	return launch_item


# Field codes like "%U" are placeholders for files, which games are not opened with
func _is_not_field_code(arg: String) -> bool:
	return not (arg.length() == 2 and arg.begins_with("%"))


func _apply_quirks(launch_item: LibraryLaunchItem) -> void:
	if launch_item.command != "steam":
		return
	if launch_item.args.size() == 0:
		return
	if "-silent" in launch_item.args:
		return
	if not _contains_string(launch_item.args, "steam://rungameid"):
		return
		
	# If the desktop shortcut is for Steam, add the '-silent' argument so it
	# doesn't launch into the Steam interface
	#var args := PackedStringArray(["-gamepadui", "-steamos3", "-steampal", "-steamdeck", "-silent"])
	var args := PackedStringArray(["-silent"])
	args.append_array(launch_item.args)
	launch_item.args = args


func _contains_string(arr: PackedStringArray, string: String) -> bool:
	for item in arr:
		if string in item:
			return true
	return false
