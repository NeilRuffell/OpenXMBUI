extends Node2D
class_name XmbMenuView

## Shows the categories, items and submenus of an [XmbNavigator]
##
## Every change calculates the final position of all elements from the state of
## the navigator and moves them there from wherever they are, so animations can
## be interrupted at any time. The origin of the view is the screen centre.

## Emitted when the first animation starts or the last one ends
signal moving_changed(is_moving: bool)

const XMB_THEME := preload("res://core/ui/xmb/xmb_theme.tres")
const ITEM_SCENE := preload("res://core/ui/xmb/xmb_menu_item.tscn")
# Only this many items exist on each side of the focused one. Five of them fit on
# the screen, and the others leave room for the scroll animation.
const ITEM_BUFFER := 9
# Lists that fade out are removed below this opacity
const MIN_OPACITY := 0.01

## Number of open lists of the options menu. The interface recedes behind them.
var options_depth := 0:
	set(value):
		if value == options_depth:
			return
		options_depth = value
		_motion.follow(self, "position:x", -XMB_THEME.options_background_shift if value > 1 else 0.0)
		_motion.follow(self, "modulate:a", XMB_THEME.options_background_opacity if value > 1 else 1.0)
		_layout()

## Whether an image replaces the title of the focused item
var is_title_replaced := false:
	set(value):
		if value == is_title_replaced:
			return
		is_title_replaced = value
		_layout()

var _navigator: XmbNavigator
# The column of every open list. The first belongs to the current category.
var _columns: Array[XmbMenuColumn] = []
# The columns of other categories that are fading out
var _leaving: Dictionary[int, XmbMenuColumn] = {}
var _motion := XmbMotion.new()
var _is_first_frame := false

@onready var _categories := $Categories as Node2D
@onready var _labels := $Labels as Node2D
@onready var _column_container := $Columns as Node2D
@onready var _arrow := $BackArrow as XmbIcon


func _ready() -> void:
	set_process(false)
	_arrow.position = XmbTheme.to_canvas(XMB_THEME.submenu_arrow_position)
	_arrow.cell_size = XMB_THEME.submenu_arrow_size


func _process(delta: float) -> void:
	# The time before the input does not belong to the motion
	if _is_first_frame:
		var refresh_rate := DisplayServer.screen_get_refresh_rate()
		delta = minf(delta, 1.0 / (refresh_rate if refresh_rate > 0.0 else 60.0))
	_is_first_frame = false
	_motion.advance(delta)
	for category: int in _leaving.keys():
		if _leaving[category].modulate.a < MIN_OPACITY:
			_leaving[category].free()
			_leaving.erase(category)
	if _motion.is_active():
		return
	set_process(false)
	moving_changed.emit(false)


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
	for column: XmbMenuColumn in _leaving.values():
		column.free()
	_leaving.clear()
	_motion.finish()


func _rebuild() -> void:
	snap()
	for container: Node2D in [_categories, _labels, _column_container]:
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
		_add_column(depth)
	_layout()
	snap()


func _on_category_changed(from: int, to: int) -> void:
	var column := _columns.pop_back() as XmbMenuColumn
	_leaving[from] = column
	var returning := _leaving.get(to) as XmbMenuColumn
	_leaving.erase(to)
	if returning and is_same(returning.entries, _navigator.get_parent_entry().children):
		_columns.append(returning)
		_layout()
		return
	if returning:
		returning.free()

	# The list of a category moves together with its icon
	column = _add_column(0)
	var icon := _categories.get_child(to) as XmbIcon
	column.position.x = icon.position.x - XMB_THEME.focus_position.x
	column.modulate.a = 0.0
	_layout()


func _on_item_changed(_from: int, _to: int) -> void:
	_layout()


func _on_submenu_opened() -> void:
	var column := _add_column(_navigator.get_depth())
	column.reveal = 0.0
	_motion.ramp(column, "reveal", 1.0, XMB_THEME.submenu_reveal_delay, XMB_THEME.submenu_reveal_duration)
	_layout()


func _on_submenu_closed() -> void:
	var column := _columns.pop_back() as XmbMenuColumn
	column.free()
	_layout()


# Create the column of the given depth with all items in their places
func _add_column(depth: int) -> XmbMenuColumn:
	var column := XmbMenuColumn.new()
	column.entries = _navigator.get_parent_entry(depth).children
	_column_container.add_child(column)
	_columns.append(column)
	_add_empty_text(column, depth)
	_layout_items(depth)
	return column


func _add_empty_text(column: XmbMenuColumn, depth: int) -> void:
	if not column.entries.is_empty():
		return
	var offset := XMB_THEME.submenu_title_offset if depth > 0 else XMB_THEME.item_title_offset
	var place := XMB_THEME.focus_position + Vector2(offset, XMB_THEME.item_title_baseline)
	column.set_empty_text(_navigator.get_parent_entry(depth).empty_text, place)


