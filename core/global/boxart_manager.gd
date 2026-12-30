@icon("res://assets/icons/image.svg")
extends Resource
class_name BoxArtManager

## Fetch and manage artwork from registered [BoxArtProvider] nodes
## 
## The BoxArtManager is responsible for managing any number of [BoxArtProvider]
## nodes and providing a unified way to fetch box art from multiple sources to 
## any systems that might need them. New box art sources can be created in the 
## core code base or in plugins by implementing/extending the [BoxArtProvider]
## class and adding them to the scene.[br][br]
## 
## With registered box art providers, other systems can request box art from the 
## BoxArtManager, and it will use all available sources to return the best 
## artwork:
##     [codeblock]
##     const BoxArtManager := preload("res://core/global/boxart_manager.tres")
##     ...
##     var boxart := BoxArtManager.get_boxart(library_item, BoxArtProvider.LAYOUT.LOGO)
##     [/codeblock]
##
## Views that have to stay responsive use [method request_artwork] instead. It also finds
## artwork that is provided by a [Library], and keeps artwork that was used recently.

const settings_manager := preload("res://core/global/settings_manager.tres")

## Fields required to be set by [BoxArtProvider] implementations
const REQUIRED_FIELDS: Array = ["provider_id"]

## Emitted when a boxart provider is added to the scene tree and registers
signal provider_registered(boxart: BoxArtProvider)
## Emitted when a boxart provider is removed from the scene tree
signal provider_unregistered(provider_id: String)

var logger := Log.get_logger("BoxArtManager")

# Map the layouts to different placeholders
const _placeholder_map = {
	BoxArtProvider.LAYOUT.GRID_PORTRAIT: preload("res://assets/images/placeholder-grid-portrait.png"),
	BoxArtProvider.LAYOUT.GRID_LANDSCAPE: preload("res://assets/images/placeholder-grid-landscape.png"),
	BoxArtProvider.LAYOUT.BANNER: preload("res://assets/images/placeholder-grid-banner.png"),
	BoxArtProvider.LAYOUT.LOGO: preload("res://assets/images/empty-grid-logo.png")
}

# Dictionary of registered boxart providers
var _providers: Dictionary = {}
var _providers_by_priority: Array = []
var _library_manager := load("res://core/global/library_manager.tres") as LibraryManager
var _cache := ArtworkCache.new()


func _init() -> void:
	_library_manager.library_reloaded.connect(clear_artwork_cache)
	_library_manager.library_unregistered.connect(clear_artwork_cache.unbind(1))


## Find artwork for the given game without blocking. The callback receives a texture, or
## null if there is none. It is called at once if the artwork was used recently. If a size
## is given, the longest side of the texture does not exceed it. Textures that are narrower than
## the given width are skipped, unless the user has chosen the image.[br][br]
##
## The first artwork that can be loaded is used:[br]
## 1. The image that the user has chosen, see [method set_artwork_override][br]
## 2. The [BoxArtProvider] that the user has selected for this game[br]
## 3. Artwork of the [Library] that the game belongs to[br]
## 4. Other [BoxArtProvider] nodes[br]
## 5. Only for icons: the emblem of the [Library]
func request_artwork(item: LibraryItem, kind: BoxArtProvider.LAYOUT, callback: Callable, max_size := 0, min_width := 0) -> ArtworkRequest:
	var request := ArtworkRequest.new(callback)
	_find_artwork(request, item, kind, max_size, min_width)
	return request


## Use the image at the given path for a game instead of any other artwork of this kind. An
## empty path removes the choice. Artwork is found as usual while the image can not be read.
func set_artwork_override(item: LibraryItem, kind: BoxArtProvider.LAYOUT, path: String) -> void:
	if path.is_empty():
		settings_manager.erase_library_key(item, _get_override_key(kind))
		return
	settings_manager.set_library_value(item, _get_override_key(kind), path)


## Returns the path of the image that the user has chosen, or an empty string
func get_artwork_override(item: LibraryItem, kind: BoxArtProvider.LAYOUT) -> String:
	return settings_manager.get_library_value(item, _get_override_key(kind), "") as String


func _get_override_key(kind: BoxArtProvider.LAYOUT) -> String:
	return "artwork_" + (BoxArtProvider.LAYOUT.find_key(kind) as String).to_lower()


## Returns the emblem of the [Library] that the given game belongs to, or null if it has none.
## All games of a library share the same texture.
func get_emblem(item: LibraryItem) -> Texture2D:
	if not item or item.launch_items.is_empty():
		return null
	var library := _library_manager.get_library_by_id(item.launch_items[0]._provider_id)
	return library.library_icon if library else null


## Load all artwork again the next time it is requested. Modified files are noticed without
## this.
func clear_artwork_cache() -> void:
	_cache.clear()


func _find_artwork(request: ArtworkRequest, item: LibraryItem, kind: BoxArtProvider.LAYOUT, max_size: int, min_width: int) -> void:
	for load_artwork in _get_sources(item, kind, max_size, min_width):
		var texture := await load_artwork.call() as Texture2D
		if request.is_done():
			return
		if texture:
			request._finish(texture)
			return
	request._finish(null)


