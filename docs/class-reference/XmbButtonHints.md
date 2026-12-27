# XmbButtonHints

**Inherits:** [Control](https://docs.godotengine.org/en/stable/classes/class_control.html)

Shows what the controller buttons do in the current context
## Description

Any screen can add this scene and describe its buttons:
```gdscript

hints.show_hints([
    XmbButtonHint.create(XmbButtonGlyph.Type.CROSS, "Enter"),
    XmbButtonHint.create(XmbButtonGlyph.Type.CIRCLE, "Back"),
])
hints.clear()
```


Every call replaces the previous hints. The size of the control follows its content, and [member pivot](https://docs.godotengine.org/en/stable/classes/class_member pivot.html) decides which point of it stays in place. This does not handle input, so the screen has to make sure that the hints are correct.
## Properties

| Type | Name | Default |
| ---- | ---- | ------- |
| [bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) | [has_panel](./#has_panel) | false |
| [int](https://docs.godotengine.org/en/stable/classes/class_int.html) | [glyph_style](./#glyph_style) | 0 |
| [String](https://docs.godotengine.org/en/stable/classes/class_string.html) | [separator](./#separator) | "" |
| [float](https://docs.godotengine.org/en/stable/classes/class_float.html) | [gap](./#gap) | 4.0 |
| [float](https://docs.godotengine.org/en/stable/classes/class_float.html) | [spacing](./#spacing) | 32.0 |
| [float](https://docs.godotengine.org/en/stable/classes/class_float.html) | [pitch](./#pitch) | 0.0 |
| [Vector2](https://docs.godotengine.org/en/stable/classes/class_vector2.html) | [pivot](./#pivot) | Vector2(0, 0.5) |
| [Vector2](https://docs.godotengine.org/en/stable/classes/class_vector2.html) | [anchor_point](./#anchor_point) | Vector2(0, 0) |
| [float](https://docs.godotengine.org/en/stable/classes/class_float.html) | [delay](./#delay) | 0.0 |
| [float](https://docs.godotengine.org/en/stable/classes/class_float.html) | [duration](./#duration) | 0.0 |

## Methods

| Returns | Signature |
| ------- | --------- |
| void | [show_hints](./#show_hints)(hints: [XmbButtonHint[]](../XmbButtonHint)) |
| void | [clear](./#clear)() |


------------------

## Property Descriptions

### `has_panel`


[bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) has_panel = <span style="color: red;">false</span>


Whether the hints are inside a box
### `glyph_style`


[int](https://docs.godotengine.org/en/stable/classes/class_int.html) glyph_style = <span style="color: red;">0</span>


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `separator`


[String](https://docs.godotengine.org/en/stable/classes/class_string.html) separator = <span style="color: red;">""</span>


Text between a symbol and its label
### `gap`


[float](https://docs.godotengine.org/en/stable/classes/class_float.html) gap = <span style="color: red;">4.0</span>


Distance between a symbol and its label
### `spacing`


[float](https://docs.godotengine.org/en/stable/classes/class_float.html) spacing = <span style="color: red;">32.0</span>


Smallest distance between two hints
### `pitch`


[float](https://docs.godotengine.org/en/stable/classes/class_float.html) pitch = <span style="color: red;">0.0</span>


Smallest distance between the left edges of two hints
### `pivot`


[Vector2](https://docs.godotengine.org/en/stable/classes/class_vector2.html) pivot = <span style="color: red;">Vector2(0, 0.5)</span>


Point of the control that stays at [member anchor_point](https://docs.godotengine.org/en/stable/classes/class_member anchor_point.html). (0, 0) is the upper left corner and (1, 1) the lower right one.
### `anchor_point`


[Vector2](https://docs.godotengine.org/en/stable/classes/class_vector2.html) anchor_point = <span style="color: red;">Vector2(0, 0)</span>


Position relative to the parent, in Godot coordinates
### `delay`


[float](https://docs.godotengine.org/en/stable/classes/class_float.html) delay = <span style="color: red;">0.0</span>


Seconds until the hints appear
### `duration`


[float](https://docs.godotengine.org/en/stable/classes/class_float.html) duration = <span style="color: red;">0.0</span>


Seconds until the hints disappear again. They stay if this is 0.



------------------

## Method Descriptions

### `show_hints()`


void **show_hints**(hints: [XmbButtonHint[]](../XmbButtonHint))


Replace the hints. Previous hints fade out before the new ones appear. Hints that do not have a delay are replaced immediately.
### `clear()`


void **clear**()


Remove the hints
