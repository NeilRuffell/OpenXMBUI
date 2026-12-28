extends RefCounted
class_name ControllerMode

## Chooses what kind of controller Windows games get
##
## Apps always get filtered input, see [ControllerInstance]. Other apps are not affected by
## this, because they can use all features of a controller in both modes.[br][br]
##
## Proton only offers a DualShock 4 or DualSense in one of two ways. Steam Input is
## independent of this. The user configures it for each game in Steam.

## Windows games get an Xbox controller, which almost all of them support. Motion sensors,
## the touchpad and adaptive triggers do not work.
const STANDARD := "standard"
## Windows games get the real controller with all features. Games that only support Xbox
## controllers have no input.
const NATIVE := "native"
const CHOICES: Array[String] = [STANDARD, NATIVE]

const SETTINGS_SECTION := "controller_mode"
## All games of Steam inherit the environment of the client, so they share a choice
const STEAM_ID := "steam"
const STANDARD_ENVIRONMENT := {
	"PROTON_DISABLE_HIDRAW": "0x054C/0x05C4,0x054C/0x09CC,0x054C/0x0BA0,0x054C/0x0CE6,0x054C/0x0DF2",
}

var settings_manager := load("res://core/global/settings_manager.tres") as SettingsManager


static func is_steam_game(item: LibraryLaunchItem) -> bool:
	return SteamLibrary.METADATA_APP_ID in item.metadata


## Returns the choice of the user for the given game, which is one of [constant CHOICES]
func get_choice(item: LibraryLaunchItem) -> String:
	return _get_saved(_get_id(item))


## Save the choice of the user. It is used the next time the game is launched, or the next
## time Steam starts.
func set_choice(item: LibraryLaunchItem, choice: String) -> void:
	settings_manager.set_value(SETTINGS_SECTION, _get_id(item), choice)


## Returns the environment variables to launch the given game with
func get_environment(item: LibraryLaunchItem) -> Dictionary:
	return _create_environment(get_choice(item))


## Returns the environment variables to start the Steam client with
func get_steam_environment() -> Dictionary:
	return _create_environment(_get_saved(STEAM_ID))


func _get_id(item: LibraryLaunchItem) -> String:
	return STEAM_ID if is_steam_game(item) else item.get_stable_id()


func _get_saved(id: String) -> String:
	var choice := settings_manager.get_value(SETTINGS_SECTION, id, STANDARD) as String
	return choice if choice in CHOICES else STANDARD


func _create_environment(choice: String) -> Dictionary:
	return STANDARD_ENVIRONMENT if choice == STANDARD else {}
