@icon("res://assets/icons/trello.svg")
extends Resource
class_name LibraryManager

## Unified interface to manage games from multiple sources
##
## The LibraryManager is responsible for managing any number of [Library] providers 
## and offers a unified interface to manage games from multiple sources. New game 
## library sources can be created in the core code base or in plugins by 
## implementing/extending the [Library] class and registering the provider 
## with the library manager.[br][br]
##
## With registered library providers, other systems can request library items 
## from the LibraryManager, and it will use all available sources to return a 
## unified library item:
##
##     [codeblock]
##     const LibraryManager := preload("res://core/global/library_manager.tres")
##     ...
##     # Return a dictionary of all installed games from every library provider
##     var installed_games := LibraryManager.get_installed()
##     [/codeblock]
##
## Games in the LibraryManager are stored as [LibraryItem] resources, which contains 
## information about each game. Each [LibraryItem] has a list of 
## [LibraryLaunchItems] which contains the data for how to launch that game 
## through a specific Library provider.[br][br]
##
## Games are identified by their provider and the ID that the provider uses for them, see
## [method LibraryLaunchItem.get_stable_id]. Several games can have the same name.

const REQUIRED_FIELDS: Array = ["library_id"]

## Emitted when a new [Library] has been registered with the [LibraryManager]
signal library_registered(library: Library)
## Emitted when a [Library] unregisters with the [LibraryManager]
signal library_unregistered(library_id: String)
## Emitted when 'reload_library()' is called
signal library_reloaded()
## Emitted when a [Library] has finished loading
signal library_loaded(library_id: String)
## Emitted when a new [LibraryItem] is added to the library
signal library_item_added(item: LibraryItem)
## Emitted when a [LibraryItem] is removed from the library
signal library_item_removed(item: LibraryItem)
## Emitted when a [LibraryItem] is hidden from the library
signal library_item_hidden(item: LibraryItem)
## Emitted when a [LibraryItem] is unhidden from the library
signal library_item_unhidden(item: LibraryItem)
## Emitted when a [LibraryLaunchItem] is added to a [LibraryItem]
signal library_launch_item_added(item: LibraryLaunchItem)
## Emitted when a [LibraryLaunchItem] is removed from a [LibraryItem]
signal library_launch_item_removed(item: LibraryLaunchItem)

var settings_manager := load("res://core/global/settings_manager.tres") as SettingsManager

# Dictionary of registered library providers
# The dictionary is in the form of:
#   {
#     "library-id": <Library>
#   }
var _libraries: Dictionary = {}
# Mapping of all available apps from all library providers
# The dictionary is in the form of:
#   {
#     "provider:game-id": <LibraryItem>
#   }
var _available_apps: Dictionary = {}
var logger := Log.get_logger("LibraryManager", Log.LEVEL.INFO)


## Returns library items based on the given modifiers. A modifier is a [Callable]
## that takes an array of [LibraryItem] objects and returns an array of those 
## items that may be sorted or filtered out.[br][br]
##
##     [codeblock]
##     const LibraryManager := preload("res://core/global/library_manager.tres")
##     ...
##     var filter := func(apps: Array[LibraryItem]) -> Array[LibraryItem]:
##         return apps.filter(func(item: LibraryItem): not item.is_installed())
##     
##     # Return non-installed games
##     var not_installed := LibraryManager.get_library_items([filter])
##     [/codeblock]
##
func get_library_items(modifiers: Array[Callable] = [sort_by_name]) -> Array[LibraryItem]:
	var available_apps := get_available()
	var sorted: Array[LibraryItem] = []
	sorted.assign(available_apps.values())

	for modify in modifiers:
		sorted = modify.call(sorted)

	return sorted


## Sorts the given array of apps by name
func sort_by_name(apps: Array[LibraryItem]) -> Array[LibraryItem]:
	var sorter := func(a: LibraryItem, b: LibraryItem): return b.name > a.name
	var sorted := apps.duplicate()
	sorted.sort_custom(sorter)

	return sorted


