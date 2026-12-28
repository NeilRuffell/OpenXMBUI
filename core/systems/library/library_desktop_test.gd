extends GutTest

const FOLDER := "user://library_desktop_test"
const FILES: Array[String] = [
	"user/applications/a.desktop", "system/applications/a.desktop", "system/applications/b.desktop",
	"system/icons/hicolor/48x48/apps/game.png",
]
const ICON := BoxArtProvider.LAYOUT.ICON

var library: Library


func before_each() -> void:
	library = (load("res://core/systems/library/library_desktop.tscn") as PackedScene).instantiate() as Library
	library.logger = Log.get_logger("DesktopLibraryTest")
	library.set("desktop_folders", [FOLDER.path_join("user/applications"), FOLDER.path_join("system/applications")])
	for file: String in FILES:
		_write(file, "[Desktop Entry]\nName=Game\nExec=game\nCategories=Game;\nIcon=game\n")


func after_each() -> void:
	library.free()
	for file: String in FILES:
		DirAccess.remove_absolute(FOLDER.path_join(file))


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER.path_join(path).get_base_dir())
	FileAccess.open(FOLDER.path_join(path), FileAccess.WRITE).store_string(text)


func test_files_of_the_user_replace_those_of_the_system() -> void:
	var ids := library.get_library_launch_items().map(func(item: LibraryLaunchItem) -> String: return item.provider_app_id)
	assert_eq(ids, [FOLDER.path_join("user/applications/a.desktop"), FOLDER.path_join("system/applications/b.desktop")])


func test_icons_are_found() -> void:
	var item := library.get_library_launch_items()[0] as LibraryLaunchItem
	assert_eq(library.get_artwork_path(item, ICON), FOLDER.path_join("system/icons/hicolor/48x48/apps/game.png"))
	assert_eq(library.get_artwork_path(item, BoxArtProvider.LAYOUT.BACKGROUND), "")
	item.metadata["icon"] = "missing"
	assert_eq(library.get_artwork_path(item, ICON), "")
	item.metadata["icon"] = "/a/b.png"
	assert_eq(library.get_artwork_path(item, ICON), "/a/b.png")
