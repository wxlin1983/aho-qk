extends ConfirmationDialog
## Confirmation in the look of the other dialogs: no window bar, Cancel focused first. Embedded confirmations inherit
## the owning controller's input policy before their buttons handle events.

const W := preload("res://ui/menu_widgets.gd")

var _heading: Label
var _message: Label


func _init() -> void:
	borderless = true
	transparent = true                   # Or the corners of the window show behind the rounded panel.
	transparent_bg = true
	add_theme_constant_override("buttons_min_width", 180)
	add_theme_constant_override("buttons_min_height", 40)
	add_theme_stylebox_override("panel", W.dialog_style())
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	_heading = W.title("", false)
	box.add_child(_heading)
	_message = W.dim("")
	_message.custom_minimum_size.x = 480
	box.add_child(_message)
	for button: Button in [get_ok_button(), get_cancel_button()]:
		W.style_button(button, false)


func ask(heading: String, message: String, confirm: String) -> void:
	title = heading                      # Not shown, but names the window.
	_heading.text = heading
	_message.text = message
	ok_button_text = confirm
	cancel_button_text = Lang.t("Cancel")
	popup_centered(Vector2i(540, 200))
	get_cancel_button().grab_focus.call_deferred()


func _input(event: InputEvent) -> void:
	if not preload("res://ui/pad_nav.gd").accepts(self, event):
		get_viewport().set_input_as_handled()
