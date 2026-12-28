extends GutTest

const APP_ID := GamescopeInstance.OVERLAY_GAME_ID

var gamescope := load("res://core/systems/gamescope/gamescope.tres") as GamescopeInstance


# An app can create its window after the list of windows was read
func test_window_missing_from_window_list_is_not_wayland() -> void:
	var xwayland := gamescope.get_xwayland(gamescope.XWAYLAND_TYPE_PRIMARY)
	if not xwayland:
		pending("Gamescope is required to run this test")
		return
	var windows := xwayland.get_windows_for_pid(OS.get_process_id())
	if windows.is_empty() or xwayland.set_main_app(windows[0]) != OK:
		pending("The test window is required to run this test")
		return
	var deadline := Time.get_ticks_msec() + 5000
	while not APP_ID in xwayland.focusable_apps and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	assert_has(xwayland.focusable_apps, APP_ID, "the test window should be focusable")

	var app := RunningApp.new(LibraryLaunchItem.new(), xwayland.name)
	app.app_id = APP_ID
	assert_eq(app.discover_app_type(PackedInt64Array(), PackedInt64Array()), RunningApp.APP_TYPE.X11)
	assert_eq(app.window_ids, windows)
