extends Control
class_name XmbButtonHints

## Shows what the controller buttons do in the current context
##
## Any screen can add this scene and describe its buttons:
## [codeblock]
## hints.show_hints([
##     XmbButtonHint.create(XmbButtonGlyph.Type.CROSS, "Enter"),
##     XmbButtonHint.create(XmbButtonGlyph.Type.CIRCLE, "Back"),
## ])
## hints.clear()
## [/codeblock]
## Every call replaces the previous hints. The size of the control follows its
## content, and [member pivot] decides which point of it stays in place. This does not
## handle input, so the screen has to make sure that the hints are correct.

const XMB_THEME := preload("res://core/ui/xmb/xmb_theme.tres")

## Whether the hints are inside a box
@export var has_panel := false
@export var glyph_style := XmbButtonGlyph.Style.PLAIN
## Text between a symbol and its label
@export var separator := ""
## Distance between a symbol and its label
@export var gap := 4.0
## Smallest distance between two hints
@export var spacing := 32.0
## Smallest distance between the left edges of two hints
@export var pitch := 0.0
## Point of the control that stays at [member anchor_point]. (0, 0) is the upper left
## corner and (1, 1) the lower right one.
@export var pivot := Vector2(0.0, 0.5)
## Position relative to the parent, in Godot coordinates
@export var anchor_point := Vector2.ZERO:
	set(value):
		anchor_point = value
		_place()
## Seconds until the hints appear
@export var delay := 0.0
## Seconds until the hints disappear again. They stay if this is 0.
@export var duration := 0.0

var _tween: Tween

@onready var _panel := $Panel as ColorRect
@onready var _indicators := $Indicators as Control


func _ready() -> void:
	hide()
	modulate.a = 0.0


func _notification(what: int) -> void:
	# The indicators update their labels first
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_arrange.call_deferred()


## Replace the hints. Previous hints fade out before the new ones appear. Hints that
## do not have a delay are replaced immediately.
func show_hints(hints: Array[XmbButtonHint]) -> void:
	if hints.is_empty():
		clear()
		return
	_restart_tween()
	if delay <= 0.0:
		_set_hints(hints)
		modulate.a = 1.0
		return
	var fade_time := _fade_out()
	_tween.tween_interval(maxf(delay - fade_time, 0.0))
	_tween.tween_callback(_set_hints.bind(hints))
	_tween.tween_property(self, "modulate:a", 1.0, XMB_THEME.indicator_fade_duration)
	if duration <= 0.0:
		return
	_tween.tween_interval(duration)
	_tween.tween_property(self, "modulate:a", 0.0, XMB_THEME.indicator_fade_duration)
	_tween.tween_callback(hide)


## Remove the hints
func clear() -> void:
	if not visible and not _tween:
		return
	_restart_tween()
	_fade_out()
	_tween.tween_callback(hide)


func _restart_tween() -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	# A tween without steps is an error
	_tween.tween_interval(0.0)


# Returns the time that this takes
func _fade_out() -> float:
	if not visible:
		return 0.0
	var time := modulate.a * XMB_THEME.indicator_fade_duration
	_tween.tween_property(self, "modulate:a", 0.0, time)
	return time


func _set_hints(hints: Array[XmbButtonHint]) -> void:
	for indicator in _indicators.get_children():
		indicator.free()
	for hint in hints:
		var indicator := XmbButtonIndicator.new()
		indicator.button = hint.button
		indicator.text = hint.text
		indicator.is_enabled = hint.is_enabled
		indicator.separator = separator
		indicator.glyph_style = glyph_style
		indicator.gap = gap
		_indicators.add_child(indicator)
	_arrange()
	show()


# Put the indicators next to each other and fit the box around them
func _arrange() -> void:
	var margin := XMB_THEME.indicator_panel_margin if has_panel else Vector2.ZERO
	var start := margin.x
	var end := start
	var height := 0.0
	for indicator: XmbButtonIndicator in _indicators.get_children():
		indicator.size = indicator.get_minimum_size()
		indicator.position = Vector2(start, margin.y)
		end = start + indicator.size.x
		height = maxf(height, indicator.size.y)
		start = maxf(start + pitch, end + spacing)
	size = Vector2(end + margin.x, height + margin.y * 2.0).round()
	_place()
	_update_panel()


func _place() -> void:
	position = anchor_point - size * pivot


func _update_panel() -> void:
	_panel.visible = has_panel
	if not has_panel:
		return
	var shadow := XMB_THEME.indicator_panel_shadow
	_panel.position = Vector2.ONE * -shadow
	_panel.size = size + Vector2.ONE * shadow * 2.0
	var panel_material := _panel.material as ShaderMaterial
	panel_material.set_shader_parameter("size", _panel.size)
	panel_material.set_shader_parameter("margin", shadow)
	panel_material.set_shader_parameter("corner_radius", XMB_THEME.indicator_panel_corner_radius)
	panel_material.set_shader_parameter("fill", XMB_THEME.indicator_panel_fill)
	panel_material.set_shader_parameter("edge_light", XMB_THEME.indicator_panel_edge_light)
	panel_material.set_shader_parameter("shadow_opacity", XMB_THEME.indicator_panel_shadow_opacity)
