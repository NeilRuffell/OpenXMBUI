# XmbOptionsMenu

**Inherits:** [Node2D](https://docs.godotengine.org/en/stable/classes/class_node2d.html)

A menu with options for the focused item, which slides in from the right edge of the screen. The origin of the menu is the screen centre.
## Properties

| Type | Name | Default |
| ---- | ---- | ------- |
| [bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) | [is_open](./#is_open) | false |

## Methods

| Returns | Signature |
| ------- | --------- |
| void | [open](./#open)(entry: [XmbEntry](../XmbEntry)) |
| void | [close](./#close)() |
| void | [refresh](./#refresh)() |
| void | [move_selection](./#move_selection)(direction: [int](https://docs.godotengine.org/en/stable/classes/class_int.html)) |
| void | [confirm](./#confirm)() |
| void | [back](./#back)() |


------------------

## Property Descriptions

### `is_open`


[bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) is_open = <span style="color: red;">false</span>


Whether the menu receives input



------------------

## Method Descriptions

### `open()`


void **open**(entry: [XmbEntry](../XmbEntry))


Show the options of the given entry
### `close()`


void **close**()


!!! note
    There is currently no description for this method. Please help us by contributing one!

### `refresh()`


void **refresh**()


Return to the first page and show the current values
### `move_selection()`


void **move_selection**(direction: [int](https://docs.godotengine.org/en/stable/classes/class_int.html))


!!! note
    There is currently no description for this method. Please help us by contributing one!

### `confirm()`


void **confirm**()


!!! note
    There is currently no description for this method. Please help us by contributing one!

### `back()`


void **back**()


Return to the previous page, or close the menu if this is the first one
