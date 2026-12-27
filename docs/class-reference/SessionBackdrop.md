# SessionBackdrop

**Inherits:** [Window](https://docs.godotengine.org/en/stable/classes/class_window.html)

Black window that is always behind the user interface and the running app
## Description

While an app is running, the user interface is an overlay, and Gamescope does not focus overlays. Without another window there is nothing left to focus as soon as the app closes its window. A nested Gamescope then closes its own window on the host until the session has noticed that the app is gone.
## Properties

| Type | Name | Default |
| ---- | ---- | ------- |
| [int](https://docs.godotengine.org/en/stable/classes/class_int.html) | [window_id](./#window_id) | 0 |



------------------

## Property Descriptions

### `window_id`


[int](https://docs.godotengine.org/en/stable/classes/class_int.html) window_id = <span style="color: red;">0</span>


The X11 window, or zero if this is not running in X11

