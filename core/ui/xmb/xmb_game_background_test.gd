extends GutTest

const XMB_THEME := preload("res://core/ui/xmb/xmb_theme.tres")
const FADE := 0.183

var background: XmbGameBackground
# Unfinished and finished requests by "<key> background" or "<key> foreground"
var requests: Dictionary[String, ArtworkRequest] = {}
var foreground_changes: Array[bool] = []


func before_each() -> void:
	requests.clear()
	foreground_changes.clear()
	background = XmbGameBackground.new()
	background.size = Vector2(1920, 1080)
	add_child_autofree(background)
	background.foreground_changed.connect(foreground_changes.append)


func _create_texture(width := 16, height := 9) -> Texture2D:
	return ImageTexture.create_from_image(Image.create_empty(width, height, false, Image.FORMAT_RGBA8))


func _create_game(key: String) -> XmbEntry:
	var entry := XmbEntry.create(key, &"gamepad_item")
	entry.id = key
	entry.request_background = _request.bind(key + " background")
	entry.request_foreground = _request.bind(key + " foreground")
	return entry


func _request(callback: Callable, key: String) -> ArtworkRequest:
	requests[key] = ArtworkRequest.new(callback)
	return requests[key]


# The test decides how much time passes. Processing by the scene tree has to be stopped after
# every change, because it is started by it.
func _select(entry: XmbEntry) -> void:
	background.select(entry)
	_step(0.0)


func _step(delta: float) -> void:
	background._process(delta)
	background.set_process(false)


func _advance(time: float, rate := 60.0) -> void:
	for i in roundi(time * rate):
		_step(1.0 / rate)


func _finish(key: String, texture: Texture2D, foreground: Texture2D = null) -> void:
	requests[key + " background"]._finish(texture)
	requests[key + " foreground"]._finish(foreground)


# Select a game and wait until its artwork is visible
func _show_game(key: String, texture: Texture2D, foreground: Texture2D = null) -> void:
	_select(_create_game(key))
	_advance(0.5)
	_finish(key, texture, foreground)
	_advance(1.0)
	assert_eq(background.modulate.a, 1.0)


func test_artwork_is_loaded_and_shown_after_a_delay() -> void:
	for rate: float in [60.0, 165.0]:
		background.clear()
		requests.clear()
		_select(_create_game("a"))
		_advance(0.28, rate)
		assert_true(requests.is_empty())
		_advance(0.04, rate)
		assert_eq(requests.size(), 2)
		var texture := _create_texture()
		_finish("a", texture)
		_advance(0.66, rate)
		assert_eq(background.modulate.a, 0.0)
		assert_null(background._background)
		_advance(0.04, rate)
		assert_gt(background.modulate.a, 0.0)
		assert_same(background._background, texture)


func test_fades_are_linear() -> void:
	for rate: float in [60.0, 165.0]:
		background.clear()
		_show_game("a", _create_texture())
		background.select(null)
		for i in floori(FADE * rate):
			_step(1.0 / rate)
			assert_almost_eq(background.modulate.a, 1.0 - (i + 1) / rate / FADE, 0.001)
		_step(1.0 / rate)
		assert_eq(background.modulate.a, 0.0)
		assert_null(background._background, "should release the texture")

		_select(_create_game("b"))
		_advance(0.5, rate)
		_finish("b", _create_texture())
		while not background._is_shown:
			_step(1.0 / rate)
		for i in floori(FADE * rate):
			_step(1.0 / rate)
			assert_almost_eq(background.modulate.a, (i + 1) / rate / FADE, 0.001)


func test_interrupted_fade_continues_from_its_opacity() -> void:
	_select(_create_game("a"))
	_advance(0.5)
	_finish("a", _create_texture())
	while background.modulate.a < 0.5:
		_step(0.01)
	var opacity := background.modulate.a
	background.select(_create_game("b"))
	_step(0.01)
	assert_almost_eq(background.modulate.a, opacity * (1.0 - 0.01 / FADE), 0.001)
	_step(FADE / 2.0 - 0.01)
	assert_almost_eq(background.modulate.a, opacity / 2.0, 0.001)


func test_fade_can_be_interrupted_before_its_first_step() -> void:
	_select(_create_game("a"))
	_advance(0.5)
	_finish("a", _create_texture())
	while not background._is_shown:
		_step(0.01)
	assert_eq(background.modulate.a, 0.0)
	_select(null)
	_advance(0.5)
	assert_eq(background.modulate.a, 0.0)
	assert_null(background._background)


func test_returning_during_the_fade_restarts_the_delay() -> void:
	var texture := _create_texture()
	_show_game("a", texture)
	_select(_create_game("b"))
	_advance(0.05)
	_select(_create_game("a"))
	var opacity := background.modulate.a
	_advance(0.05)
	assert_lt(background.modulate.a, opacity)
	_advance(0.5)
	assert_null(background._background)
	_finish("a", texture)
	_advance(0.4)
	assert_eq(background.modulate.a, 0.0)
	_advance(0.3)
	assert_eq(background.modulate.a, 1.0)


func test_backgrounds_are_never_mixed() -> void:
	var first := _create_texture()
	var second := _create_texture()
	_show_game("a", first)
	_select(_create_game("b"))
	var was_empty := false
	for i in 100:
		_step(1.0 / 60.0)
		if i == 25:
			_finish("b", second)
		if background.modulate.a <= 0.0:
			was_empty = true
		elif not was_empty:
			assert_same(background._background, first)
		else:
			assert_same(background._background, second)
	assert_eq(background.modulate.a, 1.0)


