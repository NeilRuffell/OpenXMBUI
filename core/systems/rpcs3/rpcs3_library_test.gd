extends GutTest

const SfoTest := preload("res://core/systems/rpcs3/param_sfo_test.gd")
const ICON := BoxArtProvider.LAYOUT.ICON
const BACKGROUND := BoxArtProvider.LAYOUT.BACKGROUND
const FOREGROUND := BoxArtProvider.LAYOUT.FOREGROUND
const VARIABLES: Array[String] = ["HOME", "PATH", "XDG_DATA_HOME", "XDG_DATA_DIRS", "XDG_CONFIG_HOME"]
const DISC_SFO := {"CATEGORY": "DG", "TITLE_ID": "BLES00001", "TITLE": "Disc Game"}

var library_manager := load("res://core/global/library_manager.tres") as LibraryManager
var launch_manager := load("res://core/global/launch_manager.tres") as LaunchManager
var boxart_manager := load("res://core/global/boxart_manager.tres") as BoxArtManager

# All files of a test are in this folder
var root := ProjectSettings.globalize_path("user://rpcs3 tëst")
var config_dir := root.path_join(".config/rpcs3")
var hdd_dir: String
var library: Rpcs3Library
var _environment := {}


func before_each() -> void:
	for variable in VARIABLES:
		_environment[variable] = OS.get_environment(variable)
		OS.unset_environment(variable)
	OS.set_environment("HOME", root)
	OS.set_environment("PATH", root.path_join("bin"))
	_remove_folder(root)
	hdd_dir = config_dir.path_join("dev_hdd0/game")
	_write_program(root.path_join("bin/rpcs3"))


func after_each() -> void:
	if library:
		if library_manager.has_library(library.library_id):
			library_manager.unregister_library(library)
		library.free()
		library = null
	for variable in VARIABLES:
		if (_environment[variable] as String).is_empty():
			OS.unset_environment(variable)
		else:
			OS.set_environment(variable, _environment[variable] as String)
	_remove_folder(root)


func _remove_folder(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	var directory := DirAccess.open(path)
	directory.include_hidden = true
	for folder in directory.get_directories():
		_remove_folder(path.path_join(folder))
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)


func _write(path: String, data: PackedByteArray = [0]) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	FileAccess.open(path, FileAccess.WRITE).store_buffer(data)


func _write_text(path: String, text: String) -> void:
	_write(path, text.to_utf8_buffer())


# Writes the arguments that it is started with to a file
func _write_program(path: String) -> void:
	_write_text(path, "#!/bin/sh\nprintf '%s\\n' \"$@\" > \"$HOME/args\"\n")
	FileAccess.set_unix_permissions(path, 0x1ED)


