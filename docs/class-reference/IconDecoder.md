# IconDecoder

**Inherits:** [RefCounted](https://docs.godotengine.org/en/stable/classes/class_refcounted.html)

Decodes icon formats that the engine does not support: ICO, XPM, and icons inside of Windows programs
## Description

Files can be damaged, so every position is checked. Can be used in any thread.
## Methods

| Returns | Signature |
| ------- | --------- |
| [Image](https://docs.godotengine.org/en/stable/classes/class_image.html) | [decode_ico](./#decode_ico)(data: [PackedByteArray](https://docs.godotengine.org/en/stable/classes/class_packedbytearray.html)) |
| [Image](https://docs.godotengine.org/en/stable/classes/class_image.html) | [decode_program](./#decode_program)(file: [FileAccess](https://docs.godotengine.org/en/stable/classes/class_fileaccess.html)) |
| [Image](https://docs.godotengine.org/en/stable/classes/class_image.html) | [decode_xpm](./#decode_xpm)(text: [String](https://docs.godotengine.org/en/stable/classes/class_string.html)) |


------------------

## Method Descriptions

### `decode_ico()`


[Image](https://docs.godotengine.org/en/stable/classes/class_image.html) **decode_ico**(data: [PackedByteArray](https://docs.godotengine.org/en/stable/classes/class_packedbytearray.html))


Returns the largest image of an ICO file, or null
### `decode_program()`


[Image](https://docs.godotengine.org/en/stable/classes/class_image.html) **decode_program**(file: [FileAccess](https://docs.godotengine.org/en/stable/classes/class_fileaccess.html))


Returns the icon of a Windows program, or null. The program is only read.
### `decode_xpm()`


[Image](https://docs.godotengine.org/en/stable/classes/class_image.html) **decode_xpm**(text: [String](https://docs.godotengine.org/en/stable/classes/class_string.html))


Returns the image of an XPM file, or null
