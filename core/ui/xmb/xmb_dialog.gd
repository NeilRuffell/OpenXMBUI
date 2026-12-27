extends Node2D
class_name XmbDialog

## Asks a question, or shows a list of actions or information. The origin of the
## dialog is the screen centre.

signal closed

const XMB_THEME := preload("res://core/ui/xmb/xmb_theme.tres")
const YES := "Yes"
const NO := "No"

# The actions that the user can select
var _entries: Array[XmbEntry] = []
var _selected := 0
# Whether the entries are below each other
var _is_list := false

@onready var _content := $Content as Node2D
@onready var _hints := $ButtonHints as XmbButtonHints


func _ready() -> void:
	hide()
	_hints.pitch = XMB_THEME.dialog_hints_pitch
	for rule: ColorRect in [$TopRule, $BottomRule]:
		var side := 1.0 if rule == $TopRule else -1.0
		rule.position.y = XmbTheme.to_canvas(Vector2(0, XMB_THEME.dialog_rule_height * side)).y


## Ask a question and run the action if the answer is "Yes". "No" is selected until the
## user moves the selection.
func ask(question: String, action: Callable) -> void:
	var yes := XmbEntry.create(YES, &"")
	yes.action = action
	_open([yes, XmbEntry.create(NO, &"")], 1, false)
	var center := HORIZONTAL_ALIGNMENT_CENTER
	for i in _entries.size():
		var place := Vector2((i - 0.5) * XMB_THEME.dialog_answer_pitch, XMB_THEME.dialog_answer_baseline)
		_add_text(_entries[i].title, place, center)
	_update_selection()
	_add_text(question, Vector2(0, XMB_THEME.dialog_question_baseline), center)


## Let the user select one of the given actions
func choose(entries: Array[XmbEntry]) -> void:
	_open(entries, 0, true)
	var width := 0.0
	for i in entries.size():
		var line := _add_text(entries[i].title, Vector2(0, XMB_THEME.dialog_list_baseline - i * XMB_THEME.dialog_list_pitch))
		width = maxf(width, line.get_text_width())
	for line: XmbText in _content.get_children():
		line.position.x = -width / 2.0
	_update_selection()


## Show the titles and the values of the given entries
func inform(entries: Array[XmbEntry]) -> void:
	_open([], 0, true)
	for i in entries.size():
		var place := XMB_THEME.dialog_information_position - Vector2(0, i * XMB_THEME.dialog_list_pitch)
		var value := _add_text(entries[i].value, place)
		value.shorten(XMB_THEME.dialog_information_width)
		_add_text(entries[i].title, place - Vector2(XMB_THEME.dialog_information_gap, 0), HORIZONTAL_ALIGNMENT_RIGHT)


## Move the selection if the answers are in the given direction
func move_selection(direction: StringName) -> void:
	var previous: StringName = &"ui_up" if _is_list else &"ui_left"
	var next: StringName = &"ui_down" if _is_list else &"ui_right"
	if direction not in [previous, next] or _entries.is_empty():
		return
	_selected = clampi(_selected + (1 if direction == next else -1), 0, _entries.size() - 1)
	_update_selection()


## Run the selected action
func confirm() -> void:
	if _entries.is_empty():
		return
	var action := _entries[_selected].action
	close()
	if action.is_valid():
		action.call()


func close() -> void:
	if not visible:
		return
	hide()
	_hints.clear()
	closed.emit()


func _open(entries: Array[XmbEntry], selected: int, is_list: bool) -> void:
	for text in _content.get_children():
		text.free()
	_entries = entries
	_selected = selected
	_is_list = is_list
	_show_hints()
	show()


# "Back" is at the same place if there is nothing to enter
func _show_hints() -> void:
	var hints: Array[XmbButtonHint] = [XmbButtonHint.create(XmbButtonGlyph.Type.CIRCLE, "Back")]
	var place := XMB_THEME.dialog_hints_position
	if _entries.is_empty():
		place.x += XMB_THEME.dialog_hints_pitch
	else:
		hints.push_front(XmbButtonHint.create(XmbButtonGlyph.Type.CROSS, "Enter"))
	_hints.anchor_point = XmbTheme.to_canvas(place)
	_hints.show_hints(hints)


func _add_text(text: String, place: Vector2, alignment := HORIZONTAL_ALIGNMENT_LEFT) -> XmbText:
	var node := XmbText.new()
	node.style = XmbText.Style.MENU
	node.alignment = alignment
	node.shadow = XMB_THEME.menu_shadow_strength
	node.text = text
	node.position = XmbTheme.to_canvas(place)
	_content.add_child(node)
	return node


# The first texts are those of the entries
func _update_selection() -> void:
	for i in _entries.size():
		var line := _content.get_child(i) as XmbText
		line.glow = 1.0 if i == _selected else 0.0
		line.modulate.a = 1.0 if i == _selected else XMB_THEME.options_text_opacity
