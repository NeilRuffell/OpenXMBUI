extends RefCounted
class_name Rpcs3Installation

## Finds an installation of RPCS3 and its folders without running it
##
## The desktop entry of RPCS3 is preferred, because it exists for packages, for Flatpak and for
## AppImages that were integrated into the desktop. Otherwise the program has to be in the PATH.
## Nothing is ever written to the folders of RPCS3.

const PROGRAM := "rpcs3"
const FLATPAK_ID := "net.rpcs3.RPCS3"
const EMULATOR_DIR := "$(EmulatorDir)"
## Names of the system languages in the order of their numbers, which are part of file names
const LANGUAGES: Array[String] = [
	"Japanese", "English (US)", "French", "Spanish", "German", "Italian", "Dutch",
	"Portuguese (Portugal)", "Russian", "Korean", "Chinese (Traditional)", "Chinese (Simplified)",
	"Finnish", "Swedish", "Danish", "Norwegian", "Polish", "Portuguese (Brazil)", "English (UK)",
	"Turkish",
]
const DEFAULT_LANGUAGE := 1

var command: String
## Arguments that are needed before those of RPCS3
var args: PackedStringArray
var env: Dictionary = {}
## Path or name of the icon that belongs to the program
var icon := PROGRAM
## Folder with the settings, which also contains the library
var config_dir: String


## Returns the installation of the user, or null if there is none. If there are several, the first
## one that was used already is preferred. The given program is used instead if it is not empty.
static func find(program := "", data_folders := IconTheme.get_data_folders()) -> Rpcs3Installation:
	if not program.is_empty():
		return _create([program])
	var installations: Array[Rpcs3Installation] = []
	for data_folder in data_folders:
		installations.append_array(_read_desktop_entries(data_folder.path_join("applications")))
	installations.append(_create([PROGRAM]))
	installations = installations.filter(func(installation: Rpcs3Installation) -> bool: return installation != null)
	for installation in installations:
		if DirAccess.dir_exists_absolute(installation.config_dir):
			return installation
	return null if installations.is_empty() else installations[0]


static func _read_desktop_entries(folder: String) -> Array[Rpcs3Installation]:
	var installations: Array[Rpcs3Installation] = []
	if not DirAccess.dir_exists_absolute(folder):
		return installations
	for file in DirAccess.get_files_at(folder):
		if PROGRAM in file.to_lower() and file.get_extension() == "desktop":
			installations.append(_read_desktop_entry(folder.path_join(file)))
	return installations


static func _read_desktop_entry(path: String) -> Rpcs3Installation:
	var entry := IconTheme.read_sections(path).get("Desktop Entry", {}) as Dictionary
	var words := split_command(entry.get("Exec", "") as String)
	# RPCS3 also creates entries that start a single game
	if entry.get("Hidden", "") == "true" or "--no-gui" in words:
		return null
	var installation := _create(words)
	if installation and not (entry.get("Icon", "") as String).is_empty():
		installation.icon = entry["Icon"]
	return installation


# Returns null if the program does not exist
static func _create(words: PackedStringArray) -> Rpcs3Installation:
	var installation := Rpcs3Installation.new()
	var remaining := Array(words)
	if not remaining.is_empty() and (remaining[0] as String).get_file() == "env":
		remaining.pop_front()
		while not remaining.is_empty() and "=" in remaining[0]:
			var variable := remaining.pop_front() as String
			installation.env[variable.get_slice("=", 0)] = variable.substr(variable.find("=") + 1)
	if remaining.is_empty():
		return null
	installation.command = _find_program(remaining.pop_front() as String)
	if installation.command.is_empty():
		return null
	installation.args = remaining
	installation.config_dir = installation._find_config_dir()
	return installation


## Splits the command of a desktop entry into its arguments, without placeholders for files
static func split_command(text: String) -> PackedStringArray:
	var words := PackedStringArray()
	var word := ""
	var is_word := false
	var is_quoted := false
	var is_escaped := false
	for character in text + " ":
		if is_escaped:
			word += character
			is_escaped = false
		elif character == "\\":
			is_escaped = true
		elif character == "\"":
			is_quoted = not is_quoted
			is_word = true
		elif character != " " or is_quoted:
			word += character
			is_word = true
		elif is_word:
			if not _is_placeholder(word):
				words.append(word.replace("%%", "%"))
			word = ""
			is_word = false
	return words


