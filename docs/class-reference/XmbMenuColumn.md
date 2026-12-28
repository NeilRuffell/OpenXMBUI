# XmbMenuColumn

**Inherits:** [Node2D](https://docs.godotengine.org/en/stable/classes/class_node2d.html)

The visible part of a list in the XMB. The children are its [XmbMenuItem](../XmbMenuItem) nodes.
## Properties

| Type | Name | Default |
| ---- | ---- | ------- |
| [XmbEntry[]](../XmbEntry) | [entries](./#entries) | [] |
| [float](https://docs.godotengine.org/en/stable/classes/class_float.html) | [reveal](./#reveal) | 1.0 |

## Methods

| Returns | Signature |
| ------- | --------- |
| [XmbMenuItem[]](../XmbMenuItem) | [get_items](./#get_items)() |
| void | [set_empty_text](./#set_empty_text)(text: [String](https://docs.godotengine.org/en/stable/classes/class_string.html), place: [Vector2](https://docs.godotengine.org/en/stable/classes/class_vector2.html)) |


------------------

## Property Descriptions

### `entries`


[XmbEntry[]](../XmbEntry) entries = <span style="color: red;">[]</span>


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `reveal`


[float](https://docs.godotengine.org/en/stable/classes/class_float.html) reveal = <span style="color: red;">1.0</span>


How far the list has appeared, from 0 to 1



------------------

## Method Descriptions

### `get_items()`


[XmbMenuItem[]](../XmbMenuItem) **get_items**()


!!! note
    There is currently no description for this method. Please help us by contributing one!

### `set_empty_text()`


void **set_empty_text**(text: [String](https://docs.godotengine.org/en/stable/classes/class_string.html), place: [Vector2](https://docs.godotengine.org/en/stable/classes/class_vector2.html))


Show the given text at a reference position
