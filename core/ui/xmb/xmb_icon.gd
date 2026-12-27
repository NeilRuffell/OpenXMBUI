extends Node2D
class_name XmbIcon

## An icon that stays sharp at any size. The origin of the node is its centre.

## How the shader lights an icon. Must match the constants in the shader.
enum Style {BEVEL, DOME, FADE}

const XMB_THEME := preload("res://core/ui/xmb/xmb_theme.tres")
const SHADER := preload("res://core/ui/xmb/xmb_icon.gdshader")
const ICON_PATH := "res://assets/ui/xmb/icons/%s.svg"
const STYLES: Dictionary[StringName, Style] = {
	&"setting": Style.DOME,
	&"back_arrow": Style.FADE,
}

# Shared by all icons
static var _material: ShaderMaterial
static var _textures: Dictionary[StringName, Texture2D] = {}

@export var icon: StringName:
	set(value):
		icon = value
		set_instance_shader_parameter(&"style", STYLES.get(icon, Style.BEVEL))
		queue_redraw()
@export var badge: StringName:
	set(value):
		badge = value
		_update_badge()
		queue_redraw()
## Size of the 128x128 artboard on the reference canvas
@export var cell_size := 80.0:
	set(value):
		cell_size = value
		_update_badge()
		queue_redraw()

var _badge_icon: XmbIcon


func _init() -> void:
	material = _get_material()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _draw() -> void:
	var texture := _get_texture(icon)
	if not texture:
		return
	var size := cell_size
	var center := Vector2.ZERO
	if badge:
		size *= XMB_THEME.badged_icon_scale
		center = XmbTheme.to_canvas(XMB_THEME.badged_icon_offset) * cell_size
	draw_texture_rect(texture, Rect2(center - Vector2.ONE * size / 2.0, Vector2.ONE * size), false)


func _update_badge() -> void:
	if not _badge_icon and not badge:
		return
	if not _badge_icon:
		_badge_icon = XmbIcon.new()
		add_child(_badge_icon, false, Node.INTERNAL_MODE_BACK)
	_badge_icon.icon = badge
	_badge_icon.cell_size = cell_size * XMB_THEME.badge_scale
	_badge_icon.position = XmbTheme.to_canvas(XMB_THEME.badge_offset) * cell_size


# Returns null if the icon does not exist
static func _get_texture(icon_name: StringName) -> Texture2D:
	if not icon_name:
		return null
	if _textures.has(icon_name):
		return _textures[icon_name]
	var path := ICON_PATH % icon_name
	var texture: Texture2D
	if ResourceLoader.exists(path):
		texture = load(path) as Texture2D
	if not texture:
		push_warning("XMB icon does not exist: ", path)
	_textures[icon_name] = texture
	return texture


static func _get_material() -> ShaderMaterial:
	if _material:
		return _material
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"body_color", XMB_THEME.icon_color)
	_material.set_shader_parameter(&"body_opacity", XMB_THEME.icon_opacity)
	_material.set_shader_parameter(&"bevel_width", XMB_THEME.icon_bevel_width)
	_material.set_shader_parameter(&"bevel_shade", XMB_THEME.icon_bevel_shade)
	_material.set_shader_parameter(&"bevel_light", XMB_THEME.icon_bevel_light)
	_material.set_shader_parameter(&"light_direction", _get_direction(XMB_THEME.icon_light_direction))
	_material.set_shader_parameter(&"glint_strength", XMB_THEME.icon_glint_strength)
	_material.set_shader_parameter(&"glint_sharpness", XMB_THEME.icon_glint_sharpness)
	_material.set_shader_parameter(&"glint_direction", _get_direction(XMB_THEME.icon_glint_direction))
	_material.set_shader_parameter(&"dome_strength", XMB_THEME.icon_dome_strength)
	return _material


static func _get_direction(direction: Vector2) -> Vector2:
	return XmbTheme.to_canvas(direction).normalized()
