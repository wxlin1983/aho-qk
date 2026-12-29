extends RefCounted
## Gamepad input for human players; player/player.gd calls update() each physics step before held()/just().
##
## device:
##   -1 accepts any connected pad alongside keyboard/mouse in single-player.
##   Nonnegative IDs select a pad explicitly for split screen.
##   NONE disables gamepad input, e.g. 1P with only one pad assigned to 2P.
##
## Bindings come from Settings.PAD_ACTIONS and Settings.pad_bindings.
## Xbox labels are used; PlayStation equivalents are cross, circle, square, triangle for A/B/X/Y.
##   Left stick moves, right stick looks, right-stick click crouches; stick axes are fixed.
##   RT fires; LT or A jumps, keeping the right thumb on aim while hopping.
##   B crouches; RB/LB cycle weapons; Y selects the previous weapon.
##   D-pad: up rockets, right rail, down shotgun, left lightning.
##   Hold Back/View for scores; Start/Menu opens pause and cannot be rebound.

const DEADZONE_MOVE := 0.2
const DEADZONE_LOOK := 0.12
const LOOK_CURVE := 1.8            # Apply a response curve for fine aim near center and fast turning at full deflection.
const TRIGGER := 0.35              # Trigger activation threshold.

## Help-panel entries [binding, action] reflect current bindings.
static func help(device := -1) -> Array:
	var out := [[Lang.t("Left stick"), Lang.t("Move")], [Lang.t("Right stick"), Lang.t("Look")]]
	for a in Settings.PAD_ACTIONS:
		var list := Settings.pad_binding_of(a[0])
		if not list.is_empty():
			out.append([" / ".join(Array(list).map(func(c): return Settings.pad_label_of(c, device))), Lang.t(a[1])])
	out.append([Settings.pad_label_of(Settings.PAD_FIXED, device), Lang.t("Menu")])
	return out

const ANY := -1
const NONE := -2

var device := ANY
## Test hook: replace hardware input with axis names and button indices mapped to values.
var fake: Dictionary = {}
var _now := {}
var _prev := {}


func _init(dev := -1) -> void:
	device = dev


## Whether the selected pad, or any pad, is connected.
func connected() -> bool:
	if not fake.is_empty():
		return true
	if device == NONE:
		return false
	var pads := Input.get_connected_joypads()
	return not pads.is_empty() if device == ANY else device in pads


## Refresh held and edge states once per physics step.
func update() -> void:
	_prev = _now
	_now = {}
	for a in Settings.PAD_ACTIONS:
		_now[a[0]] = _raw(Settings.pad_binding_of(a[0]))
	_now["pause"] = _raw([Settings.PAD_FIXED])


## Whether a virtual action is held.
func held(key: String) -> bool:
	return _now.get(key, false)


## Whether an action was pressed this step.
func just(key: String) -> bool:
	return _now.get(key, false) and not _prev.get(key, false)


## Whether an action was released this step.
func released(key: String) -> bool:
	return _prev.get(key, false) and not _now.get(key, false)


## Movement: +x right, +y forward; radial deadzone and unit-length clamp.
func move() -> Vector2:
	var v := Vector2(_axis(JOY_AXIS_LEFT_X, "lx"), -_axis(JOY_AXIS_LEFT_Y, "ly"))
	return _deadzone(v, DEADZONE_MOVE, 1.0)


## Look: +x right, +y down, matching mouse input; apply deadzone and curve.
func look() -> Vector2:
	return _deadzone(Vector2(_axis(JOY_AXIS_RIGHT_X, "rx"), _axis(JOY_AXIS_RIGHT_Y, "ry")), DEADZONE_LOOK, LOOK_CURVE)


## Assign [1P, 2P]: one pad each when available, a lone pad to 2P, or NONE for both.
static func assign_split() -> Array[int]:
	var pads := Input.get_connected_joypads()
	if pads.size() >= 2:
		return [pads[0], pads[1]]
	if pads.size() == 1:
		return [NONE, pads[0]]
	return [NONE, NONE]


## Gamepad display name for menus.
static func pad_name(dev: int) -> String:
	var n := Input.get_joy_name(dev)
	return n if not n.is_empty() else Lang.t("Controller %d") % dev


## Radial deadzone: preserve direction while remapping the remaining magnitude to 0-1 and applying the curve.
static func _deadzone(v: Vector2, dz: float, curve: float) -> Vector2:
	var mag := v.length()
	if mag <= dz:
		return Vector2.ZERO
	var k := pow(clampf((mag - dz) / (1.0 - dz), 0.0, 1.0), curve)
	return v / mag * k


func _axis(axis: JoyAxis, fake_key: String) -> float:
	if not fake.is_empty():
		return float(fake.get(fake_key, 0.0))
	if device >= 0:
		return Input.get_joy_axis(device, axis)
	if device == NONE:
		return 0.0
	var best := 0.0                     # For ANY, use the strongest stick deflection.
	for d in Input.get_connected_joypads():
		var a := Input.get_joy_axis(d, axis)
		if absf(a) > absf(best):
			best = a
	return best


func _button(b: JoyButton) -> bool:
	if not fake.is_empty():
		return bool(fake.get(b, false))
	if device >= 0:
		return Input.is_joy_button_pressed(device, b)
	if device == NONE:
		return false
	for d in Input.get_connected_joypads():
		if Input.is_joy_button_pressed(d, b):
			return true
	return false


## Test whether any binding encoded as j:n / t:l / t:r is held.
func _raw(codes) -> bool:
	for c: String in codes:
		if c == "t:l" or c == "t:r":
			var axis := JOY_AXIS_TRIGGER_LEFT if c == "t:l" else JOY_AXIS_TRIGGER_RIGHT
			if _axis(axis, "lt" if c == "t:l" else "rt") > TRIGGER:
				return true
		elif c.begins_with("j:") and _button(int(c.substr(2)) as JoyButton):
			return true
	return false
