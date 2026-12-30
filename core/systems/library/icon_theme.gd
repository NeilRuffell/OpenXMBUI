extends RefCounted
class_name IconTheme

## Finds the icons that applications have installed
##
## Follows the Icon Theme Specification of freedesktop.org. The icon theme of the user is
## preferred, followed by the themes it inherits from and by icons without a theme. A theme
## that only has a small version of an icon is skipped if another one has a larger version.

const FALLBACK_THEME := "hicolor"
## Icons should at least have this size
const MIN_SIZE := 48
const EXTENSIONS: Array[String] = ["svg", "png", "xpm"]
# Files that contain the name of the theme, and the key before it
const SETTINGS: Dictionary[String, String] = {
	"kdeglobals": "Theme",
	"kdedefaults/kdeglobals": "Theme",
	"gtk-4.0/settings.ini": "gtk-icon-theme-name",
	"gtk-3.0/settings.ini": "gtk-icon-theme-name",
}
# Applications install their icons here, even if the theme itself is not installed
const FALLBACK_SIZES: Array[int] = [1024, 512, 256, 192, 128, 96, 72, 64, 48, 36, 32, 24, 22, 16]

# Folders with an "icons" folder
var _data_folders: PackedStringArray
var _themes: Array[ThemeFolders] = []
# Paths by icon name. Missing icons have an empty path.
var _paths: Dictionary[String, String] = {}


class ThemeFolders extends RefCounted:
	var name: String
	## Folders of applications, the one with the largest icons first
	var folders: Array[Folder] = []


class Folder extends RefCounted:
	var path: String
	var size: int


## Uses the icon theme of the user if no name is given
func _init(data_folders := get_data_folders(), theme_name := get_current_theme()) -> void:
	_data_folders = data_folders
	_add_theme(theme_name)
	_add_theme(FALLBACK_THEME)


## Returns the folders with files of applications, those of the user first
static func get_data_folders() -> PackedStringArray:
	var home := OS.get_environment("HOME")
	var data_home := OS.get_environment("XDG_DATA_HOME")
	if data_home.is_empty():
		data_home = home.path_join(".local/share")
	var folders := PackedStringArray([data_home])
	folders.append_array(OS.get_environment("XDG_DATA_DIRS").split(":", false))
	folders.append_array([
		data_home.path_join("flatpak/exports/share"), "/var/lib/flatpak/exports/share",
		"/usr/local/share", "/usr/share", "/run/current-system/sw/share", "/var/lib/snapd/desktop",
	])
	return folders


## Returns the name of the icon theme that is selected in KDE or GTK, or an empty string
static func get_current_theme() -> String:
	var folder := OS.get_environment("XDG_CONFIG_HOME")
	if folder.is_empty():
		folder = OS.get_environment("HOME").path_join(".config")
	for file: String in SETTINGS:
		var sections := read_sections(folder.path_join(file))
		var section := sections.get("Icons", sections.get("Settings", {})) as Dictionary
		var theme := section.get(SETTINGS[file], "") as String
		if not theme.is_empty():
			return theme
	return ""


## Returns the path of the icon with the given name, or an empty string. Paths are returned
## without a change.
func find_icon(icon: String) -> String:
	if icon.is_empty() or icon.is_absolute_path():
		return icon
	if not icon in _paths:
		_paths[icon] = _find(icon.get_basename() if icon.get_extension() in EXTENSIONS else icon)
	return _paths[icon]


func _find(icon: String) -> String:
	var best := ""
	var best_size := 0
	for theme in _themes:
		for folder in theme.folders:
			if folder.size <= best_size:
				break
			var path := _find_file(folder.path, icon)
			if path.is_empty():
				continue
			best = path
			best_size = folder.size
			break
		if best_size >= MIN_SIZE:
			return best
	for folder in _data_folders:
		var path := _find_file(folder.path_join("pixmaps"), icon)
		if not path.is_empty():
			return path
	return best


func _find_file(folder: String, icon: String) -> String:
	for extension in EXTENSIONS:
		var path := folder.path_join(icon) + "." + extension
		if FileAccess.file_exists(path):
			return path
	return ""


# Adds a theme and those it inherits from
func _add_theme(theme_name: String) -> void:
	var is_known := _themes.any(func(other: ThemeFolders) -> bool: return other.name == theme_name)
	if theme_name.is_empty() or is_known:
		return
	var theme := ThemeFolders.new()
	theme.name = theme_name
	_themes.append(theme)
	if theme_name == FALLBACK_THEME:
		_add_fallback_folders(theme)
		return

	var sections := {}
	for folder in _get_theme_folders(theme_name):
		sections = read_sections(folder.path_join("index.theme"))
		if not sections.is_empty():
			break
	for section: String in sections:
		var values := sections[section] as Dictionary
		if values.get("Context", "") != "Applications" or "symbolic" in section:
			continue
		var is_scalable: bool = values.get("Type", "") == "Scalable"
		var size := values.get("MaxSize" if is_scalable else "Size", values.get("Size", "")) as String
		_add_folders(theme, section, size.to_int() * maxi((values.get("Scale", "1") as String).to_int(), 1))
	theme.folders.sort_custom(func(a: Folder, b: Folder) -> bool: return a.size > b.size)

	var header := sections.get("Icon Theme", {}) as Dictionary
	for parent in (header.get("Inherits", "") as String).split(",", false):
		if parent.strip_edges() != FALLBACK_THEME:
			_add_theme(parent.strip_edges())


func _add_fallback_folders(theme: ThemeFolders) -> void:
	_add_folders(theme, "scalable/apps", FALLBACK_SIZES[0])
	for size in FALLBACK_SIZES:
		_add_folders(theme, "%dx%d/apps" % [size, size], size)


func _add_folders(theme: ThemeFolders, name: String, size: int) -> void:
	for theme_folder in _get_theme_folders(theme.name):
		var folder := Folder.new()
		folder.path = theme_folder.path_join(name)
		folder.size = size
		if DirAccess.dir_exists_absolute(folder.path):
			theme.folders.append(folder)


func _get_theme_folders(theme_name: String) -> PackedStringArray:
	var folders := PackedStringArray()
	for data_folder in _data_folders:
		var folder := data_folder.path_join("icons").path_join(theme_name)
		if not folder in folders and DirAccess.dir_exists_absolute(folder):
			folders.append(folder)
	return folders


## Returns the values of a file like a desktop entry by section and key, or nothing if it does
## not exist
static func read_sections(path: String) -> Dictionary:
	var sections := {}
	if not FileAccess.file_exists(path):
		return sections
	var values := {}
	for line in FileAccess.get_file_as_string(path).split("\n"):
		line = line.strip_edges()
		if line.begins_with("["):
			values = {}
			sections[line.trim_prefix("[").trim_suffix("]")] = values
			continue
		var separator := line.find("=")
		if separator > 0 and not line.begins_with("#"):
			values[line.left(separator).strip_edges()] = line.substr(separator + 1).strip_edges()
	return sections
