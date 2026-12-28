extends GutTest


func test_build_paths_prefer_matching_profile() -> void:
	var release_paths := Reaper._get_build_paths("x86_64", false)
	assert_eq(release_paths[0], "./extensions/target/x86_64-unknown-linux-gnu/release")
	assert_eq(release_paths[1], "./extensions/target/x86_64-unknown-linux-gnu/debug")

	var debug_paths := Reaper._get_build_paths("x86_64", true)
	assert_eq(debug_paths[0], "./extensions/target/x86_64-unknown-linux-gnu/debug")
	assert_eq(debug_paths[1], "./extensions/target/x86_64-unknown-linux-gnu/release")


func test_build_paths_use_rust_architecture_name() -> void:
	var paths := Reaper._get_build_paths("arm64", false)
	assert_eq(paths[0], "./extensions/target/aarch64-unknown-linux-gnu/release")


func test_reaper_from_build_is_discovered() -> void:
	var command := Reaper.get_reaper_command()
	assert_string_contains(command, "-unknown-linux-gnu/")
	assert_true(FileAccess.file_exists(command), "should find the reaper from the build")
