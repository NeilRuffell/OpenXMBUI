extends Node2D
class_name XmbMenuItem

## An entry in a column of the XMB
##
## [XmbMenuView] animates the properties of this node.

const XMB_THEME := preload("res://core/ui/xmb/xmb_theme.tres")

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
		is_focused = value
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

## How far the list has appeared, from 0 to 1. Subtitles appear later than the rest.
var reveal := 1.0:
	set(value):
		reveal = value
		modulate.a = value
		_update()

var _in_submenu := false

@onready var _icon := $Icon as XmbIcon
@onready var _title := $Title as XmbText
@onready var _value := $Value as XmbText
@onready var _subtitles: Array[XmbText] = [$Subtitle, $Subtitle2]


## Show the given entry. The item must be inside the scene tree.
func setup(entry: XmbEntry, in_submenu: bool) -> void:
	_in_submenu = in_submenu
	_icon.icon = entry.icon
	_icon.badge = entry.badge

	var left := XMB_THEME.submenu_title_offset if in_submenu else XMB_THEME.item_title_offset
	_title.text = entry.title
	_title.position = XmbTheme.to_canvas(Vector2(left, XMB_THEME.item_title_baseline))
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
	_update()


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
	_icon.modulate = Color(Color.WHITE * XMB_THEME.item_icon_brightness, icon_opacity * lerpf(XMB_THEME.item_icon_opacity, 1.0, focus))

	_title.glow = focus if is_focused else 0.0
	var title_opacity := text_opacity * lerpf(XMB_THEME.item_title_opacity, 1.0, focus)
	_set_opacity(_title, title_opacity)
	_set_opacity(_value, title_opacity)
	for subtitle in _subtitles:
		_set_opacity(subtitle, text_opacity * reveal * focus if is_focused else 0.0)


func _set_opacity(node: XmbText, opacity: float) -> void:
	node.modulate.a = opacity
	node.visible = opacity > 0.0
