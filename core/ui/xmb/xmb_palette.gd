extends Resource
class_name XmbPalette

## Colors of the background of the XMB, usually for one month

@export_group("Day")
@export var top_left := Color.GRAY
@export var top_right := Color.GRAY
@export var bottom_left := Color.GRAY
@export var bottom_right := Color.GRAY

@export_group("Night")
## Color at the bottom of the screen on each side. It fades to black further up.
@export var night_left := Color.GRAY
@export var night_right := Color.GRAY


## Returns a mix of this palette and another one
func blend(other: XmbPalette, weight: float) -> XmbPalette:
	var result := XmbPalette.new()
	result.top_left = top_left.lerp(other.top_left, weight)
	result.top_right = top_right.lerp(other.top_right, weight)
	result.bottom_left = bottom_left.lerp(other.bottom_left, weight)
	result.bottom_right = bottom_right.lerp(other.bottom_right, weight)
	result.night_left = night_left.lerp(other.night_left, weight)
	result.night_right = night_right.lerp(other.night_right, weight)
	return result
