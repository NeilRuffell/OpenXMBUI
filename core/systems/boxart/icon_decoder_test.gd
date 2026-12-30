extends GutTest

const PATH := "user://icon_decoder_test"
const XPM := """/* XPM */
static char * icon[] = {
"3 2 4 1",
"  c None",
". c #FF0000",
"{ s name c #0000FFFF0000 m white",
"x	c	blue",
".{x",
"x. "};
"""


func after_each() -> void:
	DirAccess.remove_absolute(PATH)


func _load(data: PackedByteArray) -> Image:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_buffer(data)
	file.close()
	return ArtworkCache.read_image(PATH)


func _u16(value: int) -> PackedByteArray:
	return [value & 255, value >> 8]


func _u32(value: int) -> PackedByteArray:
	return _u16(value & 65535) + _u16(value >> 16)


# Create an ICO file that contains the given images. The sizes are those in the list.
func _create_ico(images: Array[PackedByteArray], sizes: Array[int]) -> PackedByteArray:
	var list := _u16(0) + _u16(1) + _u16(images.size())
	var content := PackedByteArray()
	for i in images.size():
		list += PackedByteArray([sizes[i], sizes[i], 0, 0]) + _u16(1) + _u16(32)
		list += _u32(images[i].size()) + _u32(6 + images.size() * 16 + content.size())
		content += images[i]
	return list + content


# Bitmaps begin with the line at the bottom and end with the mask
func _create_bitmap(width: int, height: int, bits: int, content: PackedByteArray) -> PackedByteArray:
	var header := _u32(40) + _u32(width) + _u32(height * 2) + _u16(1) + _u16(bits)
	header.resize(40)
	return header + content


func _create_png(size: int, color: Color) -> PackedByteArray:
	var image := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return image.save_png_to_buffer()


# Create a Windows program with an icon
func _create_program(icon: PackedByteArray) -> PackedByteArray:
	const ADDRESS := 0x3000
	var leaf := func(id: int, target: int) -> PackedByteArray:
		return _u32(0) + _u32(0) + _u32(0) + _u16(0) + _u16(1) + _u32(id) + _u32(target)
	var folder := 1 << 31
	var group := _u16(0) + _u16(1) + _u16(1) + PackedByteArray([0, 0, 0, 0]) + _u16(1) + _u16(32) + _u32(icon.size()) + _u16(7)
	var resources := _u32(0) + _u32(0) + _u32(0) + _u16(0) + _u16(2)
	resources += _u32(3) + _u32(folder | 32) + _u32(14) + _u32(folder | 80)
	resources += leaf.call(7, folder | 56) + leaf.call(1033, 128)
	resources += leaf.call(1, folder | 104) + leaf.call(1033, 144)
	resources += _u32(ADDRESS + 160) + _u32(icon.size()) + _u32(0) + _u32(0)
	resources += _u32(ADDRESS + 160 + icon.size()) + _u32(group.size()) + _u32(0) + _u32(0)
	resources += icon + group

	var program := "MZ".to_ascii_buffer()
	program.resize(0x3c)
	program += _u32(0x40) + "PE".to_ascii_buffer() + _u16(0) + _u16(0) + _u16(1) + _u32(0) + _u32(0) + _u32(0) + _u16(240) + _u16(0)
	var optional := _u16(0x20b)
	optional.resize(128)
	optional += _u32(ADDRESS) + _u32(resources.size())
	optional.resize(240)
	program += optional + ".rsrc".to_ascii_buffer()
	program.resize(program.size() + 3)
	program += _u32(resources.size()) + _u32(ADDRESS) + _u32(resources.size()) + _u32(1024)
	program.resize(1024)
	return program + resources


func test_largest_image_of_an_ico_file_is_used() -> void:
	var image := _load(_create_ico([_create_png(16, Color.RED), _create_png(256, Color.BLUE), _create_png(32, Color.RED)], [16, 0, 32]))
	assert_eq(image.get_size(), Vector2i(256, 256))
	assert_eq(image.get_pixel(5, 5), Color.BLUE)


func test_bitmaps_with_an_alpha_channel() -> void:
	var content := PackedByteArray([0, 0, 255, 255, 0, 255, 0, 128]) + PackedByteArray([255, 0, 0, 255, 0, 0, 0, 0])
	var image := _load(_create_ico([_create_bitmap(2, 2, 32, content)], [2]))
	assert_eq(image.get_pixel(0, 1), Color.RED)
	assert_eq(image.get_pixel(1, 1), Color8(0, 255, 0, 128))
	assert_eq(image.get_pixel(0, 0), Color.BLUE)
	assert_eq(image.get_pixel(1, 0).a, 0.0)


func test_bitmaps_with_a_mask() -> void:
	var palette := PackedByteArray([0, 0, 255, 0, 255, 0, 0, 0])
	var content := palette + PackedByteArray([0x40, 0, 0, 0]) + PackedByteArray([0x20, 0, 0, 0])
	var image := _load(_create_ico([_create_bitmap(3, 1, 1, content)], [3]))
	assert_eq(image.get_pixel(0, 0), Color.RED)
	assert_eq(image.get_pixel(1, 0), Color.BLUE)
	assert_eq(image.get_pixel(2, 0).a, 0.0)

	content = PackedByteArray([0, 0, 255, 0, 0, 255, 0, 0]) + PackedByteArray([0x40, 0, 0, 0])
	image = _load(_create_ico([_create_bitmap(2, 1, 32, content)], [2]))
	assert_eq(image.get_pixel(0, 0), Color.RED, "should not use an empty alpha channel")
	assert_eq(image.get_pixel(1, 0).a, 0.0)


func test_icon_of_a_windows_program() -> void:
	var image := _load(_create_program(_create_png(256, Color.GREEN)))
	assert_not_null(image)
	assert_eq(image.get_size(), Vector2i(256, 256))
	assert_eq(image.get_pixel(0, 0), Color.GREEN)


func test_xpm() -> void:
	var image := _load(XPM.to_utf8_buffer())
	assert_eq(image.get_size(), Vector2i(3, 2))
	assert_eq(image.get_pixel(0, 0), Color.RED)
	assert_eq(image.get_pixel(1, 0), Color.GREEN)
	assert_eq(image.get_pixel(2, 0), Color.BLUE)
	assert_eq(image.get_pixel(2, 1).a, 0.0)


func test_damaged_files() -> void:
	var bitmap := _create_ico([_create_bitmap(16, 16, 32, [])], [16])
	for data: PackedByteArray in [_create_program(_create_png(16, Color.RED)), bitmap, XPM.to_utf8_buffer()]:
		for divisor in [2, 3, 5, 9]:
			_load(data.slice(0, data.size() / divisor as int))
	assert_null(_load(bitmap))
	assert_null(_load(XPM.to_utf8_buffer().slice(0, 80)))
	var program := _create_program(_create_png(16, Color.RED))
	program.fill(255)
	program[0] = 0x4d
	program[1] = 0x5a
	assert_null(_load(program))
