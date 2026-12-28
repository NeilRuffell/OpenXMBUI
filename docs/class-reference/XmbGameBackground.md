# XmbGameBackground

**Inherits:** [Control](https://docs.godotengine.org/en/stable/classes/class_control.html)

Shows artwork of the selected game in front of the animated background
## Description

The artwork appears some time after the selection has changed, and disappears as soon as it changes again. Artwork of two games is never visible at the same time. This only knows the textures that an [XmbEntry](../XmbEntry) requests, but not where they come from.
## Properties

| Type | Name | Default |
| ---- | ---- | ------- |
| [bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) | [is_covered](./#is_covered) | false |

## Methods

| Returns | Signature |
| ------- | --------- |
| void | [select](./#select)(entry: [XmbEntry](../XmbEntry)) |
| void | [clear](./#clear)() |
| [Rect2](https://docs.godotengine.org/en/stable/classes/class_rect2.html) | [get_visible_region](./#get_visible_region)(image_size: [Vector2](https://docs.godotengine.org/en/stable/classes/class_vector2.html), view_size: [Vector2](https://docs.godotengine.org/en/stable/classes/class_vector2.html)) |
| [Rect2](https://docs.godotengine.org/en/stable/classes/class_rect2.html) | [get_foreground_rect](./#get_foreground_rect)() |


------------------

## Property Descriptions

### `is_covered`


[bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) is_covered = <span style="color: red;">false</span>


Whether something else needs the whole screen. The artwork returns without the usual delay.



------------------

## Method Descriptions

### `select()`


void **select**(entry: [XmbEntry](../XmbEntry))


Show the artwork of the given entry, which can be null. Nothing changes if the entry with the same key is selected already.
### `clear()`


void **clear**()


Remove the artwork immediately
### `get_visible_region()`


[Rect2](https://docs.godotengine.org/en/stable/classes/class_rect2.html) **get_visible_region**(image_size: [Vector2](https://docs.godotengine.org/en/stable/classes/class_vector2.html), view_size: [Vector2](https://docs.godotengine.org/en/stable/classes/class_vector2.html))


Returns the part of an image that is visible if it fills the view without being distorted
### `get_foreground_rect()`


[Rect2](https://docs.godotengine.org/en/stable/classes/class_rect2.html) **get_foreground_rect**()


Returns the place of the image that replaces the title
