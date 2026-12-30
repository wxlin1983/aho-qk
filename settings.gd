class_name Settings
extends RefCounted
## Mouse, gamepad, display, and binding settings share user://settings.cfg with menu and audio options.
##
##   Settings.load_all(): load once at startup; repeated calls are safe.
##   Settings.save_all(): persist changes.
##   Settings.apply_display(): fullscreen, resolution and frame cap.
##   Settings.needs_setup(): nobody has chosen language and display on this computer yet (menu.gd "setup" page).
##   Settings.ensure_input(): install default and overridden InputMap actions.

const PATH := "user://settings.cfg"

## Rebindable [action, label for Lang.t, defaults...] using k:<physical keycode> or m:<mouse button>.
const ACTIONS := [
	["move_forward", "Forward", "k:%d" % KEY_W],
	["move_back", "Backward", "k:%d" % KEY_S],
	["move_left", "Strafe left", "k:%d" % KEY_A],
	["move_right", "Strafe right", "k:%d" % KEY_D],
	["jump", "Jump", "k:%d" % KEY_SPACE, "m:%d" % MOUSE_BUTTON_WHEEL_DOWN],
	["crouch", "Crouch", "k:%d" % KEY_C, "k:%d" % KEY_CTRL],
	["fire", "Fire", "m:%d" % MOUSE_BUTTON_LEFT],
	["weapon_1", "Gauntlet", "k:%d" % KEY_1],
	["weapon_2", "Machine gun", "k:%d" % KEY_2],
	["weapon_3", "Shotgun", "k:%d" % KEY_3],
	["weapon_4", "Grenade launcher", "k:%d" % KEY_4],
	["weapon_5", "Rocket launcher", "k:%d" % KEY_5],
	["weapon_6", "Lightning gun", "k:%d" % KEY_6],
	["weapon_7", "Railgun", "k:%d" % KEY_7],
	["weapon_8", "Plasma gun", "k:%d" % KEY_8],
	["weapon_last", "Last weapon", "k:%d" % KEY_Q],
	["scoreboard", "Scoreboard", "k:%d" % KEY_TAB],
	["toggle_help", "Controls help", "k:%d" % KEY_H],
	["reset", "Respawn (practice)", "k:%d" % KEY_R],
	["toggle_cpm", "VQ3 / CPM", "k:%d" % KEY_F1],
	["toggle_autohop", "Auto-hop", "k:%d" % KEY_F2],
	["toggle_strafe_hud", "Trainer display", "k:%d" % KEY_F3],
	["toggle_self_damage", "Self-damage (practice)", "k:%d" % KEY_F4],
	["leave_game", "Main menu", "k:%d" % KEY_F10],
]

## Gamepad [action, label for Lang.t, defaults...] uses j:<JoyButton> or trigger t:l / t:r.
## Stick axes and Start are fixed; Start cancels rebinding so pad users cannot become trapped.
const PAD_ACTIONS := [
	["fire", "Fire", "t:r"],
	["jump", "Jump", "t:l", "j:%d" % JOY_BUTTON_A],
	["crouch", "Crouch", "j:%d" % JOY_BUTTON_B, "j:%d" % JOY_BUTTON_RIGHT_STICK],
	["weapon_next", "Next weapon", "j:%d" % JOY_BUTTON_RIGHT_SHOULDER],
	["weapon_prev", "Previous weapon", "j:%d" % JOY_BUTTON_LEFT_SHOULDER],
	["weapon_last", "Last used weapon", "j:%d" % JOY_BUTTON_Y],
	["weapon_1", "Gauntlet", ],
	["weapon_2", "Machine gun", ],
	["weapon_3", "Shotgun", "j:%d" % JOY_BUTTON_DPAD_DOWN],
	["weapon_4", "Grenade launcher", ],
	["weapon_5", "Rocket launcher", "j:%d" % JOY_BUTTON_DPAD_UP],
	["weapon_6", "Lightning gun", "j:%d" % JOY_BUTTON_DPAD_LEFT],
	["weapon_7", "Railgun", "j:%d" % JOY_BUTTON_DPAD_RIGHT],
	["weapon_8", "Plasma gun", ],
	["scoreboard", "Scoreboard (hold)", "j:%d" % JOY_BUTTON_BACK],
]
const PAD_FIXED := "j:%d" % JOY_BUTTON_START      # Menu button, not rebindable.

