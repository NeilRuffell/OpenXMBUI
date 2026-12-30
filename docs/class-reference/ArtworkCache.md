# ArtworkCache

**Inherits:** [RefCounted](https://docs.godotengine.org/en/stable/classes/class_refcounted.html)

Loads artwork in the background and keeps the textures that were used recently
## Description

Files are read again if they were modified. Files that can not be read are remembered as well, so that they are not decoded again and again.
## Properties

| Type | Name | Default |
| ---- | ---- | ------- |
| [int](https://docs.godotengine.org/en/stable/classes/class_int.html) | [max_bytes](./#max_bytes) | 201326592 |

## Methods

| Returns | Signature |
| ------- | --------- |
| [Texture2D](https://docs.godotengine.org/en/stable/classes/class_texture2d.html) | [load_file](./#load_file)(path: [String](https://docs.godotengine.org/en/stable/classes/class_string.html), max_size: [int](https://docs.godotengine.org/en/stable/classes/class_int.html) = 0) |
| [Texture2D](https://docs.godotengine.org/en/stable/classes/class_texture2d.html) | [get_texture](./#get_texture)(key: [String](https://docs.godotengine.org/en/stable/classes/class_string.html), version: [int](https://docs.godotengine.org/en/stable/classes/class_int.html), load_texture: [Callable](https://docs.godotengine.org/en/stable/classes/class_callable.html)) |
| void | [clear](./#clear)() |
| void | [remove](./#remove)(prefix: [String](https://docs.godotengine.org/en/stable/classes/class_string.html)) |
| [Image](https://docs.godotengine.org/en/stable/classes/class_image.html) | [read_image](./#read_image)(path: [String](https://docs.godotengine.org/en/stable/classes/class_string.html), max_size: [int](https://docs.godotengine.org/en/stable/classes/class_int.html) = 0) |


------------------

## Property Descriptions

### `max_bytes`


[int](https://docs.godotengine.org/en/stable/classes/class_int.html) max_bytes = <span style="color: red;">201326592</span>


Textures that were not used for the longest time are removed above this size



------------------

## Method Descriptions

### `load_file()`


[Texture2D](https://docs.godotengine.org/en/stable/classes/class_texture2d.html) **load_file**(path: [String](https://docs.godotengine.org/en/stable/classes/class_string.html), max_size: [int](https://docs.godotengine.org/en/stable/classes/class_int.html) = 0)


Returns the image at the given path, or null if it can not be read. If a size is given, the longest side of the texture does not exceed it. SVG images are drawn at that size.
### `get_texture()`


[Texture2D](https://docs.godotengine.org/en/stable/classes/class_texture2d.html) **get_texture**(key: [String](https://docs.godotengine.org/en/stable/classes/class_string.html), version: [int](https://docs.godotengine.org/en/stable/classes/class_int.html), load_texture: [Callable](https://docs.godotengine.org/en/stable/classes/class_callable.html))


Returns the texture with the given key. The callable is only used if the texture is not in the cache or if it has another version. It can be a coroutine. If the version is zero, the callable is used again after it has returned null.
### `clear()`


void **clear**()


Remove all textures. Those that are being loaded are not saved.
### `remove()`


void **remove**(prefix: [String](https://docs.godotengine.org/en/stable/classes/class_string.html))


Remove all textures whose key begins with the given text, and stop waiting for them
### `read_image()`


[Image](https://docs.godotengine.org/en/stable/classes/class_image.html) **read_image**(path: [String](https://docs.godotengine.org/en/stable/classes/class_string.html), max_size: [int](https://docs.godotengine.org/en/stable/classes/class_int.html) = 0)


Returns the image at the given path, or null if it can not be read. This blocks, so it should not be used while the user navigates. If a size is given, the longest side does not exceed it.
