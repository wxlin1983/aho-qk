extends CanvasLayer
## Controller navigation for every menu and panel; core/app.gd keeps one for the whole game.
##   D-pad / left stick: move the focus, repeating while held. Godot's own choice of the next control skips check boxes
##   that stand side by side and cannot leave a scrolled list, see neighbor().
##   Left / right on a choice (ui/stepper.gd), number (ui/number_field.gd) or slider: change the value, faster the longer it is held.
##   LB / RB: PAGE rows up or down in a scrolled list, such as the key bindings.
##   A bright frame shows the focused control, or its whole row, until the mouse or keyboard is used.

const W := preload("res://ui/menu_widgets.gd")
const Stepper := preload("res://ui/stepper.gd")
const NumberField := preload("res://ui/number_field.gd")
const FIRST_REPEAT := 0.4              # Seconds until a held direction repeats ...
const REPEAT := 0.09                   # ... and between repeats.
const PAGE := 6
const STICK_ON := 0.55
const STICK_OFF := 0.3
const NEAR := 6.0                      # Pixels by which neighbors may overlap in the direction of travel.
const BUTTONS := {JOY_BUTTON_DPAD_LEFT: SIDE_LEFT, JOY_BUTTON_DPAD_UP: SIDE_TOP, JOY_BUTTON_DPAD_RIGHT: SIDE_RIGHT,
		JOY_BUTTON_DPAD_DOWN: SIDE_BOTTOM}

var _frame := Panel.new()
var _pad_used := false
var _held := -1                        # Side held down, or -1.
var _stick := {}                       # Device -> side its left stick points to.
var _wait := 0.0
var _repeats := 0


func _init() -> void:
	name = "PadNav"
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	var style := StyleBoxFlat.new()
	style.draw_center = false
	style.border_color = W.C_ACCENT
	style.set_border_width_all(3)
	style.set_corner_radius_all(8)
	style.set_expand_margin_all(5)
	_frame.add_theme_stylebox_override("panel", style)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.visible = false
	add_child(_frame)


## Panels further down the tree see input first, so capturing a new binding takes precedence.
func _input(event: InputEvent) -> void:
	if event is InputEventMouse or event is InputEventKey:
		if not event is InputEventMouseMotion or event.relative.length() > 2.0:
			_pad_used = false
		return
	var side := -1
	if event is InputEventJoypadButton:
		_pad_used = true
		if event.pressed and event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER] and _target() \
				and _scroll_of(_target()):
			for i in PAGE:
				var next := neighbor(_target(), SIDE_TOP if event.button_index == JOY_BUTTON_LEFT_SHOULDER else SIDE_BOTTOM)
				if next and _scroll_of(next) == _scroll_of(_target()):
					next.grab_focus()
			get_viewport().set_input_as_handled()
			return
		if not event.button_index in BUTTONS:
			return
		side = BUTTONS[event.button_index]
		if not event.pressed:
			if _held == side:
				_held = -1
			return
	elif event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		var pointed := _stick_side(event)
		if pointed == -2:                      # Still where it was; Godot must not move the focus a second time.
			if _target():
				get_viewport().set_input_as_handled()
			return
		_held = pointed
		if pointed == -1:
			return
		side = pointed
		_pad_used = true
	else:
		return
	var focus := _target()
	if focus == null:
		return                                  # The menu picks the first control; in a match the pad belongs to the player.
	_held = side
	_wait = FIRST_REPEAT
	_repeats = 0
	_go(focus, side)
	get_viewport().set_input_as_handled()


## Side the stick now points to, -1 when it returned to the middle, -2 when nothing changed.
func _stick_side(event: InputEventJoypadMotion) -> int:
	var sides := [SIDE_LEFT, SIDE_RIGHT] if event.axis == JOY_AXIS_LEFT_X else [SIDE_TOP, SIDE_BOTTOM]
	var old: int = _stick.get(event.device, -1)
	var value: float = event.axis_value
	if absf(value) > STICK_ON:
		var side: int = sides[0] if value < 0.0 else sides[1]
		if old == side or (old != -1 and not old in sides):
			return -2
		_stick[event.device] = side
		return side
	if old in sides and absf(value) < STICK_OFF:
		_stick[event.device] = -1
		return -1
	return -2


func _process(delta: float) -> void:
	var focus := _target()
	_frame.visible = _pad_used and focus != null
	if focus == null:
		_held = -1
		return
	if _frame.visible:
		var box := _row_of(focus).get_global_rect()
		_frame.position = box.position
		_frame.size = box.size
	if _held == -1:
		return
	_wait -= delta
	if _wait <= 0.0:
		_wait = REPEAT
		_repeats += 1
		_go(focus, _held)


