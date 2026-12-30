extends GutTest

const FOLDER := "user://boxart_manager_test"
const ICON := BoxArtProvider.LAYOUT.ICON
const BACKGROUND := BoxArtProvider.LAYOUT.BACKGROUND

var boxart_manager := load("res://core/global/boxart_manager.tres") as BoxArtManager
var library_manager := load("res://core/global/library_manager.tres") as LibraryManager
var settings_manager := load("res://core/global/settings_manager.tres") as SettingsManager

var emulator: ExampleEmulator
var provider: ExampleProvider


# A game source with artwork needs nothing else
class ExampleEmulator extends Library:
	var alternatives := PackedStringArray()

	func _init() -> void:
		super()
		library_id = "example"
		library_name = "Example Emulator"
		library_icon = PlaceholderTexture2D.new()

	func get_library_launch_items() -> Array[LibraryLaunchItem]:
		var items: Array[LibraryLaunchItem] = []
		for id: String in ["red", "blue", "plain"]:
			var item := LibraryLaunchItem.new()
			item.provider_app_id = id
			item.name = "Same Title"
			item.command = "true"
			items.append(item)
		return items

	func get_artwork_paths(item: LibraryLaunchItem, kind: BoxArtProvider.LAYOUT) -> PackedStringArray:
		return alternatives + super(item, kind)

	func get_artwork_path(item: LibraryLaunchItem, kind: BoxArtProvider.LAYOUT) -> String:
		var suffix := "-background.png" if kind == BACKGROUND else ".png"
		return FOLDER.path_join(item.provider_app_id + suffix)


class ExampleProvider extends BoxArtProvider:
	signal released
	var texture: Texture2D = PlaceholderTexture2D.new()
	var is_slow := false
	var count := 0
	var layouts: Array[LAYOUT] = super.get_supported_layouts()

	func _init(id: String) -> void:
		super()
		provider_id = id

	func get_supported_layouts() -> Array[LAYOUT]:
		return layouts

	func get_boxart(_item: LibraryItem, _kind: LAYOUT) -> Texture2D:
		count += 1
		if is_slow:
			await released
		return texture


func before_each() -> void:
	settings_manager._config = ConfigFile.new()
	DirAccess.make_dir_recursive_absolute(FOLDER)
	_save("red.png", Color.RED)
	_save("blue.png", Color.BLUE)
	_save("red-background.png", Color.GREEN)
	emulator = ExampleEmulator.new()
	add_child(emulator)
	await wait_frames(2)


func after_each() -> void:
	emulator.free()
	if is_instance_valid(provider):
		provider.free()
	for file in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER.path_join(file))
	settings_manager._config = ConfigFile.new()


func _save(file_name: String, color: Color) -> void:
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(color)
	image.save_png(FOLDER.path_join(file_name))


func _add_provider(id: String, supports_icons: bool) -> void:
	provider = ExampleProvider.new(id)
	if supports_icons:
		provider.layouts = [ICON]
	add_child(provider)


func _get_item(id: String) -> LibraryItem:
	return library_manager.get_app("example:" + id)


func _request(id: String, kind := ICON) -> Texture2D:
	var results := []
	boxart_manager.request_artwork(_get_item(id), kind, results.append)
	for i in 300:
		if not results.is_empty():
			return results[0]
		await wait_frames(1)
	fail_test("The request did not finish")
	return null


func _get_color(texture: Texture2D) -> Color:
	return texture.get_image().get_pixel(0, 0)


func test_library_provides_artwork_for_each_game() -> void:
	assert_eq(_get_color(await _request("red")), Color.RED)
	assert_eq(_get_color(await _request("blue")), Color.BLUE)
	assert_eq(_get_color(await _request("red", BACKGROUND)), Color.GREEN)


func test_missing_artwork() -> void:
	assert_same(await _request("plain"), emulator.library_icon, "should use the emblem as an icon")
	assert_null(await _request("plain", BACKGROUND), "should not use other artwork")
	emulator.library_icon = null
	assert_null(await _request("plain"))
	assert_null(boxart_manager.get_emblem(_get_item("plain")))


func test_emblem_is_shared() -> void:
	assert_same(boxart_manager.get_emblem(_get_item("red")), emulator.library_icon)
	assert_same(boxart_manager.get_emblem(_get_item("blue")), emulator.library_icon)


func test_cached_artwork_is_available_at_once() -> void:
	var texture := await _request("red")
	var results := []
	boxart_manager.request_artwork(_get_item("red"), ICON, results.append)
	assert_eq(results.size(), 1)
	assert_same(results[0], texture)

	library_manager.library_reloaded.emit()
	assert_not_same(await _request("red"), texture, "should load it again")


func test_artwork_is_not_assigned_to_another_game() -> void:
	var results := []
	var request := boxart_manager.request_artwork(_get_item("red"), ICON, results.append)
	request.cancel()
	assert_eq(_get_color(await _request("blue")), Color.BLUE)
	await wait_frames(5)
	assert_true(results.is_empty())


func test_order_of_providers() -> void:
	_add_provider("example_art", true)
	assert_eq(_get_color(await _request("red")), Color.RED, "the library is more important")
	assert_same(await _request("plain"), provider.texture, "but not its emblem")
	settings_manager.set_library_value(_get_item("red"), "boxart_provider", "example_art", false)
	assert_same(await _request("red"), provider.texture, "the user has selected it")

	boxart_manager.set_artwork_override(_get_item("red"), ICON, FOLDER.path_join("blue.png"))
	assert_eq(_get_color(await _request("red")), Color.BLUE, "the user has chosen this image")
	boxart_manager.set_artwork_override(_get_item("red"), ICON, "")
	assert_same(await _request("red"), provider.texture)


