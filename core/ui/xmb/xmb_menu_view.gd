extends Node2D
class_name XmbMenuView

## Shows the categories, items and submenus of an [XmbNavigator]
##
## Every change calculates the final position of all elements from the state of
## the navigator and moves them there from wherever they are, so animations can
## be interrupted at any time. The origin of the view is the screen centre.

const XMB_THEME := preload("res://core/ui/xmb/xmb_theme.tres")
const ITEM_SCENE := preload("res://core/ui/xmb/xmb_menu_item.tscn")
# Only this many items exist on each side of the focused one. Seven of them fit on
# the screen, and the others leave room for the scroll animation.
const ITEM_BUFFER := 12

var _navigator: XmbNavigator
# The column of every open list. The first belongs to the current category.
var _columns: Array[Node2D] = []
var _tween: Tween

@onready var _categories := $Categories as Node2D
@onready var _labels := $Labels as Node2D
@onready var _column_container := $Columns as Node2D
@onready var _arrow := $BackArrow as XmbIcon


func _ready() -> void:
	_arrow.position = XmbTheme.to_canvas(XMB_THEME.submenu_arrow_position)
	_arrow.cell_size = XMB_THEME.submenu_arrow_size


## Show the state of the given navigator and follow its changes. Can be called
## once, when the view is inside the scene tree.
func bind(navigator: XmbNavigator) -> void:
	_navigator = navigator
	navigator.reset.connect(_rebuild)
	navigator.category_changed.connect(_on_category_changed)
	navigator.item_changed.connect(_on_item_changed)
	navigator.submenu_opened.connect(_on_submenu_opened)
	navigator.submenu_closed.connect(_on_submenu_closed)
	if not navigator.categories.is_empty():
		_rebuild()


## Finish all animations immediately
func snap() -> void:
	_layout(0.0)
	for column in _column_container.get_children():
		if column not in _columns:
			column.free()


func _rebuild() -> void:
	for container: Node2D in [_categories, _labels]:
		for child in container.get_children():
			child.free()
	_columns.clear()
	for category in _navigator.categories:
		var icon := XmbIcon.new()
		icon.icon = category.icon
		icon.badge = category.badge
		_categories.add_child(icon)
		var label := XmbText.new()
		label.style = XmbText.Style.CATEGORY
		label.alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.text = category.title
		_labels.add_child(label)
	for depth in _navigator.get_depth() + 1:
		_add_column(depth, 0.0)
	snap()


func _on_category_changed(from: int, to: int) -> void:
	var distance := signi(to - from) * (XMB_THEME.category_pitch + XMB_THEME.category_selected_gap)
	_remove_column(-distance, XMB_THEME.category_duration)
	_add_column(0, distance)
	_layout(XMB_THEME.category_duration)


func _on_item_changed(_from: int, _to: int) -> void:
	_layout(XMB_THEME.item_duration)


func _on_submenu_opened() -> void:
	_add_column(_navigator.get_depth(), XMB_THEME.submenu_shift)
	_layout(XMB_THEME.submenu_duration)


func _on_submenu_closed() -> void:
	_remove_column(XMB_THEME.submenu_shift, XMB_THEME.submenu_duration)
	_layout(XMB_THEME.submenu_duration)


# Create the column of the given depth. It fades in from the given distance.
func _add_column(depth: int, distance: float) -> void:
	var column := Node2D.new()
	_column_container.add_child(column)
	_columns.append(column)
	_add_empty_text(column, depth)
	_stop()
	_layout_column(depth)
	column.position.x = distance
	column.modulate.a = 0.0


func _add_empty_text(column: Node2D, depth: int) -> void:
	var parent := _navigator.get_parent_entry(depth)
	if not parent.children.is_empty():
		return
	var offset := XMB_THEME.submenu_title_offset if depth > 0 else XMB_THEME.item_title_offset
	var label := XmbText.new()
	label.text = parent.empty_text
	label.position = XmbTheme.to_canvas(XMB_THEME.focus_position + Vector2(offset, XMB_THEME.item_title_baseline))
	label.modulate.a = XMB_THEME.item_title_opacity
	column.add_child(label)


# Fade out the last column while it moves by the given distance
func _remove_column(distance: float, duration: float) -> void:
	var column := _columns.pop_back() as Node2D
	if not column:
		return
	var tween := column.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(column, "position:x", distance, duration)
	tween.tween_property(column, "modulate:a", 0.0, duration)
	tween.chain().tween_callback(column.queue_free)


func _stop() -> void:
	if _tween:
		_tween.kill()
	_tween = null


