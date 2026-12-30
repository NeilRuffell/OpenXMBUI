# XmbEntry

**Inherits:** [RefCounted](https://docs.godotengine.org/en/stable/classes/class_refcounted.html)

A category, an item, or an item of a submenu
## Properties

| Type | Name | Default |
| ---- | ---- | ------- |
| [String](https://docs.godotengine.org/en/stable/classes/class_string.html) | [title](./#title) |  |
| [String](https://docs.godotengine.org/en/stable/classes/class_string.html) | [id](./#id) |  |
| [String](https://docs.godotengine.org/en/stable/classes/class_string.html) | [subtitle](./#subtitle) |  |
| [StringName](https://docs.godotengine.org/en/stable/classes/class_stringname.html) | [icon](./#icon) |  |
| [Callable](https://docs.godotengine.org/en/stable/classes/class_callable.html) | [request_artwork](./#request_artwork) |  |
| [Callable](https://docs.godotengine.org/en/stable/classes/class_callable.html) | [request_background](./#request_background) |  |
| [Callable](https://docs.godotengine.org/en/stable/classes/class_callable.html) | [request_foreground](./#request_foreground) |  |
| [bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) | [hides_unfocused_title](./#hides_unfocused_title) | false |
| [StringName](https://docs.godotengine.org/en/stable/classes/class_stringname.html) | [badge](./#badge) |  |
| [String](https://docs.godotengine.org/en/stable/classes/class_string.html) | [value](./#value) |  |
| [XmbEntry[]](../XmbEntry) | [children](./#children) | [] |
| [String](https://docs.godotengine.org/en/stable/classes/class_string.html) | [empty_text](./#empty_text) |  |
| [int](https://docs.godotengine.org/en/stable/classes/class_int.html) | [default_index](./#default_index) | 0 |
| [Callable](https://docs.godotengine.org/en/stable/classes/class_callable.html) | [action](./#action) |  |
| [Callable](https://docs.godotengine.org/en/stable/classes/class_callable.html) | [get_options](./#get_options) |  |

## Methods

| Returns | Signature |
| ------- | --------- |
| [String](https://docs.godotengine.org/en/stable/classes/class_string.html) | [get_key](./#get_key)() |
| [XmbEntry](../XmbEntry) | [create](./#create)(entry_title: [String](https://docs.godotengine.org/en/stable/classes/class_string.html), entry_icon: [StringName](https://docs.godotengine.org/en/stable/classes/class_stringname.html), entry_subtitle: [String](https://docs.godotengine.org/en/stable/classes/class_string.html) = "", entry_children: [XmbEntry[]](../XmbEntry) = []) |


------------------

## Property Descriptions

### `title`


[String](https://docs.godotengine.org/en/stable/classes/class_string.html) title


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `id`


[String](https://docs.godotengine.org/en/stable/classes/class_string.html) id


Tells entries with the same title apart, for example games
### `subtitle`


[String](https://docs.godotengine.org/en/stable/classes/class_string.html) subtitle


Shown below the title while the entry is focused
### `icon`


[StringName](https://docs.godotengine.org/en/stable/classes/class_stringname.html) icon


Name of the icon in [XmbIcon](../XmbIcon)
### `request_artwork`


[Callable](https://docs.godotengine.org/en/stable/classes/class_callable.html) request_artwork


Requests artwork that replaces the icon, or is empty if there is only the icon. It is called with a method that receives the artwork and the emblem of its source. Both are textures or null. Returns an [ArtworkRequest](../ArtworkRequest).
### `request_background`


[Callable](https://docs.godotengine.org/en/stable/classes/class_callable.html) request_background


Requests the image that fills the screen while the entry is focused, or is empty. It is called with a method that receives a texture or null. Returns an [ArtworkRequest](../ArtworkRequest).
### `request_foreground`


[Callable](https://docs.godotengine.org/en/stable/classes/class_callable.html) request_foreground


Requests the image that replaces the title in front of the background. It is used like [member request_background](https://docs.godotengine.org/en/stable/classes/class_member request_background.html).
### `hides_unfocused_title`


[bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) hides_unfocused_title = <span style="color: red;">false</span>


Whether the title is only visible while the entry is focused
### `badge`


[StringName](https://docs.godotengine.org/en/stable/classes/class_stringname.html) badge


Name of a small icon that is drawn over the corner of the main icon
### `value`


[String](https://docs.godotengine.org/en/stable/classes/class_string.html) value


Current value, shown at the right of submenu entries
### `children`


[XmbEntry[]](../XmbEntry) children = <span style="color: red;">[]</span>


Entries of the category or the submenu
### `empty_text`


[String](https://docs.godotengine.org/en/stable/classes/class_string.html) empty_text


Shown instead of the children if there are none. Entries with this text can be opened even if they are empty.
### `default_index`


[int](https://docs.godotengine.org/en/stable/classes/class_int.html) default_index = <span style="color: red;">0</span>


Index of the child that is focused the first time the entry is opened
### `action`


[Callable](https://docs.godotengine.org/en/stable/classes/class_callable.html) action


Called when the entry is confirmed and it has no children
### `get_options`


[Callable](https://docs.godotengine.org/en/stable/classes/class_callable.html) get_options


Returns the entries of the options menu, or is empty if there is no such menu



------------------

## Method Descriptions

### `get_key()`


[String](https://docs.godotengine.org/en/stable/classes/class_string.html) **get_key**()


Returns the text that the entry is found by after the entries were replaced
### `create()`


[XmbEntry](../XmbEntry) **create**(entry_title: [String](https://docs.godotengine.org/en/stable/classes/class_string.html), entry_icon: [StringName](https://docs.godotengine.org/en/stable/classes/class_stringname.html), entry_subtitle: [String](https://docs.godotengine.org/en/stable/classes/class_string.html) = "", entry_children: [XmbEntry[]](../XmbEntry) = [])


!!! note
    There is currently no description for this method. Please help us by contributing one!

