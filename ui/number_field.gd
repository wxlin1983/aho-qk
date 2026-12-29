extends LineEdit
## A number with an arrow at each end, like ui/stepper.gd, that can also be typed. The arrows go to the next multiple
## of increment, never below zero. Changes of every kind arrive as text_changed.

const Stepper := preload("res://ui/stepper.gd")
const W := preload("res://ui/menu_widgets.gd")

var increment := 1.0
var _hovered := 0                      # -1 or 1 while the mouse is over that arrow.


func _init() -> void:
	set_meta("numeric_entry", true)
	custom_minimum_size = Vector2(220, 40)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	alignment = HORIZONTAL_ALIGNMENT_CENTER
	for state: Array in [["normal", W.C_PANEL, Color.TRANSPARENT], ["focus", Color.TRANSPARENT, W.C_ACCENT]]:
		var style := W.panel_style(state[1], state[2])
		style.content_margin_left = Stepper.ARROW
		style.content_margin_right = Stepper.ARROW
		add_theme_stylebox_override(state[0], style)
	mouse_exited.connect(_hover.bind(0))


func step(direction: int) -> void:
	var number := float(text) if text.is_valid_float() else 0.0
	var next := floorf(number / increment) + 1.0 if direction > 0 else ceilf(number / increment) - 1.0
	var changed := str(roundi(maxf(next * increment, 0.0)))
	if changed != text:
		text = changed
		text_changed.emit(text)                # Setting the text does not report it.
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse:
		return
	var over := -1 if event.position.x < Stepper.ARROW else 1 if event.position.x > size.x - Stepper.ARROW else 0
	_hover(over)
	if over != 0 and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			step(over)
		accept_event()                         # Otherwise the click would also place the cursor.


func _hover(over: int) -> void:
	mouse_default_cursor_shape = Control.CURSOR_ARROW if over != 0 else Control.CURSOR_IBEAM
	if over != _hovered:
		_hovered = over
		queue_redraw()


func _draw() -> void:
	Stepper.draw_arrows(self, _hovered, text.is_valid_float() and float(text) <= 0.0, false)
