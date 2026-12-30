extends GutTest

const NAME := "Performance Manager Test"

var library_manager := load("res://core/global/library_manager.tres") as LibraryManager
var performance_manager := load("res://core/systems/performance/performance_manager.tres") as PerformanceManager


func after_each() -> void:
	library_manager._available_apps.erase("other:1")


func test_profiles_that_were_saved_by_name_are_found() -> void:
	var item := LibraryLaunchItem.new()
	item._provider_id = "test"
	item.provider_app_id = "1"
	item.name = NAME
	var path := "user://%s.tres" % item.get_library_item_id().sha256_text()
	var old_path := "user://%s.tres" % NAME.sha256_text()
	var old_profile := PerformanceProfile.new()
	old_profile.name = "Old"
	ResourceSaver.save(old_profile, old_path)
	assert_eq(performance_manager.load_or_create_profile(path, item).name, "Old")

	var other := LibraryItem.new()
	other._id = "other:1"
	other.name = NAME
	library_manager._available_apps[other._id] = other
	assert_eq(performance_manager.load_or_create_profile(path, item).name, NAME, "it is not known which game it belongs to")
	DirAccess.remove_absolute(old_path)
