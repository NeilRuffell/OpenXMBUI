extends ColorRect
class_name XmbBackground

## Fills the whole screen with the background gradient of the theme

const XMB_THEME := preload("res://core/ui/xmb/xmb_theme.tres")


func _ready() -> void:
	var texture := GradientTexture1D.new()
	texture.width = 1024
	texture.use_hdr = true
	texture.gradient = XMB_THEME.background
	(material as ShaderMaterial).set_shader_parameter("gradient", texture)
