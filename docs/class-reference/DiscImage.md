# DiscImage

**Inherits:** [RefCounted](https://docs.godotengine.org/en/stable/classes/class_refcounted.html)

Reads files inside of an ISO 9660 image without mounting it
## Methods

| Returns | Signature |
| ------- | --------- |
| [DiscImage](../DiscImage) | [open](./#open)(path: [String](https://docs.godotengine.org/en/stable/classes/class_string.html)) |
| [String](https://docs.godotengine.org/en/stable/classes/class_string.html) | [get_version](./#get_version)() |
| [bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) | [has_file](./#has_file)(path: [String](https://docs.godotengine.org/en/stable/classes/class_string.html)) |
| [PackedByteArray](https://docs.godotengine.org/en/stable/classes/class_packedbytearray.html) | [read_file](./#read_file)(path: [String](https://docs.godotengine.org/en/stable/classes/class_string.html)) |


------------------

## Method Descriptions

### `open()`


[DiscImage](../DiscImage) **open**(path: [String](https://docs.godotengine.org/en/stable/classes/class_string.html))


Returns the image at the given path, or null if it is not an image that can be read
### `get_version()`


[String](https://docs.godotengine.org/en/stable/classes/class_string.html) **get_version**()


Returns text that is different if the image was replaced or changed
### `has_file()`


[bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) **has_file**(path: [String](https://docs.godotengine.org/en/stable/classes/class_string.html))


Returns true if the image contains a file with the given path, like "PS3_GAME/PARAM.SFO"
### `read_file()`


[PackedByteArray](https://docs.godotengine.org/en/stable/classes/class_packedbytearray.html) **read_file**(path: [String](https://docs.godotengine.org/en/stable/classes/class_string.html))


Returns the content of the file, or an empty array if it can not be read
