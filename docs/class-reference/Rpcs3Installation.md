# Rpcs3Installation

**Inherits:** [RefCounted](https://docs.godotengine.org/en/stable/classes/class_refcounted.html)

Finds an installation of RPCS3 and its folders without running it
## Description

The desktop entry of RPCS3 is preferred, because it exists for packages, for Flatpak and for AppImages that were integrated into the desktop. Otherwise the program has to be in the PATH. Nothing is ever written to the folders of RPCS3.
## Properties

| Type | Name | Default |
| ---- | ---- | ------- |
| [String](https://docs.godotengine.org/en/stable/classes/class_string.html) | [command](./#command) |  |
| [PackedStringArray](https://docs.godotengine.org/en/stable/classes/class_packedstringarray.html) | [args](./#args) |  |
| [Dictionary](https://docs.godotengine.org/en/stable/classes/class_dictionary.html) | [env](./#env) | {} |
| [String](https://docs.godotengine.org/en/stable/classes/class_string.html) | [icon](./#icon) | "rpcs3" |
| [String](https://docs.godotengine.org/en/stable/classes/class_string.html) | [config_dir](./#config_dir) |  |

## Methods

| Returns | Signature |
| ------- | --------- |
| [Rpcs3Installation](../Rpcs3Installation) | [find](./#find)(program: [String](https://docs.godotengine.org/en/stable/classes/class_string.html) = "", data_folders: [PackedStringArray](https://docs.godotengine.org/en/stable/classes/class_packedstringarray.html) = <unknown>) |
| [PackedStringArray](https://docs.godotengine.org/en/stable/classes/class_packedstringarray.html) | [split_command](./#split_command)(text: [String](https://docs.godotengine.org/en/stable/classes/class_string.html)) |
| [String](https://docs.godotengine.org/en/stable/classes/class_string.html) | [get_hdd_game_dir](./#get_hdd_game_dir)() |
| [Dictionary[String, String]](https://docs.godotengine.org/en/stable/classes/class_dictionary.html) | [get_registered_games](./#get_registered_games)() |
| [int](https://docs.godotengine.org/en/stable/classes/class_int.html) | [get_language](./#get_language)() |
| [Dictionary[String, String]](https://docs.godotengine.org/en/stable/classes/class_dictionary.html) | [read_yaml](./#read_yaml)(path: [String](https://docs.godotengine.org/en/stable/classes/class_string.html), section: [String](https://docs.godotengine.org/en/stable/classes/class_string.html) = "") |


------------------

## Property Descriptions

### `command`


[String](https://docs.godotengine.org/en/stable/classes/class_string.html) command


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `args`


[PackedStringArray](https://docs.godotengine.org/en/stable/classes/class_packedstringarray.html) args


Arguments that are needed before those of RPCS3
### `env`


[Dictionary](https://docs.godotengine.org/en/stable/classes/class_dictionary.html) env = <span style="color: red;">{}</span>


!!! note
    There is currently no description for this property. Please help us by contributing one!

### `icon`


[String](https://docs.godotengine.org/en/stable/classes/class_string.html) icon = <span style="color: red;">"rpcs3"</span>


Path or name of the icon that belongs to the program
### `config_dir`


[String](https://docs.godotengine.org/en/stable/classes/class_string.html) config_dir


Folder with the settings, which also contains the library



------------------

## Method Descriptions

### `find()`


[Rpcs3Installation](../Rpcs3Installation) **find**(program: [String](https://docs.godotengine.org/en/stable/classes/class_string.html) = "", data_folders: [PackedStringArray](https://docs.godotengine.org/en/stable/classes/class_packedstringarray.html) = <unknown>)


Returns the installation of the user, or null if there is none. If there are several, the first one that was used already is preferred. The given program is used instead if it is not empty.
### `split_command()`


[PackedStringArray](https://docs.godotengine.org/en/stable/classes/class_packedstringarray.html) **split_command**(text: [String](https://docs.godotengine.org/en/stable/classes/class_string.html))


Splits the command of a desktop entry into its arguments, without placeholders for files
### `get_hdd_game_dir()`


[String](https://docs.godotengine.org/en/stable/classes/class_string.html) **get_hdd_game_dir**()


Returns the folder of the virtual hard disk that contains games, updates and game data
### `get_registered_games()`


[Dictionary[String, String]](https://docs.godotengine.org/en/stable/classes/class_dictionary.html) **get_registered_games**()


Returns the paths of the games outside of the virtual hard disk by their title ID
### `get_language()`


[int](https://docs.godotengine.org/en/stable/classes/class_int.html) **get_language**()


Returns the number of the language that RPCS3 is set to
### `read_yaml()`


[Dictionary[String, String]](https://docs.godotengine.org/en/stable/classes/class_dictionary.html) **read_yaml**(path: [String](https://docs.godotengine.org/en/stable/classes/class_string.html), section: [String](https://docs.godotengine.org/en/stable/classes/class_string.html) = "")


Returns the texts of a YAML file that RPCS3 has written by their key. Only the values of the given section are returned, or those outside of sections if it is empty.
