extends RefCounted
class_name IconDecoder

## Decodes icon formats that the engine does not support: ICO, XPM, and icons inside of
## Windows programs
##
## Files can be damaged, so every position is checked. Can be used in any thread.

const PNG_HEADER := 0x474e5089
const MAX_ICON_SIZE := 1024
# Types of resources in a Windows program
const RESOURCE_ICON := 3
const RESOURCE_ICON_GROUP := 14
# Larger resources are not read
const MAX_RESOURCES := 64 * 1024 * 1024


## Returns the largest image of an ICO file, or null
static func decode_ico(data: PackedByteArray) -> Image:
	var best := _find_largest(data, 16)
	if best < 0:
		return null
	var start := _u32(data, best + 12)
	return _decode_ico_image(data.slice(start, start + _u32(data, best + 8)))


## Returns the icon of a Windows program, or null. The program is only read.
static func decode_program(file: FileAccess) -> Image:
	file.seek(0)
	var header := file.get_buffer(4096)
	var pe := _u32(header, 0x3c)
	if _u32(header, pe) != 0x4550:
		return null
	var directories := pe + (136 if _u16(header, pe + 24) == 0x20b else 120)
	var address := _u32(header, directories + 16)
	var sections := pe + 24 + _u16(header, pe + 20)
	for i in _u16(header, pe + 6):
		var section := sections + i * 40
		var size := _u32(header, section + 16)
		if address == 0 or _u32(header, section + 12) != address or size > MAX_RESOURCES:
			continue
		file.seek(_u32(header, section + 20))
		return _decode_resources(file.get_buffer(size), address)
	return null


## Returns the image of an XPM file, or null
static func decode_xpm(text: String) -> Image:
	var lines := PackedStringArray()
	for part in text.substr(text.find("{") + 1).split("\n"):
		var start := part.find("\"")
		var end := part.rfind("\"")
		if end > start:
			lines.append(part.substr(start + 1, end - start - 1))
	if lines.is_empty():
		return null
	var header := lines[0].replace("\t", " ").split(" ", false)
	if header.size() < 4:
		return null
	var width := header[0].to_int()
	var height := header[1].to_int()
	var color_count := header[2].to_int()
	var length := header[3].to_int()
	var is_valid := _is_valid_size(width, height) and color_count > 0 and length > 0
	if not is_valid or lines.size() < 1 + color_count + height:
		return null

	var colors: Dictionary[String, Color] = {}
	for line in lines.slice(1, 1 + color_count):
		colors[line.left(length)] = _parse_xpm_color(line.substr(length))
	var image := Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
	for y in height:
		var line := lines[1 + color_count + y]
		for x in width:
			image.set_pixel(x, y, colors.get(line.substr(x * length, length), Color.TRANSPARENT) as Color)
	return image


# A line contains colors for several kinds of displays. "c" is the one for color displays.
static func _parse_xpm_color(line: String) -> Color:
	var words := line.replace("\t", " ").split(" ", false)
	var index := words.find("c")
	if index < 0 or index + 1 >= words.size():
		return Color.TRANSPARENT
	var color := words[index + 1]
	# Some files have 16 bits for each channel
	if color.begins_with("#") and color.length() == 13:
		color = "#" + color.substr(1, 2) + color.substr(5, 2) + color.substr(9, 2)
	var gray := color.to_lower().replace("grey", "gray").trim_prefix("gray")
	if gray.is_valid_int():
		return Color.BLACK.lerp(Color.WHITE, gray.to_int() / 100.0)
	return Color.from_string(color, Color.TRANSPARENT)


# Returns the position of the largest entry with the most colors in the list of an ICO file
# or an icon group, or -1. The entries have different lengths.
static func _find_largest(data: PackedByteArray, entry_size: int) -> int:
	var best := -1
	var best_score := -1
	for i in _u16(data, 4):
		var entry := 6 + i * entry_size
		if entry + entry_size > data.size():
			break
		# 256 is saved as 0
		var width := data[entry] if data[entry] > 0 else 256
		var score := width * 256 + _u16(data, entry + 6)
		if score > best_score:
			best = entry
			best_score = score
	return best


