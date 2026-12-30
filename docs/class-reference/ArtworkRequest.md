# ArtworkRequest

**Inherits:** [RefCounted](https://docs.godotengine.org/en/stable/classes/class_refcounted.html)

Artwork that was requested from the [BoxArtManager](../BoxArtManager)
## Description

Views that show another game before the artwork was loaded have to [method cancel](https://docs.godotengine.org/en/stable/classes/class_method cancel.html) the request. Otherwise they would get the artwork of the previous game.
## Methods

| Returns | Signature |
| ------- | --------- |
| void | [cancel](./#cancel)() |
| [bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) | [is_done](./#is_done)() |


------------------

## Method Descriptions

### `cancel()`


void **cancel**()


The callback will not be called anymore
### `is_done()`


[bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) **is_done**()


Returns true if nothing waits for the artwork anymore
