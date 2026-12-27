extends Node2D
class_name XmbOptionsPage

## A list of an [XmbOptionsMenu]
##
## The origin of the page is on the left edge of its panel, at the height of the
## screen centre.

const XMB_THEME := preload("res://core/ui/xmb/xmb_theme.tres")

## Height of the baseline of the first entry
var first_baseline := 0.0

var _entries: Array[XmbEntry] = []
var _back_arrow_baseline := 0.0
var _has_back_arrow := false
var _is_parent := false

@onready var _fill := $Fill as TextureRect
@onready var _rows := $Rows as Node2D


func _ready() -> void:
	_fill.texture = XMB_THEME.options_panel_fill
	_fill.size.x = XMB_THEME.options_width


## Show the given entries. The first one is on the given baseline.
func setup(entries: Array[XmbEntry], baseline: float) -> void:
	_entries = entries
	first_baseline = baseline
	for i in entries.size():
		var row := XmbText.new()
		row.style = XmbText.Style.MENU
		row.shadow = XMB_THEME.menu_shadow_strength
		row.text = entries[i].title
		row.position = XmbTheme.to_canvas(Vector2(XMB_THEME.options_margin, get_baseline(i)))
		_rows.add_child(row)


## Show an arrow to the previous page on the given baseline
func add_back_arrow(baseline: float) -> void:
	_has_back_arrow = true
	_back_arrow_baseline = baseline


## Returns the height of the baseline of the entry with the given index
func get_baseline(index: int) -> float:
	return first_baseline - index * XMB_THEME.options_pitch


## Highlight an entry. The entries of a parent page are not highlighted, because the
## focus is on the page of the focused entry.
func set_focus(index: int, is_parent: bool) -> void:
	_is_parent = is_parent
	for i in _rows.get_child_count():
		var row := _rows.get_child(i) as XmbText
		var is_focused := i == index
		row.glow = 1.0 if is_focused and not is_parent else 0.0
		row.modulate.a = XMB_THEME.options_text_opacity
		if is_focused and not is_parent:
			row.modulate.a = 1.0
		elif is_parent and not is_focused:
			row.modulate.a = XMB_THEME.options_sibling_opacity
	queue_redraw()


func _draw() -> void:
	if _has_back_arrow and not _is_parent:
		_draw_arrow(XMB_THEME.options_back_arrow_position + Vector2(0, _back_arrow_baseline), -1.0)
	if _is_parent:
		return
	for i in _entries.size():
		if not _entries[i].children.is_empty():
			_draw_arrow(XMB_THEME.options_arrow_position + Vector2(0, get_baseline(i)), 1.0)


# The tip of the arrow is brighter than its base
func _draw_arrow(place: Vector2, direction: float) -> void:
	var center := XmbTheme.to_canvas(place)
	var half := XMB_THEME.options_arrow_size / 2.0
	var points := PackedVector2Array([
		center + Vector2(half.x * direction, 0), center + Vector2(-half.x * direction, -half.y), center + Vector2(-half.x * direction, half.y),
	])
	var base := Color(XMB_THEME.text_color, 0.0)
	draw_polygon(points, [XMB_THEME.text_color, base, base])