# Move everything to where it belongs
func _layout(duration: float) -> void:
	_stop()
	if duration > 0.0:
		_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_tween.tween_interval(duration)
	_layout_categories(duration)
	for depth in _columns.size():
		_layout_column(depth, duration)
	_move(_arrow, "modulate:a", 1.0 if _navigator.get_depth() > 0 else 0.0, duration)


func _layout_categories(duration: float) -> void:
	var in_submenu := _navigator.get_depth() > 0
	var shift := XMB_THEME.submenu_shift if in_submenu else 0.0
	for i in _categories.get_child_count():
		var offset := i - _navigator.category_index
		var selected := offset == 0
		var icon := _categories.get_child(i) as XmbIcon
		var label := _labels.get_child(i) as XmbText
		var place := XMB_THEME.focus_position
		place.x += offset * XMB_THEME.category_pitch + signi(offset) * XMB_THEME.category_selected_gap - shift
		var label_place := place + Vector2(0, XMB_THEME.category_label_baseline)
		place.y += XMB_THEME.category_selected_height if selected else XMB_THEME.category_height
		var cell_size := XMB_THEME.category_icon_size * (XMB_THEME.category_selected_scale if selected else 1.0)
		var opacity := 0.0 if in_submenu else XMB_THEME.category_opacity
		_move(icon, "position", XmbTheme.to_canvas(place), duration)
		_move(icon, "cell_size", cell_size, duration)
		_move(icon, "modulate:a", 1.0 if selected else opacity, duration)
		_move(label, "position", XmbTheme.to_canvas(label_place), duration)
		_move(label, "modulate:a", 1.0 if selected and not in_submenu else 0.0, duration)


func _layout_column(depth: int, duration := 0.0) -> void:
	var column := _columns[depth]
	# Number of submenus that are open on top of this column
	var level := _navigator.get_depth() - depth
	var focused := _navigator.get_index(depth)
	_move(column, "position:x", 0.0, duration)
	_move(column, "modulate:a", 1.0 if level < 2 else 0.0, duration)

	var entries := _navigator.get_parent_entry(depth).children
	if entries.is_empty():
		return
	var missing := range(maxi(focused - ITEM_BUFFER, 0), mini(focused + ITEM_BUFFER + 1, entries.size()))
	for item: XmbMenuItem in column.get_children():
		if item.index not in missing:
			item.free()
			continue
		missing.erase(item.index)
		_layout_item(item, depth, duration)
	for index: int in missing:
		var item := ITEM_SCENE.instantiate() as XmbMenuItem
		item.index = index
		column.add_child(item)
		item.setup(entries[index], depth > 0)
		_layout_item(item, depth, 0.0)


func _layout_item(item: XmbMenuItem, depth: int, duration: float) -> void:
	var level := _navigator.get_depth() - depth
	var offset := item.index - _navigator.get_index(depth)
	var is_focused := offset == 0
	var icon_opacity := 1.0
	if level > 0:
		icon_opacity = XMB_THEME.submenu_parent_opacity if is_focused else XMB_THEME.submenu_sibling_opacity
	_move(item, "place", _get_place(offset, depth, level), duration)
	_move(item, "focus", 1.0 if is_focused else 0.0, duration)
	_move(item, "text_opacity", 1.0 if level == 0 else 0.0, duration)
	_move(item, "icon_opacity", icon_opacity, duration)
	_move(item, "icon_scale", XMB_THEME.submenu_sibling_scale if level > 0 and not is_focused else 1.0, duration)


# Returns the reference position of an item that is the given number of items
# away from the focused one
func _get_place(offset: int, depth: int, level: int) -> Vector2:
	var focus := XMB_THEME.focus_position
	if offset == 0:
		return focus - Vector2(XMB_THEME.submenu_shift * level, 0)

	var x := focus.x
	var pitch := XMB_THEME.item_pitch
	var above := XMB_THEME.item_first_above
	var below := XMB_THEME.item_first_below
	if level > 0:
		x = XMB_THEME.submenu_sibling_position - XMB_THEME.submenu_shift * (level - 1)
		pitch = XMB_THEME.submenu_sibling_pitch
		above = XMB_THEME.submenu_sibling_first_above
		below = XMB_THEME.submenu_sibling_first_below
	# Only the first column has to leave room for the categories
	if depth > 0:
		above = below
	if offset < 0:
		return Vector2(x, focus.y + above - (offset + 1) * pitch)
	return Vector2(x, focus.y - below - (offset - 1) * pitch)


func _move(node: Node2D, property: NodePath, value: Variant, duration: float) -> void:
	if node.get_indexed(property) == value:
		return
	if duration <= 0.0:
		node.set_indexed(property, value)
		return
	_tween.tween_property(node, property, value, duration)
