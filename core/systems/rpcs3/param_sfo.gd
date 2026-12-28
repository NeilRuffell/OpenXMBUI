extends RefCounted
class_name ParamSfo

## Reads the metadata of PlayStation 3 content
##
## Files with the name PARAM.SFO contain the title, the identifier and the category of a game.

const MAX_SIZE := 1024 * 1024
const HEADER_SIZE := 20
const ENTRY_SIZE := 16
# "\0PSF" as a little endian number
const MAGIC := 0x46535000

enum FORMAT {
	ARRAY = 0x0004,
	STRING = 0x0204,
	INTEGER = 0x0404,
}


## Returns the values by their key, which are strings or integers. Returns an empty dictionary
## if the data is damaged or incomplete.
static func parse(data: PackedByteArray) -> Dictionary:
	var values: Dictionary = {}
	if data.size() < HEADER_SIZE or data.size() > MAX_SIZE or data.decode_u32(0) != MAGIC:
		return {}
	var keys_offset := data.decode_u32(8)
	var values_offset := data.decode_u32(12)
	var count := data.decode_u32(16)
	if HEADER_SIZE + count * ENTRY_SIZE > keys_offset or keys_offset > values_offset or values_offset > data.size():
		return {}

	for i in count:
		var entry := HEADER_SIZE + i * ENTRY_SIZE
		var key_start := keys_offset + data.decode_u16(entry)
		var length := data.decode_u32(entry + 4)
		var start := values_offset + data.decode_u32(entry + 12)
		var key_end := data.find(0, key_start) if key_start < values_offset else -1
		if key_end < 0 or key_end >= values_offset or start + length > data.size():
			return {}
		var key := data.slice(key_start, key_end).get_string_from_ascii()
		match data.decode_u16(entry + 2):
			FORMAT.INTEGER:
				if length != 4:
					return {}
				values[key] = data.decode_u32(start)
			FORMAT.STRING, FORMAT.ARRAY:
				values[key] = _decode_text(data.slice(start, start + length))
	return values


static func _decode_text(data: PackedByteArray) -> String:
	var end := data.find(0)
	return (data if end < 0 else data.slice(0, end)).get_string_from_utf8()