enum FpsMode { CAP_120, VSYNC, UNLIMITED }
const FPS_NAMES := ["120 fps", "Match the screen", "Unlimited"]

const RESOLUTIONS: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440),
		Vector2i(3840, 2160)]

const FOV_MIN := 80.0
const FOV_MAX := 130.0

## Quake sensitivity: each mouse count rotates sensitivity * 0.022 degrees.
static var sensitivity := 3.0
static var ui_large := false
## Prompt appearance only: auto, Xbox, PlayStation, Nintendo. Gameplay bindings never change with the labels.
static var pad_scheme := 0
static var language := ""               # Key of Lang.LIST; "" follows the system.
## Quake Live cg_fov is 4:3 horizontal FOV; wider screens extend horizontally (Hor+).
static var fov := 115.0
static var invert_y := false
static var fullscreen := false
## Size of the window, or in fullscreen of the 3D picture; the interface stays at the size of the screen. Zero: never chosen.
static var resolution := Vector2i.ZERO
static var setup_done := false          # The first-start page was confirmed.
static var fps_mode := FpsMode.CAP_120
static var bindings := {}               # Action -> PackedStringArray overriding defaults.
static var pad_bindings := {}           # Gamepad action -> PackedStringArray overriding PAD_ACTIONS.
## Full-stick degrees/s, pitch scaled by PAD_PITCH_SCALE, plus inversion and aim assist.
static var pad_speed := 200.0
static var pad_invert_y := false
static var aim_assist := true
const PAD_SPEED_MIN := 60.0
const PAD_SPEED_MAX := 480.0
const PAD_PITCH_SCALE := 0.7

static var _loaded := false
static var _input_ready := false
static var _applied := []               # Fullscreen and resolution last applied; keeps a window that was resized by hand.


## Convert 4:3 horizontal cg_fov to Godot Camera3D vertical FOV.
static func vertical_fov(cg_fov: float = fov) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(cg_fov) * 0.5) * 3.0 / 4.0))


## Load once, unless force requests a reload.
static func load_all(force := false) -> void:
	if _loaded and not force:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	var err := cfg.load(PATH)
	sensitivity = clampf(float(cfg.get_value("mouse", "sensitivity", 3.0)), 0.1, 30.0)
	language = str(cfg.get_value("ui", "language", ""))
	ui_large = bool(cfg.get_value("ui", "large", false))
	pad_scheme = clampi(int(cfg.get_value("ui", "pad_scheme", 0)), 0, 3)
	invert_y = bool(cfg.get_value("mouse", "invert_y", false))
	fov = clampf(float(cfg.get_value("video", "fov", 115.0)), FOV_MIN, FOV_MAX)
	fullscreen = bool(cfg.get_value("video", "fullscreen", false))
	var size: Variant = cfg.get_value("video", "resolution", Vector2i.ZERO)
	resolution = size if size is Vector2i and size.x >= 640 and size.y >= 360 else Vector2i.ZERO
	setup_done = bool(cfg.get_value("ui", "setup_done", err == OK))       # Settings from before the page count as done.
	fps_mode = clampi(int(cfg.get_value("video", "fps_mode", FpsMode.CAP_120)), 0, 2) as FpsMode
	pad_speed = clampf(float(cfg.get_value("pad", "speed", 200.0)), PAD_SPEED_MIN, PAD_SPEED_MAX)
	pad_invert_y = bool(cfg.get_value("pad", "invert_y", false))
	aim_assist = bool(cfg.get_value("pad", "aim_assist", true))
	bindings = {}
	if cfg.has_section("keys"):
		for action in cfg.get_section_keys("keys"):
			bindings[action] = PackedStringArray(cfg.get_value("keys", action, []))
	pad_bindings = {}
	if cfg.has_section("pad_keys"):
		for action in cfg.get_section_keys("pad_keys"):
			pad_bindings[action] = PackedStringArray(cfg.get_value("pad_keys", action, []))
	if err == OK:
		Log.info("settings", "Settings loaded: %s" % summary())
	elif err == ERR_FILE_NOT_FOUND:
		Log.info("settings", "Settings file not found; using defaults")
	else:
		Log.warn("settings", "Settings load failed; using defaults: error=%s" % error_string(err))


