# BoxArtManager

**Inherits:** [Resource](https://docs.godotengine.org/en/stable/classes/class_resource.html)

Fetch and manage artwork from registered [BoxArtProvider](../BoxArtProvider) nodes
## Description

The BoxArtManager is responsible for managing any number of [BoxArtProvider](../BoxArtProvider) nodes and providing a unified way to fetch box art from multiple sources to any systems that might need them. New box art sources can be created in the core code base or in plugins by implementing/extending the [BoxArtProvider](../BoxArtProvider) class and adding them to the scene.
With registered box art providers, other systems can request box art from the BoxArtManager, and it will use all available sources to return the best artwork:
```gdscript

    const BoxArtManager := preload("res://core/global/boxart_manager.tres")
    ...
    var boxart := BoxArtManager.get_boxart(library_item, BoxArtProvider.LAYOUT.LOGO)

```


Views that have to stay responsive use [method request_artwork](https://docs.godotengine.org/en/stable/classes/class_method request_artwork.html) instead. It also finds artwork that is provided by a [Library](../Library), and keeps artwork that was used recently.
## Properties

| Type | Name | Default |
| ---- | ---- | ------- |
| [CustomLogger](../CustomLogger) | [logger](./#logger) | <unknown> |

## Methods

| Returns | Signature |
| ------- | --------- |
| [ArtworkRequest](../ArtworkRequest) | [request_artwork](./#request_artwork)(item: [LibraryItem](../LibraryItem), kind: [int](https://docs.godotengine.org/en/stable/classes/class_int.html), callback: [Callable](https://docs.godotengine.org/en/stable/classes/class_callable.html), max_size: [int](https://docs.godotengine.org/en/stable/classes/class_int.html) = 0, min_width: [int](https://docs.godotengine.org/en/stable/classes/class_int.html) = 0) |
| void | [set_artwork_override](./#set_artwork_override)(item: [LibraryItem](../LibraryItem), kind: [int](https://docs.godotengine.org/en/stable/classes/class_int.html), path: [String](https://docs.godotengine.org/en/stable/classes/class_string.html)) |
| [String](https://docs.godotengine.org/en/stable/classes/class_string.html) | [get_artwork_override](./#get_artwork_override)(item: [LibraryItem](../LibraryItem), kind: [int](https://docs.godotengine.org/en/stable/classes/class_int.html)) |
| [Texture2D](https://docs.godotengine.org/en/stable/classes/class_texture2d.html) | [get_emblem](./#get_emblem)(item: [LibraryItem](../LibraryItem)) |
| void | [clear_artwork_cache](./#clear_artwork_cache)() |
| [Texture2D](https://docs.godotengine.org/en/stable/classes/class_texture2d.html) | [get_boxart](./#get_boxart)(item: [LibraryItem](../LibraryItem), kind: [int](https://docs.godotengine.org/en/stable/classes/class_int.html)) |
| [Texture2D](https://docs.godotengine.org/en/stable/classes/class_texture2d.html) | [get_boxart_or_placeholder](./#get_boxart_or_placeholder)(item: [LibraryItem](../LibraryItem), kind: [int](https://docs.godotengine.org/en/stable/classes/class_int.html)) |
| [Texture2D](https://docs.godotengine.org/en/stable/classes/class_texture2d.html) | [get_placeholder](./#get_placeholder)(kind: [int](https://docs.godotengine.org/en/stable/classes/class_int.html)) |
| [BoxArtProvider](../BoxArtProvider) | [get_provider_by_id](./#get_provider_by_id)(id: [String](https://docs.godotengine.org/en/stable/classes/class_string.html)) |
| [Array](https://docs.godotengine.org/en/stable/classes/class_array.html) | [get_providers](./#get_providers)() |
| [Array](https://docs.godotengine.org/en/stable/classes/class_array.html) | [get_provider_ids](./#get_provider_ids)() |
| void | [register_provider](./#register_provider)(provider: [BoxArtProvider](../BoxArtProvider)) |
| void | [unregister_provider](./#unregister_provider)(provider: [BoxArtProvider](../BoxArtProvider)) |


------------------

## Property Descriptions

### `logger`


[CustomLogger](../CustomLogger) logger


!!! note
    There is currently no description for this property. Please help us by contributing one!




------------------

## Method Descriptions

### `request_artwork()`


[ArtworkRequest](../ArtworkRequest) **request_artwork**(item: [LibraryItem](../LibraryItem), kind: [int](https://docs.godotengine.org/en/stable/classes/class_int.html), callback: [Callable](https://docs.godotengine.org/en/stable/classes/class_callable.html), max_size: [int](https://docs.godotengine.org/en/stable/classes/class_int.html) = 0, min_width: [int](https://docs.godotengine.org/en/stable/classes/class_int.html) = 0)


Find artwork for the given game without blocking. The callback receives a texture, or null if there is none. It is called at once if the artwork was used recently. If a size is given, the longest side of the texture does not exceed it. Textures that are narrower than the given width are skipped, unless the user has chosen the image.
The first artwork that can be loaded is used:
1. The image that the user has chosen, see [method set_artwork_override](https://docs.godotengine.org/en/stable/classes/class_method set_artwork_override.html)
2. The [BoxArtProvider](../BoxArtProvider) that the user has selected for this game
3. Artwork of the [Library](../Library) that the game belongs to
4. Other [BoxArtProvider](../BoxArtProvider) nodes
5. Only for icons: the emblem of the [Library](../Library)
### `set_artwork_override()`


void **set_artwork_override**(item: [LibraryItem](../LibraryItem), kind: [int](https://docs.godotengine.org/en/stable/classes/class_int.html), path: [String](https://docs.godotengine.org/en/stable/classes/class_string.html))


Use the image at the given path for a game instead of any other artwork of this kind. An empty path removes the choice. Artwork is found as usual while the image can not be read.
### `get_artwork_override()`


[String](https://docs.godotengine.org/en/stable/classes/class_string.html) **get_artwork_override**(item: [LibraryItem](../LibraryItem), kind: [int](https://docs.godotengine.org/en/stable/classes/class_int.html))


Returns the path of the image that the user has chosen, or an empty string
### `get_emblem()`


[Texture2D](https://docs.godotengine.org/en/stable/classes/class_texture2d.html) **get_emblem**(item: [LibraryItem](../LibraryItem))


Returns the emblem of the [Library](../Library) that the given game belongs to, or null if it has none. All games of a library share the same texture.
### `clear_artwork_cache()`


void **clear_artwork_cache**()


Load all artwork again the next time it is requested. Modified files are noticed without this.
### `get_boxart()`


[Texture2D](https://docs.godotengine.org/en/stable/classes/class_texture2d.html) **get_boxart**(item: [LibraryItem](../LibraryItem), kind: [int](https://docs.godotengine.org/en/stable/classes/class_int.html))


Returns the boxart of the given kind for the given library item.
### `get_boxart_or_placeholder()`


[Texture2D](https://docs.godotengine.org/en/stable/classes/class_texture2d.html) **get_boxart_or_placeholder**(item: [LibraryItem](../LibraryItem), kind: [int](https://docs.godotengine.org/en/stable/classes/class_int.html))


Returns the boxart of the given kind for the given library item. If one is not found, a placeholder texture will be returned
### `get_placeholder()`


[Texture2D](https://docs.godotengine.org/en/stable/classes/class_texture2d.html) **get_placeholder**(kind: [int](https://docs.godotengine.org/en/stable/classes/class_int.html))


Returns a boxart placeholder for the given layout, or null if there is none
### `get_provider_by_id()`


[BoxArtProvider](../BoxArtProvider) **get_provider_by_id**(id: [String](https://docs.godotengine.org/en/stable/classes/class_string.html))


Returns the given boxart implementation by id
### `get_providers()`


[Array](https://docs.godotengine.org/en/stable/classes/class_array.html) **get_providers**()


Returns a list of all registered boxart providers
### `get_provider_ids()`


[Array](https://docs.godotengine.org/en/stable/classes/class_array.html) **get_provider_ids**()


Returns a list of all registered boxart provider ids
### `register_provider()`


void **register_provider**(provider: [BoxArtProvider](../BoxArtProvider))


Registers the given boxart provider with the boxart manager.
### `unregister_provider()`


void **unregister_provider**(provider: [BoxArtProvider](../BoxArtProvider))


Unregisters the given boxart provider