static func _decode_resources(data: PackedByteArray, address: int) -> Image:
	var group := _get_resource(data, address, RESOURCE_ICON_GROUP)
	var best := _find_largest(group, 14)
	if best < 0:
		return null
	return _decode_ico_image(_get_resource(data, address, RESOURCE_ICON, _u16(group, best + 12)))


# Resources are sorted by type, ID and language. Returns the first one without an ID.
static func _get_resource(data: PackedByteArray, address: int, type: int, id := -1) -> PackedByteArray:
	var entry := 0
	for wanted: int in [type, id, -1]:
		entry = _find_resource_entry(data, entry & 0x7fffffff, wanted)
		if entry < 0:
			return []
	var start := _u32(data, entry) - address
	if start < 0:
		return []
	return data.slice(start, start + _u32(data, entry + 4))


static func _find_resource_entry(data: PackedByteArray, folder: int, id: int) -> int:
	for i in _u16(data, folder + 12) + _u16(data, folder + 14):
		var entry := folder + 16 + i * 8
		if entry + 8 > data.size():
			return -1
		if id < 0 or _u32(data, entry) == id:
			return _u32(data, entry + 4)
	return -1


# The image is a PNG file, or a bitmap followed by a mask with one bit for each pixel
static func _decode_ico_image(data: PackedByteArray) -> Image:
	if _u32(data, 0) == PNG_HEADER:
		var png := Image.new()
		return png if png.load_png_from_buffer(data) == OK else null
	var header_size := _u32(data, 0)
	var width := _u32(data, 4)
	# Includes the mask
	var height := _u32(data, 8) >> 1
	var bits := _u16(data, 14)
	var is_supported := _u32(data, 16) == 0 and bits in [1, 4, 8, 24, 32]
	if header_size < 40 or not is_supported or not _is_valid_size(width, height):
		return null
	var color_count := 0
	if bits <= 8:
		color_count = _u32(data, 32) if _u32(data, 32) > 0 else 1 << bits
	var pixels := header_size + color_count * 4
	# Lines are padded to 32 bits
	var stride := ceili(width * bits / 32.0) * 4
	var mask := pixels + stride * height
	var mask_stride := ceili(width / 32.0) * 4
	# An index can be larger than the palette
	if mask > data.size() or (bits <= 8 and header_size + (4 << bits) > data.size()):
		return null
	var has_mask := mask + mask_stride * height <= data.size()

	# Old images with 32 bits do not use the alpha channel
	var has_alpha := bits == 32 and range(pixels + 3, mask, 4).any(func(i: int) -> bool: return data[i] > 0)
	var output := PackedByteArray()
	output.resize(width * height * 4)
	for y in height:
		var line := pixels + (height - 1 - y) * stride
		var mask_line := mask + (height - 1 - y) * mask_stride
		for x in width:
			var target := (y * width + x) * 4
			var source := line + (x * bits >> 3)
			if bits <= 8:
				var shift := 8 - bits - (x * bits) % 8
				source = header_size + ((data[source] >> shift) & ((1 << bits) - 1)) * 4
			output[target] = data[source + 2]
			output[target + 1] = data[source + 1]
			output[target + 2] = data[source]
			if has_alpha:
				output[target + 3] = data[source + 3]
				continue
			var is_hidden := has_mask and (data[mask_line + (x >> 3)] >> (7 - x % 8)) & 1 == 1
			output[target + 3] = 0 if is_hidden else 255
	return Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, output)


static func _is_valid_size(width: int, height: int) -> bool:
	return width > 0 and height > 0 and width <= MAX_ICON_SIZE and height <= MAX_ICON_SIZE


# Returns 0 outside of the data
static func _u16(data: PackedByteArray, position: int) -> int:
	return data.decode_u16(position) if position >= 0 and position + 2 <= data.size() else 0


static func _u32(data: PackedByteArray, position: int) -> int:
	return data.decode_u32(position) if position >= 0 and position + 4 <= data.size() else 0
