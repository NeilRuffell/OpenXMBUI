# XmbMotion

**Inherits:** [RefCounted](https://docs.godotengine.org/en/stable/classes/class_refcounted.html)

Moves properties of nodes the way the XMB does
## Description

A property covers the same share of the remaining distance in equal periods of time. The motion has no fixed end, so it can get another target at any time and continues from where it is, independent of the frame rate.
## Properties

| Type | Name | Default |
| ---- | ---- | ------- |
| [float](https://docs.godotengine.org/en/stable/classes/class_float.html) | [time](./#time) | 0.0613 |

## Methods

| Returns | Signature |
| ------- | --------- |
| [bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) | [is_active](./#is_active)() |
| void | [follow](./#follow)(node: [Node](https://docs.godotengine.org/en/stable/classes/class_node.html), property: [NodePath](https://docs.godotengine.org/en/stable/classes/class_nodepath.html), target: [Variant](https://docs.godotengine.org/en/stable/classes/class_variant.html), hold: [float](https://docs.godotengine.org/en/stable/classes/class_float.html) = 0.0) |
| void | [ramp](./#ramp)(node: [Node](https://docs.godotengine.org/en/stable/classes/class_node.html), property: [NodePath](https://docs.godotengine.org/en/stable/classes/class_nodepath.html), target: [Variant](https://docs.godotengine.org/en/stable/classes/class_variant.html), hold: [float](https://docs.godotengine.org/en/stable/classes/class_float.html), duration: [float](https://docs.godotengine.org/en/stable/classes/class_float.html)) |
| void | [jump](./#jump)(node: [Node](https://docs.godotengine.org/en/stable/classes/class_node.html), property: [NodePath](https://docs.godotengine.org/en/stable/classes/class_nodepath.html), value: [Variant](https://docs.godotengine.org/en/stable/classes/class_variant.html)) |
| void | [advance](./#advance)(delta: [float](https://docs.godotengine.org/en/stable/classes/class_float.html)) |
| void | [finish](./#finish)() |


------------------

## Property Descriptions

### `time`


[float](https://docs.godotengine.org/en/stable/classes/class_float.html) time = <span style="color: red;">0.0613</span>


Time constant of all motions in seconds



------------------

## Method Descriptions

### `is_active()`


[bool](https://docs.godotengine.org/en/stable/classes/class_bool.html) **is_active**()


!!! note
    There is currently no description for this method. Please help us by contributing one!

### `follow()`


void **follow**(node: [Node](https://docs.godotengine.org/en/stable/classes/class_node.html), property: [NodePath](https://docs.godotengine.org/en/stable/classes/class_nodepath.html), target: [Variant](https://docs.godotengine.org/en/stable/classes/class_variant.html), hold: [float](https://docs.godotengine.org/en/stable/classes/class_float.html) = 0.0)


Move the property to the target. The first part of the motion is not shown until the given hold time is over.
### `ramp()`


void **ramp**(node: [Node](https://docs.godotengine.org/en/stable/classes/class_node.html), property: [NodePath](https://docs.godotengine.org/en/stable/classes/class_nodepath.html), target: [Variant](https://docs.godotengine.org/en/stable/classes/class_variant.html), hold: [float](https://docs.godotengine.org/en/stable/classes/class_float.html), duration: [float](https://docs.godotengine.org/en/stable/classes/class_float.html))


Change the property linearly after the given hold time
### `jump()`


void **jump**(node: [Node](https://docs.godotengine.org/en/stable/classes/class_node.html), property: [NodePath](https://docs.godotengine.org/en/stable/classes/class_nodepath.html), value: [Variant](https://docs.godotengine.org/en/stable/classes/class_variant.html))


Set the property immediately and stop its motion
### `advance()`


void **advance**(delta: [float](https://docs.godotengine.org/en/stable/classes/class_float.html))


Continue all motions by the given time in seconds
### `finish()`


void **finish**()


Move everything to its target immediately
