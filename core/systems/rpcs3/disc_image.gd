extends RefCounted
class_name DiscImage

## Reads files inside of an ISO 9660 image without mounting it

const SECTOR_SIZE := 2048
const DESCRIPTOR_OFFSET := 16 * SECTOR_SIZE
const ROOT_RECORD_OFFSET := 156
const MIN_RECORD_SIZE := 34
const DIRECTORY_FLAG := 2
## Larger files and folders are treated as if they were empty
const MAX_READ_SIZE := 16 * 1024 * 1024

var _file: FileAccess
var _root: Entry


class Entry extends RefCounted:
	var name: String
	var offset: int
	var size: int
	var is_directory: bool


## Returns the image at the given path, or null if it is not an image that can be read
static func open(path: String) -> DiscImage:
	var file := FileAccess.open(path, FileAccess.READ) if FileAccess.file_exists(path) else null
	if not file or file.get_length() < DESCRIPTOR_OFFSET + SECTOR_SIZE:
		return null
	file.seek(DESCRIPTOR_OFFSET)
	var descriptor := file.get_buffer(SECTOR_SIZE)
	if descriptor.size() != SECTOR_SIZE or descriptor.slice(0, 6) != PackedByteArray([1, 0x43, 0x44, 0x30, 0x30, 0x31]):
		return null
	var image := DiscImage.new()
	image._file = file
	image._root = _parse_record(descriptor, ROOT_RECORD_OFFSET)
	return image if image._root else null


## Returns text that is different if the image was replaced or changed
func get_version() -> String:
	var path := _file.get_path_absolute()
	return "%s\n%d\n%d" % [path, FileAccess.get_modified_time(path), _file.get_length()]


## Returns true if the image contains a file with the given path, like "PS3_GAME/PARAM.SFO"
func has_file(path: String) -> bool:
	var entry := _find(path)
	return entry != null and not entry.is_directory


## Returns the content of the file, or an empty array if it can not be read
func read_file(path: String) -> PackedByteArray:
	return _read(_find(path)) if has_file(path) else PackedByteArray()


func _read(entry: Entry) -> PackedByteArray:
	if entry.size > MAX_READ_SIZE or entry.offset + entry.size > _file.get_length():
		return []
	_file.seek(entry.offset)
	return _file.get_buffer(entry.size)


func _find(path: String) -> Entry:
	var entry := _root
	for name in path.split("/", false):
		if not entry or not entry.is_directory:
			return null
		entry = _find_child(entry, name)
	return entry


func _find_child(directory: Entry, name: String) -> Entry:
	var data := _read(directory)
	var position := 0
	while position < data.size():
		# Records do not cross sectors, so the rest of a sector can be empty
		if data[position] == 0:
			position += SECTOR_SIZE - position % SECTOR_SIZE
			continue
		var entry := _parse_record(data, position)
		if not entry:
			return null
		if entry.name == name:
			return entry
		position += data[position]
	return null


static func _parse_record(data: PackedByteArray, position: int) -> Entry:
	var length := data[position]
	if length < MIN_RECORD_SIZE or position + length > data.size() or data[position + 32] == 0 or 33 + data[position + 32] > length:
		return null
	var entry := Entry.new()
	entry.offset = data.decode_u32(position + 2) * SECTOR_SIZE
	entry.size = data.decode_u32(position + 10)
	entry.is_directory = data[position + 25] & DIRECTORY_FLAG != 0
	var name := data.slice(position + 33, position + 33 + data[position + 32])
	# The folder itself and the one above it only have a number instead of a name
	if name.size() > 1 or name[0] > 1:
		# Names of files end with a version, like ";1"
		entry.name = name.get_string_from_ascii().get_slice(";", 0)
	return entry
