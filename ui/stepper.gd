extends Button
## A choice between a few values: an arrow at each end and the current value between them. Click an arrow, press
## left / right, or press A for the next one. Used instead of drop-down lists, which take four presses on a controller.

signal item_selected(index: int)       # The player chose; not sent when code sets selected.

const W := preload("res://ui/menu_widgets.gd")
const ARROW := 38.0                    # Width of the arrow buttons at the ends.

var wrap := true                       # Going on from the last value leads to the first.
var item_count: int:
	get:
		return _items.size()
var selected := 0:
	set(value):
		selected = clampi(value, 0, maxi(_items.size() - 1, 0))
		text = _items[selected] if not _items.is_empty() else ""
		queue_redraw()

var _items: PackedStringArray = []
var _direction := 1                    # Where the click that is under way will lead.
var _hovered := 0                      # -1 or 1 while the mouse is over that arrow.


func _init() -> void:
	custom_minimum_size = Vector2(220, 40)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clip_text = true
	W.style_button(self, false)
	remove_meta("selected")                # That mark is for the chosen one of several cards.
	pressed.connect(func() -> void: step(_direction))
	mouse_exited.connect(func() -> void:
		_hovered = 0
		queue_redraw())


func add_item(label: String) -> void:
	_items.append(label)
	selected = selected                    # Show the first one as soon as there is one.
	var width := get_theme_font("font").get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, get_theme_font_size("font_size")).x
	custom_minimum_size.x = maxf(custom_minimum_size.x, width + ARROW * 2.0 + 16.0)


func step(direction: int) -> void:
	if _items.is_empty():
		return
	var next := posmod(selected + direction, _items.size()) if wrap else clampi(selected + direction, 0, _items.size() - 1)
	if next != selected:
		selected = next
		item_selected.emit(next)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		var left: bool = event.position.x < size.x * 0.5
		_direction = -1 if left else 1
		var over := _direction if event.position.x < ARROW or event.position.x > size.x - ARROW else 0
		if over != _hovered:
			_hovered = over
			queue_redraw()
	elif event is InputEventKey and event.pressed and (event.is_action("ui_left") or event.is_action("ui_right")):
		step(-1 if event.is_action("ui_left") else 1)
		accept_event()
	else:
		_direction = 1


func _draw() -> void:
	draw_arrows(self, _hovered, not wrap and selected == 0, not wrap and selected == _items.size() - 1)


## Arrows at both ends of c; first and last dim the one that leads nowhere. Also for ui/number_field.gd.
static func draw_arrows(c: Control, hovered: int, first: bool, last: bool) -> void:
	for side in [-1, 1]:
		var tip := Vector2(ARROW * 0.5 if side < 0 else c.size.x - ARROW * 0.5, c.size.y * 0.5) + Vector2(5.0 * side, 0)
		var color := W.C_DIM.darkened(0.6) if (first if side < 0 else last) else Color.WHITE if hovered == side else W.C_ACCENT
		c.draw_polyline([tip + Vector2(-9.0 * side, -8), tip, tip + Vector2(-9.0 * side, 8)], color, 3.0, true)
