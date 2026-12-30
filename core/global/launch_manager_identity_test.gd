extends GutTest

const NAME := "Launch Manager Test"

var launch_manager := load("res://core/global/launch_manager.tres") as LaunchManager
var library_manager := load("res://core/global/library_manager.tres") as LibraryManager


func after_each() -> void:
	launch_manager._running.clear()
	library_manager._available_apps.clear()


func _create_item(provider_id: String, id: String, steam_app_id := 0, title := NAME) -> LibraryLaunchItem:
	var item := LibraryLaunchItem.new()
	item._provider_id = provider_id
	item.provider_app_id = id
	item.name = title
	if steam_app_id > 0:
		item.metadata[SteamLibrary.METADATA_APP_ID] = steam_app_id
	return item


func _add_game(item: LibraryLaunchItem) -> LibraryLaunchItem:
	var game := library_manager.get_app(item.get_library_item_id())
	if not game:
		game = LibraryItem.new_from_launch_item(item)
		library_manager._available_apps[game._id] = game
	game.set_launch_item(item)
	return item


func _run(item: LibraryLaunchItem, app_id := 0) -> RunningApp:
	var app := RunningApp.new(item, "")
	app.app_id = app_id
	launch_manager._running.append(app)
	return app


# An app that was not launched by a library
func _run_unknown(app_id := 0) -> RunningApp:
	return _run(_create_item("", ""), app_id)


func test_running_app_is_found_by_id() -> void:
	var first := _add_game(_create_item("a", "1"))
	for other: LibraryLaunchItem in [_add_game(_create_item("b", "1")), _add_game(_create_item("a", "2"))]:
		var app := _run(first)
		assert_same(launch_manager.find_running("a:1"), app)
		assert_null(launch_manager.find_running(other.get_library_item_id()))
		assert_true(launch_manager.has_name_conflict(other))
		assert_false(launch_manager.has_name_conflict(first))
		launch_manager._running.clear()


func test_conflicting_launch_is_refused() -> void:
	watch_signals(launch_manager)
	_run(_add_game(_create_item("a", "1")))
	var other := _add_game(_create_item("b", "1"))
	assert_null(await launch_manager.launch(other))
	assert_signal_emitted_with_parameters(launch_manager, "launch_refused", [other])
	assert_eq(launch_manager.get_running().size(), 1)


func test_stopped_app_does_not_hide_another_one() -> void:
	var first := _run(_add_game(_create_item("a", "1")))
	var second := _run(_add_game(_create_item("b", "1")))
	launch_manager._remove_running(first)
	assert_null(launch_manager.find_running("a:1"))
	assert_same(launch_manager.find_running("b:1"), second)
	assert_true(launch_manager.is_running(NAME))


func test_combined_games_share_the_running_app() -> void:
	var first := _add_game(_create_item("a", "1"))
	var second := _create_item("b", "1")
	second.library_item_id = "a:1"
	_add_game(second)
	var app := _run(second)
	assert_same(launch_manager.find_running("a:1"), app)
	assert_false(launch_manager.has_name_conflict(first))


func test_unknown_app_belongs_to_the_only_game_with_its_name() -> void:
	var app := _run_unknown()
	assert_null(launch_manager.find_running("a:1"), "the library is not loaded yet")
	_add_game(_create_item("a", "1"))
	assert_same(launch_manager.find_running("a:1"), app)


func test_ambiguous_app_is_not_selected() -> void:
	_run_unknown()
	for id: String in ["a", "b"]:
		_add_game(_create_item(id, "1"))
	for id: String in ["a", "b"]:
		assert_null(launch_manager.find_running(id + ":1"))
		assert_true(launch_manager.has_name_conflict(library_manager.get_app(id + ":1").launch_items[0]))


func test_steam_app_id_is_more_important_than_the_name() -> void:
	_add_game(_create_item("a", "1"))
	_add_game(_create_item("steam", "10", 10, NAME + " (2)"))
	var app := _run_unknown(10)
	assert_same(launch_manager.find_running("steam:10"), app)
	assert_null(launch_manager.find_running("a:1"))