func _get_sources(item: LibraryItem, kind: BoxArtProvider.LAYOUT, max_size: int, min_width: int) -> Array[Callable]:
	var sources: Array[Callable] = []
	if not item:
		return sources
	sources.append(_cache.load_file.bind(get_artwork_override(item, kind), max_size))
	var selected_id := settings_manager.get_library_value(item, "boxart_provider", "") as String
	var other_sources: Array[Callable] = []
	for id: String in _providers_by_priority:
		var provider := _providers[id] as BoxArtProvider
		if not kind in provider.get_supported_layouts():
			continue
		var source := _load_from_provider.bind(id, item, kind, max_size, min_width)
		if id == selected_id:
			sources.append(source)
		else:
			other_sources.append(source)
	for launch_item in item.launch_items:
		sources.append(_load_from_library.bind(launch_item, kind, max_size, min_width))
	sources.append_array(other_sources)
	if kind == BoxArtProvider.LAYOUT.ICON:
		sources.append(get_emblem.bind(item))
	return sources


func _load_from_provider(id: String, item: LibraryItem, kind: BoxArtProvider.LAYOUT, max_size: int, min_width: int) -> Texture2D:
	var provider := _providers.get(id) as BoxArtProvider
	if not provider:
		return null
	var path := provider.get_artwork_path(item, kind)
	var texture: Texture2D
	if path.is_empty():
		var key := "%s%s\n%d" % [_get_cache_prefix(id), item._id, kind]
		texture = await _cache.get_texture(key, 0, provider.get_boxart.bind(item, kind))
	else:
		texture = await _cache.load_file(path, max_size)
	return texture if _providers.get(id) == provider and _is_wide_enough(texture, min_width) else null


func _load_from_library(launch_item: LibraryLaunchItem, kind: BoxArtProvider.LAYOUT, max_size: int, min_width: int) -> Texture2D:
	var library := _library_manager.get_library_by_id(launch_item._provider_id)
	var paths := library.get_artwork_paths(launch_item, kind) if library else PackedStringArray()
	for path in paths:
		var texture := await _cache.load_file(path, max_size)
		if not _library_manager.has_library(launch_item._provider_id):
			return null
		if _is_wide_enough(texture, min_width):
			return texture
	return null


func _is_wide_enough(texture: Texture2D, min_width: int) -> bool:
	return texture and texture.get_width() >= min_width


func _get_cache_prefix(provider_id: String) -> String:
	return "provider\n%s\n" % provider_id


## Returns the boxart of the given kind for the given library item. 
func get_boxart(item: LibraryItem, kind: BoxArtProvider.LAYOUT) -> Texture2D:
	return await _get_boxart_sync(item, kind)


func _get_boxart_sync(item: LibraryItem, kind: BoxArtProvider.LAYOUT) -> Texture2D:
	if not item:
		return null

	var override := await _cache.load_file(get_artwork_override(item, kind))
	if override:
		return override

	if _providers.is_empty():
		logger.error("No box art providers were found!")
		return null

	# Check to see if the given library item has a provider set
	var provider_id := settings_manager.get_library_value(item, "boxart_provider", "") as String
	if provider_id != "" and provider_id in _providers:
		var provider: BoxArtProvider = _providers[provider_id]
		var texture: Texture2D = await provider.get_boxart(item, kind)
		return texture
	
	# Try each provider in order of priority
	for id in _providers_by_priority:
		logger.debug("Trying to load boxart for {0} using provider: {1}".format([item.name, id]))
		var provider: BoxArtProvider = _providers[id]
		if not kind in provider.get_supported_layouts():
			continue
		var texture: Texture2D = await provider.get_boxart(item, kind)
		if texture == null:
			continue
		return texture
	return null


## Returns the boxart of the given kind for the given library item. If one is not
## found, a placeholder texture will be returned
func get_boxart_or_placeholder(item: LibraryItem, kind: BoxArtProvider.LAYOUT) -> Texture2D:
	var boxart: Texture2D = await get_boxart(item, kind)
	if boxart == null:
		return get_placeholder(kind)
	return boxart


## Returns a boxart placeholder for the given layout, or null if there is none
func get_placeholder(kind:  BoxArtProvider.LAYOUT) -> Texture2D:
	return _placeholder_map.get(kind)


## Returns the given boxart implementation by id
func get_provider_by_id(id: String) -> BoxArtProvider:
	return _providers[id]


## Returns a list of all registered boxart providers
func get_providers() -> Array:
	return _providers.values()


## Returns a list of all registered boxart provider ids
func get_provider_ids() -> Array:
	return _providers.keys()


## Registers the given boxart provider with the boxart manager.
func register_provider(provider: BoxArtProvider) -> void:
	if not _is_valid_provider(provider):
		logger.error("Invalid boxart provider defined! Ensure you have all required properties set: " + ",".join(REQUIRED_FIELDS))
		return
	if provider.provider_id in _providers:
		logger.debug("Provider already registered: " + provider.provider_id)
		return
	_providers[provider.provider_id] = provider
	_providers_by_priority.push_back(provider.provider_id)
	logger.info("Registered boxart provider: " + provider.provider_id)
	provider_registered.emit(provider)


## Unregisters the given boxart provider
func unregister_provider(provider: BoxArtProvider) -> void:
	if not provider.provider_id in _providers:
		logger.warn("BoxArt provider already unregistered")
		return
	_providers.erase(provider.provider_id)
	_providers_by_priority.erase(provider.provider_id)
	_cache.remove(_get_cache_prefix(provider.provider_id))
	logger.info("Unregistered boxart provider: " + provider.provider_id)
	provider_unregistered.emit(provider.provider_id)


# Validates the given provider and returns true if it has the required properties
# set.
func _is_valid_provider(provider: BoxArtProvider) -> bool:
	for field in REQUIRED_FIELDS:
		var data = provider.get(field)
		if data == "":
			return false
	return true
