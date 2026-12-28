extends GutTest

var launch_manager := load("res://core/global/launch_manager.tres") as LaunchManager
var controller_mode := ControllerMode.new()


func _create_item(id: String) -> LibraryLaunchItem:
	var item := LibraryLaunchItem.new()
	item.name = id
	item.provider_app_id = id
	item.command = "true"
	return item


func test_standard_is_the_default() -> void:
	var item := _create_item("default")
	assert_eq(controller_mode.get_choice(item), ControllerMode.STANDARD)
	assert_has(controller_mode.get_environment(item), "PROTON_DISABLE_HIDRAW")


func test_the_choice_is_saved_for_each_game() -> void:
	var item := _create_item("native")
	controller_mode.set_choice(item, ControllerMode.NATIVE)
	assert_eq(ControllerMode.new().get_choice(item), ControllerMode.NATIVE)
	assert_eq(controller_mode.get_environment(item), {})
	assert_eq(controller_mode.get_choice(_create_item("other")), ControllerMode.STANDARD)

	var file := ConfigFile.new()
	assert_eq(file.load(controller_mode.settings_manager.settings_file), OK)
	assert_eq(file.get_value(ControllerMode.SETTINGS_SECTION, item.get_stable_id()), ControllerMode.NATIVE)


func test_only_the_launched_app_is_changed() -> void:
	var item := _create_item("launched")
	item.env = {"PROTON_DISABLE_HIDRAW": "1"}
	var command := launch_manager._launch(item).command
	assert_has(command, "PROTON_DISABLE_HIDRAW=1", "variables of the user are more important")
	assert_eq(OS.get_environment("PROTON_DISABLE_HIDRAW"), "")

	controller_mode.set_choice(item, ControllerMode.NATIVE)
	command = launch_manager._launch(item).command
	assert_does_not_have(command, "SDL_JOYSTICK_HIDAPI=0")


func test_games_of_steam_share_the_choice() -> void:
	var item := _create_item("steam game")
	item.metadata = {SteamLibrary.METADATA_APP_ID: 1}
	var other := _create_item("other steam game")
	other.metadata = {SteamLibrary.METADATA_APP_ID: 2}
	controller_mode.set_choice(item, ControllerMode.NATIVE)
	assert_eq(controller_mode.get_choice(other), ControllerMode.NATIVE)
	assert_eq(controller_mode.get_steam_environment(), {})
	controller_mode.set_choice(other, ControllerMode.STANDARD)
	assert_has(controller_mode.get_steam_environment(), "PROTON_DISABLE_HIDRAW")
