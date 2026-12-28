# IconTheme

**Inherits:** [RefCounted](https://docs.godotengine.org/en/stable/classes/class_refcounted.html)

Finds the icons that applications have installed
## Description

Follows the Icon Theme Specification of freedesktop.org. The icon theme of the user is preferred, followed by the themes it inherits from and by icons without a theme. A theme that only has a small version of an icon is skipped if another one has a larger version.
## Methods

| Returns | Signature |
| ------- | --------- |
| [PackedStringArray](https://docs.godotengine.org/en/stable/classes/class_packedstringarray.html) | [get_data_folders](./#get_data_folders)() |
| [String](https://docs.godotengine.org/en/stable/classes/class_string.html) | [get_current_theme](./#get_current_theme)() |
| [String](https://docs.godotengine.org/en/stable/classes/class_string.html) | [find_icon](./#find_icon)(icon: [String](https://docs.godotengine.org/en/stable/classes/class_string.html)) |
| [Dictionary](https://docs.godotengine.org/en/stable/classes/class_dictionary.html) | [read_sections](./#read_sections)(path: [String](https://docs.godotengine.org/en/stable/classes/class_string.html)) |


------------------

## Method Descriptions

### `get_data_folders()`


[PackedStringArray](https://docs.godotengine.org/en/stable/classes/class_packedstringarray.html) **get_data_folders**()


Returns the folders with files of applications, those of the user first
### `get_current_theme()`


[String](https://docs.godotengine.org/en/stable/classes/class_string.html) **get_current_theme**()


Returns the name of the icon theme that is selected in KDE or GTK, or an empty string
### `find_icon()`


[String](https://docs.godotengine.org/en/stable/classes/class_string.html) **find_icon**(icon: [String](https://docs.godotengine.org/en/stable/classes/class_string.html))


Returns the path of the icon with the given name, or an empty string. Paths are returned without a change.
### `read_sections()`


[Dictionary](https://docs.godotengine.org/en/stable/classes/class_dictionary.html) **read_sections**(path: [String](https://docs.godotengine.org/en/stable/classes/class_string.html))


Returns the values of a file like a desktop entry by section and key, or nothing if it does not exist