## Filters the given array of apps by installed status
func filter_installed(apps: Array[LibraryItem]) -> Array[LibraryItem]:
	var filter := func(item: LibraryItem): return item.is_installed()
	return apps.filter(filter)


## Filter the given array of apps by library provider
func filter_by_library(apps: Array[LibraryItem], library_id: String) -> Array[LibraryItem]:
	var filter := func(item: LibraryItem): return item.has_launch_item(library_id)
	return apps.filter(filter)


## Filters the given array of apps by hidden
func filter_by_hidden(apps: Array[LibraryItem]) -> Array[LibraryItem]:
	var filter := func(item: LibraryItem): return item.is_hidden
	return apps.filter(filter)


## Returns a dictionary of all available apps by their ID
func get_available() -> Dictionary:
	return _available_apps.duplicate()


## Loads all library items from each provider and sorts them. This can take
## a while, so should be called asyncronously
func reload_library() -> void:
	for library in get_libraries():
		load_library(library.library_id)

	library_reloaded.emit()


## Add the given library launch item to the list of available apps. This replaces the launch
## item with the same ID if there is one.
func add_library_launch_item(library_id: String, item: LibraryLaunchItem) -> void:
	if not has_library(library_id):
		logger.warn("Unable to add library launch item. Library is not registered: " + library_id)
		return

	# Create a new library item if one does not exist.
	item._provider_id = library_id
	var library_item := get_app(item.get_library_item_id())
	var is_new := library_item == null
	if is_new:
		library_item = LibraryItem.new_from_launch_item(item)
		_available_apps[library_item._id] = library_item
		_update_hidden(library_item)
	item = library_item.set_launch_item(item)

	# Send signals to inform about library item
	if is_new:
		library_item_added.emit(library_item)
		library_item.added_to_library.emit()
		logger.debug("New library item added: " + library_item.name)
	library_launch_item_added.emit(item)
	item.added_to_library.emit()


func _update_hidden(library_item: LibraryItem) -> void:
	var is_hidden := settings_manager.get_library_value(library_item, "hidden", false) as bool
	if is_hidden == library_item.is_hidden:
		return
	library_item.is_hidden = is_hidden
	if not is_hidden:
		library_item_unhidden.emit(library_item)


## Remove the launch item with the given name from the list of available apps. Use
## [method remove_launch_item] if the provider can have several games with this name.
func remove_library_launch_item(library_id: String, name: String) -> void:
	var apps := filter_by_library(get_apps_by_name(name), library_id)
	if apps.size() != 1:
		logger.warn("Unable to remove {0}. {1} has {2} items with this name.".format([name, library_id, apps.size()]))
		return
	remove_launch_item(library_id, apps[0].get_launch_item(library_id))


## Remove the given launch item from the list of available apps
func remove_launch_item(library_id: String, item: LibraryLaunchItem) -> void:
	item._provider_id = library_id
	var app := get_app(item.get_library_item_id())
	var launch_item := app.remove_launch_item(item) if app else null
	if not launch_item:
		logger.warn("Unable to remove {0}. Item does not exist in library.".format([item.get_stable_id()]))
		return
	library_launch_item_removed.emit(launch_item)
	launch_item.removed_from_library.emit()

	# Remove the library item if no launch items exist for it anymore
	if app.launch_items.is_empty():
		_available_apps.erase(app._id)
		library_item_removed.emit(app)
		app.removed_from_library.emit()


## Loads the launch items from the given library
func load_library(library_id: String) -> void:
	logger.debug("Loading library from provider:", library_id)
	var library := get_library_by_id(library_id)
	if not library:
		logger.warn("Unable to load library. Library is not registered: " + library_id)
		return
	var items: Array = await library.get_library_launch_items()
	# The library may have been removed in the meantime
	if get_library_by_id(library_id) != library:
		return
	var ids := {}
	for i in items:
		var item: LibraryLaunchItem = i
		item._provider_id = library_id
		var id := item.get_stable_id()
		if id in ids:
			logger.warn("Ignoring {0}, because {1} is used by several items".format([item.name, id]))
			continue
		ids[id] = true
		add_library_launch_item.call_deferred(library_id, item)
	_finish_loading.call_deferred(library_id)


