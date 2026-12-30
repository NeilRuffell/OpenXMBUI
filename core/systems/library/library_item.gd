@icon("res://assets/icons/package.svg")
extends Resource
class_name LibraryItem

## LibraryItem is a high-level structure that contains data about a game.
##
## A LibraryItem is a single installation of a game. Games with the same name from different
## providers are separate items, unless the providers combine them with
## [member LibraryLaunchItem.library_item_id]. It contains an array of [LibraryLaunchItem]
## resources that can tell us how to launch a game.

## Is emitted when the [LibraryManager] adds this item to the library
signal added_to_library
## Is emitted when the [LibraryManager] removes this item from the library
signal removed_from_library
## Emitted when a user has updated the boxart for this library item
signal boxart_updated
## Emitted when the [InstallManager] has installed this library item
signal installed(launch_item: LibraryLaunchItem)
## Emitted when the [InstallManager] has uninstalled this library item
signal uninstalled(launch_item: LibraryLaunchItem)
## Emitted when the [InstallManager] has updated this library item
signal upgraded(launch_item: LibraryLaunchItem)
## Emitted when this library item is hidden from the library
signal hidden
## Emitted when this library item is unhidden from the library
signal unhidden

## The unique ID of the library item, which does not depend on its name
@export var _id: String
## Name of the game
@export var name: String
## An array of [LibraryLaunchItem] resources that this game supports
@export var launch_items: Array[LibraryLaunchItem] = []
## An array of tags associated with this game
@export var tags: PackedStringArray
## An array of categories the game belongs to
@export var categories: PackedStringArray
## Whether or not this library item should be hidden in the library
var is_hidden: bool:
	set(_is_hidden):
		is_hidden = _is_hidden
		if is_hidden:
			hidden.emit()
		else:
			unhidden.emit()


## Creates a new library item from the given library launch item
static func new_from_launch_item(launch_item: LibraryLaunchItem) -> LibraryItem:
	var item: LibraryItem = LibraryItem.new()
	item._id = launch_item.get_library_item_id()
	item.name = launch_item.name
	item.tags = launch_item.tags
	item.categories = launch_item.categories
	return item

## Returns the library launch item for the given provider. Returns null if the 
## given provider doesn't manage this game.
func get_launch_item(provider_id: String) -> LibraryLaunchItem:
	for i in launch_items:
		var launch_item: LibraryLaunchItem = i
		if launch_item._provider_id == provider_id:
			return launch_item
	return null


## Add the given launch item, or replace the one with the same ID. Returns the item that is
## used, which is the existing one if nothing has changed.
func set_launch_item(launch_item: LibraryLaunchItem) -> LibraryLaunchItem:
	var index := _find_launch_item(launch_item)
	if index >= 0 and launch_items[index].to_dict() == launch_item.to_dict():
		return launch_items[index]
	if index < 0:
		launch_items.append(launch_item)
	else:
		launch_items[index] = launch_item
	name = launch_items[0].name
	tags = launch_items[0].tags
	categories = launch_items[0].categories
	return launch_item


## Remove the launch item with the same ID as the given one. Returns the removed item, or
## null if there is none.
func remove_launch_item(launch_item: LibraryLaunchItem) -> LibraryLaunchItem:
	var index := _find_launch_item(launch_item)
	return launch_items.pop_at(index) if index >= 0 else null


func _find_launch_item(launch_item: LibraryLaunchItem) -> int:
	var id := launch_item.get_stable_id()
	return launch_items.find_custom(func(item: LibraryLaunchItem) -> bool: return item.get_stable_id() == id)


## Returns true if the [LibraryItem] has a [LibraryLaunchItem] from the given provider
func has_launch_item(provider_id: String) -> bool:
	return get_launch_item(provider_id) != null


## Removes the [LibraryLaunchItem] associated with the given launch provider.
func erase_launch_item(provider_id: String) -> void:
	var to_erase: Array[LibraryLaunchItem] = []
	for launch_item in launch_items:
		if launch_item._provider_id == provider_id:
			to_erase.append(launch_item)
	
	for item in to_erase:
		launch_items.erase(item)


## Returns true if at least one library provider has this item installed.
func is_installed() -> bool:
	for i in launch_items:
		var launch_item: LibraryLaunchItem = i
		if launch_item.installed:
			return true
	return false


func _to_string() -> String:
	var fields := {"name": self.name}
	return "<LibraryItem: {name}>".format(fields)
