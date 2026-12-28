extends ColorRect
class_name XmbBackground

## Draws the animated background of the XMB
##
## A ribbon of fabric and particles float in front of a gradient. Everything is
## calculated by shaders. The ribbon is drawn into its own texture, which allows
## it to be smoothed and blurred.

const XMB_THEME := preload("res://core/ui/xmb/xmb_theme.tres")
const RIBBON_SHADER := preload("res://core/ui/xmb/xmb_ribbon.gdshader")
const DUST_SHADER := preload("res://core/ui/xmb/xmb_dust.gdshader")
## Seconds until the parts of the motion repeat at normal speed. The first two were
## measured. The others are estimates without a common multiple, so the ribbon as a
## whole does not repeat.
const PERIODS: Array[float] = [20.5, 11.0, 167.0, 73.0, 29.3, -21.7, 15.1, 25.9, 41.3, 33.1, 37.7, 19.9]
## Must match the shader of the particles
const DUST_CYCLE := 3600.0
# Vertices along and across the ribbon
const RIBBON_SEGMENTS := Vector2i(160, 112)
# Resolution of the sharp ribbon relative to the screen. The folds are almost horizontal,
# so few columns are enough, and their interpolation smooths the edges.
const RIBBON_RESOLUTION := Vector2(0.25, 1.0)
# The blurred ribbon is drawn with a fraction of the resolution
const BLUR_DOWNSCALE := 4
# Longest time that passes during one frame
const MAX_STEP := 0.1

## Whether the background is blurred, as it is behind submenus
var is_blurred := false

var _time := 0.0
var _dust_time := 0.0
var _blur := 0.0
var _ribbon_material := ShaderMaterial.new()
var _dust_material := ShaderMaterial.new()

@onready var _material := material as ShaderMaterial
@onready var _ribbon := $Ribbon as SubViewport
@onready var _small_ribbon := $SmallRibbon as SubViewport
@onready var _blurred_ribbon := $BlurredRibbon as SubViewport
@onready var _blur_rect := $BlurredRibbon/Blur as ColorRect
@onready var _dust := $Dust as MultiMeshInstance2D
@onready var _colors := $Colors as XmbBackgroundColors


func _ready() -> void:
	_time = XMB_THEME.wave_start
	_ribbon_material.shader = RIBBON_SHADER
	_ribbon_material.set_shader_parameter(&"amplitude", XMB_THEME.wave_amplitude)
	_ribbon_material.set_shader_parameter(&"thickness", XMB_THEME.ribbon_thickness)
	_ribbon_material.set_shader_parameter(&"layer_light", XMB_THEME.ribbon_layer_light)
	_ribbon_material.set_shader_parameter(&"edge_light", XMB_THEME.ribbon_highlight)
	_ribbon_material.set_shader_parameter(&"edge_sharpness", XMB_THEME.ribbon_highlight_sharpness)
	var mesh := _create_ribbon_mesh()
	for viewport: SubViewport in [_ribbon, _small_ribbon]:
		var instance := viewport.get_child(0) as MeshInstance2D
		instance.mesh = mesh
		instance.material = _ribbon_material

	_dust_material.shader = DUST_SHADER
	_dust_material.set_shader_parameter(&"amplitude", XMB_THEME.wave_amplitude)
	_dust_material.set_shader_parameter(&"drift", XMB_THEME.particle_speed)
	_dust_material.set_shader_parameter(&"size", XMB_THEME.particle_size)
	_dust_material.set_shader_parameter(&"color_strength", XMB_THEME.particle_color_strength)
	_dust.material = _dust_material

	_material.set_shader_parameter(&"ribbon", _ribbon.get_texture())
	_material.set_shader_parameter(&"blurred_ribbon", _blurred_ribbon.get_texture())
	_material.set_shader_parameter(&"night_gradient", _create_night_gradient())
	_material.set_shader_parameter(&"day_light", XMB_THEME.background_day_light)
	_material.set_shader_parameter(&"dusk_depth", XMB_THEME.background_dusk_depth)
	_material.set_shader_parameter(&"brightness", XMB_THEME.background_brightness)
	var blur_material := _blur_rect.material as ShaderMaterial
	blur_material.set_shader_parameter(&"ribbon", _small_ribbon.get_texture())

	_colors.changed.connect(_update_colors)
	_update_colors()
	resized.connect(_update_size)
	_update_size()
	visibility_changed.connect(_on_visibility_changed)
	_on_visibility_changed()


func _process(delta: float) -> void:
	delta = minf(delta, MAX_STEP)
	_time += delta * XMB_THEME.wave_speed
	_dust_time = fposmod(_dust_time + delta, DUST_CYCLE)

	var phases := PackedFloat32Array()
	for period in PERIODS:
		phases.append(fposmod(_time / period, 1.0) * TAU)
	_ribbon_material.set_shader_parameter(&"phases", phases)
	_dust_material.set_shader_parameter(&"phases", phases)
	_dust_material.set_shader_parameter(&"time", _dust_time)

	var duration := XMB_THEME.blur_enter_duration if is_blurred else XMB_THEME.blur_exit_duration
	var blur := move_toward(_blur, float(is_blurred), delta / maxf(duration, 0.001))
	if blur != _blur:
		_blur = blur
		_update_blur()