func test_rapid_navigation_loads_nothing() -> void:
	for i in 50:
		_select(_create_game(str(i)))
		_advance(0.2)
	assert_true(requests.is_empty())
	_advance(0.2)
	assert_eq(requests.keys(), ["49 background", "49 foreground"])


func test_late_artwork_of_another_game_is_ignored() -> void:
	_select(_create_game("a"))
	_advance(0.5)
	_select(_create_game("b"))
	_finish("a", _create_texture(), _create_texture())
	_advance(2.0)
	assert_null(background._background)
	assert_eq(background.modulate.a, 0.0)
	var texture := _create_texture()
	_finish("b", texture)
	_advance(0.3)
	assert_same(background._background, texture)


func test_slow_artwork_appears_when_it_is_ready() -> void:
	_select(_create_game("a"))
	_advance(3.0)
	requests["a background"]._finish(_create_texture())
	_advance(0.5)
	assert_null(background._background, "should wait for both images")
	requests["a foreground"]._finish(_create_texture())
	_advance(FADE + 0.05)
	assert_eq(background.modulate.a, 1.0)


func test_missing_artwork_is_not_requested_again() -> void:
	_select(_create_game("a"))
	_advance(0.5)
	_finish("a", null)
	requests.clear()
	_advance(2.0)
	assert_true(requests.is_empty())
	assert_eq(background.modulate.a, 0.0)
	assert_eq(foreground_changes, [] as Array[bool])
	background.set_process(true)
	background._process(0.01)
	assert_false(background.is_processing())


func test_same_entry_does_not_restart_the_delay() -> void:
	_select(_create_game("a"))
	_advance(0.6)
	# The entries are replaced when the library is loaded again
	_finish("a", _create_texture())
	background.select(_create_game("a"))
	_advance(0.45)
	assert_true(background._is_shown)
	background.select(_create_game("a"))
	_advance(0.3)
	assert_eq(background.modulate.a, 1.0)


func test_clear_removes_everything_at_once() -> void:
	_show_game("a", _create_texture(), _create_texture())
	background.clear()
	assert_eq(background.modulate.a, 0.0)
	assert_null(background._background)
	assert_null(background._foreground)
	_select(_create_game("b"))
	_advance(0.5)
	background.clear()
	assert_true(requests["b background"].is_done())
	_advance(2.0)
	assert_eq(background.modulate.a, 0.0)


func test_only_one_kind_of_artwork_is_needed() -> void:
	_show_game("a", _create_texture())
	assert_null(background._foreground)
	assert_eq(foreground_changes, [] as Array[bool])
	_select(null)
	_advance(0.5)
	_show_game("b", null, _create_texture())
	assert_null(background._background)
	assert_eq(foreground_changes, [true] as Array[bool])
	_select(null)
	assert_eq(foreground_changes, [true, false] as Array[bool])
	assert_not_null(background._foreground, "should be visible while it fades out")


func test_covered_artwork_returns_without_a_delay() -> void:
	_show_game("a", _create_texture())
	background.is_covered = true
	_advance(FADE + 0.05)
	assert_eq(background.modulate.a, 0.0)
	_advance(2.0)
	background.is_covered = false
	_step(0.01)
	assert_almost_eq(background.modulate.a, 0.01 / FADE, 0.001)
	_advance(FADE)
	assert_eq(background.modulate.a, 1.0)


func test_artwork_waits_while_it_is_covered() -> void:
	_select(_create_game("a"))
	background.is_covered = true
	_advance(0.5)
	_finish("a", _create_texture())
	_advance(1.0)
	assert_eq(background.modulate.a, 0.0)
	background.is_covered = false
	_advance(FADE + 0.05)
	assert_eq(background.modulate.a, 1.0)


func test_images_fill_the_view_without_distortion() -> void:
	var views: Array[Vector2] = [Vector2(1920, 1080), Vector2(1920, 1200), Vector2(2560, 1080), Vector2(1080, 1920), Vector2(333, 777)]
	for image: Vector2 in [Vector2(1920, 1080), Vector2(1920, 620), Vector2(1280, 2000), Vector2(4096, 100)]:
		for view in views:
			var region := XmbGameBackground.get_visible_region(image, view)
			assert_almost_eq(region.size.aspect(), view.aspect(), 0.001)
			assert_almost_eq(region.get_center(), image / 2.0, Vector2.ONE * 0.01)
			assert_true(region.size.x <= image.x + 0.01 and region.size.y <= image.y + 0.01)
			assert_true(is_equal_approx(region.size.x, image.x) or is_equal_approx(region.size.y, image.y))
	assert_eq(XmbGameBackground.get_visible_region(Vector2(1920, 1080), Vector2(1920, 1080)), Rect2(0, 0, 1920, 1080))


func test_foreground_is_at_the_measured_place() -> void:
	_show_game("a", null, _create_texture(1000, 560))
	assert_eq(background.get_foreground_rect(), Rect2(750, 417, 1000, 560))
	background._foreground = _create_texture(500, 280)
	assert_eq(background.get_foreground_rect(), Rect2(750, 417, 1000, 560))
	background._foreground = _create_texture(100, 100)
	assert_eq(background.get_foreground_rect(), Rect2(970, 417, 560, 560))
	background.size = Vector2(1920, 1200)
	background._foreground = _create_texture(1000, 560)
	assert_eq(background.get_foreground_rect(), Rect2(750, 477, 1000, 560))


func test_artwork_is_not_darkened_by_default() -> void:
	assert_eq(XMB_THEME.game_background_dim, 0.0)
