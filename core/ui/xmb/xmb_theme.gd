extends Resource
class_name XmbTheme

## All adjustable visual parameters of the XMB
##
## Lengths are in units of a 1920x1080 canvas. Positions are relative to the
## screen centre with positive Y pointing up. Use [method to_canvas] to convert
## them to Godot coordinates.

@export_group("Canvas")
@export var reference_size := Vector2i(1920, 1080)

@export_group("Categories")
## Horizontal distance between categories
@export var category_pitch := 200.0
## Additional distance on each side of the selected category
@export var category_selected_gap := 10.0
## Height of the category icons above the focused item
@export var category_height := 215.0
@export var category_selected_height := 225.0
## Size of the 128x128 artboard of category icons
@export var category_icon_size := 118.0
@export var category_selected_scale := 1.42
@export var category_opacity := 0.62
@export var category_label_baseline := 146.0

@export_group("Items")
## Centre of the icon of the focused item
@export var focus_position := Vector2(-395, 35)
@export var item_pitch := 80.0
## Distance between the focused item and the first item below it
@export var item_first_below := 175.0
## Distance between the focused item and the first item above the categories
@export var item_first_above := 385.0
## Size of the 128x128 artboard of unfocused item icons
@export var item_icon_size := 80.0
@export var item_focused_scale := 2.37
@export var item_icon_opacity := 1.0
## Item icons are lighter than category icons
@export var item_icon_brightness := 1.0
@export var item_title_offset := 116.0
@export var item_title_opacity := 0.45
## Height of the title baseline relative to the centre of the item
@export var item_title_baseline := -12.0
@export var item_subtitle_baseline := -37.0
## Distance between the lines of a subtitle or description
@export var item_subtitle_pitch := 22.0
## Right edge of subtitles and descriptions
@export var item_text_right := 864.0

@export_group("Submenu")
## Distance the parent column moves to the left
@export var submenu_shift := 262.0
@export var submenu_title_offset := 60.0
@export var submenu_value_position := 340.0
@export var submenu_value_baseline := -10.0
@export var submenu_description_baseline := -38.0
@export var submenu_arrow_position := Vector2(-515, 35)
## Size of the 128x128 artboard of the back arrow
@export var submenu_arrow_size := 38.0
@export var submenu_icon_size := 26.5
@export var submenu_icon_focused_scale := 2.37
## Opacity of the entry whose submenu is open
@export var submenu_parent_opacity := 0.65
@export var submenu_sibling_position := -504.5
@export var submenu_sibling_pitch := 75.5
@export var submenu_sibling_first_above := 362.0
@export var submenu_sibling_first_below := 153.0
@export var submenu_sibling_scale := 0.945
## Opacity relative to the unfocused items of the main menu
@export var submenu_sibling_opacity := 0.26

@export_group("Typography")
@export var font: Font
@export var title_size := 32
@export var category_size := 21
@export var subtitle_size := 18
@export var description_size := 19
@export var value_size := 19
@export var clock_size := 26
@export var text_color := Color.WHITE
## The reference shows no shadow behind text, so its strength is zero
@export var shadow_strength := 0.0
@export var shadow_offset := Vector2(1, -2)
## Standard deviation of the blur
@export var shadow_blur := 2.0
## The glow covers 1 - exp(-strength) of the background where it is densest
@export var glow_strength := 1.0
## Standard deviation of the blur
@export var glow_radius := 4.0

@export_group("Status panel")
@export var status_left := 369.0
@export var status_center := 436.0
@export var status_height := 58.0
@export var status_corner_radius := 5.0
## Distance over which the light of the edges fades out
@export var status_edge_width := 8.0
@export var status_edge_opacity := 0.4
@export var status_fill_opacity := 0.4
@export var clock_right := 802.5
## Height of the baseline of the clock relative to the centre of the box
@export var clock_baseline := -11.0
@export var clock_icon_position := Vector2(830, 436)
@export var clock_icon_size := 32.0

@export_group("Icons")
@export var icon_color := Color(0.585, 0.562, 0.555)
## Opacity of the body. The background shines through and brightens the icons.
@export var icon_opacity := 0.58
## Width of the bevel in units of the 128x128 artboard
@export var icon_bevel_width := 6.0
## How much darker the edge is than the body
@export var icon_bevel_shade := 0.3
## How much brighter the bevel is on the side of the light
@export var icon_bevel_light := 0.18
## Direction towards the light, with positive Y pointing up
@export var icon_light_direction := Vector2(-0.8, 0.6)
@export var icon_glint_strength := 0.4
## Higher values limit the glint to a smaller part of the edge
@export var icon_glint_sharpness := 40.0
## Direction of the edges that glint, with positive Y pointing up
@export var icon_glint_direction := Vector2(0.67, -0.74)
## Difference in brightness across icons that are shaded like a dome
@export var icon_dome_strength := 0.25
## Size of the badge relative to the icon
@export var badge_scale := 0.47
## Position of the badge relative to the size of the icon
@export var badge_offset := Vector2(-0.295, 0.208)
## Size and position of the main icon while it has a badge
@export var badged_icon_scale := 0.88
@export var badged_icon_offset := Vector2(0.07, -0.04)

@export_group("Background")
## Colors of the background from top to bottom
@export var background: Gradient

@export_group("Dialog")
## Distance of the lines above and below a dialog from the screen centre
@export var dialog_rule_height := 340.0

@export_group("Overlay")
## Opacity of the black layer between the menu and a running game
@export var overlay_dim := 0.6

@export_group("Motion")
## All times are in seconds. They were measured unless they are marked as estimates.
## Time constant of all movements and most fades. The remaining distance shrinks to
## 37% in this time, to 10% in 0.14 seconds and to 1% in 0.28 seconds.
@export var motion_time := 0.0613
## Time until the list of a submenu starts to appear, and how long that takes
@export var submenu_reveal_delay := 0.133
@export var submenu_reveal_duration := 0.183
## Time until the focused title and the other titles return after a submenu closes
@export var submenu_title_delay := 0.042
@export var submenu_sibling_title_delay := 0.075
## Distance the other categories move to the left while they disappear
@export var submenu_category_shift := 30.0
## Time between the first and the second step while a direction is held
@export var repeat_delay := 0.3
@export var repeat_interval_categories := 0.05
@export var repeat_interval_items := 0.0667
## Estimate: long lists scroll faster after a direction was held for this time. The
## measurements only cover the first 1.2 seconds, which have a constant speed.
@export var repeat_acceleration_delay := 1.5
## Estimate: time until the highest speed is reached
@export var repeat_acceleration_duration := 1.5
## Estimate: interval at the highest speed. Set it to [member repeat_interval_items]
## to scroll at a constant speed.
@export var repeat_interval_items_fast := 0.0333


## Convert a reference position to Godot coordinates relative to the screen centre
static func to_canvas(position: Vector2) -> Vector2:
	return Vector2(position.x, -position.y)
