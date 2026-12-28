# XmbMenuView

**Inherits:** [Node2D](https://docs.godotengine.org/en/stable/classes/class_node2d.html)

Shows the categories, items and submenus of an [XmbNavigator](../XmbNavigator)
## Description

Every change calculates the final position of all elements from the state of the navigator and moves them there from wherever they are, so animations can be interrupted at any time. The origin of the view is the screen centre.
## Properties

| Type | Name | Default |
| ---- | ---- | ------- |
| [int](https://docs.godotengine.org/en/stable/classes/class_int.html) | [options_depth](./#options_depth) | 0 |
| [bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) | [is_title_replaced](./#is_title_replaced) | false |

## Methods

| Returns | Signature |
| ------- | --------- |
| void | [bind](./#bind)(navigator: [XmbNavigator](../XmbNavigator)) |
| void | [snap](./#snap)() |


------------------

## Property Descriptions

### `options_depth`


[int](https://docs.godotengine.org/en/stable/classes/class_int.html) options_depth = <span style="color: red;">0</span>


Number of open lists of the options menu. The interface recedes behind them.
### `is_title_replaced`


[bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) is_title_replaced = <span style="color: red;">false</span>


Whether an image replaces the title of the focused item



------------------

## Method Descriptions

### `bind()`


void **bind**(navigator: [XmbNavigator](../XmbNavigator))


Show the state of the given navigator and follow its changes. Can be called once, when the view is inside the scene tree.
### `snap()`


void **snap**()


Finish all animations immediately
