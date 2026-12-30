extends RefCounted
class_name ArtworkRequest

## Artwork that was requested from the [BoxArtManager]
##
## Views that show another game before the artwork was loaded have to [method cancel] the
## request. Otherwise they would get the artwork of the previous game.

var _callback: Callable


func _init(callback: Callable) -> void:
	_callback = callback


## The callback will not be called anymore
func cancel() -> void:
	_callback = Callable()


## Returns true if nothing waits for the artwork anymore
func is_done() -> bool:
	return not _callback.is_valid()


# Only used by the [BoxArtManager]
func _finish(texture: Texture2D) -> void:
	if is_done():
		return
	var callback := _callback
	_callback = Callable()
	callback.call(texture)
