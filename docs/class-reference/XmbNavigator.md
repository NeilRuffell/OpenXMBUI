# XmbNavigator

**Inherits:** [RefCounted](https://docs.godotengine.org/en/stable/classes/class_refcounted.html)

Keeps track of what is selected in the XMB
## Description

This contains no presentation. Views listen to the signals and read the state.
## Properties

| Type | Name | Default |
| ---- | ---- | ------- |
| [XmbEntry[]](../XmbEntry) | [categories](./#categories) | [] |
| [int](https://docs.godotengine.org/en/stable/classes/class_int.html) | [category_index](./#category_index) | 0 |

## Methods

| Returns | Signature |
| ------- | --------- |
| void | [set_categories](./#set_categories)(entries: [XmbEntry[]](../XmbEntry), index: [int](https://docs.godotengine.org/en/stable/classes/class_int.html)) |
| void | [set_children](./#set_children)(entry: [XmbEntry](../XmbEntry), children: [XmbEntry[]](../XmbEntry)) |
| [int](https://docs.godotengine.org/en/stable/classes/class_int.html) | [get_depth](./#get_depth)() |
| [XmbEntry](../XmbEntry) | [get_parent_entry](./#get_parent_entry)(depth: [int](https://docs.godotengine.org/en/stable/classes/class_int.html) = get_depth()) |
| [int](https://docs.godotengine.org/en/stable/classes/class_int.html) | [get_index](./#get_index)(depth: [int](https://docs.godotengine.org/en/stable/classes/class_int.html) = get_depth()) |
| [int](https://docs.godotengine.org/en/stable/classes/class_int.html) | [get_entry_index](./#get_entry_index)(entry: [XmbEntry](../XmbEntry)) |
| [XmbEntry](../XmbEntry) | [get_focused](./#get_focused)() |
| void | [move_category](./#move_category)(direction: [int](https://docs.godotengine.org/en/stable/classes/class_int.html)) |
| void | [focus_item](./#focus_item)(index: [int](https://docs.godotengine.org/en/stable/classes/class_int.html), key: [String](https://docs.godotengine.org/en/stable/classes/class_string.html)) |
| void | [move_item](./#move_item)(direction: [int](https://docs.godotengine.org/en/stable/classes/class_int.html)) |
| void | [confirm](./#confirm)() |
| [bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) | [back](./#back)() |


------------------

## Property Descriptions

### `categories`


[XmbEntry[]](../XmbEntry) categories = <span style="color: red;">[]</span>


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `category_index`


[int](https://docs.godotengine.org/en/stable/classes/class_int.html) category_index = <span style="color: red;">0</span>


!!! note
    There is currently no description for this property. Please help us by contributing one!




------------------

## Method Descriptions

### `set_categories()`


void **set_categories**(entries: [XmbEntry[]](../XmbEntry), index: [int](https://docs.godotengine.org/en/stable/classes/class_int.html))


!!! note
    There is currently no description for this method. Please help us by contributing one!

### `set_children()`


void **set_children**(entry: [XmbEntry](../XmbEntry), children: [XmbEntry[]](../XmbEntry))


Replace the children of the given entry. This closes its submenus. The focus stays on the child with the same key, see [method XmbEntry.get_key](https://docs.godotengine.org/en/stable/classes/class_method xmbentry.get_key.html).
### `get_depth()`


[int](https://docs.godotengine.org/en/stable/classes/class_int.html) **get_depth**()


Number of open submenus
### `get_parent_entry()`


[XmbEntry](../XmbEntry) **get_parent_entry**(depth: [int](https://docs.godotengine.org/en/stable/classes/class_int.html) = get_depth())


Returns the entry whose children are listed at the given depth
### `get_index()`


[int](https://docs.godotengine.org/en/stable/classes/class_int.html) **get_index**(depth: [int](https://docs.godotengine.org/en/stable/classes/class_int.html) = get_depth())


Returns the focused index at the given depth
### `get_entry_index()`


[int](https://docs.godotengine.org/en/stable/classes/class_int.html) **get_entry_index**(entry: [XmbEntry](../XmbEntry))


Returns the focused index in the list of the given entry
### `get_focused()`


[XmbEntry](../XmbEntry) **get_focused**()


Returns the focused entry, or null if the list is empty
### `move_category()`


void **move_category**(direction: [int](https://docs.godotengine.org/en/stable/classes/class_int.html))


Select another category. Does nothing while a submenu is open.
### `focus_item()`


void **focus_item**(index: [int](https://docs.godotengine.org/en/stable/classes/class_int.html), key: [String](https://docs.godotengine.org/en/stable/classes/class_string.html))


Close all submenus and focus the item with the given key in a category
### `move_item()`


void **move_item**(direction: [int](https://docs.godotengine.org/en/stable/classes/class_int.html))


Focus another entry of the current list
### `confirm()`


void **confirm**()


Open the submenu of the focused entry, or run its action
### `back()`


[bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) **back**()


Close the current submenu. Returns false if none is open.
