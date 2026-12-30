extends GutTest

const NAME := "Library Manager Test"

var launch_manager := load("res://core/global/launch_manager.tres") as LaunchManager
var library_manager := load("res://core/global/library_manager.tres") as LibraryManager
var settings_manager := load("res://core/global/settings_manager.tres") as SettingsManager

var first: TestLibrary
var second: TestLibrary


class TestLibrary extends Library:
	var games := {}
	var group := ""

	func get_library_launch_items() -> Array[LibraryLaunchItem]:
		var items: Array[LibraryLaunchItem] = []
		for id: String in games:
			items.append(create_item(id, games[id] as String))
		return items

	func create_item(id: String, title: String) -> LibraryLaunchItem:
		var item := LibraryLaunchItem.new()
		item.provider_app_id = id
		item.name = title
		item.command = id
		item.library_item_id = group
		return item


func before_each() -> void:
	settings_manager._config = ConfigFile.new()
	first = _create_library("test_first", {"1": NAME})
	second = _create_library("test_second", {"1": NAME})


func after_each() -> void:
	for library: TestLibrary in [first, second]:
		if library_manager.has_library(library.library_id):
			library_manager.unregister_library(library)
		library.free()
	settings_manager._config = ConfigFile.new()


func _create_library(id: String, games: Dictionary) -> TestLibrary:
	var library := TestLibrary.new()
	library.library_id = id
	library.games = games
	return library


func _register(library: TestLibrary) -> void:
	library_manager.register_library(library)
	await wait_frames(2)


func test_games_with_the_same_name_are_separate() -> void:
	second.games["2"] = NAME
	await _register(first)
	await _register(second)
	assert_eq(library_manager.get_apps_by_name(NAME).size(), 3)
	for id: String in ["test_first:1", "test_second:1", "test_second:2"]:
		var item := library_manager.get_app(id)
		assert_eq(item.launch_items.size(), 1, id)
		assert_eq(item.launch_items[0].get_stable_id(), id)


func test_unregistering_only_removes_games_of_the_library() -> void:
	await _register(first)
	await _register(second)
	library_manager.unregister_library(first)
	assert_null(library_manager.get_app("test_first:1"))
	assert_not_null(library_manager.get_app("test_second:1"))


func test_removing_a_game_keeps_others_with_its_name() -> void:
	first.games["2"] = NAME
	await _register(first)
	await _register(second)
	first.launch_item_removed.emit(first.create_item("2", NAME))
	assert_null(library_manager.get_app("test_first:2"))
	assert_eq(library_manager.get_apps_by_name(NAME).size(), 2)


func test_reload_updates_renamed_games() -> void:
	await _register(first)
	var item := library_manager.get_app("test_first:1")
	var launch_item := item.launch_items[0]
	settings_manager.set_library_value(item, "gamepad_profile", "a")

	library_manager.load_library(first.library_id)
	await wait_frames(2)
	assert_same(item.launch_items[0], launch_item, "unchanged items should be kept")

	first.games["1"] = "Renamed"
	library_manager.load_library(first.library_id)
	await wait_frames(2)
	assert_same(library_manager.get_app("test_first:1"), item)
	assert_eq(item.name, "Renamed")
	assert_eq(item.launch_items.size(), 1)
	assert_eq(settings_manager.get_library_value(item, "gamepad_profile", ""), "a")


func test_providers_can_combine_games() -> void:
	first.group = "group"
	second.group = "group"
	await _register(first)
	await _register(second)
	var item := library_manager.get_app("group")
	assert_eq(item.launch_items.size(), 2)
	library_manager.unregister_library(first)
	assert_false(item.has_launch_item("test_first"))
	assert_true(item.has_launch_item("test_second"))


func test_old_settings_are_used_and_kept() -> void:
	var section := "game." + NAME.to_lower()
	settings_manager.set_value(section, "hidden", true, false)
	settings_manager.set_value(section, "gamepad_profile", "old", false)
	await _register(first)
	var item := library_manager.get_app("test_first:1")
	assert_true(item.is_hidden)

	settings_manager.set_library_value(item, "gamepad_profile", "new", false)
	assert_true(settings_manager.get_library_value(item, "hidden", false))
	assert_eq(settings_manager.get_launch_item_value(item.launch_items[0], "gamepad_profile"), "new")
	assert_eq(settings_manager.get_value(section, "gamepad_profile"), "old", "should not be changed")

	settings_manager.erase_library_key(item, "gamepad_profile", false)
	assert_eq(settings_manager.get_library_value(item, "gamepad_profile", ""), "", "should not return")


func test_ambiguous_old_settings_are_not_used() -> void:
	var section := "game." + NAME.to_lower()
	settings_manager.set_value(section, "hidden", true, false)
	settings_manager.set_value(section, "command.test_second", "command", false)
	await _register(first)
	await _register(second)
	for id: String in ["test_first:1", "test_second:1"]:
		assert_false(library_manager.get_app(id).is_hidden, id)
	var launch_item := library_manager.get_app("test_second:1").launch_items[0]
	assert_eq(settings_manager.get_launch_item_value(launch_item, "command.test_second", ""), "command", "only one game can own this")


func test_settings_of_games_with_the_same_name_are_independent() -> void:
	await _register(first)
	await _register(second)
	var item := library_manager.get_app("test_first:1")
	settings_manager.set_library_value(item, "hidden", true, false)
	assert_true(settings_manager.get_library_value(item, "hidden", false))
	assert_false(settings_manager.get_library_value(library_manager.get_app("test_second:1"), "hidden", false))


func test_settings_with_special_ids_are_saved() -> void:
	const PATH := "user://library_manager_test.cfg"
	var item := LibraryItem.new_from_launch_item(first.create_item("/a [b]/c=d.desktop", NAME))
	settings_manager.set_library_value(item, "hidden", true, false)
	settings_manager._config.save(PATH)
	settings_manager._config = ConfigFile.new()
	settings_manager._config.load(PATH)
	assert_true(settings_manager.get_library_value(item, "hidden", false))


func test_recent_games_can_be_listed_by_name() -> void:
	await _register(first)
	assert_eq(launch_manager.find_recent_app("test_first:1"), launch_manager.find_recent_app(NAME))
	await _register(second)
	assert_null(launch_manager.find_recent_app(NAME), "should not guess")


func test_menu_focus_follows_the_id() -> void:
	var entries: Array[XmbEntry] = []
	for id: String in ["1", "2"]:
		var entry := XmbEntry.create(NAME, &"")
		entry.id = id
		entries.append(entry)
	var category := XmbEntry.create("Game", &"", "", entries)
	var navigator := XmbNavigator.new()
	navigator.set_categories([category], 0)
	navigator.move_item(1)
	navigator.set_children(category, entries.duplicate())
	assert_eq(navigator.get_focused().id, "2")
