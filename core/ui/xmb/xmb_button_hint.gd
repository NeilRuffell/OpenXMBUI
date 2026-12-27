extends RefCounted
class_name XmbButtonHint

## Describes what a controller button does in the current context

var button: XmbButtonGlyph.Type
## Translation key or text of the label
var text: String
## Hints that are not enabled are dimmed
var is_enabled := true


static func create(hint_button: XmbButtonGlyph.Type, hint_text: String, enabled := true) -> XmbButtonHint:
	var hint := XmbButtonHint.new()
	hint.button = hint_button
	hint.text = hint_text
	hint.is_enabled = enabled
	return hint
