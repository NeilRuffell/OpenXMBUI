extends Control
class_name XmbGameBackground

## Shows artwork of the selected game in front of the animated background
##
## The artwork appears some time after the selection has changed, and disappears as soon as
## it changes again. Artwork of two games is never visible at the same time. This only knows
## the textures that an [XmbEntry] requests, but not where they come from.

## Emitted when the image that replaces the title of the game appears or disappears
signal foreground_changed(has_foreground: bool)

const XMB_THEME := preload("res://core/ui/xmb/xmb_theme.tres")
const OPACITY := ^"modulate:a"
# Longest first step of a motion
const FIRST_STEP := 1.0 / 60.0

## Whether something else needs the whole screen. The artwork returns without the usual delay.
var is_covered := false:
	set(value):
		if value == is_covered:
			return
		is_covered = value
		if _is_shown:
			_fade_to(0.0 if value else 1.0)

var _key := ""
# The selected entry until its artwork is shown, or null if there is nothing to wait for
var _entry: XmbEntry
var _requests: Array[ArtworkRequest] = []
# Artwork of the selected entry that is not shown yet
var _next_background: Texture2D
var _next_foreground: Texture2D
# Artwork that is drawn. It can still belong to the previous entry.
var _background: Texture2D
var _foreground: Texture2D
# Whether the artwork that is drawn belongs to the selected entry
var _is_shown := false
var _elapsed := 0.0
var _is_first_frame := false
var _motion := XmbMotion.new()


func _ready() -> void:
	modulate.a = 0.0
	set_process(false)


func _exit_tree() -> void:
	_cancel_requests()


func _process(delta: float) -> void:
	# The time before the input does not belong to the selection
	if _is_first_frame:
		delta = minf(delta, FIRST_STEP)
	else:
		_elapsed += delta
	_is_first_frame = false
	_motion.advance(delta)
	if not _is_shown and modulate.a <= 0.0:
		_set_artwork(null, null)
	if _entry:
		_prepare()
	set_process(_entry != null or _motion.is_active())


## Show the artwork of the given entry, which can be null. Nothing changes if the entry with
## the same key is selected already.
func select(entry: XmbEntry) -> void:
	var key := entry.get_key() if entry else ""
	if key == _key:
		return
	_deselect()
	_key = key
	if entry and (entry.request_background.is_valid() or entry.request_foreground.is_valid()):
		_entry = entry
	_elapsed = 0.0
	_fade_to(0.0)


## Remove the artwork immediately
func clear() -> void:
	_deselect()
	_motion.jump(self, OPACITY, 0.0)
	_set_artwork(null, null)


## Returns the part of an image that is visible if it fills the view without being distorted
static func get_visible_region(image_size: Vector2, view_size: Vector2) -> Rect2:
	var ratio := view_size / image_size
	var visible_size := view_size / maxf(ratio.x, ratio.y)
	return Rect2((image_size - visible_size) / 2.0, visible_size)


## Returns the place of the image that replaces the title
func get_foreground_rect() -> Rect2:
	var space := XMB_THEME.game_foreground_size
	var ratio := space / _foreground.get_size()
	var image_size := _foreground.get_size() * minf(ratio.x, ratio.y)
	var place := size / 2.0 + XmbTheme.to_canvas(XMB_THEME.game_foreground_position)
	return Rect2(place + (space - image_size) / 2.0, image_size)


func _draw() -> void:
	if _background:
		var region := get_visible_region(_background.get_size(), size)
		var brightness := 1.0 - XMB_THEME.game_background_dim
		draw_texture_rect_region(_background, Rect2(Vector2.ZERO, size), region, Color(brightness, brightness, brightness))
	if _foreground:
		draw_texture_rect(_foreground, get_foreground_rect(), false)


# Load the artwork of the selected entry, and show it when it is time
func _prepare() -> void:
	if _elapsed < XMB_THEME.game_artwork_preload_delay:
		return
	if _requests.is_empty():
		_request()
	if not _requests.all(func(request: ArtworkRequest) -> bool: return request.is_done()):
		return
	if not _next_background and not _next_foreground:
		_entry = null
		return
	if is_covered or _elapsed < XMB_THEME.game_artwork_delay or modulate.a > 0.0:
		return
	_entry = null
	_is_shown = true
	_set_artwork(_next_background, _next_foreground)
	_next_background = null
	_next_foreground = null
	if _foreground:
		foreground_changed.emit(true)
	_fade_to(1.0)


func _request() -> void:
	if _entry.request_background.is_valid():
		_requests.append(_entry.request_background.call(func(texture: Texture2D) -> void: _next_background = texture))
	if _entry.request_foreground.is_valid():
		_requests.append(_entry.request_foreground.call(func(texture: Texture2D) -> void: _next_foreground = texture))


func _cancel_requests() -> void:
	for request in _requests:
		request.cancel()
	_requests.clear()


func _deselect() -> void:
	_cancel_requests()
	_key = ""
	_entry = null
	_next_background = null
	_next_foreground = null
	if _is_shown and _foreground:
		foreground_changed.emit(false)
	_is_shown = false


func _set_artwork(background: Texture2D, foreground: Texture2D) -> void:
	if background == _background and foreground == _foreground:
		return
	_background = background
	_foreground = foreground
	queue_redraw()


# Every fade takes the same time, even if it does not start at the end of the previous one
func _fade_to(opacity: float) -> void:
	if modulate.a == opacity:
		_motion.jump(self, OPACITY, opacity)
	else:
		_motion.ramp(self, OPACITY, opacity, 0.0, XMB_THEME.game_artwork_fade_duration)
	_is_first_frame = true
	set_process(true)
