extends RefCounted
class_name ArtworkCache

## Loads artwork in the background and keeps the textures that were used recently
##
## Files are read again if they were modified. Files that can not be read are remembered as
## well, so that they are not decoded again and again.

const MAX_FILE_SIZE := 64 * 1024 * 1024
## Larger images are scaled down
const MAX_DIMENSION := 4096
# Assumed size of an entry in addition to its texture
const ENTRY_SIZE := 1024
# Assumed size of a pixel with four channels. Mipmaps add a third.
const PIXEL_SIZE := 16.0 / 3.0

## Textures that were not used for the longest time are removed above this size
var max_bytes := 192 * 1024 * 1024

# Entries by key. The one that was used last is at the end.
var _entries: Dictionary[String, Entry] = {}
var _loads: Array[Load] = []
var _bytes := 0


class Entry extends RefCounted:
	var texture: Texture2D
	var version: int
	var bytes: int


class Load extends RefCounted:
	signal finished
	var key: String
	var version: int
	var texture: Texture2D
	var is_finished := false
	## The result can still be used, but it is not saved
	var is_outdated := false

	func finish(result: Texture2D) -> void:
		texture = result
		is_finished = true
		finished.emit()


## Returns the image at the given path, or null if it can not be read. If a size is given,
## the longest side of the texture does not exceed it. SVG images are drawn at that size.
func load_file(path: String, max_size := 0) -> Texture2D:
	var is_resource := _is_resource(path)
	if not (ResourceLoader.exists(path) if is_resource else FileAccess.file_exists(path)):
		return null
	var version := 1 if is_resource else FileAccess.get_modified_time(path)
	return await get_texture("%s\n%d" % [path, max_size], version, _load_in_background.bind(path, max_size))


## Returns the texture with the given key. The callable is only used if the texture is not in
## the cache or if it has another version. It can be a coroutine. If the version is zero, the
## callable is used again after it has returned null.
func get_texture(key: String, version: int, load_texture: Callable) -> Texture2D:
	var entry := _entries.get(key) as Entry
	if entry and entry.version == version:
		_entries.erase(key)
		_entries[key] = entry
		return entry.texture

	var current := _find_load(key, version)
	if not current:
		current = Load.new()
		current.key = key
		current.version = version
		_loads.append(current)
		_run(current, load_texture)
	if not current.is_finished:
		await current.finished
	return current.texture


## Remove all textures. Those that are being loaded are not saved.
func clear() -> void:
	_entries.clear()
	_bytes = 0
	for current in _loads:
		current.is_outdated = true


## Remove all textures whose key begins with the given text, and stop waiting for them
func remove(prefix: String) -> void:
	for key: String in _entries.keys():
		if key.begins_with(prefix):
			_remove_entry(key)
	for current: Load in _loads.duplicate():
		if current.key.begins_with(prefix):
			_loads.erase(current)
			current.finish(null)


func _find_load(key: String, version: int) -> Load:
	for current in _loads:
		if current.key == key and current.version == version and not current.is_outdated:
			return current
	return null


func _run(current: Load, load_texture: Callable) -> void:
	var texture := await load_texture.call() as Texture2D
	if current.is_finished:
		return
	_loads.erase(current)
	if not current.is_outdated and (texture or current.version > 0):
		_add_entry(current.key, current.version, texture)
	current.finish(texture)


func _add_entry(key: String, version: int, texture: Texture2D) -> void:
	_remove_entry(key)
	var entry := Entry.new()
	entry.texture = texture
	entry.version = version
	entry.bytes = ENTRY_SIZE
	if texture:
		entry.bytes += ceili(texture.get_width() * texture.get_height() * PIXEL_SIZE)
	_entries[key] = entry
	_bytes += entry.bytes
	while _bytes > max_bytes:
		_remove_entry(_entries.keys()[0] as String)


func _remove_entry(key: String) -> void:
	if not key in _entries:
		return
	_bytes -= _entries[key].bytes
	_entries.erase(key)


static func _is_resource(path: String) -> bool:
	return path.begins_with("res://") or path.begins_with("uid://")


# Only the main thread creates textures
func _load_in_background(path: String, max_size: int) -> Texture2D:
	var output := []
	var task := WorkerThreadPool.add_task(_read.bind(path, max_size, output))
	while not WorkerThreadPool.is_task_completed(task):
		await (Engine.get_main_loop() as SceneTree).process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	var image := output[0] as Image
	return ImageTexture.create_from_image(image) if image else output[0] as Texture2D


# Runs in another thread. Adds an image, a texture or null to the output.
static func _read(path: String, max_size: int, output: Array) -> void:
	output.append(ResourceLoader.load(path) if _is_resource(path) else read_image(path, max_size))


## Returns the image at the given path, or null if it can not be read. This blocks, so it should
## not be used while the user navigates. If a size is given, the longest side does not exceed it.
static func read_image(path: String, max_size := 0) -> Image:
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		return null
	var image := _decode(file, max_size)
	if not image or image.is_empty():
		return null
	var size := image.get_size()
	var limit := mini(max_size, MAX_DIMENSION) if max_size > 0 else MAX_DIMENSION
	var longest := maxi(size.x, size.y)
	if longest > limit:
		size = (Vector2(size) * limit / longest).round().max(Vector2.ONE)
		image.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
	# Icons are often drawn much smaller. Hidden pixels would darken the edges then.
	if image.get_format() == Image.FORMAT_RGBA8:
		image.fix_alpha_edges()
	# Graphics cards do not support three channels. The main thread would be blocked for longer
	# than a frame if it had to convert a large image.
	if image.get_format() == Image.FORMAT_RGB8:
		image.convert(Image.FORMAT_RGBA8)
	image.generate_mipmaps()
	return image


# The extension of a file does not always match its format
static func _decode(file: FileAccess, max_size: int) -> Image:
	# Only the icon of a program is read, so its size does not matter
	if file.get_buffer(2).get_string_from_ascii() == "MZ":
		return IconDecoder.decode_program(file)
	if file.get_length() > MAX_FILE_SIZE:
		return null
	file.seek(0)
	var data := file.get_buffer(file.get_length())
	var image := Image.new()
	var error := ERR_FILE_UNRECOGNIZED
	var header := data.slice(0, 12).hex_encode()
	if header.begins_with("89504e47"):
		error = image.load_png_from_buffer(data)
	elif header.begins_with("ffd8ff"):
		error = image.load_jpg_from_buffer(data)
	elif header.begins_with("52494646") and header.ends_with("57454250"):
		error = image.load_webp_from_buffer(data)
	elif header.begins_with("424d"):
		error = image.load_bmp_from_buffer(data)
	elif header.begins_with("00000100"):
		return IconDecoder.decode_ico(data)
	elif header.begins_with("2f2a2058504d"):
		return IconDecoder.decode_xpm(data.get_string_from_utf8())
	elif data.slice(0, 4096).get_string_from_utf8().contains("<svg"):
		error = _draw_svg(image, data, max_size)
	return image if error == OK else null


static func _draw_svg(image: Image, data: PackedByteArray, max_size: int) -> Error:
	var error := image.load_svg_from_buffer(data)
	if error != OK or max_size <= 0:
		return error
	var longest := maxi(image.get_width(), image.get_height())
	return image.load_svg_from_buffer(data, minf(max_size, MAX_DIMENSION) / longest)
