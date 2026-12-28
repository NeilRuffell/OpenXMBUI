extends GutHookScript

var PID: int
var gamescope: GamescopeInstance
var window_id: int


func run() -> void:
	var problem := _get_isolation_problem()
	if not problem.is_empty():
		push_error("Tests are not isolated from the desktop: ", problem, ". Use `make test`.")
		abort()
		OS.kill(OS.get_process_id())
		return

	PID = OS.get_process_id()
	gamescope = load("res://core/systems/gamescope/gamescope.tres") as GamescopeInstance
	var xwayland := gamescope.get_xwayland(gamescope.XWAYLAND_TYPE_OGUI)
	if not xwayland:
		return
	var window_ids := xwayland.get_windows_for_pid(PID)
	if not window_ids.is_empty():
		window_id = window_ids[0]
	if window_id < 0:
		return

	gamescope.set_main_app(window_id)
	gamescope.set_input_focus(window_id, 1)


# Tests would press buttons in other applications, or ask the user for a password
func _get_isolation_problem() -> String:
	if not OS.has_environment("OPENXMBUI_TEST"):
		return "OPENXMBUI_TEST is not set"
	if DisplayServer.get_name() != "headless":
		return "there is a display"
	for path: String in ["/dev/input", "/dev/uinput", "/run/dbus/system_bus_socket"]:
		if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
			return path + " is accessible"
	return ""
