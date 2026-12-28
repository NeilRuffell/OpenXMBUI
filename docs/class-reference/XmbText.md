# XmbText

**Inherits:** [Node2D](https://docs.godotengine.org/en/stable/classes/class_node2d.html)

A single line of text. The origin of the node is on the baseline.
## Properties

| Type | Name | Default |
| ---- | ---- | ------- |
| [String](https://docs.godotengine.org/en/stable/classes/class_string.html) | [text](./#text) | "" |
| [int](https://docs.godotengine.org/en/stable/classes/class_int.html) | [style](./#style) | 0 |
| [int](https://docs.godotengine.org/en/stable/classes/class_int.html) | [alignment](./#alignment) | 0 |
| [float](https://docs.godotengine.org/en/stable/classes/class_float.html) | [shadow](./#shadow) | 0.0 |
| [float](https://docs.godotengine.org/en/stable/classes/class_float.html) | [glow](./#glow) | 0.0 |

## Methods

| Returns | Signature |
| ------- | --------- |
| [float](https://docs.godotengine.org/en/stable/classes/class_float.html) | [get_text_width](./#get_text_width)() |
| void | [shorten](./#shorten)(width: [float](https://docs.godotengine.org/en/stable/classes/class_float.html)) |


------------------

## Property Descriptions

### `text`


[String](https://docs.godotengine.org/en/stable/classes/class_string.html) text = <span style="color: red;">""</span>


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `style`


[int](https://docs.godotengine.org/en/stable/classes/class_int.html) style = <span style="color: red;">0</span>


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `alignment`


[int](https://docs.godotengine.org/en/stable/classes/class_int.html) alignment = <span style="color: red;">0</span>


Which part of the text is at the origin of the node
### `shadow`


[float](https://docs.godotengine.org/en/stable/classes/class_float.html) shadow = <span style="color: red;">0.0</span>


Strength of the shadow, if it is stronger than that of the theme
### `glow`


[float](https://docs.godotengine.org/en/stable/classes/class_float.html) glow = <span style="color: red;">0.0</span>


Strength of the glow of focused text, from 0 to 1



------------------

## Method Descriptions

### `get_text_width()`


[float](https://docs.godotengine.org/en/stable/classes/class_float.html) **get_text_width**()


Returns the width of the text on the reference canvas
### `shorten()`


void **shorten**(width: [float](https://docs.godotengine.org/en/stable/classes/class_float.html))


Remove letters from the end of the text until it is not wider than the given width
