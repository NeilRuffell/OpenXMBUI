extends Node2D
class_name XmbOptionsMenu

## A menu with options for the focused item, which appears on the right side of the
## screen. The origin of the menu is the screen centre.
##
## An option with children opens a second list, and the first one moves to the left.

## Emitted when the menu has opened or closed, or another list has opened. The depth is
## the number of open lists.
signal depth_changed(depth: int)
## Emitted when an animation starts or ends
signal moving_changed(is_moving: bool)

const XMB_THEME := preload("res://core/ui/xmb/xmb_theme.tres")
const PAGE_SCENE := preload("res://core/ui/xmb/xmb_options_page.tscn")

## Whether the menu receives input
var is_open := false

var _navigator := XmbNavigator.new()
var _motion := XmbMotion.new()
var _pages: Array[XmbOptionsPage] = []
# Pages that are fading out
var _leaving: Array[XmbOptionsPage] = []


func _ready() -> void:
	set_process(false)
	_motion.time = XMB_THEME.options_motion_time
	_navigator.submenu_opened.connect(_on_submenu_opened)
	_navigator.submenu_closed.connect(_on_submenu_closed)
	_navigator.item_changed.connect(_update_focus.unbind(2))


func _process(delta: float) -> void:
	_motion.advance(delta)
	if _motion.is_active():
		return
	for page in _leaving:
		page.queue_free()
	_leaving.clear()
	set_process(false)
	moving_changed.emit(false)


## Show the options of the given entry
func open(entry: XmbEntry) -> void:
	_remove_pages()
	_navigator.set_categories([XmbEntry.create(entry.title, &"", "", entry.get_options.call())], 0)
	is_open = true
	_add_page(XMB_THEME.options_baseline)


## Close the menu with all of its lists
func close() -> void:
	if not is_open:
		return
	is_open = false
	_remove_pages()
	_layout()


## Number of open lists
func get_depth() -> int:
	return _pages.size()


func move_selection(direction: int) -> void:
	_navigator.move_item(direction)


## Run the focused option, or open its list
func confirm() -> void:
	_navigator.confirm()


## Open the list of the focused option, if it has one
func enter() -> void:
	var focused := _navigator.get_focused()
	if focused and not focused.children.is_empty():
		_navigator.confirm()


## Return to the previous list. Returns false if this is the first one.
func back() -> bool:
	return _navigator.back()


# The selected choice of a list is next to the option that it belongs to
func _on_submenu_opened() -> void:
	var parent := _pages.back() as XmbOptionsPage
	var baseline := parent.get_baseline(_navigator.get_index(_navigator.get_depth() - 1))
	var page := _add_page(baseline + _navigator.get_index() * XMB_THEME.options_pitch)
	page.add_back_arrow(baseline)


func _on_submenu_closed() -> void:
	_leave(_pages.pop_back() as XmbOptionsPage)
	_update_focus()
	_layout()


func _add_page(first_baseline: float) -> XmbOptionsPage:
	var page := PAGE_SCENE.instantiate() as XmbOptionsPage
	add_child(page)
	page.setup(_navigator.get_parent_entry().children, first_baseline)
	page.position.x = XMB_THEME.options_left + XMB_THEME.options_enter_distance
	page.modulate.a = 0.0
	_motion.ramp(page, "modulate:a", 1.0, 0.0, XMB_THEME.options_fade_duration)
	_pages.append(page)
	_update_focus()
	_layout()
	return page


func _remove_pages() -> void:
	for page in _pages:
		_leave(page)
	_pages.clear()


func _leave(page: XmbOptionsPage) -> void:
	_leaving.append(page)
	_motion.follow(page, "position:x", page.position.x + XMB_THEME.options_enter_distance)
	_motion.ramp(page, "modulate:a", 0.0, 0.0, XMB_THEME.options_fade_duration)


func _layout() -> void:
	for i in _pages.size():
		var level := _pages.size() - 1 - i
		_motion.follow(_pages[i], "position:x", XMB_THEME.options_left - level * XMB_THEME.options_shift)
	set_process(true)
	moving_changed.emit(true)
	depth_changed.emit(_pages.size())


func _update_focus() -> void:
	for i in _pages.size():
		_pages[i].set_focus(_navigator.get_index(i), i < _pages.size() - 1)
