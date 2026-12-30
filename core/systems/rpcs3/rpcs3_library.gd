extends Library
class_name Rpcs3Library

## Adds the games of RPCS3 to the library and starts them without its window
##
## RPCS3 is optional. Nothing happens if it is not installed. It uses its own settings for each
## game, and nothing in its folders is changed.

var settings_manager := load("res://core/global/settings_manager.tres") as SettingsManager

# Items that were returned last
var _items: Array[LibraryLaunchItem] = []
var _is_scanning := false


func get_library_launch_items() -> Array[LibraryLaunchItem]:
	var tree := Engine.get_main_loop() as SceneTree
	while _is_scanning:
		await tree.process_frame
	_is_scanning = true
	var scanner := Rpcs3Scanner.new(_get_artwork_cache_dir(), settings_manager.get_value("library.rpcs3", "executable", "") as String)
	await _run_in_background(scanner.run)
	_is_scanning = false

	for path in scanner.skipped:
		logger.debug(path, scanner.skipped[path])
	library_icon = ImageTexture.create_from_image(scanner.emblem) if scanner.emblem else null
	var ids := scanner.items.map(func(item: LibraryLaunchItem) -> String: return item.provider_app_id)
	for item in _items:
		if not item.provider_app_id in ids:
			launch_item_removed.emit(item)
	_items = scanner.items
	return _items


func _get_artwork_cache_dir() -> String:
	return Cache.get_cache_dir().path_join("library").path_join(library_id)


# This is static, so the task is also completed if the library is removed
static func _run_in_background(callable: Callable) -> void:
	var task := WorkerThreadPool.add_task(callable)
	while not WorkerThreadPool.is_task_completed(task):
		await (Engine.get_main_loop() as SceneTree).process_frame
	WorkerThreadPool.wait_for_task_completion(task)


func get_artwork_paths(item: LibraryLaunchItem, kind: BoxArtProvider.LAYOUT) -> PackedStringArray:
	match kind:
		BoxArtProvider.LAYOUT.ICON:
			return item.metadata.get(Rpcs3Scanner.METADATA_ICONS, PackedStringArray()) as PackedStringArray
		BoxArtProvider.LAYOUT.BACKGROUND:
			return item.metadata.get(Rpcs3Scanner.METADATA_BACKGROUNDS, PackedStringArray()) as PackedStringArray
		BoxArtProvider.LAYOUT.FOREGROUND:
			return item.metadata.get(Rpcs3Scanner.METADATA_FOREGROUNDS, PackedStringArray()) as PackedStringArray
	return []
