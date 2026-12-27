extends Node2D
class_name XmbDialog

## Asks the user to confirm an action. The origin of the dialog is the screen centre.

signal closed

const XMB_THEME := preload("res://core/ui/xmb/xmb_theme.tres")

# Called when the user confirms
var _action: Callable
var _is_cancel_selected := true

@onready var _question := $Question as XmbText
@onready var _cancel := $Cancel as XmbText
@onready var _confirm := $Confirm as XmbText


func _ready() -> void:
	hide()
	for rule: ColorRect in [$TopRule, $BottomRule]:
		var side := 1.0 if rule == $TopRule else -1.0
		rule.position.y = XmbTheme.to_canvas(Vector2(0, XMB_THEME.dialog_rule_height * side)).y


## Show the given question. "Cancel" is selected until the user moves the selection.
func open(question: String, confirm_label: String, action: Callable) -> void:
	_question.text = question
	_confirm.text = confirm_label
	_action = action
	_is_cancel_selected = true
	_update()
	show()


func move_selection() -> void:
	_is_cancel_selected = not _is_cancel_selected
	_update()


## Run the selected option
func confirm() -> void:
	var is_canceled := _is_cancel_selected
	close()
	if not is_canceled:
		_action.call()


func close() -> void:
	hide()
	closed.emit()


func _update() -> void:
	for option: XmbText in [_cancel, _confirm]:
		var is_selected := (option == _cancel) == _is_cancel_selected
		option.glow = 1.0 if is_selected else 0.0
		option.modulate.a = 1.0 if is_selected else XMB_THEME.item_title_opacity