## Persist settings while preserving menu fields such as name and IP.
static func save_all() -> void:
	var cfg := ConfigFile.new()
	cfg.load(PATH)                              # Preserve unrelated menu settings.
	cfg.set_value("ui", "language", language)
	cfg.set_value("ui", "large", ui_large)
	cfg.set_value("ui", "pad_scheme", pad_scheme)
	cfg.set_value("ui", "setup_done", setup_done)
	cfg.set_value("mouse", "sensitivity", sensitivity)
	cfg.set_value("mouse", "invert_y", invert_y)
	cfg.set_value("video", "fov", fov)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("video", "resolution", resolution)
	cfg.set_value("video", "fps_mode", int(fps_mode))
	cfg.set_value("pad", "speed", pad_speed)
	cfg.set_value("pad", "invert_y", pad_invert_y)
	cfg.set_value("pad", "aim_assist", aim_assist)
	if cfg.has_section("keys"):
		cfg.erase_section("keys")
	for action in bindings:
		cfg.set_value("keys", action, Array(bindings[action]))
	if cfg.has_section("pad_keys"):
		cfg.erase_section("pad_keys")
	for action in pad_bindings:
		cfg.set_value("pad_keys", action, Array(pad_bindings[action]))
	var err := cfg.save(PATH)
	if err != OK:
		Log.warn("settings", "Settings save failed: path=%s error=%s" % [PATH, error_string(err)])
	else:
		Log.debug("settings", "Settings saved: %s" % summary())


## canvas_items scales menus and HUDs while 3D remains at its configured pixel resolution.
static func apply_interface() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree:
		tree.root.content_scale_factor = 1.25 if ui_large else 1.0


## Notify visible prompt panels after changing their presentation, without changing input bindings.
static func notify_interface() -> void:
	apply_interface()
	var tree := Engine.get_main_loop() as SceneTree
	var app := tree.root.get_node_or_null("App") if tree else null
	if app:
		app.interface_changed.emit()


## Window mode to switch to. Without fullscreen a maximized or minimized window is the player's own choice: keep it.
static func window_mode(current: DisplayServer.WindowMode, want_fullscreen: bool) -> DisplayServer.WindowMode:
	if want_fullscreen:
		return DisplayServer.WINDOW_MODE_FULLSCREEN
	if current in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]:
		return DisplayServer.WINDOW_MODE_WINDOWED
	return current


## Tests start on the home page: tests/with_test_data.sh sets AHOQK_SETUP=skip for its empty settings directory.
static func needs_setup() -> bool:
	load_all()
	return not setup_done and OS.get_environment("AHOQK_SETUP") != "skip"


## Sizes to choose from on a screen: the usual ones that fit, and always the screen's own as the last.
static func resolutions(screen: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for size in RESOLUTIONS:
		if size != screen and size.x <= screen.x and size.y <= screen.y:
			out.append(size)
	out.append(screen)
	return out


## Share of the screen's height to draw the 3D picture with. Godot's fullscreen never changes the screen mode.
static func render_scale(size: Vector2i, screen: Vector2i, in_fullscreen: bool) -> float:
	if not in_fullscreen or size == Vector2i.ZERO or screen.y <= 0:
		return 1.0
	return clampf(float(size.y) / screen.y, 0.25, 1.0)


static func _apply_resolution() -> void:
	var screen := DisplayServer.screen_get_size()
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.scaling_3d_scale = render_scale(resolution, screen, fullscreen)      # ui/split_view.gd copies it.
	if _applied == [fullscreen, resolution]:
		return
	_applied = [fullscreen, resolution]
	if fullscreen or resolution == Vector2i.ZERO:
		return
	var usable := DisplayServer.screen_get_usable_rect()
	if resolution.x >= usable.size.x or resolution.y >= usable.size.y:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(resolution)
	DisplayServer.window_set_position(usable.position + (usable.size - resolution) / 2)


## Apply fullscreen/resolution/frame cap; do nothing headless.
static func apply_display() -> void:
	load_all()
	if DisplayServer.get_name() == "headless":
		return
	var mode := window_mode(DisplayServer.window_get_mode(), fullscreen)
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)
	_apply_resolution()
	# Honor an explicit --disable-vsync used by tests or locked-screen diagnostics.
	var keep_vsync := "--disable-vsync" in OS.get_cmdline_args()
	match fps_mode:
		FpsMode.CAP_120:
			Engine.max_fps = 120
			if not keep_vsync:
				DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ADAPTIVE)
		FpsMode.VSYNC:
			Engine.max_fps = 0
			if not keep_vsync:
				DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
		FpsMode.UNLIMITED:
			Engine.max_fps = 0
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)


