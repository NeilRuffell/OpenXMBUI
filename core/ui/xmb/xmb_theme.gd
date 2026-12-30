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
## Largest size of the artwork of unfocused items. The width belongs to images with the format
## of the PS3, which is 320x176. Square images can be higher than those.
@export var item_artwork_size := Vector2(84, 60)
## Size of the emblem relative to the shorter side of the artwork
@export var item_emblem_scale := 0.24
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
## Size of options, questions and answers
@export var menu_size := 23
## Strength of the shadow of options, dialogs and button indicators
@export var menu_shadow_strength := 0.45
@export var indicator_size := 21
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
## Seconds between two moments with the brightest glow. It does not pulsate if this is 0.
@export var glow_period := 1.168
## Lowest strength of the glow relative to the highest
@export_range(0.0, 1.0) var glow_minimum := 0.5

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
## Brightness of the background from top to bottom at night
@export var background: Gradient
@export var background_brightness := 1.0
## Colors that are used unless they follow the month
@export var background_palette: XmbPalette
## Whether every month has its own colors
@export var background_follows_month := false
## Colors from January to December
@export var month_palettes: Array[XmbPalette] = []
## Estimate: day of the month on which the colors start to change to those of the next month
@export var month_change_start := 11.0
## Estimate: days until the colors of the next month are reached
@export var month_change_duration := 15.0
## Brightness that is used unless it follows the time, from 0 at night to 1 during the day
@export_range(0.0, 1.0) var background_daylight := 0.0
## Whether the background is brighter during the day
@export var background_follows_time := false
## Brightness from midnight to midnight. Eight times were measured, and the brightness
## between them is an estimate.
@export var daylight_curve: Curve
## Light in the middle of the upper and the lower edge during the day
@export var background_day_light := 0.16
## How much darker the upper half gets between day and night
@export var background_dusk_depth := 1.0

@export_group("Ribbon")
## Speed relative to the reference
@export var wave_speed := 1.0
## Height of the waves relative to the reference
@export var wave_amplitude := 1.0
## Seconds of motion that have passed when the background appears
@export var wave_start := 0.0
## Vertical size of the folds relative to the reference
@export var ribbon_thickness := 1.0
@export var ribbon_opacity := 1.0
## Opacity during the day relative to the night
@export var ribbon_day_opacity := 0.7
## Light of a layer of the ribbon that is seen from the front
@export var ribbon_layer_light := 0.06
## Additional light of the folds, which are seen from the side
@export var ribbon_highlight := 0.23
## Higher values limit the light to a smaller part of the folds
@export var ribbon_highlight_sharpness := 1.8

@export_group("Particles")
## Number of particles on a screen that is as wide as the reference
@export var particle_count := 1100
## Speed relative to the reference
@export var particle_speed := 1.0
@export var particle_size := 1.0
@export var particle_opacity := 1.0
@export_range(0.0, 1.0) var particle_color_strength := 1.0

@export_group("Background blur")
## Standard deviation of the blur behind submenus and dialogs
@export var blur_strength := 17.0
@export var blur_enter_duration := 0.15
@export var blur_exit_duration := 0.2

@export_group("Dialog")
## Distance of the lines above and below a dialog from the screen centre
@export var dialog_rule_height := 340.0
## Height of the baselines of a question and its answers
@export var dialog_question_baseline := 30.0
@export var dialog_answer_baseline := -44.0
## Distance between the centres of the two answers
@export var dialog_answer_pitch := 158.0
## Height of the first line and distance between the lines of a list
@export var dialog_list_baseline := 9.0
@export var dialog_list_pitch := 40.0
## Left edge and height of the baseline of the first value of an information page
@export var dialog_information_position := Vector2(-118, 29)
## Distance between the names and the values
@export var dialog_information_gap := 37.0
## Widest value
@export var dialog_information_width := 978.0
## Left edge of the first button hint and height of the centre of all hints
@export var dialog_hints_position := Vector2(-235, -366)
## Distance between the button hints
@export var dialog_hints_pitch := 430.0

@export_group("Options menu")
## Left edge of the menu
@export var options_left := 360.0
@export var options_width := 460.0
## Color from the left to the right edge
@export var options_panel_fill: GradientTexture1D
## Distance between the edge of the menu and its text
@export var options_margin := 16.0
## Height of the baseline of the first entry
@export var options_baseline := -19.0
@export var options_pitch := 40.0
## Opacity of the text that is not focused
@export var options_text_opacity := 0.9
## Opacity of the entries next to the one whose list is open
@export var options_sibling_opacity := 0.8
## Position of the arrows relative to the left edge and the baseline
@export var options_arrow_position := Vector2(373.5, 7)
@export var options_back_arrow_position := Vector2(-22, 7)
@export var options_arrow_size := Vector2(17, 16)
## Distance that the menu moves to the left when another list opens
@export var options_shift := 394.0
## Distance that the menu moves while it appears or disappears
@export var options_enter_distance := 72.0
## Time constant of the movement in seconds
@export var options_motion_time := 0.095
@export var options_fade_duration := 0.18
## Time between two steps while a direction is held
@export var options_repeat_interval := 0.05
## Distance that the interface moves to the left behind a second list
@export var options_background_shift := 200.0
@export var options_background_opacity := 0.55
@export var options_category_opacity := 0.35
## Opacity of the items that are not focused
@export var options_item_opacity := 0.35
@export var options_focused_scale := 1.24
## Distance that the title of the focused item moves
@export var options_title_shift := 23.0

@export_group("Button symbols")
@export var glyph_size := 21.0
@export var glyph_line_width := 2.4
@export var glyph_disc_color := Color(0.01, 0.01, 0.01)
@export var glyph_rim_color := Color(0.4, 0.4, 0.4)
@export var glyph_cross_color := Color(0.49, 0.61, 0.89)
@export var glyph_circle_color := Color(0.93, 0.27, 0.3)
@export var glyph_square_color := Color(0.9, 0.36, 0.78)
@export var glyph_triangle_color := Color(0.0, 0.84, 0.38)
@export var glyph_shadow_offset := Vector2(2, -2)
@export var glyph_shadow_opacity := 0.5

@export_group("Button indicators")
## Height of the baseline of labels below the centre of the symbol
@export var indicator_baseline := 7.0
@export var indicator_disabled_opacity := 0.4
## Lower right corner of the hints for the focused item
@export var indicator_position := Vector2(856, -455)
@export var indicator_panel_margin := Vector2(20, 10)
@export var indicator_panel_corner_radius := 4.0
## Color of the box from top to bottom
@export var indicator_panel_fill: GradientTexture1D
@export var indicator_panel_edge_light := 0.02
@export var indicator_panel_shadow := 3.0
@export var indicator_panel_shadow_opacity := 0.35
## Time without navigation until the hints appear, and how long they stay
@export var indicator_delay := 1.0
@export var indicator_duration := 3.0
@export var indicator_fade_duration := 0.18

@export_group("Overlay")
## Opacity of the black layer between the menu and a running game
@export var overlay_dim := 0.6

@export_group("Game artwork")
## Time without navigation until the artwork of a game is loaded, and until it appears
@export var game_artwork_preload_delay := 0.3
@export var game_artwork_delay := 1.0
## Time in which the artwork appears or disappears at a constant rate
@export var game_artwork_fade_duration := 0.183
## Darkens images that fill the screen. The PS3 does not do this.
@export_range(0.0, 1.0) var game_background_dim := 0.0
## Upper left corner and size of the image that replaces the title
@export var game_foreground_position := Vector2(-210, 123)
@export var game_foreground_size := Vector2(1000, 560)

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
