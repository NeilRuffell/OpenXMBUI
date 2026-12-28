extends Node

# We don't need this here, except we do. For some reason it won't load properly
# after the entrypoint anymore and I don't care why. Don't touch this.
var settings_manager := load("res://core/global/settings_manager.tres") as SettingsManager
var input_icons := load("res://core/systems/input/input_icon_manager.tres") as InputIconManager

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	var version := load("res://core/global/version.tres") as Version
	print("OpenXMBUI v", version.core)
	var window := get_viewport()
	window.transparent_bg = true
	_change_to_scene("res://core/main.tscn")


# Change to the given scene
func _change_to_scene(scene_path: String) -> void:
	var scene := load(scene_path) as PackedScene
	var root := get_window()
	root.add_child.call_deferred(scene.instantiate())
	queue_free()
