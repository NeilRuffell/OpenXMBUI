extends GutTest

const FOLDER := "user://artwork_cache_test"

var cache: ArtworkCache
var load_count := 0

signal released


func before_each() -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	cache = ArtworkCache.new()
	load_count = 0


func after_each() -> void:
	for file in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER.path_join(file))


func _create_texture(size := 16) -> Texture2D:
	return ImageTexture.create_from_image(Image.create_empty(size, size, false, Image.FORMAT_RGBA8))


func _load_slowly() -> Texture2D:
	load_count += 1
	await released
	return _create_texture()


func _load_at_once() -> Texture2D:
	load_count += 1
	return _create_texture()


func _save(file_name: String, width: int, height: int) -> String:
	var path := FOLDER.path_join(file_name)
	Image.create_empty(width, height, false, Image.FORMAT_RGBA8).save_png(path)
	return path


func test_files_are_loaded_once() -> void:
	var path := _save("a.png", 200, 100)
	var texture := await cache.load_file(path)
	assert_eq(texture.get_size(), Vector2(200, 100))
	assert_same(await cache.load_file(path), texture)

	var small := await cache.load_file(path, 50)
	assert_eq(small.get_size(), Vector2(50, 25))


func test_format_does_not_depend_on_the_extension() -> void:
	assert_not_null(await cache.load_file(_save("a.jpg", 8, 8)))


func test_svg_is_drawn_at_the_requested_size() -> void:
	var path := FOLDER.path_join("a.svg")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string('<svg xmlns="http://www.w3.org/2000/svg" width="16" height="8"><rect width="16" height="8" fill="#f00"/></svg>')
	file.close()
	var texture := await cache.load_file(path, 256)
	assert_eq(texture.get_size(), Vector2(256, 128))
	assert_eq(texture.get_image().get_pixel(128, 64), Color.RED)


func test_missing_and_invalid_files() -> void:
	assert_null(await cache.load_file(FOLDER.path_join("missing.png")))
	var path := FOLDER.path_join("invalid.png")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("This is not an image")
	file.close()
	assert_null(await cache.load_file(path))
	assert_eq(cache._entries.size(), 1, "should remember the invalid file")


func test_new_version_replaces_the_texture() -> void:
	var texture := await cache.get_texture("a", 1, _load_at_once)
	assert_same(await cache.get_texture("a", 1, _load_at_once), texture)
	assert_not_same(await cache.get_texture("a", 2, _load_at_once), texture)
	assert_eq(load_count, 2)
	assert_eq(cache._entries.size(), 1)


func test_concurrent_requests_share_a_load() -> void:
	var results := []
	for i in 3:
		var request := func() -> void: results.append(await cache.get_texture("a", 0, _load_slowly))
		request.call()
	assert_eq(load_count, 1)
	released.emit()
	assert_eq(results.size(), 3)
	assert_same(results[0], results[2])


func test_oldest_textures_are_evicted() -> void:
	cache.max_bytes = 2 * (ceili(16 * 16 * ArtworkCache.PIXEL_SIZE) + ArtworkCache.ENTRY_SIZE)
	for key: String in ["a", "b", "a", "c"]:
		await cache.get_texture(key, 0, _load_at_once)
	assert_eq(cache._entries.keys(), ["a", "c"] as Array[String], "b was not used for the longest time")
	assert_eq(cache._bytes, cache.max_bytes)


func test_outdated_loads_are_not_saved() -> void:
	var results := []
	var request := func() -> void: results.append(await cache.get_texture("a", 0, _load_slowly))
	request.call()
	cache.clear()
	released.emit()
	assert_not_null(results[0])
	assert_true(cache._entries.is_empty())


func test_removed_loads_finish_at_once() -> void:
	var results := []
	var request := func() -> void: results.append(await cache.get_texture("a", 0, _load_slowly))
	request.call()
	cache.remove("a")
	assert_eq(results, [null])
	released.emit()
	assert_true(cache._entries.is_empty())
