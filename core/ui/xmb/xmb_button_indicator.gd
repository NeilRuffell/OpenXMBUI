extends Control
class_name XmbButtonIndicator

## A button symbol with a label
##
## The minimum size of the control follows its content. [XmbButtonHints] shows one
## or more of these. This only informs the user and does not handle any input.

const XMB_THEME := preload("res://core/ui/xmb/xmb_theme.tres")

@export var button := XmbButtonGlyph.Type.CROSS:
	set(value):
		button = value
		_update()
## Translation key or text of the label
@export var text := "":
	set(value):
		text = value
		_update()
## Text between the symbol and the label
@export var separator := "":
	set(value):
		separator = value
		_update()
@export var glyph_style := XmbButtonGlyph.Style.PLAIN:
	set(value):
		glyph_style = value
		_update()
## Distance between the symbol and the text
@export var gap := 4.0:
	set(value):
		gap = value
		_update()
## Indicators that are not enabled are dimmed
@export var is_enabled := true:
	set(value):
		is_enabled = value
		_update()

var _glyph := XmbButtonGlyph.new()
var _label := XmbText.new()


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_label.style = XmbText.Style.INDICATOR
	_label.shadow = XMB_THEME.menu_shadow_strength
	add_child(_glyph)
	add_child(_label)
	_update()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_update()


func _get_minimum_size() -> Vector2:
	var glyph_size := _glyph.get_minimum_size()
	return Vector2(glyph_size.x + gap + _label.get_text_width(), maxf(glyph_size.y, XMB_THEME.indicator_size))


func _update() -> void:
	_glyph.button = button
	_glyph.style = glyph_style
	_glyph.glyph_size = XMB_THEME.glyph_size
	_label.text = separator + tr(text)
	modulate.a = 1.0 if is_enabled else XMB_THEME.indicator_disabled_opacity
	var height := _get_minimum_size().y
	_glyph.size = _glyph.get_minimum_size()
	_glyph.position.y = (height - _glyph.size.y) / 2.0
	_label.position = Vector2(_glyph.size.x + gap, height / 2.0 + XMB_THEME.indicator_baseline)
	update_minimum_size()
