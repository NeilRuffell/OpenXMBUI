extends Node2D
class_name XmbOptionsMenu

## A menu with options for the focused item, which slides in from the right edge
## of the screen. The origin of the menu is the screen centre.

## Emitted when the user has left the menu. It may still be moving off the screen.
signal closed
## Emitted when an animation starts or ends
signal moving_changed(is_moving: bool)

const XMB_THEME := preload("res://core/ui/xmb/xmb_theme.tres")

## Whether the menu receives input
var is_open := false

var _navigator := XmbNavigator.new()
var _motion := XmbMotion.new()
var _get_entries: Callable

@onready var _shade := $Shade as ColorRect
@onready var _panel := $Panel as Node2D
@onready var _title := $Panel/Title as XmbText
@onready var _rows := $Panel/Rows as Node2D


func _ready() -> void:
	hide()
	set_process(false)
	_shade.color.a = XMB_THEME.options_dim
	($Panel/Fill as ColorRect).color = XMB_THEME.options_panel_color
	($Panel/Edge as ColorRect).color = XMB_THEME.options_edge_color
	_title.position = XmbTheme.to_canvas(Vector2(XMB_THEME.options_margin, XMB_THEME.options_title_position))
	for changed: Signal in [_navigator.reset, _navigator.submenu_opened, _navigator.submenu_closed]:
		changed.connect(_create_rows)
	_navigator.item_changed.connect(_update_focus.unbind(2))


func _process(delta: float) -> void:
	_motion.advance(delta)
	if _motion.is_active():
		return
	set_process(false)
	visible = is_open
	moving_changed.emit(false)


## Show the options of the given entry
func open(entry: XmbEntry) -> void:
	_get_entries = entry.get_options
	_navigator.set_categories([_create_root(entry.title)], 0)
	if not visible:
		_panel.position.x = _get_right_edge()
		_shade.modulate.a = 0.0
	is_open = true
	show()
	_move()


func close() -> void:
	if not is_open:
		return
	is_open = false
	_move()
	closed.emit()


## Return to the first page and show the current values
func refresh() -> void:
	var title := _navigator.get_parent_entry(0).title
	var index := _navigator.get_index(0)
	var root := _create_root(title)
	root.default_index = index
	_navigator.set_categories([root], 0)


func move_selection(direction: int) -> void:
	_navigator.move_item(direction)


func confirm() -> void:
	_navigator.confirm()


## Return to the previous page, or close the menu if this is the first one
func back() -> void:
	if not _navigator.back():
		close()


func _create_root(title: String) -> XmbEntry:
	return XmbEntry.create(title, &"", "", _get_entries.call())


func _get_right_edge() -> float:
	return get_viewport_rect().size.x / 2.0


func _move() -> void:
	var edge := _get_right_edge()
	_motion.follow(_panel, "position:x", edge - XMB_THEME.options_width if is_open else edge)
	_motion.follow(_shade, "modulate:a", 1.0 if is_open else 0.0)
	set_process(true)
	moving_changed.emit(true)


func _create_rows() -> void:
	for row in _rows.get_children():
		row.free()
	var parent := _navigator.get_parent_entry()
	_set_text(_title, parent.title)
	var height := XMB_THEME.options_top
	for entry in parent.children:
		var row := Node2D.new()
		row.position = XmbTheme.to_canvas(Vector2(XMB_THEME.options_margin, height))
		_rows.add_child(row)
		_add_text(row, entry.title, XmbText.Style.TITLE)
		if not entry.subtitle.is_empty():
			var subtitle := _add_text(row, entry.subtitle, XmbText.Style.DESCRIPTION)
			subtitle.position.y = XMB_THEME.item_subtitle_pitch + XMB_THEME.description_size / 2.0
		if not entry.value.is_empty():
			var value := _add_text(row, entry.value, XmbText.Style.VALUE)
			value.alignment = HORIZONTAL_ALIGNMENT_RIGHT
			value.position.x = XMB_THEME.options_width - XMB_THEME.options_margin * 2.0
		height -= XMB_THEME.options_pitch if entry.subtitle.is_empty() else XMB_THEME.options_information_pitch
	_update_focus()


func _add_text(row: Node2D, text: String, style: XmbText.Style) -> XmbText:
	var node := XmbText.new()
	node.style = style
	row.add_child(node)
	_set_text(node, text)
	return node


# Shorten the text until it fits into the menu
func _set_text(node: XmbText, text: String) -> void:
	var width := XMB_THEME.options_width - XMB_THEME.options_margin * 2.0
	node.text = text
	while node.get_text_width() > width and not text.is_empty():
		text = text.left(-1)
		node.text = text.strip_edges() + "…"


func _update_focus() -> void:
	for i in _rows.get_child_count():
		var is_focused := i == _navigator.get_index()
		var row := _rows.get_child(i) as Node2D
		row.modulate.a = 1.0 if is_focused else XMB_THEME.item_title_opacity
		(row.get_child(0) as XmbText).glow = 1.0 if is_focused else 0.0
