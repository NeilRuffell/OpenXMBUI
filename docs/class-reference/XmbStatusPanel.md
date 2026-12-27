# XmbStatusPanel

**Inherits:** [Node2D](https://docs.godotengine.org/en/stable/classes/class_node2d.html)

The box in the upper right corner of the screen that shows the time
## Properties

| Type | Name | Default |
| ---- | ---- | ------- |
| [String](https://docs.godotengine.org/en/stable/classes/class_string.html) | [fixed_time](./#fixed_time) | "" |
| [ColorRect](https://docs.godotengine.org/en/stable/classes/class_colorrect.html) | [box](./#box) | <unknown> |
| [XmbText](../XmbText) | [clock_text](./#clock_text) | <unknown> |
| [ColorRect](https://docs.godotengine.org/en/stable/classes/class_colorrect.html) | [clock_icon](./#clock_icon) | <unknown> |
| [Timer](https://docs.godotengine.org/en/stable/classes/class_timer.html) | [timer](./#timer) | <unknown> |

## Methods

| Returns | Signature |
| ------- | --------- |
| void | [set_faded](./#set_faded)(is_faded: [bool](https://docs.godotengine.org/en/stable/classes/class_bool.html)) |
| void | [update_time](./#update_time)() |


------------------

## Property Descriptions

### `fixed_time`


[String](https://docs.godotengine.org/en/stable/classes/class_string.html) fixed_time = <span style="color: red;">""</span>


Shown instead of the current time, in the same format
### `box`


[ColorRect](https://docs.godotengine.org/en/stable/classes/class_colorrect.html) box


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `clock_text`


[XmbText](../XmbText) clock_text


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `clock_icon`


[ColorRect](https://docs.godotengine.org/en/stable/classes/class_colorrect.html) clock_icon


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `timer`


[Timer](https://docs.godotengine.org/en/stable/classes/class_timer.html) timer


!!! note
    There is currently no description for this property. Please help us by contributing one!




------------------

## Method Descriptions

### `set_faded()`


void **set_faded**(is_faded: [bool](https://docs.godotengine.org/en/stable/classes/class_bool.html))


Fade the panel out while something is in front of it, or fade it in again
### `update_time()`


void **update_time**()


Show the current time, and update it again when the next minute starts
