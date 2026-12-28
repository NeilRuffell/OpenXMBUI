extends Node2D
class_name XmbStatusPanel

## The box in the upper right corner of the screen that shows the time

const XMB_THEME := preload("res://core/ui/xmb/xmb_theme.tres")
# Long enough to leave the screen on every aspect ratio
const BOX_WIDTH := 4000.0
const BOX_MARGIN := 2.0
# Size of the artboard of the icon relative to the icon
const ICON_ARTBOARD := 36.0 / 32.0

## Shown instead of the current time, in the same format
@export var fixed_time := "":
	set(value):
		fixed_time = value
		if is_node_ready():
			update_time()

var _tween: Tween

@onready var box := $Box as ColorRect
@onready var clock_text := $ClockText as XmbText
@onready var clock_icon := $ClockIcon as ColorRect
@onready var timer := $Timer as Timer


func _ready() -> void:
	var height := XMB_THEME.status_height
	box.position = XmbTheme.to_canvas(Vector2(XMB_THEME.status_left, XMB_THEME.status_center + height / 2.0)) - Vector2.ONE * BOX_MARGIN
	box.size = Vector2(BOX_WIDTH, height + BOX_MARGIN * 2.0)
	var material_box := box.material as ShaderMaterial
	material_box.set_shader_parameter("size", box.size)
	material_box.set_shader_parameter("margin", BOX_MARGIN)
	material_box.set_shader_parameter("corner_radius", XMB_THEME.status_corner_radius)
	material_box.set_shader_parameter("edge_width", XMB_THEME.status_edge_width)
	material_box.set_shader_parameter("edge_opacity", XMB_THEME.status_edge_opacity)
	material_box.set_shader_parameter("fill_opacity", XMB_THEME.status_fill_opacity)

	clock_text.position = XmbTheme.to_canvas(Vector2(XMB_THEME.clock_right, XMB_THEME.status_center + XMB_THEME.clock_baseline))
	clock_icon.size = Vector2.ONE * XMB_THEME.clock_icon_size * ICON_ARTBOARD
	clock_icon.position = XmbTheme.to_canvas(XMB_THEME.clock_icon_position) - clock_icon.size / 2.0
	clock_icon.color = XMB_THEME.text_color

	timer.timeout.connect(update_time)
	update_time()


## Fade the panel out while something is in front of it, or fade it in again
func set_faded(is_faded: bool) -> void:
	var opacity := 0.0 if is_faded else 1.0
	if modulate.a == opacity and not (_tween and _tween.is_running()):
		return
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", opacity, XMB_THEME.options_fade_duration)


## Show the current time, and update it again when the next minute starts
func update_time() -> void:
	var now := Time.get_datetime_dict_from_system()
	var time := fixed_time
	if time.is_empty():
		time = "%d/%d %d:%02d" % [now["day"], now["month"], now["hour"], now["minute"]]
	clock_text.text = time

	var hands := time.get_slice(" ", 1).split_floats(":")
	if hands.size() == 2:
		var material_icon := clock_icon.material as ShaderMaterial
		material_icon.set_shader_parameter("hour_angle", TAU * (hands[0] + hands[1] / 60.0) / 12.0)
		material_icon.set_shader_parameter("minute_angle", TAU * hands[1] / 60.0)

	timer.start(60.0 - fmod(Time.get_unix_time_from_system(), 60.0))