func _create_image(color := Color.RED) -> PackedByteArray:
	var image := Image.create(32, 17, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return image.save_png_to_buffer()


func _add_content(folder: String, metadata: Dictionary, has_program := true) -> void:
	_write(folder.path_join("PARAM.SFO"), SfoTest.create_sfo(metadata))
	if has_program:
		_write(folder.path_join("USRDIR/EBOOT.BIN"))


func _add_installed(id: String, title: String, category := "HG") -> String:
	var folder := hdd_dir.path_join(id)
	_add_content(folder, {"CATEGORY": category, "TITLE_ID": id, "TITLE": title})
	return folder


func _add_disc(path: String, metadata := DISC_SFO) -> void:
	_write(path.path_join("PS3_DISC.SFB"))
	_add_content(path.path_join("PS3_GAME"), metadata)


func _create_record(record_name: String, sector: int, size: int, is_directory: bool) -> PackedByteArray:
	var record := PackedByteArray()
	record.resize(33)
	record += record_name.to_ascii_buffer()
	if record.size() % 2:
		record.append(0)
	record[0] = record.size()
	record.encode_u32(2, sector)
	record.encode_u32(10, size)
	record[25] = DiscImage.DIRECTORY_FLAG if is_directory else 0
	record[32] = record_name.length()
	return record


# Returns an ISO image. Folders are dictionaries and files are arrays.
func _create_disc_image(files: Dictionary) -> PackedByteArray:
	var sectors: Array[PackedByteArray] = []
	for i in 17:
		sectors.append(PackedByteArray())
	var root_record := _add_to_image(sectors, String.chr(0), files)
	var descriptor := PackedByteArray([1]) + "CD001".to_ascii_buffer()
	descriptor.resize(DiscImage.ROOT_RECORD_OFFSET)
	sectors[16] = descriptor + root_record
	var data := PackedByteArray()
	for sector in sectors:
		sector.resize(DiscImage.SECTOR_SIZE)
		data += sector
	return data


func _add_to_image(sectors: Array[PackedByteArray], entry_name: String, content: Variant) -> PackedByteArray:
	var data := PackedByteArray()
	if content is Dictionary:
		for child: String in content:
			data += _add_to_image(sectors, child, content[child])
	else:
		data = content
	var record := _create_record(entry_name, sectors.size(), data.size(), content is Dictionary)
	for start in range(0, maxi(data.size(), 1), DiscImage.SECTOR_SIZE):
		sectors.append(data.slice(start, start + DiscImage.SECTOR_SIZE))
	return record


func _scan(program := "") -> Rpcs3Scanner:
	var scanner := Rpcs3Scanner.new(root.path_join("cache"), program)
	# Programs of this system must not be found
	scanner.data_folders = [root.path_join(".local/share")]
	scanner.run()
	return scanner


func _get_ids(items: Array[LibraryLaunchItem]) -> Array[String]:
	var ids: Array[String] = []
	for item in items:
		ids.append(item.provider_app_id)
	ids.sort()
	return ids


func _register_library() -> void:
	library = (load("res://core/systems/rpcs3/rpcs3_library.tscn") as PackedScene).instantiate() as Rpcs3Library
	library.logger = Log.get_logger("Rpcs3LibraryTest")
	library.library_id = "rpcs3_test"
	library_manager.register_library(library)
	await _wait_until_loaded()


func _wait_until_loaded() -> void:
	watch_signals(library_manager)
	await wait_for_signal(library_manager.library_loaded, 5)
	assert_signal_emitted_with_parameters(library_manager, "library_loaded", ["rpcs3_test"])


func test_nothing_happens_without_rpcs3() -> void:
	DirAccess.remove_absolute(root.path_join("bin/rpcs3"))
	_add_installed("NPUB00001", "Game")
	var scanner := _scan()
	assert_eq(scanner.items.size(), 0)
	assert_null(scanner.emblem)
	assert_false(DirAccess.dir_exists_absolute(root.path_join("cache")))


func test_nothing_happens_without_games() -> void:
	assert_eq(_scan().items.size(), 0)
	assert_false(DirAccess.dir_exists_absolute(config_dir), "should not create folders of RPCS3")


func test_desktop_entry_is_preferred() -> void:
	var program := root.path_join("App Images/rpcs3 1%.appimage")
	_write_program(program)
	_write(root.path_join("icon"), _create_image())
	var folder := root.path_join(".local/share/applications")
	_write_text(folder.path_join("a rpcs3.desktop"), "[Desktop Entry]\nExec=rpcs3 --no-gui \"%%RPCS3_GAMEID%%:X\"\n")
	_write_text(folder.path_join("b rpcs3.desktop"), "[Desktop Entry]\nExec=/missing/rpcs3 %f\n")
	var entry := "[Desktop Entry]\nExec=env A=1=2 \"%s\" --option %%f\nIcon=%s\n[Desktop Action a]\nExec=b\n"
	_write_text(folder.path_join("rpcs3.desktop"), entry % [program.replace("%", "%%"), root.path_join("icon")])
	var installation := Rpcs3Installation.find()
	assert_eq(installation.command, program)
	assert_eq(installation.args, PackedStringArray(["--option"]))
	assert_eq(installation.env, {"A": "1=2"})
	assert_eq(installation.config_dir, config_dir)
	assert_not_null(_scan().emblem)


func test_flatpak_uses_its_own_folder() -> void:
	_write_program(root.path_join("bin/flatpak"))
	var exec := "flatpak run --command=rpcs3 --file-forwarding net.rpcs3.RPCS3 @@ %f @@"
	var path := root.path_join(".local/share/applications/net.rpcs3.RPCS3.desktop")
	_write_text(path, "[Desktop Entry]\nExec=%s\n" % exec)
	var installation := Rpcs3Installation.find()
	assert_eq(installation.args, PackedStringArray(["run", "--command=rpcs3", "--file-forwarding", "net.rpcs3.RPCS3"]))
	assert_eq(installation.config_dir, root.path_join(".var/app/net.rpcs3.RPCS3/config/rpcs3"))


func test_installation_that_was_used_is_preferred() -> void:
	_write_program(root.path_join("unused"))
	_write_text(root.path_join(".local/share/applications/rpcs3.desktop"), "[Desktop Entry]\nExec=env XDG_CONFIG_HOME=/missing \"%s\"\n" % root.path_join("unused"))
	assert_eq(Rpcs3Installation.find("", [root.path_join(".local/share")]).command, root.path_join("unused"))
	_add_installed("NPUB00001", "Game")
	assert_eq(_scan().items[0].command, root.path_join("bin/rpcs3"))


func test_portable_installations_are_found() -> void:
	var program := root.path_join("portable app/rpcs3.AppImage")
	_write_program(program)
	assert_eq(Rpcs3Installation.find(program).config_dir, config_dir)
	DirAccess.make_dir_absolute(program + ".config")
	assert_eq(Rpcs3Installation.find(program).config_dir, program + ".config/rpcs3")
	DirAccess.make_dir_absolute(program.get_base_dir().path_join("portable"))
	assert_eq(Rpcs3Installation.find(program).config_dir, program.get_base_dir().path_join("portable"))
	assert_null(Rpcs3Installation.find("/missing"))


func test_only_games_on_the_hard_disk_are_found() -> void:
	_add_installed("NPUB00001", "Größe: 日本\n")
	_add_installed("BLES00001", "Update", "GD")
	_add_installed("NPUB00002", "Application", "AV")
	_add_content(hdd_dir.path_join("NPUB00003"), {"CATEGORY": "HG", "TITLE_ID": "NPUB00003"}, false)
	_add_content(hdd_dir.path_join("NPUB00004"), {"CATEGORY": "HG", "TITLE_ID": "../x"})
	_write(hdd_dir.path_join("NPUB00005/PARAM.SFO"), "damaged".to_ascii_buffer())
	DirAccess.make_dir_recursive_absolute(hdd_dir.path_join("TEST12345/USRDIR"))
	var scanner := _scan()
	assert_eq(_get_ids(scanner.items), ["NPUB00001"] as Array[String])
	assert_eq(scanner.skipped.size(), 6)
	var item := scanner.items[0]
	assert_eq(item.name, "Größe: 日本")
	assert_eq(item.command, root.path_join("bin/rpcs3"))
	assert_eq(item.args, PackedStringArray(["--no-gui", "%RPCS3_GAMEID%:NPUB00001"]))
	assert_false(ControllerMode.is_steam_game(item))


func test_title_uses_the_language_of_the_system() -> void:
	var metadata := {"CATEGORY": "HG", "TITLE_ID": "NPUB00001", "TITLE": "Game", "TITLE_04": "Spiel"}
	_add_content(hdd_dir.path_join("NPUB00001"), metadata)
	assert_eq(_scan().items[0].name, "Game")
	_write_text(config_dir.path_join("config.yml"), "Core:\n  Language: French\nSystem:\n  Language: German\nVideo:\n  A: B\n")
	assert_eq(_scan().items[0].name, "Spiel")


func test_hard_disk_can_be_somewhere_else() -> void:
	hdd_dir = root.path_join("other: \"disk\"/hdd/game")
	_add_installed("NPUB00001", "Game")
	var emulator_dir := JSON.stringify(root.path_join("other: \"disk\""))
	_write_text(config_dir.path_join("vfs.yml"), "$(EmulatorDir): %s\n/dev_hdd0/: $(EmulatorDir)hdd/\n/dev_usb***/:\n  /dev_usb000:\n    Path: a\n" % emulator_dir)
	assert_eq(_get_ids(_scan().items), ["NPUB00001"] as Array[String])


func test_folder_with_another_name_is_started_by_its_path() -> void:
	_add_installed("NPUB00001", "Game")
	var folder := hdd_dir.path_join("NPUB00001_B")
	_add_content(folder, {"CATEGORY": "HG", "TITLE_ID": "NPUB00001", "TITLE": "Game"})
	var items := _scan().items
	assert_eq(_get_ids(items), ["NPUB00001", "NPUB00001/NPUB00001_B"] as Array[String])
	var index := items.find_custom(func(item: LibraryLaunchItem) -> bool: return item.provider_app_id.contains("/"))
	assert_eq(items[index].args[1], folder.path_join("USRDIR/EBOOT.BIN"))


func test_registered_games_are_found() -> void:
	var disc := root.path_join("My Gämes/Disc")
	_add_disc(disc)
	_add_disc(root.path_join("US"), {"CATEGORY": "DG", "TITLE_ID": "BLUS00001", "TITLE": "Disc Game"})
	_add_content(root.path_join("external"), {"CATEGORY": "HG", "TITLE_ID": "NPUB00009", "TITLE": "External"})
	# An update belongs to the disc, and is not another game
	_add_installed("BLES00001", "Update", "GD")
	_add_installed("NPUB00001", "Installed")
	_add_content(root.path_join("copy"), {"CATEGORY": "HG", "TITLE_ID": "NPUB00001", "TITLE": "Copy"})
	_write_text(config_dir.path_join("games.yml"), "\n".join([
		"BLES00001: " + disc + "/", "BLUS00001: \"%s\"" % root.path_join("US"),
		"NPUB00009: " + root.path_join("external"), "NPUB00001: " + root.path_join("copy"),
		"BLES00002: /missing", "BLES00003: " + disc, "NPUB00008: " + hdd_dir.path_join("BLES00001"), "broken",
	]))
	var scanner := _scan()
	assert_eq(_get_ids(scanner.items), ["BLES00001", "BLUS00001", "NPUB00001", "NPUB00009"] as Array[String])
	var names := scanner.items.map(func(item: LibraryLaunchItem) -> String: return item.name)
	assert_eq(names.count("Disc Game"), 2, "should keep both regions")
	assert_does_not_have(names, "Copy")


func test_disc_images_are_found() -> void:
	var icon := _create_image()
	var game := {"PARAM.SFO;1": SfoTest.create_sfo(DISC_SFO), "ICON0.PNG;1": icon, "PIC0.PNG;1": icon, "PIC1.PNG;1": "encrypted".to_ascii_buffer(), "USRDIR": {"EBOOT.BIN;1": PackedByteArray([0])}}
	# Fills more than one sector
	for i in 60:
		game["FILE%04d.DAT;1" % i] = PackedByteArray()
	var path := root.path_join("Größe: (EU).iso")
	_write(path, _create_disc_image({"PS3_GAME": game}))
	_write_text(config_dir.path_join("games.yml"), "BLES00001: %s\n" % JSON.stringify(path))
	var item := _scan().items[0]
	assert_eq(item.name, "Disc Game")
	assert_eq(item.args[1], "%RPCS3_GAMEID%:BLES00001")
	var icons := item.metadata[Rpcs3Scanner.METADATA_ICONS] as PackedStringArray
	assert_eq(icons.size(), 1)
	assert_eq(FileAccess.get_file_as_bytes(icons[0]), icon)
	assert_eq((item.metadata[Rpcs3Scanner.METADATA_BACKGROUNDS] as PackedStringArray).size(), 0)
	var foregrounds := item.metadata[Rpcs3Scanner.METADATA_FOREGROUNDS] as PackedStringArray
	assert_eq(foregrounds.size(), 1)
	assert_eq(FileAccess.get_file_as_bytes(foregrounds[0]), icon)

	# Copies are used again, and are removed together with the game
	assert_eq(_scan().items[0].to_dict(), item.to_dict())
	DirAccess.remove_absolute(path)
	assert_eq(_scan().items.size(), 0)
	assert_false(FileAccess.file_exists(icons[0]))


func test_damaged_disc_images_are_skipped() -> void:
	var data := _create_disc_image({"PS3_GAME": {"PARAM.SFO;1": SfoTest.create_sfo(DISC_SFO), "USRDIR": {"EBOOT.BIN;1": PackedByteArray([0])}}})
	_write_text(config_dir.path_join("games.yml"), "BLES00001: %s\n" % root.path_join("a.iso"))
	_write(root.path_join("a.iso"), data)
	assert_eq(_scan().items.size(), 1)
	# Folders and metadata are at the end
	for start in range(0, data.size(), DiscImage.SECTOR_SIZE):
		_write(root.path_join("a.iso"), data.slice(0, start))
		assert_eq(_scan().items.size(), 0)
	for start in range(17 * DiscImage.SECTOR_SIZE, data.size(), DiscImage.SECTOR_SIZE):
		var damaged := data.duplicate()
		for i in DiscImage.SECTOR_SIZE:
			damaged[start + i] = 0xFF
		_write(root.path_join("a.iso"), damaged)
		_scan()
	pass_test("should not crash")


func test_artwork_of_an_update_is_preferred() -> void:
	var disc := root.path_join("Disc")
	_add_disc(disc)
	_write_text(config_dir.path_join("games.yml"), "BLES00001: %s\n" % disc)
	library = Rpcs3Library.new()
	assert_eq(library.get_artwork_paths(_scan().items[0], ICON), PackedStringArray())

	var game := disc.path_join("PS3_GAME")
	var update := _add_installed("BLES00001", "Update", "GD")
	var custom := config_dir.path_join("Icons/game_icons/BLES00001")
	# User profiles have the title ID of the game, but an icon of their own
	var profile := hdd_dir.path_join("BLES00001_USER1")
	_add_content(profile, {"CATEGORY": "GD", "TITLE_ID": "BLES00001", "TITLE": "Profile"}, false)
	for folder: String in [game, update, custom, profile]:
		_write(folder.path_join("ICON0.PNG"), _create_image())
	_write(update.path_join("ICON0_01.PNG"), _create_image())
	_write(game.path_join("PIC1.PNG"), _create_image())
	_write(game.path_join("PIC0.PNG"), _create_image())
	_write(update.path_join("PIC0_01.PNG"), _create_image())
	var items := _scan().items
	assert_eq(items.size(), 1)
	assert_eq(library.get_artwork_paths(items[0], ICON), PackedStringArray([
		custom.path_join("ICON0.PNG"), update.path_join("ICON0_01.PNG"), update.path_join("ICON0.PNG"), game.path_join("ICON0.PNG"),
	]))
	assert_eq(library.get_artwork_paths(items[0], BACKGROUND), PackedStringArray([game.path_join("PIC1.PNG")]))
	assert_eq(library.get_artwork_paths(items[0], FOREGROUND), PackedStringArray([update.path_join("PIC0_01.PNG"), game.path_join("PIC0.PNG")]))
	assert_eq(library.get_artwork_paths(items[0], BoxArtProvider.LAYOUT.LOGO), PackedStringArray())


func test_reload_adds_changes_and_removes_games() -> void:
	_write(root.path_join(".local/share/icons/hicolor/256x256/apps/rpcs3.png"), _create_image(Color.BLUE))
	var folder := _add_installed("NPUB00001", "First")
	_add_installed("NPUB00002", "Second")
	await _register_library()
	var first := library_manager.get_app("rpcs3_test:NPUB00001")
	assert_not_null(library_manager.get_app("rpcs3_test:NPUB00002"))
	assert_eq(library.get_library_name(), "RPCS3")
	assert_not_null(library.library_icon)
	assert_eq(boxart_manager.get_emblem(first), library.library_icon)

	_remove_folder(hdd_dir.path_join("NPUB00002"))
	_add_installed("NPUB00001", "Renamed")
	_write(folder.path_join("ICON0.PNG"), _create_image())
	_add_installed("NPUB00003", "Third")
	library_manager.load_library("rpcs3_test")
	await _wait_until_loaded()
	assert_null(library_manager.get_app("rpcs3_test:NPUB00002"))
	assert_not_null(library_manager.get_app("rpcs3_test:NPUB00003"))
	assert_eq(library_manager.get_app("rpcs3_test:NPUB00001"), first)
	assert_eq(first.name, "Renamed")
	assert_eq(first.launch_items.size(), 1)
	assert_eq(library.get_artwork_paths(first.launch_items[0], ICON), PackedStringArray([folder.path_join("ICON0.PNG")]))


func test_removed_library_does_not_add_games() -> void:
	_add_installed("NPUB00001", "Game")
	await _register_library()
	library_manager.load_library("rpcs3_test")
	library_manager.load_library("rpcs3_test")
	library_manager.unregister_library(library)
	await wait_seconds(0.3)
	assert_null(library_manager.get_app("rpcs3_test:NPUB00001"))


func test_game_of_steam_with_the_same_title_is_separate() -> void:
	_add_installed("NPUB00001", "Same")
	await _register_library()
	var steam := SteamLibrary.new()
	steam.library_id = "steam_test"
	library_manager.register_library(steam)
	var shortcut := steam._create_items(["3000000001\t1\tSame\t"])[1]
	steam.launch_item_added.emit(shortcut)
	var game := library_manager.get_app("rpcs3_test:NPUB00001").launch_items[0]
	assert_ne(library_manager.get_app(shortcut.get_library_item_id()), library_manager.get_app(game.get_library_item_id()))
	assert_eq(library_manager.get_apps_by_name("Same").size(), 2)
	assert_true(SteamLibrary.has_input_settings(shortcut))
	assert_false(SteamLibrary.has_input_settings(game))
	library_manager.unregister_library(steam)
	assert_not_null(library_manager.get_app("rpcs3_test:NPUB00001"))
	steam.free()


func test_program_receives_the_game() -> void:
	var folder := hdd_dir.path_join("Größe $(x) 'a'")
	_add_content(folder, {"CATEGORY": "HG", "TITLE_ID": "NPUB00001", "TITLE": "\"; exit 1 #"})
	var app := launch_manager._launch(_scan().items[0])
	OS.set_environment("PATH", _environment["PATH"] as String)
	app.start()
	var expected := "--no-gui\n%s\n" % folder.path_join("USRDIR/EBOOT.BIN")
	for i in 100:
		if FileAccess.file_exists(root.path_join("args")) and FileAccess.get_file_as_string(root.path_join("args")) == expected:
			break
		await wait_seconds(0.05)
	assert_eq(FileAccess.get_file_as_string(root.path_join("args")), expected)
