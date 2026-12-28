extends GutTest

const NAME := "XMB Menu Test"

var launch_manager := load("res://core/global/launch_manager.tres") as LaunchManager
var library_manager := load("res://core/global/library_manager.tres") as LibraryManager

var session: SessionHost
var navigator: XmbNavigator
var menu: XmbMenu
var libraries: Array[TestLibrary] = []


class TestLibrary extends Library:
	func get_library_launch_items() -> Array[LibraryLaunchItem]:
		var item := LibraryLaunchItem.new()
		item.provider_app_id = "1"
		item.name = NAME
		return [item]


func before_each() -> void:
	session = SessionHost.new()
	navigator = XmbNavigator.new()
	menu = XmbMenu.new(navigator, session)
	for id: String in ["test_first", "test_second"]:
		var library := TestLibrary.new()
		library.library_id = id
		libraries.append(library)
		library_manager.register_library(library)
	await wait_frames(2)


func after_each() -> void:
	for library in libraries:
		library_manager.unregister_library(library)
		library.free()
	libraries.clear()
	launch_manager._running.clear()
	menu = null
	session.free()


func _set_running(id: String) -> void:
	var app := RunningApp.new(library_manager.get_app(id).launch_items[0], "")
	launch_manager._running.append(app)


func test_games_with_the_same_name_are_listed() -> void:
	var ids := menu._games.children.map(func(entry: XmbEntry) -> String: return entry.get_key())
	assert_eq(ids, ["test_first:1", "test_second:1"])


func test_only_the_running_game_is_resumed() -> void:
	watch_signals(menu)
	_set_running("test_first:1")
	menu._launch(library_manager.get_app("test_second:1"))
	assert_signal_not_emitted(menu, "resume_requested")
	assert_signal_emitted(menu, "information_requested")
	menu._launch(library_manager.get_app("test_first:1"))
	assert_signal_emitted(menu, "resume_requested")


func test_quit_entries_belong_to_their_app() -> void:
	_set_running("test_first:1")
	_set_running("test_second:1")
	menu._update_games()
	var quit := menu._games.children.slice(0, 2)
	navigator.focus_item(XmbMenu.GAME_CATEGORY, quit[1].id)
	menu._update_games()
	assert_eq(navigator.get_focused().id, quit[1].id, "should not select another app")
	assert_eq(navigator.get_focused().action.get_bound_arguments(), [launch_manager._running[1]])
	menu.focus_quit()
	assert_eq(navigator.get_focused().id, "quit:test_second:1")


func test_focus_returns_to_the_launched_game() -> void:
	var app := RunningApp.new(library_manager.get_app("test_second:1").launch_items[0], "")
	menu._on_app_launched(app)
	menu.focus_launched()
	assert_eq(navigator.get_focused().id, "test_second:1")
