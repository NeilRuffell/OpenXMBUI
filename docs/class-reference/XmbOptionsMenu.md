# XmbOptionsMenu

**Inherits:** [Node2D](https://docs.godotengine.org/en/stable/classes/class_node2d.html)

A menu with options for the focused item, which appears on the right side of the screen. The origin of the menu is the screen centre.
## Description

An option with children opens a second list, and the first one moves to the left.
## Properties

| Type | Name | Default |
| ---- | ---- | ------- |
| [bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) | [is_open](./#is_open) | false |

## Methods

| Returns | Signature |
| ------- | --------- |
| void | [open](./#open)(entry: [XmbEntry](../XmbEntry)) |
| void | [close](./#close)() |
| [int](https://docs.godotengine.org/en/stable/classes/class_int.html) | [get_depth](./#get_depth)() |
| void | [move_selection](./#move_selection)(direction: [int](https://docs.godotengine.org/en/stable/classes/class_int.html)) |
| void | [confirm](./#confirm)() |
| void | [enter](./#enter)() |
| [bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) | [back](./#back)() |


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


Close the menu with all of its lists
### `get_depth()`


[int](https://docs.godotengine.org/en/stable/classes/class_int.html) **get_depth**()


Number of open lists
### `move_selection()`


void **move_selection**(direction: [int](https://docs.godotengine.org/en/stable/classes/class_int.html))


!!! note
    There is currently no description for this method. Please help us by contributing one!

### `confirm()`


void **confirm**()


Run the focused option, or open its list
### `enter()`


void **enter**()


Open the list of the focused option, if it has one
### `back()`


[bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) **back**()


Return to the previous list. Returns false if this is the first one.