# ---------------------------------------------------------------- Keyboard/mouse bindings

## Ensure InputMap exists when a scene first needs controls.
static func ensure_input() -> void:
	if not _input_ready:
		apply_bindings()


## Rebuild this project's InputMap actions from current settings.
static func apply_bindings() -> void:
	load_all()
	_input_ready = true
	for a in ACTIONS:
		var action: String = a[0]
		if InputMap.has_action(action):
			InputMap.action_erase_events(action)
		else:
			InputMap.add_action(action)
		for code in binding_of(action):
			var ev := decode(code)
			if ev:
				InputMap.action_add_event(action, ev)
	# Add gamepad A/B for accept/back; Godot defaults cover only D-pad and left stick.
	for pair in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var jb := InputEventJoypadButton.new()
		jb.button_index = pair[1]
		jb.device = -1
		if not InputMap.action_has_event(pair[0], jb):
			InputMap.action_add_event(pair[0], jb)


## Default bindings for an action.
static func default_of(action: String) -> PackedStringArray:
	for a in ACTIONS:
		if a[0] == action:
			return PackedStringArray(a.slice(2))
	return PackedStringArray()


## Current action bindings, falling back to defaults.
static func binding_of(action: String) -> PackedStringArray:
	return bindings[action] if bindings.has(action) else default_of(action)


## Assign code to slot (0 primary, 1 secondary).
## On conflicts, swap the other action to the old binding; return its name, or "" without a swap.
static func bind(action: String, slot: int, code: String) -> String:
	var swapped := _bind_in(bindings, ACTIONS, action, slot, code)
	Log.info("settings", "Binding changed: device=keyboard/mouse action=%s slot=%d code=%s swapped_action=%s" % [action, slot, code, swapped])
	return swapped


## Shared bind/pad_bind implementation; table holds overrides, actions supplies defaults.
static func _bind_in(table: Dictionary, actions: Array, action: String, slot: int, code: String) -> String:
	var of := func(act: String) -> PackedStringArray:
		return table[act] if table.has(act) else _default_in(actions, act)
	var mine: PackedStringArray = of.call(action)
	var old := mine[slot] if slot < mine.size() else ""
	var swapped := ""
	for a in actions:
		var other: String = a[0]
		if other == action:
			continue
		var list: PackedStringArray = of.call(other)
		var i := list.find(code)
		if i >= 0:
			if old != "":
				list[i] = old
			else:
				list.remove_at(i)
			table[other] = list
			swapped = other
	mine = of.call(action)
	if slot < mine.size():
		mine[slot] = code
	else:
		mine.append(code)
	# Avoid duplicate slots within one action.
	var uniq := PackedStringArray()
	for c in mine:
		if c != "" and not uniq.has(c):
			uniq.append(c)
	table[action] = uniq
	return swapped


static func _default_in(actions: Array, action: String) -> PackedStringArray:
	for a in actions:
		if a[0] == action:
			return PackedStringArray(a.slice(2))
	return PackedStringArray()


# ---------------------------------------------------------------- Gamepad bindings

## Current gamepad bindings, falling back to defaults.
static func pad_binding_of(action: String) -> PackedStringArray:
	return pad_bindings[action] if pad_bindings.has(action) else _default_in(PAD_ACTIONS, action)


## Bind a gamepad slot with conflict swapping; return the swapped action or "".
static func pad_bind(action: String, slot: int, code: String) -> String:
	if code == PAD_FIXED:
		return ""
	var swapped := _bind_in(pad_bindings, PAD_ACTIONS, action, slot, code)
	Log.info("settings", "Binding changed: device=gamepad action=%s slot=%d code=%s swapped_action=%s" % [action, slot, code, swapped])
	return swapped


