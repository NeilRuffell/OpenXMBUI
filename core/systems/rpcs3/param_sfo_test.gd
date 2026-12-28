extends GutTest


## Returns a file with the given strings and integers
static func create_sfo(values: Dictionary) -> PackedByteArray:
	var keys := PackedByteArray()
	var content := PackedByteArray()
	var entries := PackedByteArray()
	for key: String in values:
		var value := PackedByteArray()
		var is_text := values[key] is String
		if is_text:
			value = (values[key] as String).to_utf8_buffer() + PackedByteArray([0])
		else:
			value.resize(4)
			value.encode_u32(0, values[key] as int)
		var entry := PackedByteArray()
		entry.resize(ParamSfo.ENTRY_SIZE)
		entry.encode_u16(0, keys.size())
		entry.encode_u16(2, ParamSfo.FORMAT.STRING if is_text else ParamSfo.FORMAT.INTEGER)
		entry.encode_u32(4, value.size())
		entry.encode_u32(8, value.size())
		entry.encode_u32(12, content.size())
		entries += entry
		keys += key.to_ascii_buffer() + PackedByteArray([0])
		content += value
	var header := PackedByteArray()
	header.resize(ParamSfo.HEADER_SIZE)
	header.encode_u32(0, ParamSfo.MAGIC)
	header.encode_u32(4, 0x101)
	header.encode_u32(8, header.size() + entries.size())
	header.encode_u32(12, header.size() + entries.size() + keys.size())
	header.encode_u32(16, values.size())
	return header + entries + keys + content


func test_values_are_read() -> void:
	var values := ParamSfo.parse(create_sfo({"TITLE": "Größe™ 日本", "BOOTABLE": 1, "EMPTY": ""}))
	assert_eq(values.size(), 3)
	assert_eq(values["TITLE"] as String, "Größe™ 日本")
	assert_eq(values["BOOTABLE"] as int, 1)
	assert_eq(values["EMPTY"] as String, "")


func test_truncated_data_is_rejected() -> void:
	var data := create_sfo({"TITLE": "Game", "BOOTABLE": 1})
	for size in data.size():
		assert_eq(ParamSfo.parse(data.slice(0, size)).size(), 0, "should reject %d bytes" % size)


func test_damaged_data_is_rejected() -> void:
	var data := create_sfo({"TITLE": "Game"})
	# Positions of the offsets, the number of entries, and the key, length and offset of an entry
	for position: int in [0, 8, 12, 16, 24, 32]:
		var damaged := data.duplicate()
		damaged.encode_u32(position, 0xFFFFFFFF)
		assert_eq(ParamSfo.parse(damaged).size(), 0, "should reject the value at %d" % position)
	var no_key := data.duplicate()
	no_key.encode_u16(20, 0xFFFF)
	assert_eq(ParamSfo.parse(no_key).size(), 0)