# Flatpak encloses the placeholder for files with "@@"
static func _is_placeholder(word: String) -> bool:
	return word.begins_with("@@") or (word.length() == 2 and word[0] == "%" and word[1] != "%")


# Returns the absolute path of a program that can be run, or an empty string
static func _find_program(program: String) -> String:
	var paths := PackedStringArray([program])
	if not program.is_absolute_path():
		paths.clear()
		for folder in OS.get_environment("PATH").split(":", false):
			paths.append(folder.path_join(program))
	for path in paths:
		if FileAccess.file_exists(path) and FileAccess.get_unix_permissions(path) & FileAccess.UNIX_EXECUTE_OWNER:
			return path
	return ""


# RPCS3 looks for its folders in the same order
func _find_config_dir() -> String:
	var home := OS.get_environment("HOME")
	if command.get_file() == "flatpak":
		return home.path_join(".var/app").path_join(FLATPAK_ID).path_join("config/rpcs3")
	var program := _resolve_link(command)
	var portable_dir := program.get_base_dir().path_join("portable")
	if DirAccess.dir_exists_absolute(portable_dir):
		return portable_dir
	# AppImages use these folders instead of the home directory if they exist
	if DirAccess.dir_exists_absolute(program + ".config"):
		return (program + ".config").path_join("rpcs3")
	if DirAccess.dir_exists_absolute(program + ".home"):
		return (program + ".home").path_join(".config/rpcs3")
	var config_home := env.get("XDG_CONFIG_HOME", OS.get_environment("XDG_CONFIG_HOME")) as String
	if config_home.is_empty():
		config_home = home.path_join(".config")
	return config_home.path_join("rpcs3")


static func _resolve_link(path: String) -> String:
	var directory := DirAccess.open(path.get_base_dir())
	if not directory or not directory.is_link(path):
		return path
	var target := directory.read_link(path)
	return target if target.is_absolute_path() else path.get_base_dir().path_join(target).simplify_path()


## Returns the folder of the virtual hard disk that contains games, updates and game data
func get_hdd_game_dir() -> String:
	var folders := read_yaml(config_dir.path_join("vfs.yml"))
	var emulator_dir := folders.get(EMULATOR_DIR, "") as String
	if emulator_dir.is_empty():
		emulator_dir = config_dir
	var hdd_dir := folders.get("/dev_hdd0/", "") as String
	if hdd_dir.is_empty():
		hdd_dir = EMULATOR_DIR + "dev_hdd0/"
	return hdd_dir.replace(EMULATOR_DIR, emulator_dir.trim_suffix("/") + "/").path_join("game")


## Returns the paths of the games outside of the virtual hard disk by their title ID
func get_registered_games() -> Dictionary[String, String]:
	return read_yaml(config_dir.path_join("games.yml"))


## Returns the number of the language that RPCS3 is set to
func get_language() -> int:
	var language := read_yaml(config_dir.path_join("config.yml"), "System").get("Language", "") as String
	var index := LANGUAGES.find(language)
	return index if index >= 0 else DEFAULT_LANGUAGE


## Returns the texts of a YAML file that RPCS3 has written by their key. Only the values of the
## given section are returned, or those outside of sections if it is empty.
static func read_yaml(path: String, section := "") -> Dictionary[String, String]:
	var values: Dictionary[String, String] = {}
	if not FileAccess.file_exists(path):
		return values
	var current_section := ""
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var is_indented := line.begins_with(" ")
		var separator := line.find(": ")
		if not is_indented:
			current_section = line.strip_edges().trim_suffix(":") if separator < 0 else ""
		if separator < 0 or current_section != section or is_indented == section.is_empty():
			continue
		var value := _parse_scalar(line.substr(separator + 2))
		if not value.is_empty():
			values[_parse_scalar(line.left(separator))] = value
	return values


static func _parse_scalar(text: String) -> String:
	text = text.strip_edges()
	if text.length() < 2 or text[0] != text[-1] or not text[0] in ["\"", "'"]:
		return text
	if text[0] == "'":
		return text.substr(1, text.length() - 2).replace("''", "'")
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is String else ""