func test_unusable_override_is_skipped() -> void:
	var item := _get_item("red")
	boxart_manager.set_artwork_override(item, ICON, FOLDER.path_join("missing.png"))
	assert_eq(_get_color(await _request("red")), Color.RED)

	var path := FOLDER.path_join("invalid.png")
	FileAccess.open(path, FileAccess.WRITE).store_string("This is not an image")
	boxart_manager.set_artwork_override(item, ICON, path)
	assert_eq(_get_color(await _request("red")), Color.RED)


func test_override_only_affects_its_game_and_kind() -> void:
	boxart_manager.set_artwork_override(_get_item("red"), BoxArtProvider.LAYOUT.LOGO, FOLDER.path_join("blue.png"))
	assert_eq(_get_color(await _request("red")), Color.RED)
	assert_null(await _request("plain", BoxArtProvider.LAYOUT.LOGO))
	assert_eq(_get_color(await boxart_manager.get_boxart(_get_item("red"), BoxArtProvider.LAYOUT.LOGO)), Color.BLUE)


func test_local_images_are_not_overrides() -> void:
	const PATH := "user://boxart/local/Same Title-icon.png"
	var local := (load("res://core/systems/boxart/boxart_local.tscn") as PackedScene).instantiate() as BoxArtProvider
	add_child_autofree(local)
	DirAccess.copy_absolute(FOLDER.path_join("blue.png"), PATH)
	assert_eq(_get_color(await _request("red")), Color.RED)
	assert_eq(_get_color(await _request("plain")), Color.BLUE)
	DirAccess.remove_absolute(PATH)


func test_old_providers_are_not_asked_for_new_layouts() -> void:
	_add_provider("example_art", false)
	assert_same(await _request("plain"), emulator.library_icon)
	assert_eq(provider.count, 0)
	assert_same(await boxart_manager.get_boxart(_get_item("plain"), BoxArtProvider.LAYOUT.LOGO), provider.texture)
	assert_eq([BoxArtProvider.LAYOUT.GRID_PORTRAIT, BoxArtProvider.LAYOUT.GRID_LANDSCAPE, BoxArtProvider.LAYOUT.BANNER, BoxArtProvider.LAYOUT.LOGO], [0, 1, 2, 3])


func test_removed_provider_does_not_block_requests() -> void:
	_add_provider("example_art", true)
	provider.is_slow = true
	var results := []
	boxart_manager.request_artwork(_get_item("plain"), ICON, results.append)
	assert_true(results.is_empty())
	provider.free()
	assert_eq(results, [emulator.library_icon])


func test_user_artwork_can_be_named_after_the_id() -> void:
	const LOCAL := "user://boxart/local/"
	var local := (load("res://core/systems/boxart/boxart_local.tscn") as PackedScene).instantiate() as BoxArtProvider
	add_child_autofree(local)
	for file_name: String in ["Same Title-icon.png", "example%3Ared-icon.png"]:
		DirAccess.copy_absolute(FOLDER.path_join("blue.png"), LOCAL + file_name)
	assert_eq(local.get_artwork_path(_get_item("red"), ICON), LOCAL + "example%3Ared-icon.png")
	assert_eq(local.get_artwork_path(_get_item("blue"), ICON), LOCAL + "Same Title-icon.png")
	for file_name: String in ["Same Title-icon.png", "example%3Ared-icon.png"]:
		DirAccess.remove_absolute(LOCAL + file_name)


func test_unreadable_images_are_skipped() -> void:
	FileAccess.open(FOLDER.path_join("damaged.png"), FileAccess.WRITE).store_string("damaged")
	emulator.alternatives = [FOLDER.path_join("missing.png"), FOLDER.path_join("damaged.png")]
	var results := []
	boxart_manager.request_artwork(_get_item("red"), ICON, results.append)
	while results.is_empty():
		await wait_frames(1)
	assert_eq((results[0] as Texture2D).get_image().get_pixel(4, 4), Color.RED)


func _wait_for_results(results: Array, count: int) -> void:
	for i in 300:
		if results.size() == count:
			return
		await wait_frames(1)
	fail_test("The request did not finish")


func test_small_artwork_is_skipped_unless_the_user_has_chosen_it() -> void:
	Image.create_empty(32, 8, false, Image.FORMAT_RGBA8).save_png(FOLDER.path_join("large.png"))
	var item := _get_item("red")
	var results := []
	emulator.alternatives = [FOLDER.path_join("blue.png"), FOLDER.path_join("large.png")]
	boxart_manager.request_artwork(item, BACKGROUND, results.append, 0, 32)
	await _wait_for_results(results, 1)
	assert_eq((results[0] as Texture2D).get_width(), 32)
	emulator.alternatives = []
	boxart_manager.request_artwork(item, BACKGROUND, results.append, 0, 32)
	await _wait_for_results(results, 2)
	assert_null(results[1] as Texture2D)
	boxart_manager.set_artwork_override(item, BACKGROUND, FOLDER.path_join("blue.png"))
	boxart_manager.request_artwork(item, BACKGROUND, results.append, 0, 32)
	await _wait_for_results(results, 3)
	assert_eq(_get_color(results[2] as Texture2D), Color.BLUE)
