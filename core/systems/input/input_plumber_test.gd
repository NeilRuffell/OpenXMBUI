extends GutTest


func test_the_service_is_not_contacted_by_default() -> void:
	var input_plumber := load("res://core/systems/input/input_plumber.tres") as InputPlumberInstance
	assert_false(input_plumber.is_running())
	assert_eq(input_plumber.get_composite_devices().size(), 0)
	input_plumber.manage_all_devices = true
	assert_false(input_plumber.manage_all_devices)
	input_plumber.process()
