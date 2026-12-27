# XmbDialog

**Inherits:** [Node2D](https://docs.godotengine.org/en/stable/classes/class_node2d.html)

Asks a question, or shows a list of actions or information. The origin of the dialog is the screen centre.
## Methods

| Returns | Signature |
| ------- | --------- |
| void | [ask](./#ask)(question: [String](https://docs.godotengine.org/en/stable/classes/class_string.html), action: [Callable](https://docs.godotengine.org/en/stable/classes/class_callable.html)) |
| void | [choose](./#choose)(entries: [XmbEntry[]](../XmbEntry)) |
| void | [inform](./#inform)(entries: [XmbEntry[]](../XmbEntry)) |
| void | [move_selection](./#move_selection)(direction: [StringName](https://docs.godotengine.org/en/stable/classes/class_stringname.html)) |
| void | [confirm](./#confirm)() |
| void | [close](./#close)() |


------------------

## Method Descriptions

### `ask()`


void **ask**(question: [String](https://docs.godotengine.org/en/stable/classes/class_string.html), action: [Callable](https://docs.godotengine.org/en/stable/classes/class_callable.html))


Ask a question and run the action if the answer is "Yes". "No" is selected until the user moves the selection.
### `choose()`


void **choose**(entries: [XmbEntry[]](../XmbEntry))


Let the user select one of the given actions
### `inform()`


void **inform**(entries: [XmbEntry[]](../XmbEntry))


Show the titles and the values of the given entries
### `move_selection()`


void **move_selection**(direction: [StringName](https://docs.godotengine.org/en/stable/classes/class_stringname.html))


Move the selection if the answers are in the given direction
### `confirm()`


void **confirm**()


Run the selected action
### `close()`


void **close**()


!!! note
    There is currently no description for this method. Please help us by contributing one!

