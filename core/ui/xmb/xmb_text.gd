extends Node2D
class_name XmbText

## A single line of text. The origin of the node is on the baseline.

enum Style {TITLE, CATEGORY, SUBTITLE, DESCRIPTION, VALUE, CLOCK, MENU, INDICATOR}

const XMB_THEME := preload("res://core/ui/xmb/xmb_theme.tres")
const MEASURE_SCALE := 16
const BLUR_SAMPLES := 96
# Smooths the steps between the samples
const BLUR_OUTLINE := 12
const GOLDEN_ANGLE := 2.399963

@export var text := "":
	set(value):
		text = value
		queue_redraw()
@export var style := Style.TITLE:
	set(value):
		style = value
		queue_redraw()
## Which part of the text is at the origin of the node
@export var alignment := HORIZONTAL_ALIGNMENT_LEFT:
	set(value):
		alignment = value
		queue_redraw()
## Strength of the shadow, if it is stronger than that of the theme
@export var shadow := 0.0:
	set(value):
		shadow = value
		queue_redraw()
## Strength of the glow of focused text, from 0 to 1
@export var glow := 0.0:
	set(value):
		glow = value
		_update_glow()


# Draws the glow. It only has to be redrawn if the text changes, not its strength.
var _glow_layer: Node2D


## Returns the width of the text on the reference canvas
func get_text_width() -> float:
	# Font rounds widths up to whole units, so measure a larger size
	var size := _get_font_size() * MEASURE_SCALE
	return XMB_THEME.font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x / MEASURE_SCALE


## Remove letters from the end of the text until it is not wider than the given width
func shorten(width: float) -> void:
	var remaining := text
	while get_text_width() > width and not remaining.is_empty():
		remaining = remaining.left(-1)
		text = remaining.strip_edges() + "…"


func _draw() -> void:
	var start := _get_start()
	var shadow_start := start + XmbTheme.to_canvas(XMB_THEME.shadow_offset)
	_draw_blurred(self, shadow_start, Color.BLACK, XMB_THEME.shadow_blur, maxf(XMB_THEME.shadow_strength, shadow))
	draw_string(XMB_THEME.font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, _get_font_size(), XMB_THEME.text_color)
	if _glow_layer:
		_glow_layer.queue_redraw()


func _draw_glow() -> void:
	_draw_blurred(_glow_layer, _get_start(), XMB_THEME.text_color, XMB_THEME.glow_radius, XMB_THEME.glow_strength)


func _update_glow() -> void:
	if not _glow_layer and glow <= 0.0:
		return
	if not _glow_layer:
		_glow_layer = Node2D.new()
		_glow_layer.show_behind_parent = true
		_glow_layer.draw.connect(_draw_glow)
		add_child(_glow_layer, false, Node.INTERNAL_MODE_BACK)
	_glow_layer.visible = glow > 0.0
	_glow_layer.modulate.a = glow


func _get_start() -> Vector2:
	var start := Vector2.ZERO
	if alignment == HORIZONTAL_ALIGNMENT_CENTER:
		start.x = -get_text_width() / 2.0
	if alignment == HORIZONTAL_ALIGNMENT_RIGHT:
		start.x = -get_text_width()
	return start


## Draw thick text many times with a low opacity, spread in a normal distribution
func _draw_blurred(canvas: CanvasItem, start: Vector2, color: Color, deviation: float, strength: float) -> void:
	if strength <= 0.0:
		return
	color.a = 1.0 - exp(-strength / BLUR_SAMPLES)
	for i: int in range(BLUR_SAMPLES):
		var distance := deviation * sqrt(-2.0 * log((i + 0.5) / BLUR_SAMPLES))
		var offset := Vector2.from_angle(i * GOLDEN_ANGLE) * distance
		canvas.draw_string_outline(XMB_THEME.font, start + offset, text, HORIZONTAL_ALIGNMENT_LEFT, -1, _get_font_size(), BLUR_OUTLINE, color)


func _get_font_size() -> int:
	match style:
		Style.CATEGORY:
			return XMB_THEME.category_size
		Style.SUBTITLE:
			return XMB_THEME.subtitle_size
		Style.DESCRIPTION:
			return XMB_THEME.description_size
		Style.VALUE:
			return XMB_THEME.value_size
		Style.CLOCK:
			return XMB_THEME.clock_size
		Style.MENU:
			return XMB_THEME.menu_size
		Style.INDICATOR:
			return XMB_THEME.indicator_size
	return XMB_THEME.title_size
