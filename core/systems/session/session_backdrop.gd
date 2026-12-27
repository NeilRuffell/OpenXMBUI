extends Window
class_name SessionBackdrop

## Black window that is always behind the user interface and the running app
##
## While an app is running, the user interface is an overlay, and Gamescope does not
## focus overlays. Without another window there is nothing left to focus as soon as
## the app closes its window. A nested Gamescope then closes its own window on the
## host until the session has noticed that the app is gone.

## App id of this window. It is the last one that Gamescope considers for its focus.
const APP_ID := 413090

## The X11 window, or zero if this is not running in X11
var window_id := 0


func _ready() -> void:
	if DisplayServer.get_name() != "X11":
		return
	size = DisplayServer.window_get_size()
	# Godot only creates a native window if "force_native" was set while it was hidden
	show()
	if is_embedded():
		return
	window_id = DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE, get_window_id())
