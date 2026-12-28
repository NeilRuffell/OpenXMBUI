# XmbOptionsPage

**Inherits:** [Node2D](https://docs.godotengine.org/en/stable/classes/class_node2d.html)

A list of an [XmbOptionsMenu](../XmbOptionsMenu)
## Description

The origin of the page is on the left edge of its panel, at the height of the screen centre.
## Properties

| Type | Name | Default |
| ---- | ---- | ------- |
| [float](https://docs.godotengine.org/en/stable/classes/class_float.html) | [first_baseline](./#first_baseline) | 0.0 |

## Methods

| Returns | Signature |
| ------- | --------- |
| void | [setup](./#setup)(entries: [XmbEntry[]](../XmbEntry), baseline: [float](https://docs.godotengine.org/en/stable/classes/class_float.html)) |
| void | [add_back_arrow](./#add_back_arrow)(baseline: [float](https://docs.godotengine.org/en/stable/classes/class_float.html)) |
| [float](https://docs.godotengine.org/en/stable/classes/class_float.html) | [get_baseline](./#get_baseline)(index: [int](https://docs.godotengine.org/en/stable/classes/class_int.html)) |
| void | [set_focus](./#set_focus)(index: [int](https://docs.godotengine.org/en/stable/classes/class_int.html), is_parent: [bool](https://docs.godotengine.org/en/stable/classes/class_bool.html)) |


------------------

## Property Descriptions

### `first_baseline`


[float](https://docs.godotengine.org/en/stable/classes/class_float.html) first_baseline = <span style="color: red;">0.0</span>


Height of the baseline of the first entry



------------------

## Method Descriptions

### `setup()`


void **setup**(entries: [XmbEntry[]](../XmbEntry), baseline: [float](https://docs.godotengine.org/en/stable/classes/class_float.html))


Show the given entries. The first one is on the given baseline.
### `add_back_arrow()`


void **add_back_arrow**(baseline: [float](https://docs.godotengine.org/en/stable/classes/class_float.html))


Show an arrow to the previous page on the given baseline
### `get_baseline()`


[float](https://docs.godotengine.org/en/stable/classes/class_float.html) **get_baseline**(index: [int](https://docs.godotengine.org/en/stable/classes/class_int.html))


Returns the height of the baseline of the entry with the given index
### `set_focus()`


void **set_focus**(index: [int](https://docs.godotengine.org/en/stable/classes/class_int.html), is_parent: [bool](https://docs.godotengine.org/en/stable/classes/class_bool.html))


Highlight an entry. The entries of a parent page are not highlighted, because the focus is on the page of the focused entry.
