# XmbArtwork

**Inherits:** [Node2D](https://docs.godotengine.org/en/stable/classes/class_node2d.html)

Artwork in its original colors, with the emblem of its source in the corner. The origin of the node is the centre of the artwork.
## Properties

| Type | Name | Default |
| ---- | ---- | ------- |
| [Texture2D](https://docs.godotengine.org/en/stable/classes/class_texture2d.html) | [texture](./#texture) |  |
| [Texture2D](https://docs.godotengine.org/en/stable/classes/class_texture2d.html) | [emblem](./#emblem) |  |

## Methods

| Returns | Signature |
| ------- | --------- |
| [Rect2](https://docs.godotengine.org/en/stable/classes/class_rect2.html) | [get_artwork_rect](./#get_artwork_rect)() |
| [Rect2](https://docs.godotengine.org/en/stable/classes/class_rect2.html) | [get_emblem_rect](./#get_emblem_rect)() |


------------------

## Property Descriptions

### `texture`


[Texture2D](https://docs.godotengine.org/en/stable/classes/class_texture2d.html) texture


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `emblem`


[Texture2D](https://docs.godotengine.org/en/stable/classes/class_texture2d.html) emblem


Drawn over the bottom right corner of the artwork



------------------

## Method Descriptions

### `get_artwork_rect()`


[Rect2](https://docs.godotengine.org/en/stable/classes/class_rect2.html) **get_artwork_rect**()


Returns the place of the artwork. It fills the available space without being distorted.
### `get_emblem_rect()`


[Rect2](https://docs.godotengine.org/en/stable/classes/class_rect2.html) **get_emblem_rect**()


Returns the place of the emblem
