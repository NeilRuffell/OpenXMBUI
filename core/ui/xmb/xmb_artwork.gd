extends Node2D
class_name XmbArtwork

## Artwork in its original colors, with the emblem of its source in the corner. The origin of
## the node is the centre of the artwork.

const XMB_THEME := preload("res://core/ui/xmb/xmb_theme.tres")

var texture: Texture2D:
	set(value):
		texture = value
		queue_redraw()
## Drawn over the bottom right corner of the artwork
var emblem: Texture2D:
	set(value):
		emblem = value
		queue_redraw()


## Returns the place of the artwork. It fills the available space without being distorted.
func get_artwork_rect() -> Rect2:
	if not texture:
		return Rect2()
	var size := _fit(texture, XMB_THEME.item_artwork_size)
	return Rect2(-size / 2.0, size)


## Returns the place of the emblem
func get_emblem_rect() -> Rect2:
	if not texture or not emblem:
		return Rect2()
	var artwork := get_artwork_rect()
	var size := _fit(emblem, Vector2.ONE * artwork.size[artwork.size.min_axis_index()] * XMB_THEME.item_emblem_scale)
	return Rect2(artwork.end - size, size)


func _draw() -> void:
	if not texture:
		return
	draw_texture_rect(texture, get_artwork_rect(), false)
	if emblem:
		draw_texture_rect(emblem, get_emblem_rect(), false)


static func _fit(image: Texture2D, space: Vector2) -> Vector2:
	var size := image.get_size()
	var ratio := space / size
	return size * minf(ratio.x, ratio.y)
