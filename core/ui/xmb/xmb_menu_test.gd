extends GutTest

const NAME := "XMB Menu Test"

var launch_manager := load("res://core/global/launch_manager.tres") as LaunchManager
var library_manager := load("res://core/global/library_manager.tres") as LibraryManager

var session: SessionHost
var navigator: XmbNavigator
var menu: XmbMenu
var libraries: Array[TestLibrary] = []


class TestLibrary extends Library:
	var icon := ""

	func get_library_launch_items() -> Array[LibraryLaunchItem]:
		var item := LibraryLaunchItem.new()
		item.provider_app_id = "1"
		item.name = NAME
		return [item]

	func get_artwork_path(_item: LibraryLaunchItem, _kind: BoxArtProvider.LAYOUT) -> String:
		return icon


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


# Returns the artwork and the emblem that are shown for a game
func _load_artwork(index: int) -> Array[Texture2D]:
	var results: Array[Texture2D] = []
	menu._games.children[index].request_artwork.call(func(artwork: Texture2D, emblem: Texture2D) -> void:
		results.append_array([artwork, emblem] as Array[Texture2D]))
	while results.is_empty():
		await wait_frames(1)
	return results


func test_games_with_the_same_name_have_their_own_artwork() -> void:
	var emblem := PlaceholderTexture2D.new()
	libraries[0].icon = "res://icon.svg"
	libraries[0].library_icon = emblem
	var artwork := await _load_artwork(0)
	assert_not_null(artwork[0])
	assert_same(artwork[1], emblem)
	assert_eq(await _load_artwork(1), [null, null] as Array[Texture2D], "should use the generic icon")


func test_emblem_is_not_shown_twice() -> void:
	var emblem := PlaceholderTexture2D.new()
	libraries[0].library_icon = emblem
	assert_eq(await _load_artwork(0), [emblem, null] as Array[Texture2D])


func test_native_games_have_no_emblem() -> void:
	libraries[0].icon = "res://icon.svg"
	var artwork := await _load_artwork(0)
	assert_not_null(artwork[0])
	assert_null(artwork[1])


func test_artwork_is_available_at_once_after_the_list_was_replaced() -> void:
	libraries[0].icon = "res://icon.svg"
	var artwork := await _load_artwork(0)
	menu._update_games()
	var results := []
	menu._games.children[0].request_artwork.call(func(texture: Texture2D, _emblem: Texture2D) -> void: results.append(texture))
	assert_eq(results, [artwork[0]])


func test_games_provide_fullscreen_artwork() -> void:
	const PATH := "user://xmb_menu_background.png"
	var game := menu._games.children[0]
	assert_true(game.hides_unfocused_title)
	libraries[0].icon = PATH
	for width: int in [XmbMenu.MIN_BACKGROUND_WIDTH - 1, XmbMenu.MIN_BACKGROUND_WIDTH]:
		Image.create_empty(width, 16, false, Image.FORMAT_RGBA8).save_png(PATH)
		menu.boxart_manager.clear_artwork_cache()
		var is_large := width == XmbMenu.MIN_BACKGROUND_WIDTH
		var results := []
		game.request_background.call(results.append)
		game.request_foreground.call(results.append)
		for i in 300:
			if results.size() == 2:
				break
			await wait_frames(1)
		assert_eq(results.size(), 2)
		assert_eq(results.count(null), 0 if is_large else 1, "should only skip small backgrounds")
	DirAccess.remove_absolute(PATH)
