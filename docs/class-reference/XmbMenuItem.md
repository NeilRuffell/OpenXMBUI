# XmbMenuItem

**Inherits:** [Node2D](https://docs.godotengine.org/en/stable/classes/class_node2d.html)

An entry in a column of the XMB
## Description

[XmbMenuView](../XmbMenuView) animates the properties of this node.
## Properties

| Type | Name | Default |
| ---- | ---- | ------- |
| [int](https://docs.godotengine.org/en/stable/classes/class_int.html) | [index](./#index) | 0 |
| [Vector2](https://docs.godotengine.org/en/stable/classes/class_vector2.html) | [place](./#place) | Vector2(0, 0) |
| [float](https://docs.godotengine.org/en/stable/classes/class_float.html) | [focus](./#focus) | 0.0 |
| [float](https://docs.godotengine.org/en/stable/classes/class_float.html) | [icon_scale](./#icon_scale) | 1.0 |
| [float](https://docs.godotengine.org/en/stable/classes/class_float.html) | [icon_opacity](./#icon_opacity) | 1.0 |
| [float](https://docs.godotengine.org/en/stable/classes/class_float.html) | [text_opacity](./#text_opacity) | 1.0 |

## Methods

| Returns | Signature |
| ------- | --------- |
| void | [setup](./#setup)(entry: [XmbEntry](../XmbEntry), in_submenu: [bool](https://docs.godotengine.org/en/stable/classes/class_bool.html)) |


------------------

## Property Descriptions

### `index`


[int](https://docs.godotengine.org/en/stable/classes/class_int.html) index = <span style="color: red;">0</span>


Position of the entry in its list
### `place`


[Vector2](https://docs.godotengine.org/en/stable/classes/class_vector2.html) place = <span style="color: red;">Vector2(0, 0)</span>


Position of the centre of the icon on the reference canvas
### `focus`


[float](https://docs.godotengine.org/en/stable/classes/class_float.html) focus = <span style="color: red;">0.0</span>


How much the item is focused, from 0 to 1
### `icon_scale`


[float](https://docs.godotengine.org/en/stable/classes/class_float.html) icon_scale = <span style="color: red;">1.0</span>


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `icon_opacity`


[float](https://docs.godotengine.org/en/stable/classes/class_float.html) icon_opacity = <span style="color: red;">1.0</span>


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `text_opacity`


[float](https://docs.godotengine.org/en/stable/classes/class_float.html) text_opacity = <span style="color: red;">1.0</span>


!!! note
    There is currently no description for this property. Please help us by contributing one!




------------------

## Method Descriptions

### `setup()`


void **setup**(entry: [XmbEntry](../XmbEntry), in_submenu: [bool](https://docs.godotengine.org/en/stable/classes/class_bool.html))


Show the given entry. The item must be inside the scene tree.