static func pad_unbind(action: String, slot: int) -> void:
	var mine := pad_binding_of(action)
	if slot < mine.size():
		mine.remove_at(slot)
		pad_bindings[action] = mine


static func reset_pad_bindings() -> void:
	pad_bindings = {}
	Log.info("settings", "Gamepad bindings reset to defaults")


static func pad_action_label(action: String) -> String:
	for a in PAD_ACTIONS:
		if a[0] == action:
			return Lang.t(a[1])
	return action


## Encode a pad button as j:n or a half-pressed trigger as t:l / t:r; return "" for unsupported events.
static func pad_encode(ev: InputEvent) -> String:
	if ev is InputEventJoypadButton and ev.pressed:
		return "j:%d" % ev.button_index
	if ev is InputEventJoypadMotion and ev.axis_value > 0.6:
		if ev.axis == JOY_AXIS_TRIGGER_LEFT:
			return "t:l"
		if ev.axis == JOY_AXIS_TRIGGER_RIGHT:
			return "t:r"
	return ""


## Letters and words printed on the pad stay the same in every language.
const PAD_BUTTON_MARKS := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "Back", JOY_BUTTON_GUIDE: "Guide", JOY_BUTTON_START: "Start",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
}
const PAD_BUTTON_NAMES := {
	JOY_BUTTON_LEFT_STICK: "Press left stick", JOY_BUTTON_RIGHT_STICK: "Press right stick",
	JOY_BUTTON_DPAD_UP: "D-pad up", JOY_BUTTON_DPAD_DOWN: "D-pad down",
	JOY_BUTTON_DPAD_LEFT: "D-pad left", JOY_BUTTON_DPAD_RIGHT: "D-pad right",
	JOY_BUTTON_MISC1: "Share button", JOY_BUTTON_PADDLE1: "Paddle 1", JOY_BUTTON_PADDLE2: "Paddle 2",
	JOY_BUTTON_PADDLE3: "Paddle 3", JOY_BUTTON_PADDLE4: "Paddle 4", JOY_BUTTON_TOUCHPAD: "Touchpad",
}


## A device name is only a hint. The explicit presentation setting always wins.
static func prompt_scheme(device_name: String) -> int:
	if pad_scheme != 0:
		return pad_scheme
	var lower := device_name.to_lower()
	for part in ["sony", "playstation", "dualshock", "dualsense", "ps4", "ps5"]:
		if part in lower:
			return 2
	for part in ["nintendo", "switch", "joy-con"]:
		if part in lower:
			return 3
	return 1


static func prompt_device() -> int:
	var tree := Engine.get_main_loop() as SceneTree
	var nav := tree.get_first_node_in_group("pad_navigation") if tree else null
	if nav and nav.menu_device >= 0:
		return nav.menu_device
	var pads := Input.get_connected_joypads()
	return pads[0] if not pads.is_empty() else -1


## Human-readable labels avoid unsupported symbol glyphs and follow each seat's actual device.
static func pad_label_of(code: String, device := -1) -> String:
	var chosen := device if device >= 0 else prompt_device()
	var scheme := prompt_scheme(Input.get_joy_name(chosen) if chosen >= 0 else "")
	if scheme == 2:
		match code:
			"t:l": return "L2"
			"t:r": return "R2"
			"j:%d" % JOY_BUTTON_A: return Lang.t("Cross")
			"j:%d" % JOY_BUTTON_B: return Lang.t("Circle")
			"j:%d" % JOY_BUTTON_X: return Lang.t("Square")
			"j:%d" % JOY_BUTTON_Y: return Lang.t("Triangle")
			"j:%d" % JOY_BUTTON_BACK: return "Share"
			"j:%d" % JOY_BUTTON_START: return "Options"
			"j:%d" % JOY_BUTTON_LEFT_SHOULDER: return "L1"
			"j:%d" % JOY_BUTTON_RIGHT_SHOULDER: return "R1"
	if scheme == 3:
		match code:
			"t:l": return "ZL"
			"t:r": return "ZR"
			"j:%d" % JOY_BUTTON_A: return "B"
			"j:%d" % JOY_BUTTON_B: return "A"
			"j:%d" % JOY_BUTTON_X: return "Y"
			"j:%d" % JOY_BUTTON_Y: return "X"
			"j:%d" % JOY_BUTTON_BACK: return "Minus"
			"j:%d" % JOY_BUTTON_START: return "Plus"
			"j:%d" % JOY_BUTTON_LEFT_SHOULDER: return "L"
			"j:%d" % JOY_BUTTON_RIGHT_SHOULDER: return "R"

	match code:
		"t:l": return "LT"
		"t:r": return "RT"
	var parts := code.split(":")
	if parts.size() != 2 or parts[0] != "j":
		return "—"
	var button := int(parts[1])
	if PAD_BUTTON_MARKS.has(button):
		return PAD_BUTTON_MARKS[button]
	return Lang.t(PAD_BUTTON_NAMES[button]) if PAD_BUTTON_NAMES.has(button) else Lang.t("Button %s") % parts[1]