## The focused control, unless the on-screen keyboard is open above it.
func _target() -> Control:
	var root := get_tree().root
	var focus := root.gui_get_focus_owner()
	if focus == null or not focus.is_visible_in_tree():
		return null
	return null if root.get_embedded_subwindows().any(func(w: Window) -> bool: return w.visible) else focus


## A setting is framed together with its label, unless the row holds more than one control.
static func _row_of(c: Control) -> Control:
	var row := c.get_parent() as HBoxContainer
	return row if row and row.get_child(0) is Label and _controls(row).size() == 1 else c


func _go(focus: Control, side: int) -> void:
	if side in [SIDE_LEFT, SIDE_RIGHT] and adjust(focus, -1 if side == SIDE_LEFT else 1, 1 + _repeats / 8):
		return
	var next := neighbor(focus, side)
	if next:
		next.grab_focus()


## Change the value of a choice, slider or number by speed steps. False when c has no value to change.
static func adjust(c: Control, direction: int, speed := 1) -> bool:
	if c is Stepper or c is NumberField:
		c.step(direction)
		return true
	if c is Slider:
		c.value += c.step * direction * speed
		return true
	return false


## Next control in a direction. Left and right stay in the row. Up and down take the nearest row, and in it the
## control closest to the same column. A scrolled list is searched to its end before the focus leaves it, and from
## outside only its visible part counts.
static func neighbor(c: Control, side: int) -> Control:
	var path := c.get_focus_neighbor(side as Side)
	if not path.is_empty() and c.has_node(path):
		var chosen := c.get_node(path) as Control
		if chosen and _can_focus(chosen):
			return chosen
	var scroll := _scroll_of(c)
	if scroll:
		var inside := _nearest(c.get_global_rect(), side, _controls(scroll).filter(func(o: Control) -> bool: return o != c), false)
		if inside:
			return inside
	var top := _top_of(c)
	var others := _controls(top).filter(func(o: Control) -> bool: return o != c and (scroll == null or not scroll.is_ancestor_of(o)))
	var from := c.get_global_rect()
	if scroll:
		from = from.intersection(scroll.get_global_rect()) if from.intersects(scroll.get_global_rect()) else scroll.get_global_rect()
	return _nearest(from, side, others, true)


static func _nearest(from: Rect2, side: int, others: Array, clip: bool) -> Control:
	var best: Control = null
	var least := INF
	for o: Control in others:
		var box := o.get_global_rect()
		var scroll := _scroll_of(o) if clip else null
		if scroll:
			box = box.intersection(scroll.get_global_rect())
			if box.size.y < 8.0:
				continue                          # Scrolled out of sight.
		var ahead: float
		var aside: float
		match side:
			SIDE_LEFT: ahead = from.position.x - box.end.x
			SIDE_RIGHT: ahead = box.position.x - from.end.x
			SIDE_TOP: ahead = from.position.y - box.end.y
			_: ahead = box.position.y - from.end.y
		if ahead < -NEAR:
			continue
		if side in [SIDE_LEFT, SIDE_RIGHT]:
			aside = maxf(maxf(box.position.y - from.end.y, from.position.y - box.end.y), 0.0)
			if aside > 0.0 or minf(box.end.y, from.end.y) - maxf(box.position.y, from.position.y) < 4.0:
				continue
		else:
			aside = maxf(maxf(box.position.x - from.end.x, from.position.x - box.end.x), 0.0)
		var score := maxf(ahead, 0.0) + aside * 0.4 + absf(box.position.x - from.position.x) * 0.01
		if score < least:
			least = score
			best = o
	return best


static func _controls(top: Node) -> Array:
	return top.find_children("*", "Control", true, false).filter(func(c: Control) -> bool: return _can_focus(c))


static func _can_focus(c: Control) -> bool:
	return c.focus_mode == Control.FOCUS_ALL and c.is_visible_in_tree() and not (c is BaseButton and c.disabled)


static func _scroll_of(c: Node) -> ScrollContainer:
	var n := c.get_parent()
	while n and not n is ScrollContainer:
		n = n.get_parent()
	return n as ScrollContainer


## The panel or page the control belongs to; focus never crosses to what lies behind.
static func _top_of(c: Node) -> Node:
	var n := c
	while n.get_parent() and not n is CanvasLayer and not n.get_parent() is Window:
		n = n.get_parent()
	return n
