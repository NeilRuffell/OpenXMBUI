extends GutTest

const SHORTCUT := "3000000001\t12884901892328521728\t%s\t"

var library_manager := load("res://core/global/library_manager.tres") as LibraryManager

var library: SteamLibrary


func before_each() -> void:
	library = SteamLibrary.new()


func after_each() -> void:
	library.free()


func _get_names(items: Array[LibraryLaunchItem]) -> Array[String]:
	var names: Array[String] = []
	for item in items:
		names.append(item.name)
	return names


func test_shortcut_ids_are_unsigned() -> void:
	var items := library._create_items([SHORTCUT % "Größe: 日本"])
	assert_eq(items.size(), 2)
	var item := items[1]
	assert_eq(item.name, "Größe: 日本")
	assert_eq(item.get_app_id(), 3000000001)
	assert_eq(item.args, PackedStringArray(["run", "3000000001", "12884901892328521728"]))
	assert_true(SteamLibrary.has_input_settings(item))


func test_games_with_the_same_name_are_separate() -> void:
	var lines := PackedStringArray(["10\t10\tGame\t", SHORTCUT % "Game", "3000000002\t1\tGame\t", "3000000003\t1\tSteam\t"])
	var items := library._create_items(lines)
	assert_eq(_get_names(items), ["Steam", "Game", "Game (2)", "Game (3)", "Steam (2)"] as Array[String])
	assert_eq(items[2].get_app_id(), 3000000001)

	# The title of the window in Steam has the original name
	var settings := library.create_input_settings_item(items[2])
	assert_eq(settings.name, "Game (2)")
	assert_eq(settings.args[1], "3000000001")
	assert_eq(settings.args[3], "Game")


func test_reload_finds_removed_and_changed_games() -> void:
	var old := library._create_items(["10\t10\tSame\t", SHORTCUT % "Changed", SHORTCUT % "Removed"])
	var new := library._create_items(["10\t10\tSame\t", "3000000002\t1\tChanged\t"])
	assert_eq(_get_names(library._find_outdated(old, new)), ["Changed", "Removed"] as Array[String])
	assert_eq(library._find_outdated(new, new), [] as Array[LibraryLaunchItem])


func test_removed_items_leave_the_library() -> void:
	library.library_id = "steam_test"
	library_manager.register_library(library)
	var item := library._create_items([SHORTCUT % "Steam Library Test"])[1]
	library.launch_item_added.emit(item)
	assert_true(library_manager.has_app(item.name))
	library.launch_item_removed.emit(item)
	assert_false(library_manager.has_app(item.name))
	library_manager.unregister_library(library)


func test_icons_are_provided_in_order() -> void:
	const ICON := BoxArtProvider.LAYOUT.ICON
	var lines := PackedStringArray(["10\t10\tGame\t\t/a b/64.png\t/Größe.jpg", SHORTCUT % "Game"])
	var items := library._create_items(lines)
	assert_eq(library.get_artwork_paths(items[1], ICON), PackedStringArray(["/a b/64.png", "/Größe.jpg"]))
	assert_eq(library.get_artwork_paths(items[1], BoxArtProvider.LAYOUT.BACKGROUND), PackedStringArray())
	assert_true(library.get_artwork_paths(items[2], ICON).is_empty())
	assert_true(library.get_artwork_paths(items[0], ICON).is_empty(), "should use the emblem for the client")


func test_backgrounds_follow_an_empty_field() -> void:
	const BACKGROUND := BoxArtProvider.LAYOUT.BACKGROUND
	var items := library._create_items(["10\t10\tA\t\t/icon.png\t\t/1_hero.png\t/hero.jpg", "20\t20\tB\t\t\t/hero.jpg", "30\t30\tC\t\t/icon.png"])
	assert_eq(library.get_artwork_paths(items[1], BoxArtProvider.LAYOUT.ICON), PackedStringArray(["/icon.png"]))
	assert_eq(library.get_artwork_paths(items[1], BACKGROUND), PackedStringArray(["/1_hero.png", "/hero.jpg"]))
	assert_eq(library.get_artwork_paths(items[2], BoxArtProvider.LAYOUT.ICON), PackedStringArray())
	assert_eq(library.get_artwork_paths(items[2], BACKGROUND), PackedStringArray(["/hero.jpg"]))
	assert_eq(library.get_artwork_paths(items[3], BACKGROUND), PackedStringArray())
	assert_eq(library.get_artwork_paths(items[1], BoxArtProvider.LAYOUT.FOREGROUND), PackedStringArray())
