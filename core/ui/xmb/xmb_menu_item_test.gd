extends GutTest

const ITEM_SCENE := preload("res://core/ui/xmb/xmb_menu_item.tscn")
const XMB_THEME := preload("res://core/ui/xmb/xmb_theme.tres")

var item: XmbMenuItem
var requests: Array[ArtworkRequest] = []


func before_each() -> void:
	requests.clear()
	item = _create_item()


func _create_item() -> XmbMenuItem:
	var new_item := ITEM_SCENE.instantiate() as XmbMenuItem
	add_child_autofree(new_item)
	return new_item


func _create_texture(width: int, height: int) -> Texture2D:
	return ImageTexture.create_from_image(Image.create_empty(width, height, false, Image.FORMAT_RGBA8))


# The artwork of this entry arrives when the request is finished by the test
func _create_entry() -> XmbEntry:
	var entry := XmbEntry.create("Game", &"gamepad_item")
	entry.request_artwork = func(show_artwork: Callable) -> ArtworkRequest:
		requests.append(ArtworkRequest.new(func(texture: Texture2D) -> void: show_artwork.call(texture, null)))
		return requests[-1]
	return entry


func test_artwork_keeps_its_aspect_ratio() -> void:
	var artwork := XmbArtwork.new()
	autofree(artwork)
	var space := XMB_THEME.item_artwork_size
	for size: Vector2i in [Vector2i(320, 176), Vector2i(64, 64), Vector2i(512, 512), Vector2i(300, 450), Vector2i(460, 100)]:
		artwork.texture = _create_texture(size.x, size.y)
		artwork.emblem = _create_texture(100, 50)
		var rect := artwork.get_artwork_rect()
		assert_almost_eq(rect.size.aspect(), Vector2(size).aspect(), 0.01)
		assert_almost_eq(rect.get_center(), Vector2.ZERO, Vector2.ONE * 0.01)
		assert_true(is_equal_approx(rect.size.x, space.x) or is_equal_approx(rect.size.y, space.y), "should fill the space")
		assert_true(rect.size.x <= space.x + 0.01 and rect.size.y <= space.y + 0.01)

		var emblem := artwork.get_emblem_rect()
		assert_almost_eq(emblem.end, rect.end, Vector2.ONE * 0.01)
		assert_almost_eq(emblem.size.x / minf(rect.size.x, rect.size.y), 0.24, 0.001)
		assert_almost_eq(emblem.size.aspect(), 2.0, 0.01)


func test_artwork_leaves_room_for_other_elements() -> void:
	var space := XMB_THEME.item_artwork_size
	var focused := space * XMB_THEME.item_focused_scale
	assert_lt(space.y, XMB_THEME.item_pitch)
	assert_lt((space.y + focused.y) / 2.0, XMB_THEME.item_first_below)
	assert_lt(focused.x / 2.0, XMB_THEME.item_title_offset)
	assert_lt(focused.x * XMB_THEME.options_focused_scale / 2.0, XMB_THEME.item_title_offset + XMB_THEME.options_title_shift)


func test_artwork_replaces_the_icon() -> void:
	item.setup(_create_entry(), false)
	assert_false(item._icon.visible, "should not flash while the artwork is loaded")
	var texture := _create_texture(16, 16)
	requests[0]._finish(texture)
	assert_same(item._artwork.texture, texture)
	assert_false(item._icon.visible)
	assert_null(item._artwork.material, "should not be shaded")
	item.focus = 1.0
	assert_almost_eq(item._artwork.scale.x, XMB_THEME.item_focused_scale, 0.001)


func test_icon_is_the_fallback() -> void:
	item.setup(_create_entry(), false)
	requests[0]._finish(null)
	assert_true(item._icon.visible)
	var other := _create_item()
	other.setup(XmbEntry.create("Setting", &"setting"), false)
	assert_true(other._icon.visible)
	assert_null(other._artwork.texture)


func test_icon_appears_if_the_artwork_is_slow() -> void:
	item.setup(_create_entry(), false)
	await wait_seconds(XmbMenuItem.ARTWORK_TIME + 0.1)
	assert_true(item._icon.visible)
	requests[0]._finish(_create_texture(16, 16))
	assert_false(item._icon.visible)


func test_requests_of_removed_items_are_cancelled() -> void:
	item.setup(_create_entry(), false)
	item.free()
	assert_true(requests[0].is_done())
	requests[0]._finish(_create_texture(16, 16))


func test_rapid_navigation_only_loads_items_nearby() -> void:
	var view := (load("res://core/ui/xmb/xmb_menu_view.tscn") as PackedScene).instantiate() as XmbMenuView
	add_child_autofree(view)
	var games := XmbEntry.create("Game", &"game")
	for i in 200:
		var entry := _create_entry()
		entry.id = str(i)
		games.children.append(entry)
	var navigator := XmbNavigator.new()
	navigator.set_categories([games], 0)
	view.bind(navigator)
	assert_eq(requests.size(), XmbMenuView.ITEM_BUFFER + 1)
	for i in 100:
		navigator.move_item(1)
	var waiting := requests.filter(func(request: ArtworkRequest) -> bool: return not request.is_done())
	assert_between(waiting.size(), 1, 2 * XmbMenuView.ITEM_BUFFER + 1)
	for request in requests:
		request._finish(_create_texture(8, 8))
	for column_item in view._columns[0].get_items():
		assert_not_null(column_item._artwork.texture)


func _create_view(entries: Array[XmbEntry]) -> XmbMenuView:
	var view := (load("res://core/ui/xmb/xmb_menu_view.tscn") as PackedScene).instantiate() as XmbMenuView
	add_child_autofree(view)
	var navigator := XmbNavigator.new()
	navigator.set_categories([XmbEntry.create("Game", &"game", "", entries), XmbEntry.create("Other", &"setting")], 0)
	view.bind(navigator)
	return view


func _create_library_game(id: String) -> XmbEntry:
	var entry := XmbEntry.create(id, &"gamepad_item")
	entry.hides_unfocused_title = true
	return entry


func test_only_the_focused_game_has_a_title() -> void:
	var view := _create_view([XmbEntry.create("Quit Game", &"power"), _create_library_game("a"), _create_library_game("b")])
	var items := view._columns[0].get_items()
	var navigator := view._navigator
	assert_false(items[1]._title.visible)
	navigator.move_item(1)
	view._motion.advance(0.05)
	assert_true(items[1]._title.visible)
	view.snap()
	assert_eq(items[1]._title.modulate.a, 1.0)
	assert_gt(items[1]._title.glow, 0.0)
	assert_almost_eq(items[0]._title.modulate.a, XMB_THEME.item_title_opacity, 0.001, "should keep the titles of other entries")

	navigator.move_item(1)
	assert_false(items[1]._title.visible, "should disappear at once")
	assert_true(items[1]._icon.visible)
	for i in 10:
		view._motion.advance(0.016)
		assert_false(items[1]._title.visible)
	view.options_depth = 1
	view.snap()
	assert_true(items[2]._title.visible)
	assert_false(items[1]._title.visible)


func test_foreground_artwork_replaces_the_title() -> void:
	var view := _create_view([_create_library_game("a"), _create_library_game("b")])
	var items := view._columns[0].get_items()
	view.is_title_replaced = true
	assert_false(items[0]._title.visible)
	assert_true(items[0]._icon.visible)
	view.is_title_replaced = false
	assert_true(items[0]._title.visible)
	assert_eq(items[0]._title.modulate.a, 1.0)