func _update_blur() -> void:
	# The smallest amounts of blur are a mix with the sharp ribbon
	_material.set_shader_parameter(&"blur_mix", smoothstep(0.0, 0.3, _blur))
	var deviation := XMB_THEME.blur_strength * _blur * _get_pixel_scale() / BLUR_DOWNSCALE
	(_blur_rect.material as ShaderMaterial).set_shader_parameter(&"deviation", deviation)
	# The particles disappear before the blur is complete
	var opacity := 1.0 - smoothstep(0.0, 0.45, _blur)
	_dust_material.set_shader_parameter(&"opacity", XMB_THEME.particle_opacity * opacity)
	_dust.visible = opacity > 0.0
	_update_viewports()


# Only draw what is visible
func _update_viewports() -> void:
	var is_drawn := is_visible_in_tree()
	_set_drawn(_ribbon, is_drawn and _blur < 0.3)
	_set_drawn(_small_ribbon, is_drawn and _blur > 0.0)
	_set_drawn(_blurred_ribbon, is_drawn and _blur > 0.0)


func _set_drawn(viewport: SubViewport, is_drawn: bool) -> void:
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_drawn else SubViewport.UPDATE_DISABLED


# The motion pauses while the background is hidden and continues from there
func _on_visibility_changed() -> void:
	set_process(is_visible_in_tree())
	_update_viewports()


func _update_colors() -> void:
	var palette := _colors.palette
	for parameter: StringName in [&"top_left", &"top_right", &"bottom_left", &"bottom_right", &"night_left", &"night_right"]:
		var color := palette.get(parameter) as Color
		_material.set_shader_parameter(parameter, Vector3(color.r, color.g, color.b))
	_material.set_shader_parameter(&"daylight", _colors.daylight)
	# The ribbon adds less light during the day
	var opacity := lerpf(1.0, XMB_THEME.ribbon_day_opacity, _colors.daylight)
	_material.set_shader_parameter(&"ribbon_opacity", XMB_THEME.ribbon_opacity * opacity)


# The steps of an 8 bit texture would be visible, because the colors are dark
func _create_night_gradient() -> GradientTexture1D:
	var texture := GradientTexture1D.new()
	texture.width = 1024
	texture.use_hdr = true
	texture.gradient = XMB_THEME.background
	return texture


# Returns the number of screen pixels per unit of the canvas
func _get_pixel_scale() -> float:
	return get_viewport().get_stretch_transform().get_scale().y


func _update_size() -> void:
	var pixels := Vector2i((size * _get_pixel_scale()).ceil())
	_ribbon.size = Vector2i(Vector2(pixels) * RIBBON_RESOLUTION).max(Vector2i.ONE)
	_small_ribbon.size = (pixels / BLUR_DOWNSCALE).max(Vector2i.ONE)
	_blurred_ribbon.size = _small_ribbon.size
	_blur_rect.size = _blurred_ribbon.size
	for viewport: SubViewport in [_ribbon, _small_ribbon]:
		(viewport.get_child(0) as MeshInstance2D).scale = viewport.size
	_ribbon_material.set_shader_parameter(&"canvas_size", size)
	_dust_material.set_shader_parameter(&"canvas_size", size)
	_dust_material.set_shader_parameter(&"pixel_size", 1.0 / _get_pixel_scale())
	_dust.multimesh = _create_dust()
	_update_blur()


# A grid from (0, 0) to (1, 1) that the shader moves into place
func _create_ribbon_mesh() -> ArrayMesh:
	var vertices := PackedVector2Array()
	var indices := PackedInt32Array()
	for y in RIBBON_SEGMENTS.y + 1:
		for x in RIBBON_SEGMENTS.x + 1:
			vertices.append(Vector2(x, y) / Vector2(RIBBON_SEGMENTS))
			if x == RIBBON_SEGMENTS.x or y == RIBBON_SEGMENTS.y:
				continue
			var i := y * (RIBBON_SEGMENTS.x + 1) + x
			var below := i + RIBBON_SEGMENTS.x + 1
			indices.append_array([i, i + 1, below, i + 1, below + 1, below])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


# The shader places the instances, so they are all the same here
func _create_dust() -> MultiMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 2.0
	var dust := MultiMesh.new()
	dust.mesh = quad
	dust.instance_count = roundi(XMB_THEME.particle_count * size.x / XMB_THEME.reference_size.x)
	dust.custom_aabb = AABB(Vector3.ZERO, Vector3(size.x, size.y, 0.0))
	for i in dust.instance_count:
		dust.set_instance_transform_2d(i, Transform2D.IDENTITY)
	return dust