## Clear a binding slot.
static func unbind(action: String, slot: int) -> void:
	var mine := binding_of(action)
	if slot < mine.size():
		mine.remove_at(slot)
		bindings[action] = mine


## Reset keyboard/mouse bindings; caller must apply_bindings and save_all afterward.
static func reset_bindings() -> void:
	bindings = {}
	Log.info("settings", "Keyboard/mouse bindings reset to defaults")


## English diagnostic settings summary.
static func summary() -> String:
	return "language=%s sensitivity=%.2f fov=%d invert_y=%s fullscreen=%s fps_mode=%s custom_bindings=%d pad_speed=%d pad_invert_y=%s aim_assist=%s" % [
			language if language != "" else "system", sensitivity, roundi(fov), invert_y, fullscreen, ["cap_120", "vsync", "unlimited"][fps_mode],
			bindings.size() + pad_bindings.size(), roundi(pad_speed), pad_invert_y, aim_assist]


## Encode InputEvent as k:<physical keycode> or m:<mouse button> for persistence.
static func encode(ev: InputEvent) -> String:
	if ev is InputEventKey:
		var k: int = ev.physical_keycode if ev.physical_keycode != 0 else ev.keycode
		return "k:%d" % k
	if ev is InputEventMouseButton:
		return "m:%d" % ev.button_index
	return ""


## Decode a persisted binding; return null when unsupported.
static func decode(code: String) -> InputEvent:
	var parts := code.split(":")
	if parts.size() != 2:
		return null
	if parts[0] == "k":
		var k := InputEventKey.new()
		k.physical_keycode = int(parts[1]) as Key
		return k
	if parts[0] == "m":
		var m := InputEventMouseButton.new()
		m.button_index = int(parts[1]) as MouseButton
		return m
	return null


## Localized binding label, e.g. Space or a mouse button name.
static func label_of(code: String) -> String:
	var parts := code.split(":")
	if parts.size() != 2:
		return "—"
	if parts[0] == "k":
		return OS.get_keycode_string(int(parts[1]))
	match int(parts[1]):
		MOUSE_BUTTON_LEFT: return Lang.t("Left mouse button")
		MOUSE_BUTTON_RIGHT: return Lang.t("Right mouse button")
		MOUSE_BUTTON_MIDDLE: return Lang.t("Middle mouse button")
		MOUSE_BUTTON_WHEEL_UP: return Lang.t("Wheel up")
		MOUSE_BUTTON_WHEEL_DOWN: return Lang.t("Wheel down")
		MOUSE_BUTTON_XBUTTON1: return Lang.t("Mouse button 4")
		MOUSE_BUTTON_XBUTTON2: return Lang.t("Mouse button 5")
	return Lang.t("Mouse button %s") % parts[1]


## Localized sentences use named button placeholders; this also works for remapped gameplay labels elsewhere.
static func pad_hint(sentence: String, device := -1) -> String:
	return sentence.format({
		"accept": pad_label_of("j:%d" % JOY_BUTTON_A, device),
		"cancel": pad_label_of("j:%d" % JOY_BUTTON_B, device),
		"delete": pad_label_of("j:%d" % JOY_BUTTON_X, device),
		"clear": pad_label_of("j:%d" % JOY_BUTTON_Y, device),
		"menu": pad_label_of(PAD_FIXED, device),
		"previous": pad_label_of("j:%d" % JOY_BUTTON_LEFT_SHOULDER, device),
		"next": pad_label_of("j:%d" % JOY_BUTTON_RIGHT_SHOULDER, device),
	})
