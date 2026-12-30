extends Node2D
class_name XmbMenuItem

## An entry in a column of the XMB
##
## [XmbMenuView] animates the properties of this node.

const XMB_THEME := preload("res://core/ui/xmb/xmb_theme.tres")

# The icon appears if the artwork takes longer than this
const ARTWORK_TIME := 0.25

## Position of the entry in its list
var index := 0
## Position of the centre of the icon on the reference canvas
var place := Vector2.ZERO:
	set(value):
		place = value
		position = XmbTheme.to_canvas(place)
## Whether this is the focused item. Only this one has a glow and a subtitle.
var is_focused := false:
	set(value):
		if value and not is_focused:
			_glow_time = 0.0
		is_focused = value
		set_process(value)
		_update()
## Whether the title of the focused item glows
var is_glowing := true:
	set(value):
		is_glowing = value
		_update()
## Whether an image replaces the texts of the item
var is_title_replaced := false:
	set(value):
		if value == is_title_replaced:
			return
		is_title_replaced = value
		_update()
## How much the item looks focused, from 0 to 1
var focus := 0.0:
	set(value):
		focus = value
		_update()
var icon_scale := 1.0:
	set(value):
		icon_scale = value
		_update()
var icon_opacity := 1.0:
	set(value):
		icon_opacity = value
		_update()
var text_opacity := 1.0:
	set(value):
		text_opacity = value
		_update()
## Distance of the texts from their usual place
var title_shift := 0.0:
	set(value):
		title_shift = value
		_place_texts()

## How far the list has appeared, from 0 to 1. Subtitles appear later than the rest.
var reveal := 1.0:
	set(value):
		reveal = value
		modulate.a = value
		_update()

var _in_submenu := false
var _hides_unfocused_title := false
# Left edge of the texts
var _text_left := 0.0
var _glow_time := 0.0
var _artwork_request: ArtworkRequest

@onready var _icon := $Icon as XmbIcon
@onready var _artwork := $Artwork as XmbArtwork
@onready var _title := $Title as XmbText
@onready var _value := $Value as XmbText
@onready var _subtitles: Array[XmbText] = [$Subtitle, $Subtitle2]


func _ready() -> void:
	set_process(is_focused)


func _exit_tree() -> void:
	if _artwork_request:
		_artwork_request.cancel()


func _process(delta: float) -> void:
	# Changes to hidden items would still cause frames to be drawn
	if XMB_THEME.glow_period <= 0.0 or not _title.is_visible_in_tree():
		return
	_glow_time = fposmod(_glow_time + delta, XMB_THEME.glow_period)
	_title.glow = _get_glow()


## Show the given entry. The item must be inside the scene tree.
func setup(entry: XmbEntry, in_submenu: bool) -> void:
	_in_submenu = in_submenu
	_hides_unfocused_title = entry.hides_unfocused_title
	_icon.icon = entry.icon
	_icon.badge = entry.badge
	_request_artwork(entry)

	var left := XMB_THEME.submenu_title_offset if in_submenu else XMB_THEME.item_title_offset
	_title.text = entry.title
	_text_left = left
	_value.text = entry.value
	entry.value_changed.connect(_on_value_changed.bind(entry))
	_value.position = XmbTheme.to_canvas(Vector2(
		XMB_THEME.submenu_value_position - XMB_THEME.focus_position.x, XMB_THEME.submenu_value_baseline))

	var style := XmbText.Style.DESCRIPTION if in_submenu else XmbText.Style.SUBTITLE
	var font_size := XMB_THEME.description_size if in_submenu else XMB_THEME.subtitle_size
	var baseline := XMB_THEME.submenu_description_baseline if in_submenu else XMB_THEME.item_subtitle_baseline
	var width := XMB_THEME.item_text_right - XMB_THEME.focus_position.x - left
	var lines := _wrap(entry.subtitle, font_size, width)
	for i in mini(lines.size(), _subtitles.size()):
		var subtitle := _subtitles[i]
		subtitle.style = style
		subtitle.text = lines[i]
		subtitle.position = XmbTheme.to_canvas(Vector2(left, baseline - i * XMB_THEME.item_subtitle_pitch))
	_place_texts()
	_update()


func _request_artwork(entry: XmbEntry) -> void:
	if not entry.request_artwork.is_valid():
		return
	_artwork_request = entry.request_artwork.call(_show_artwork) as ArtworkRequest
	if _artwork_request.is_done():
		return
	# Artwork is usually available after a few frames, so the icon would only flash
	_icon.hide()
	get_tree().create_timer(ARTWORK_TIME).timeout.connect(_show_icon)


func _show_icon() -> void:
	_icon.visible = not _artwork.texture


func _show_artwork(texture: Texture2D, emblem: Texture2D) -> void:
	_artwork.texture = texture
	_artwork.emblem = emblem
	_show_icon()


func _place_texts() -> void:
	_title.position = XmbTheme.to_canvas(Vector2(_text_left + title_shift, XMB_THEME.item_title_baseline))
	for subtitle in _subtitles:
		subtitle.position.x = _text_left + title_shift


func _on_value_changed(entry: XmbEntry) -> void:
	_value.text = entry.value


func _wrap(text: String, font_size: int, width: float) -> PackedStringArray:
	var lines := PackedStringArray()
	if text.is_empty():
		return lines
	var font := XMB_THEME.font if XMB_THEME.font else ThemeDB.fallback_font
	var paragraph := TextParagraph.new()
	paragraph.width = width
	paragraph.add_string(text, font, font_size)
	for i in paragraph.get_line_count():
		var line_range := paragraph.get_line_range(i)
		lines.append(text.substr(line_range.x, line_range.y - line_range.x).strip_edges())
	return lines


func _update() -> void:
	var size := XMB_THEME.submenu_icon_size if _in_submenu else XMB_THEME.item_icon_size
	var focused_scale := XMB_THEME.submenu_icon_focused_scale if _in_submenu else XMB_THEME.item_focused_scale
	_icon.cell_size = size * icon_scale * lerpf(1.0, focused_scale, focus)
	_artwork.scale = Vector2.ONE * _icon.cell_size / XMB_THEME.item_icon_size
	_artwork.modulate.a = icon_opacity * lerpf(XMB_THEME.item_icon_opacity, 1.0, focus)
	_icon.modulate = Color(Color.WHITE * XMB_THEME.item_icon_brightness, icon_opacity * lerpf(XMB_THEME.item_icon_opacity, 1.0, focus))

	_title.glow = _get_glow()
	var focused_opacity := text_opacity * focus if is_focused and not is_title_replaced else 0.0
	var title_opacity := text_opacity * lerpf(XMB_THEME.item_title_opacity, 1.0, focus)
	if _hides_unfocused_title or is_title_replaced:
		title_opacity = focused_opacity
	_set_opacity(_title, title_opacity)
	_set_opacity(_value, title_opacity)
	for subtitle in _subtitles:
		_set_opacity(subtitle, focused_opacity * reveal)


# The glow of the focused title gets stronger and weaker at a constant rate
func _get_glow() -> float:
	if not is_focused or not is_glowing:
		return 0.0
	if XMB_THEME.glow_period <= 0.0:
		return focus
	var pulse := pingpong(_glow_time * 2.0 / XMB_THEME.glow_period, 1.0)
	return focus * lerpf(XMB_THEME.glow_minimum, 1.0, pulse)


func _set_opacity(node: XmbText, opacity: float) -> void:
	node.modulate.a = opacity
	node.visible = opacity > 0.0
