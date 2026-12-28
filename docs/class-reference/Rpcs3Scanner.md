# Rpcs3Scanner

**Inherits:** [RefCounted](https://docs.godotengine.org/en/stable/classes/class_refcounted.html)

Finds the games of an RPCS3 installation
## Description

Follows the game list of RPCS3: folders on the virtual hard disk, and the paths in games.yml. A folder with metadata is not always a game. Updates and game data have a category of their own, and many of them use the title ID of their game.
This only reads files, so it can run in another thread. Artwork inside of disc images is copied to the cache.
## Properties

| Type | Name | Default |
| ---- | ---- | ------- |
| [PackedStringArray](https://docs.godotengine.org/en/stable/classes/class_packedstringarray.html) | [data_folders](./#data_folders) | <unknown> |
| [LibraryLaunchItem[]](../LibraryLaunchItem) | [items](./#items) | [] |
| [Dictionary[String, String]](https://docs.godotengine.org/en/stable/classes/class_dictionary.html) | [skipped](./#skipped) | {} |
| [Image](https://docs.godotengine.org/en/stable/classes/class_image.html) | [emblem](./#emblem) |  |

## Methods

| Returns | Signature |
| ------- | --------- |
| void | [run](./#run)() |


------------------

## Property Descriptions

### `data_folders`


[PackedStringArray](https://docs.godotengine.org/en/stable/classes/class_packedstringarray.html) data_folders


Folders with the desktop entries and the icons of applications
### `items`


[LibraryLaunchItem[]](../LibraryLaunchItem) items = <span style="color: red;">[]</span>


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `skipped`


[Dictionary[String, String]](https://docs.godotengine.org/en/stable/classes/class_dictionary.html) skipped = <span style="color: red;">{}</span>


Reasons why something in the library of RPCS3 is not a game by its path
### `emblem`


[Image](https://docs.godotengine.org/en/stable/classes/class_image.html) emblem


The icon of the program, or null



------------------

## Method Descriptions

### `run()`


void **run**()


Fills the properties of this object. Nothing is found if RPCS3 is not installed.
