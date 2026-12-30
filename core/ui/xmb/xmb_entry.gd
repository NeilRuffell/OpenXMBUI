extends RefCounted
class_name XmbEntry

## A category, an item, or an item of a submenu

signal value_changed

var title: String
## Tells entries with the same title apart, for example games
var id: String
## Shown below the title while the entry is focused
var subtitle: String
## Name of the icon in [XmbIcon]
var icon: StringName
## Requests artwork that replaces the icon, or is empty if there is only the icon. It is
## called with a method that receives the artwork and the emblem of its source. Both are
## textures or null. Returns an [ArtworkRequest].
var request_artwork: Callable
## Requests the image that fills the screen while the entry is focused, or is empty. It is called
## with a method that receives a texture or null. Returns an [ArtworkRequest].
var request_background: Callable
## Requests the image that replaces the title in front of the background. It is used like
## [member request_background].
var request_foreground: Callable
## Whether the title is only visible while the entry is focused
var hides_unfocused_title := false
## Name of a small icon that is drawn over the corner of the main icon
var badge: StringName
## Current value, shown at the right of submenu entries
var value: String:
	set(new_value):
		value = new_value
		value_changed.emit()
## Entries of the category or the submenu
var children: Array[XmbEntry] = []
## Shown instead of the children if there are none. Entries with this text can be
## opened even if they are empty.
var empty_text: String
## Index of the child that is focused the first time the entry is opened
var default_index := 0
## Called when the entry is confirmed and it has no children
var action: Callable
## Returns the entries of the options menu, or is empty if there is no such menu
var get_options: Callable


## Returns the text that the entry is found by after the entries were replaced
func get_key() -> String:
	return id if not id.is_empty() else title


static func create(entry_title: String, entry_icon: StringName, entry_subtitle := "", entry_children: Array[XmbEntry] = []) -> XmbEntry:
	var entry := XmbEntry.new()
	entry.title = entry_title
	entry.icon = entry_icon
	entry.subtitle = entry_subtitle
	entry.children = entry_children
	return entry
