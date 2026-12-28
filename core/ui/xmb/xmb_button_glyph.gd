extends Control
class_name XmbButtonGlyph

## A symbol of a controller button, which is drawn with lines at any size
##
## The names are those of the PS3 controller and describe where a button is. The
## minimum size of the control follows [member button] and [member glyph_size].

enum Type {CROSS, CIRCLE, SQUARE, TRIANGLE, L1, R1, L2, R2, L3, R3, START, SELECT, PS, DPAD}
enum Style {
	## White lines
	PLAIN,
	## The color of the button on a dark disc
	BADGE,
}

const XMB_THEME := preload("res://core/ui/xmb/xmb_theme.tres")
const LABELS: Dictionary[Type, String] = {
	Type.L1: "L1", Type.R1: "R1", Type.L2: "L2", Type.R2: "R2", Type.L3: "L3",
	Type.R3: "R3", Type.START: "START", Type.SELECT: "SELECT", Type.PS: "PS",
}
# Width of the space next to a label relative to the size of the glyph
const LABEL_MARGIN := 0.3
const LABEL_SIZE := 0.62

@export var button := Type.CROSS:
	set(value):
		button = value
		_update()
@export var style := Style.PLAIN:
	set(value):
		style = value
		_update()
## Height of the glyph on the reference canvas
@export var glyph_size := 20.0:
	set(value):
		glyph_size = value
		_update()


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_update()


func _get_minimum_size() -> Vector2:
	return Vector2(maxf(glyph_size, _get_label_width() + glyph_size * LABEL_MARGIN * 2.0), glyph_size)


func _draw() -> void:
	var center := size / 2.0
	if style == Style.BADGE and button not in LABELS:
		draw_circle(center, glyph_size / 2.0, XMB_THEME.glyph_rim_color, true, -1.0, true)
		draw_circle(center, glyph_size / 2.0 - 1.0, XMB_THEME.glyph_disc_color, true, -1.0, true)
	if style == Style.PLAIN:
		_draw_symbol(center + XmbTheme.to_canvas(XMB_THEME.glyph_shadow_offset), Color(Color.BLACK, XMB_THEME.glyph_shadow_opacity))
	_draw_symbol(center, _get_color())


func _draw_symbol(center: Vector2, color: Color) -> void:
	# The symbols are smaller on a disc
	var radius := glyph_size * (0.32 if style == Style.BADGE else 0.42)
	var width := XMB_THEME.glyph_line_width * (glyph_size / XMB_THEME.glyph_size) * (0.85 if style == Style.BADGE else 1.0)
	match button:
		Type.CROSS:
			_draw_line(center, [Vector2(-0.9, -0.9), Vector2(0.9, 0.9)], radius, width, color)
			_draw_line(center, [Vector2(-0.9, 0.9), Vector2(0.9, -0.9)], radius, width, color)
		Type.CIRCLE:
			draw_arc(center, radius, 0.0, TAU, 48, color, width, true)
		Type.SQUARE:
			_draw_shape(center, [Vector2(-0.82, -0.82), Vector2(0.82, -0.82), Vector2(0.82, 0.82), Vector2(-0.82, 0.82)], radius, width, color)
		Type.TRIANGLE:
			_draw_shape(center, [Vector2(0.0, -1.0), Vector2(1.0, 0.72), Vector2(-1.0, 0.72)], radius, width, color)
		Type.DPAD:
			_draw_shape(center, [
				Vector2(-0.35, -1), Vector2(0.35, -1), Vector2(0.35, -0.35), Vector2(1, -0.35),
				Vector2(1, 0.35), Vector2(0.35, 0.35), Vector2(0.35, 1), Vector2(-0.35, 1),
				Vector2(-0.35, 0.35), Vector2(-1, 0.35), Vector2(-1, -0.35), Vector2(-0.35, -0.35),
			], radius, width, color)
		_:
			_draw_label(center, color, width)


# Shoulder, stick and system buttons have their name in a frame
func _draw_label(center: Vector2, color: Color, width: float) -> void:
	var half := (_get_minimum_size() - Vector2.ONE * width) / 2.0
	var frame := StyleBoxFlat.new()
	frame.draw_center = style == Style.BADGE
	frame.bg_color = XMB_THEME.glyph_disc_color
	frame.border_color = color
	frame.set_border_width_all(maxi(roundi(width * 0.6), 1))
	frame.set_corner_radius_all(roundi(glyph_size * (0.5 if button == Type.PS else 0.25)))
	draw_style_box(frame, Rect2(center - half, half * 2.0))
	var font_size := roundi(glyph_size * LABEL_SIZE)
	var baseline := center + Vector2(-_get_label_width() / 2.0, font_size * 0.37)
	draw_string(XMB_THEME.font, baseline, LABELS[button], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _draw_line(center: Vector2, points: PackedVector2Array, radius: float, width: float, color: Color) -> void:
	draw_line(center + points[0] * radius, center + points[1] * radius, color, width, true)


# Overlaps the first line, so that the first corner is closed
func _draw_shape(center: Vector2, points: PackedVector2Array, radius: float, width: float, color: Color) -> void:
	points.append(points[0])
	points.append(points[1])
	draw_polyline(Transform2D(0.0, Vector2.ONE * radius, 0.0, center) * points, color, width, true)


func _get_color() -> Color:
	if style == Style.PLAIN:
		return XMB_THEME.text_color
	match button:
		Type.CROSS:
			return XMB_THEME.glyph_cross_color
		Type.CIRCLE:
			return XMB_THEME.glyph_circle_color
		Type.SQUARE:
			return XMB_THEME.glyph_square_color
		Type.TRIANGLE:
			return XMB_THEME.glyph_triangle_color
	return XMB_THEME.text_color


func _get_label_width() -> float:
	if button not in LABELS:
		return 0.0
	return XMB_THEME.font.get_string_size(LABELS[button], HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(glyph_size * LABEL_SIZE)).x


func _update() -> void:
	update_minimum_size()
	queue_redraw()