# Let everything move to where it belongs
func _layout() -> void:
	_layout_categories()
	for depth in _columns.size():
		_layout_items(depth)
		_motion.follow(_columns[depth], "modulate:a", 1.0 if _navigator.get_depth() - depth < 2 else 0.0)
	_motion.follow(_columns[0], "position:x", 0.0)
	for category in _leaving:
		var distance := _get_category_position(category).x - XMB_THEME.focus_position.x
		_motion.follow(_leaving[category], "position:x", distance)
		_motion.follow(_leaving[category], "modulate:a", 0.0)
	_motion.jump(_arrow, "modulate:a", 1.0 if _navigator.get_depth() > 0 else 0.0)
	if is_processing() or not _motion.is_active():
		return
	_is_first_frame = true
	set_process(true)
	moving_changed.emit(true)


# Returns the reference position of a category. The height is that of the focused item.
func _get_category_position(index: int) -> Vector2:
	var offset := index - _navigator.category_index
	var place := XMB_THEME.focus_position
	place.x += offset * XMB_THEME.category_pitch
	if options_depth == 0:
		place.x += signi(offset) * XMB_THEME.category_selected_gap
	if _navigator.get_depth() > 0:
		place.x -= XMB_THEME.submenu_shift if offset == 0 else XMB_THEME.submenu_category_shift
	return place


func _layout_categories() -> void:
	var in_submenu := _navigator.get_depth() > 0
	for i in _categories.get_child_count():
		var selected := i == _navigator.category_index
		var icon := _categories.get_child(i) as XmbIcon
		var label := _labels.get_child(i) as XmbText
		var place := _get_category_position(i)
		var label_place := place + Vector2(0, XMB_THEME.category_label_baseline)
		place.y += XMB_THEME.category_selected_height if selected else XMB_THEME.category_height
		var cell_size := XMB_THEME.category_icon_size * (XMB_THEME.category_selected_scale if selected else 1.0)
		var opacity := 0.0 if in_submenu else XMB_THEME.category_opacity
		if options_depth > 0:
			opacity *= XMB_THEME.options_category_opacity
		_motion.follow(icon, "position", XmbTheme.to_canvas(place))
		_motion.follow(icon, "cell_size", cell_size)
		_motion.follow(icon, "modulate:a", 1.0 if selected else opacity)
		_motion.follow(label, "position", XmbTheme.to_canvas(label_place))
		_motion.follow(label, "modulate:a", 1.0 if selected and not in_submenu and options_depth == 0 else 0.0)


# Create and remove items at the ends of a list and let the others move
func _layout_items(depth: int) -> void:
	var column := _columns[depth]
	if column.entries.is_empty():
		return
	var focused := _navigator.get_index(depth)
	var missing := range(maxi(focused - ITEM_BUFFER, 0), mini(focused + ITEM_BUFFER + 1, column.entries.size()))
	for item in column.get_items():
		if item.index not in missing:
			item.free()
			continue
		missing.erase(item.index)
		_layout_item(item, depth, _motion.follow)
	for index: int in missing:
		var item := ITEM_SCENE.instantiate() as XmbMenuItem
		item.index = index
		column.add_child(item)
		item.setup(column.entries[index], depth > 0)
		item.reveal = column.reveal
		_layout_item(item, depth, _motion.jump)


# Change the properties of an item with the given method of the motion
func _layout_item(item: XmbMenuItem, depth: int, change: Callable) -> void:
	var level := _navigator.get_depth() - depth
	var offset := item.index - _navigator.get_index(depth)
	var is_focused := offset == 0
	var icon_opacity := 1.0
	if level > 0:
		icon_opacity = XMB_THEME.submenu_parent_opacity if is_focused else XMB_THEME.submenu_sibling_opacity
	item.is_focused = is_focused
	item.is_glowing = options_depth == 0
	item.is_title_replaced = is_title_replaced and is_focused and level == 0
	change.call(item, ^"place", _get_place(offset, depth, level))
	change.call(item, ^"focus", 1.0 if is_focused else 0.0)
	change.call(item, ^"icon_opacity", icon_opacity)
	if level == 0 and options_depth > 0:
		_layout_item_behind_options(item, change)
		return
	change.call(item, ^"title_shift", 0.0)
	change.call(item, ^"icon_scale", XMB_THEME.submenu_sibling_scale if level > 0 and not is_focused else 1.0)

	# Titles disappear at once when a submenu opens and return shortly after it closes
	if level > 0:
		_motion.jump(item, "text_opacity", 0.0)
		return
	var delay := XMB_THEME.submenu_title_delay if is_focused else XMB_THEME.submenu_sibling_title_delay
	_motion.follow(item, "text_opacity", 1.0, delay)


# Only the focused item keeps its title, and its icon gets larger
func _layout_item_behind_options(item: XmbMenuItem, change: Callable) -> void:
	change.call(item, ^"title_shift", XMB_THEME.options_title_shift if item.is_focused else 0.0)
	change.call(item, ^"icon_scale", XMB_THEME.options_focused_scale if item.is_focused else 1.0)
	change.call(item, ^"icon_opacity", 1.0 if item.is_focused else XMB_THEME.options_item_opacity)
	change.call(item, ^"text_opacity", XMB_THEME.item_title_opacity if item.is_focused else 0.0)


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
