extends Node
class_name XmbBackgroundColors

## Chooses the colors of the background of the XMB from the date and the time

signal changed

const XMB_THEME := preload("res://core/ui/xmb/xmb_theme.tres")

var palette: XmbPalette
## How bright the background is, from 0 at night to 1 during the day
var daylight := 0.0


func _ready() -> void:
	($Timer as Timer).timeout.connect(update)
	update()


## Apply the settings of the theme and the current time
func update() -> void:
	var now := Time.get_datetime_dict_from_system()
	palette = XMB_THEME.background_palette
	if XMB_THEME.background_follows_month:
		palette = _get_palette_of(now)
	daylight = XMB_THEME.background_daylight
	if XMB_THEME.background_follows_time:
		daylight = _get_daylight_at(now)
	changed.emit()


# The colors of a month change to those of the next one during a few days
func _get_palette_of(date: Dictionary) -> XmbPalette:
	var month := date["month"] as int
	var day := date["day"] as int
	var progress := (day - XMB_THEME.month_change_start) / XMB_THEME.month_change_duration
	var current := XMB_THEME.month_palettes[month - 1]
	var next := XMB_THEME.month_palettes[month % 12]
	return current.blend(next, clampf(progress, 0.0, 1.0))


func _get_daylight_at(time: Dictionary) -> float:
	var hour := time["hour"] as int
	var minute := time["minute"] as int
	return XMB_THEME.daylight_curve.sample_baked((hour * 60 + minute) / 1440.0)
