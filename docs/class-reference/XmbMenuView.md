# XmbMenuView

**Inherits:** [Node2D](https://docs.godotengine.org/en/stable/classes/class_node2d.html)

Shows the categories, items and submenus of an [XmbNavigator](../XmbNavigator)
## Description

Every change calculates the final position of all elements from the state of the navigator and moves them there from wherever they are, so animations can be interrupted at any time. The origin of the view is the screen centre.
## Methods

| Returns | Signature |
| ------- | --------- |
| void | [bind](./#bind)(navigator: [XmbNavigator](../XmbNavigator)) |
| void | [snap](./#snap)() |


------------------

## Method Descriptions

### `bind()`


void **bind**(navigator: [XmbNavigator](../XmbNavigator))


Show the state of the given navigator and follow its changes. Can be called once, when the view is inside the scene tree.
### `snap()`


void **snap**()


Finish all animations immediately
