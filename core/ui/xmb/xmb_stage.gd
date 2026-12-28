extends Control
class_name XmbStage

## Places its children on the reference canvas of the XMB
##
## The origin of the stage is the screen centre and one unit is one unit of the
## reference canvas at every resolution. Screens with another aspect ratio than
## the canvas show more of it, and nothing is stretched.

signal top_offset_changed(offset: float)

const XMB_THEME := preload("res://core/ui/xmb/xmb_theme.tres")

## Height that is visible above the reference canvas. Add this to the height of
## elements that follow the top edge of the screen.
var top_offset := 0.0

var _previous_size: Vector2i


func _enter_tree() -> void:
	var window := get_window()
	_previous_size = window.content_scale_size
	window.content_scale_size = XMB_THEME.reference_size
	get_viewport().size_changed.connect(_update)
	_update()


func _exit_tree() -> void:
	get_viewport().size_changed.disconnect(_update)
	get_window().content_scale_size = _previous_size


func _update() -> void:
	var visible_size := get_viewport_rect().size
	position = visible_size / 2.0
	var offset := (visible_size.y - XMB_THEME.reference_size.y) / 2.0
	if is_equal_approx(offset, top_offset):
		return
	top_offset = offset
	top_offset_changed.emit(top_offset)
