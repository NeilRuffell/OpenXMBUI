extends Node2D
class_name XmbMenuColumn

## The visible part of a list in the XMB. The children are its [XmbMenuItem] nodes.

const XMB_THEME := preload("res://core/ui/xmb/xmb_theme.tres")

var entries: Array[XmbEntry] = []
## How far the list has appeared, from 0 to 1
var reveal := 1.0:
	set(value):
		reveal = value
		for item in get_items():
			item.reveal = value
		if _label:
			_label.modulate.a = XMB_THEME.item_title_opacity * value

# Shown instead of items if the list is empty
var _label: XmbText


func get_items() -> Array[XmbMenuItem]:
	var items: Array[XmbMenuItem] = []
	for child in get_children():
		if child is XmbMenuItem:
			items.append(child)
	return items


## Show the given text at a reference position
func set_empty_text(text: String, place: Vector2) -> void:
	_label = XmbText.new()
	_label.text = text
	_label.position = XmbTheme.to_canvas(place)
	_label.modulate.a = XMB_THEME.item_title_opacity * reveal
	add_child(_label)
