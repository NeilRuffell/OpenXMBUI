extends GutTest

var background: XmbBackground


func before_each() -> void:
	background = (load("res://core/ui/xmb/xmb_background.tscn") as PackedScene).instantiate() as XmbBackground
	add_child_autofree(background)


func _is_drawn(viewport: SubViewport) -> bool:
	return viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS


# The shader uses the sharp ribbon if the mix is below one, and the blurred one if it is above
# zero. Textures that are not drawn contain arbitrary data after a resize.
func test_visible_textures_are_drawn_after_a_resize() -> void:
	var material := background.material as ShaderMaterial
	for i in 101:
		background._blur = i / 100.0
		background.size = Vector2(1000 + i * 10, 1600 - i * 5)
		background._update_size()
		var blur_mix := material.get_shader_parameter(&"blur_mix") as float
		assert_true(blur_mix >= 1.0 or _is_drawn(background._ribbon), "sharp at %d%%" % i)
		assert_true(blur_mix <= 0.0 or _is_drawn(background._blurred_ribbon), "blurred at %d%%" % i)
		assert_eq(_is_drawn(background._small_ribbon), _is_drawn(background._blurred_ribbon))
		assert_eq(background._blurred_ribbon.size, background._small_ribbon.size)


func test_hidden_background_is_not_drawn() -> void:
	background.hide()
	background.size = Vector2(1000, 900)
	assert_false(_is_drawn(background._ribbon))
	assert_false(_is_drawn(background._blurred_ribbon))
	background.show()
	assert_true(_is_drawn(background._ribbon))