func _finish_loading(library_id: String) -> void:
	# Another game with the same name changes which old settings can be used
	for item: LibraryItem in _available_apps.values():
		_update_hidden(item)
	library_loaded.emit(library_id)


## Returns true if an app with the given name exists in the library.
func has_app(name: String) -> bool:
	return not get_apps_by_name(name).is_empty()


## Returns the library item with the given ID, or null if it does not exist
func get_app(id: String) -> LibraryItem:
	return _available_apps.get(id) as LibraryItem


## Returns all library items with the given name
func get_apps_by_name(name: String) -> Array[LibraryItem]:
	var apps := get_library_items([])
	return apps.filter(func(item: LibraryItem) -> bool: return item.name == name)


## Returns the library item with the given name. If there are several, this returns the one
## that was added first. Use [method get_app] if the ID is known.
func get_app_by_name(name: String) -> LibraryItem:
	var apps := get_apps_by_name(name)
	if apps.is_empty():
		logger.warn("App with name {0} not found".format([name]))
		return null
	return apps[0]


## Returns true if no other game has the given name, ignoring case. Data that was saved by
## name can only be used in this case. If a library ID is given, only its games count.
func is_name_unique(id: String, name: String, library_id: String = "") -> bool:
	var lower_name := name.to_lower()
	for item: LibraryItem in _available_apps.values():
		if item._id == id or item.name.to_lower() != lower_name:
			continue
		if library_id.is_empty() or item.has_launch_item(library_id):
			return false
	return true


## Returns true if the library with the given id is registered
func has_library(id: String) -> bool:
	return id in _libraries


## Returns the given library implementation by id
func get_library_by_id(id: String) -> Library:
	if not id in _libraries:
		return null
	return _libraries[id]


## Returns a list of all registered libraries
func get_libraries() -> Array[Library]:
	var libraries: Array[Library] = []
	libraries.assign(_libraries.values())
	logger.debug("Got libraries: " + str(libraries))

	return libraries


## Registers the given library with the library manager.
func register_library(library: Library) -> void:
	if not _is_valid_library(library):
		logger.error("Invalid library defined! Ensure you have all required properties set: " + ",".join(REQUIRED_FIELDS))
		return
	# Set library properties
	_libraries[library.library_id] = library
	
	# Connect to library signals
	var on_launch_item_added := func(launch_item: LibraryLaunchItem):
		add_library_launch_item(library.library_id, launch_item)
	library.launch_item_added.connect(on_launch_item_added)
	var on_launch_item_removed := func(launch_item: LibraryLaunchItem):
		remove_launch_item(library.library_id, launch_item)
	library.launch_item_removed.connect(on_launch_item_removed)
	
	# Load the library
	load_library(library.library_id)
		
	logger.info("Registered library: " + library.library_id)
	library_registered.emit(library)


## Unregisters the given library with the library manager
func unregister_library(library: Library) -> void:
	if not library.library_id in _libraries:
		logger.warn("Library is already unregistered")
		return
	
	# Find all library/launch items this library is a provider for and remove them
	var filters: Array[Callable] = [filter_by_library.bind(library.library_id)]
	var apps := get_library_items(filters)
	for app in apps:
		for launch_item: LibraryLaunchItem in app.launch_items.duplicate():
			if launch_item._provider_id == library.library_id:
				remove_launch_item(library.library_id, launch_item)

	# Disconnect from library signals
	for connection in library.launch_item_added.get_connections():
		var method := connection["callable"] as Callable
		library.launch_item_added.disconnect(method)
	for connection in library.launch_item_removed.get_connections():
		var method := connection["callable"] as Callable
		library.launch_item_removed.disconnect(method)

	# Remove the library from the library registry
	_libraries.erase(library.library_id)
	logger.info("Unregistered library: " + library.library_id)
	library_unregistered.emit(library.library_id)


# Validates the given library and returns true if it has the required properties
# set.
func _is_valid_library(library: Library) -> bool:
	for field in REQUIRED_FIELDS:
		var data = library.get(field)
		if data == "":
			return false
	return true
