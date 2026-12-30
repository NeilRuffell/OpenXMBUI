extends GutTest

const FOLDER := "user://icon_theme_test"

var folder := ProjectSettings.globalize_path(FOLDER)


func before_each() -> void:
	_write("user/icons/mine/index.theme", "[Icon Theme]\nName=Mine\nInherits=parent,hicolor\n"
			+ _get_section("16/apps", 16) + _get_section("48/apps", 48) + _get_section("64/places", 64, "Places")
			+ _get_section("symbolic/apps", 512))
	_write("system/icons/parent/index.theme", "[Icon Theme]\nInherits=mine\n" + _get_section("apps/scalable", 128))


func after_each() -> void:
	OS.execute("rm", ["-r", folder])


func _get_section(path: String, size: int, context := "Applications") -> String:
	return "\n[%s]\nSize=%d\nContext=%s\n" % [path, size, context]


func _write(path: String, text := "") -> String:
	path = folder.path_join(path)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	FileAccess.open(path, FileAccess.WRITE).store_string(text)
	return path


func _find(icon: String, theme := "mine") -> String:
	return IconTheme.new([folder.path_join("user"), folder.path_join("system")], theme).find_icon(icon)


func test_theme_of_the_user_is_preferred() -> void:
	var fallback := _write("system/icons/hicolor/256x256/apps/game.png")
	var inherited := _write("system/icons/parent/apps/scalable/game.svg")
	assert_eq(_find("game"), inherited)
	assert_eq(_find("game", "missing"), fallback)
	assert_eq(_find("game", ""), fallback)
	_write("user/icons/mine/64/places/game.png")
	_write("user/icons/mine/symbolic/apps/game.svg")
	assert_eq(_find("game"), inherited, "should only use icons of applications")
	var icon := _write("user/icons/mine/48/apps/game.png")
	_write("user/icons/mine/16/apps/game.png")
	assert_eq(_find("game"), icon)


func test_small_icons_are_only_used_without_an_alternative() -> void:
	var small := _write("user/icons/mine/16/apps/game.png")
	assert_eq(_find("game"), small)
	var large := _write("system/icons/hicolor/48x48/apps/game.png")
	assert_eq(_find("game"), large)
	var largest := _write("user/icons/hicolor/512x512/apps/game.png")
	assert_eq(_find("game"), largest)
	assert_eq(_find("game"), largest)
	var scalable := _write("system/icons/hicolor/scalable/apps/game.svg")
	assert_eq(_find("game"), scalable)


func test_names_and_paths() -> void:
	var icon := _write("system/pixmaps/Größe 日本.xpm")
	assert_eq(_find("Größe 日本"), icon)
	assert_eq(_find("Größe 日本.png"), icon, "should ignore the extension")
	var dotted := _write("system/icons/hicolor/64x64/apps/org.example.Game.png")
	assert_eq(_find("org.example.Game"), dotted)
	assert_eq(_find("/a b/c.png"), "/a b/c.png")
	assert_eq(_find("missing"), "")
	assert_eq(_find(""), "")


func test_current_theme() -> void:
	var previous := OS.get_environment("XDG_CONFIG_HOME")
	OS.set_environment("XDG_CONFIG_HOME", folder)
	assert_eq(IconTheme.get_current_theme(), "")
	_write("gtk-3.0/settings.ini", "[Settings]\ngtk-icon-theme-name = Gtk Theme\n")
	assert_eq(IconTheme.get_current_theme(), "Gtk Theme")
	_write("kdeglobals", "[General]\nTheme=wrong\n[Icons]\nTheme=breeze-dark\n")
	assert_eq(IconTheme.get_current_theme(), "breeze-dark")
	if previous.is_empty():
		OS.unset_environment("XDG_CONFIG_HOME")
		return
	OS.set_environment("XDG_CONFIG_HOME", previous)
