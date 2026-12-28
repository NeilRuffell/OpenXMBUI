extends Node

const SESSION_HOST := "res://core/systems/session/session_host.tscn"
const DEFAULT_SHELL := "card"
## Scene of every user interface that can be selected with "--shell"
const SHELLS: Dictionary[String, String] = {
	"card": "res://core/ui/card_ui/card_ui.tscn",
	"minimal": "res://core/ui/minimal/minimal_shell.tscn",
	"xmb": "res://core/ui/xmb/xmb_shell.tscn",
}

var args := OS.get_cmdline_args()
var feature_flags := load("res://core/systems/features/feature_flags.tres") as FeatureFlags


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# Resolve feature flags from launch arguments and the environment
	feature_flags.load_from_os()

	# Display a custom help if 'help' in args
	if "help" in args:
		_show_help()
		get_tree().quit()
		return

	# Launch CardUI in overlay mode
	if "--qam-only" in args or "--only-qam" in args:
		print("[WARN] Deprecation Warning: --only-qam and --qam-only launch arguments are deprecated\
		and will be removed in a future update. Use --overlay-mode instead.")
		_change_to_scene("res://core/ui/card_ui_overlay_mode/card_ui_overlay_mode.tscn")
		return
	elif "--overlay-mode" in args:
		_change_to_scene("res://core/ui/card_ui_overlay_mode/card_ui_overlay_mode.tscn")
		return

	var shell := _get_shell_name()
	if not shell in SHELLS:
		printerr("Unknown shell '{0}'. Available shells: {1}".format([shell, ", ".join(SHELLS.keys())]))
		get_tree().quit(1)
		return
	_start_session(SHELLS[shell])


# Returns the shell that was selected with "--shell <name>" or "--shell=<name>"
func _get_shell_name() -> String:
	for i in args.size():
		if args[i].begins_with("--shell="):
			return args[i].trim_prefix("--shell=")
		if args[i] == "--shell":
			return args[i + 1] if i + 1 < args.size() else ""
	return DEFAULT_SHELL


# Start the session with the given shell as its user interface
func _start_session(shell_path: String) -> void:
	var session_scene := load(SESSION_HOST) as PackedScene
	var shell_scene := load(shell_path) as PackedScene
	var session := session_scene.instantiate() as SessionHost
	session.mount_shell(shell_scene.instantiate() as Control)
	get_window().add_child(session)
	queue_free()


# Change to the given scene
func _change_to_scene(scene_path: String) -> void:
	var scene := load(scene_path) as PackedScene
	var root := get_window()
	root.add_child(scene.instantiate())
	queue_free()


# Show command-line help options
func _show_help() -> void:
	print("OpenXMBUI open source game launcher")
	print("")
	print("Usage:")
	print("  ", OS.get_executable_path(), " [flags] [command]")
	print("")
	print("Available Commands:")
	print("  help             Display this help message")
	print("")
	print("Flags:")
	print("  --shell <name>   User interface to load ({0}). Default: {1}".format([", ".join(SHELLS.keys()), DEFAULT_SHELL]))
	print("  --only-qam       Launch in overlay mode (Deprecated)")
	print("  --overlay-mode   Launch in overlay mode")
	print("")
	print("Environment Variables:")
	print("  LOG_LEVEL        Set the global log level (debug,info,warn,error)")
	print("  LOG_LEVEL_<NAME> Set the log level for one logger (debug,info,warn,error)")
	print("  OGUI_FEATURES    Comma-separated list of features to enable")
	print("  OGUI_DISABLED_FEATURES Comma-separated list of features to disable")
	print("")
	print("Features (--feature-<id> / --feature-no-<id>):")
	for feature in feature_flags.get_features():
		var description := feature.description
		if description == "":
			description = "Feature flag"
		print("  ", feature.id, "  ", description)
	print("")
