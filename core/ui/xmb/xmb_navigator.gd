extends RefCounted
class_name XmbNavigator

## Keeps track of what is selected in the XMB
##
## This contains no presentation. Views listen to the signals and read the state.

## Emitted when the entries were replaced
signal reset
signal category_changed(from: int, to: int)
## Emitted when another entry of the current list was focused
signal item_changed(from: int, to: int)
signal submenu_opened
signal submenu_closed

var categories: Array[XmbEntry] = []
var category_index := 0
# The focused index in the list of every entry that was visited
var _indices: Dictionary[XmbEntry, int] = {}
# The entries whose children are open. The first is the current category.
var _path: Array[XmbEntry] = []


func set_categories(entries: Array[XmbEntry], index: int) -> void:
	categories = entries
	category_index = clampi(index, 0, entries.size() - 1)
	_indices.clear()
	_path = [categories[category_index]]
	reset.emit()


## Replace the children of the given entry. This closes its submenus. The focus stays
## on the child with the same key, see [method XmbEntry.get_key].
func set_children(entry: XmbEntry, children: Array[XmbEntry]) -> void:
	var focused := entry.children[get_entry_index(entry)].get_key() if not entry.children.is_empty() else ""
	entry.children = children
	_indices.erase(entry)
	_set_focused_key(entry, focused)
	var depth := _path.find(entry)
	if depth < 0:
		return
	_path.resize(depth + 1)
	reset.emit()


## Number of open submenus
func get_depth() -> int:
	return _path.size() - 1


## Returns the entry whose children are listed at the given depth
func get_parent_entry(depth: int = get_depth()) -> XmbEntry:
	return _path[depth]


## Returns the focused index at the given depth
func get_index(depth: int = get_depth()) -> int:
	return get_entry_index(_path[depth])


## Returns the focused index in the list of the given entry
func get_entry_index(entry: XmbEntry) -> int:
	var index := _indices.get(entry, entry.default_index) as int
	return clampi(index, 0, maxi(entry.children.size() - 1, 0))


## Returns the focused entry, or null if the list is empty
func get_focused() -> XmbEntry:
	var entries := get_parent_entry().children
	return entries[get_index()] if not entries.is_empty() else null


## Select another category. Does nothing while a submenu is open.
func move_category(direction: int) -> void:
	var to := category_index + direction
	if get_depth() > 0 or to < 0 or to >= categories.size():
		return
	var from := category_index
	category_index = to
	_path = [categories[to]]
	category_changed.emit(from, to)


## Close all submenus and focus the item with the given key in a category
func focus_item(index: int, key: String) -> void:
	category_index = index
	_path = [categories[index]]
	_set_focused_key(categories[index], key)
	reset.emit()


func _set_focused_key(entry: XmbEntry, key: String) -> void:
	for i in entry.children.size():
		if entry.children[i].get_key() == key:
			_indices[entry] = i
			return


## Focus another entry of the current list
func move_item(direction: int) -> void:
	var from := get_index()
	var to := from + direction
	if to < 0 or to >= get_parent_entry().children.size():
		return
	_indices[get_parent_entry()] = to
	item_changed.emit(from, to)


## Open the submenu of the focused entry, or run its action
func confirm() -> void:
	var entry := get_focused()
	if not entry:
		return
	if not entry.children.is_empty() or not entry.empty_text.is_empty():
		_path.append(entry)
		submenu_opened.emit()
		return
	if entry.action.is_valid():
		entry.action.call()


## Close the current submenu. Returns false if none is open.
func back() -> bool:
	if get_depth() == 0:
		return false
	_path.pop_back()
	submenu_closed.emit()
	return true
