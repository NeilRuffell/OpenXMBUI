# ParamSfo

**Inherits:** [RefCounted](https://docs.godotengine.org/en/stable/classes/class_refcounted.html)

Reads the metadata of PlayStation 3 content
## Description

Files with the name PARAM.SFO contain the title, the identifier and the category of a game.
## Methods

| Returns | Signature |
| ------- | --------- |
| [Dictionary](https://docs.godotengine.org/en/stable/classes/class_dictionary.html) | [parse](./#parse)(data: [PackedByteArray](https://docs.godotengine.org/en/stable/classes/class_packedbytearray.html)) |


------------------

## Method Descriptions

### `parse()`


[Dictionary](https://docs.godotengine.org/en/stable/classes/class_dictionary.html) **parse**(data: [PackedByteArray](https://docs.godotengine.org/en/stable/classes/class_packedbytearray.html))


Returns the values by their key, which are strings or integers. Returns an empty dictionary if the data is damaged or incomplete.
