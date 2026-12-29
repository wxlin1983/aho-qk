extends SceneTree
## Settings tests: FOV, persistence, binding/swap/reset, sensitivity, inversion, and pause UI.
##   bash tests/run_all.sh settings
## Back up user://settings.cfg before changes and restore at completion.

var main: Node3D
var p: CharacterBody3D
var fails := 0
var _backup := PackedByteArray()
var _had_file := false

func _initialize() -> void:
	_had_file = FileAccess.file_exists(Settings.PATH)
	if _had_file:
		_backup = FileAccess.get_file_as_bytes(Settings.PATH)
	main = load("res://maps/arena.tscn").instantiate()
	root.add_child(main)
	p = main.get_node("Player")
	_run.call_deferred()

func check(name: String, ok: bool, detail: String) -> void:
	print("%s  %s  (%s)" % ["PASS" if ok else "FAIL", name, detail])
	if not ok: fails += 1

func key(code: int, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code as Key
	ev.pressed = pressed
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func _run() -> void:
	for i in 5:
		await process_frame

	# Convert Quake Live 4:3 horizontal cg_fov to vertical FOV.
	check("cg_fov 90 -> vertical 73.7 degrees", absf(Settings.vertical_fov(90.0) - 73.74) < 0.05, "%.2f" % Settings.vertical_fov(90.0))
	check("A maximized window stays maximized", Settings.window_mode(DisplayServer.WINDOW_MODE_MAXIMIZED, false) == DisplayServer.WINDOW_MODE_MAXIMIZED
			and Settings.window_mode(DisplayServer.WINDOW_MODE_WINDOWED, false) == DisplayServer.WINDOW_MODE_WINDOWED, "")
	check("Fullscreen can be entered and left", Settings.window_mode(DisplayServer.WINDOW_MODE_MAXIMIZED, true) == DisplayServer.WINDOW_MODE_FULLSCREEN
			and Settings.window_mode(DisplayServer.WINDOW_MODE_FULLSCREEN, false) == DisplayServer.WINDOW_MODE_WINDOWED, "")
	check("Default cg_fov 115 approximates vertical 100 degrees", absf(Settings.vertical_fov(115.0) - 100.0) < 1.0, "%.2f" % Settings.vertical_fov(115.0))
	check("Camera FOV is vertical, so wide screens see more to the sides", p.camera.keep_aspect == Camera3D.KEEP_HEIGHT, "")
	check("Camera applies configured FOV", absf(p.camera.fov - Settings.vertical_fov()) < 0.01, "%.2f" % p.camera.fov)

	# Resolution: window size, or in fullscreen the share of the screen the 3D picture is drawn with.
	var laptop := Vector2i(1920, 1080)
	check("Only sizes that fit are offered, the screen's own last", Settings.resolutions(laptop) == [Vector2i(1280, 720), Vector2i(1600, 900), laptop]
			and Settings.resolutions(Vector2i(1366, 768)) == [Vector2i(1280, 720), Vector2i(1366, 768)], str(Settings.resolutions(laptop)))
	check("Fullscreen draws fewer pixels at a lower resolution", is_equal_approx(Settings.render_scale(Vector2i(1280, 720), laptop, true), 2.0 / 3.0)
			and Settings.render_scale(laptop, laptop, true) == 1.0 and Settings.render_scale(Vector2i(3840, 2160), laptop, true) == 1.0, "")
	check("Windows and untouched settings draw every pixel", Settings.render_scale(Vector2i(1280, 720), laptop, false) == 1.0
			and Settings.render_scale(Vector2i.ZERO, laptop, true) == 1.0, "")
	_first_start()

	# Save and reload.
	Settings.sensitivity = 4.5
	Settings.fov = 105.0
	Settings.invert_y = true
	Settings.fps_mode = Settings.FpsMode.VSYNC
	Settings.save_all()
	Settings.sensitivity = 1.0
	Settings.fov = 90.0
	Settings.invert_y = false
	Settings.fps_mode = Settings.FpsMode.CAP_120
	Settings.load_all(true)
	check("Settings persist and reload", Settings.sensitivity == 4.5 and Settings.fov == 105.0 and Settings.invert_y
			and Settings.fps_mode == Settings.FpsMode.VSYNC, "sens %.1f fov %d invert %s fps %d" % [Settings.sensitivity, Settings.fov, Settings.invert_y, Settings.fps_mode])
	var cfg := ConfigFile.new()
	cfg.load(Settings.PATH)
	cfg.set_value("net", "name", "保留測試")
	cfg.save(Settings.PATH)
	Settings.save_all()
	cfg.load(Settings.PATH)
	check("Saving settings preserves menu name", cfg.get_value("net", "name", "") == "保留測試", str(cfg.get_value("net", "name", "")))

	# Sensitivity/inversion: 100 mouse counts rotate 100 * 0.022 * sensitivity degrees.
	Settings.sensitivity = 4.5
	Settings.invert_y = false
	var yaw0: float = p.head.rotation.y
	var pitch0: float = p.camera.rotation.x
	p.look(Vector2(100, 10))
	var turned := rad_to_deg(yaw0 - p.head.rotation.y)
	var pitched := rad_to_deg(pitch0 - p.camera.rotation.x)
	check("Sensitivity: 100 * 0.022 * 4.5 = 9.9 degrees", absf(turned - 9.9) < 0.01, "%.2f°" % turned)
	Settings.invert_y = true
	p.look(Vector2(0, 10))
	var pitched2 := rad_to_deg(pitch0 - p.camera.rotation.x)
	check("Invert vertical look", pitched > 0.0 and absf(pitched2) < 0.001, "normal=%.2f degrees inverted_return=%.3f degrees" % [pitched, pitched2])
	Settings.invert_y = false

	# Rebind jump to E.
	Settings.reset_bindings()
	Settings.apply_bindings()
	Settings.bind("jump", 0, "k:%d" % KEY_E)
	Settings.apply_bindings()
	key(KEY_E, true)
	var e_jump := Input.is_action_pressed("jump")
	key(KEY_E, false)
	key(KEY_SPACE, true)
	var space_jump := Input.is_action_pressed("jump")
	key(KEY_SPACE, false)
	check("Rebind jump to E, removing Space", e_jump and not space_jump, "E %s Space %s" % [e_jump, space_jump])
	check("Secondary wheel-down binding retained", Settings.binding_of("jump").has("m:%d" % MOUSE_BUTTON_WHEEL_DOWN), str(Settings.binding_of("jump")))

	# Binding forward to S swaps backward to W.
	var swapped := Settings.bind("move_forward", 0, "k:%d" % KEY_S)
	Settings.apply_bindings()
	check("Conflict swaps forward S and backward W", swapped == "move_back"
			and Settings.binding_of("move_forward")[0] == "k:%d" % KEY_S
			and Settings.binding_of("move_back")[0] == "k:%d" % KEY_W, "%s / %s" % [Settings.binding_of("move_forward"), Settings.binding_of("move_back")])

	# Persist/reload bindings and restore defaults.
	Settings.save_all()
	Settings.bindings = {}
	Settings.load_all(true)
	check("Custom bindings persist and reload", Settings.binding_of("jump")[0] == "k:%d" % KEY_E, str(Settings.binding_of("jump")))
	Settings.reset_bindings()
	Settings.apply_bindings()
	key(KEY_SPACE, true)
	var back := Input.is_action_pressed("jump")
	key(KEY_SPACE, false)
	check("Restore defaults", back and Settings.binding_of("move_forward")[0] == "k:%d" % KEY_W, "")
	check("Binding labels", Settings.label_of("m:%d" % MOUSE_BUTTON_LEFT) == "滑鼠左鍵" and Settings.label_of("k:%d" % KEY_SPACE) == "Space",
			Settings.label_of("k:%d" % KEY_SPACE))

	# Gamepad rebind/swap, fixed Start, persistence, actual input behavior, and reset.
	Settings.reset_pad_bindings()
	var sw := Settings.pad_bind("fire", 0, "j:%d" % JOY_BUTTON_X)
	check("Gamepad fire rebound from RT to X", Settings.pad_binding_of("fire")[0] == "j:%d" % JOY_BUTTON_X and sw == "",
			str(Settings.pad_binding_of("fire")))
	sw = Settings.pad_bind("jump", 0, "j:%d" % JOY_BUTTON_X)
	check("Gamepad conflicts swap bindings", sw == "fire" and Settings.pad_binding_of("fire")[0] == "t:l"
			and Settings.pad_binding_of("jump")[0] == "j:%d" % JOY_BUTTON_X, "%s / %s" % [Settings.pad_binding_of("fire"), Settings.pad_binding_of("jump")])
	Settings.pad_bind("crouch", 0, Settings.PAD_FIXED)
	check("Start cannot be rebound", not Settings.pad_binding_of("crouch").has(Settings.PAD_FIXED), "")
	var pad = load("res://core/pad_input.gd").new()
	pad.fake = {JOY_BUTTON_X: true}
	pad.update()
	check("Gamepad reads new bindings", pad.held("jump") and not pad.held("fire"), "")
	pad.fake = {"lt": 1.0}
	pad.update()
	check("LT rebound to fire", pad.held("fire"), "")
	Settings.save_all()
	Settings.pad_bindings = {}
	Settings.load_all(true)
	check("Gamepad bindings persist and reload", Settings.pad_binding_of("jump")[0] == "j:%d" % JOY_BUTTON_X, str(Settings.pad_binding_of("jump")))
	check("Gamepad button labels", Settings.pad_label_of("t:r") == "RT" and Settings.pad_label_of("j:%d" % JOY_BUTTON_DPAD_UP) == "十字鍵上", "")
	check("Help reflects current bindings", pad.help().any(func(h): return h[0].begins_with("X") and h[1] == "跳"), str(pad.help()))
	Settings.reset_pad_bindings()
	check("Restore gamepad defaults", Settings.pad_binding_of("fire")[0] == "t:r", "")
	var ev := InputEventJoypadMotion.new()
	ev.axis = JOY_AXIS_TRIGGER_RIGHT
	ev.axis_value = 0.9
	check("Trigger event encodes as t:r", Settings.pad_encode(ev) == "t:r", Settings.pad_encode(ev))

	# Offline pause freezes gameplay and resumes on close.
	p.pause_menu.open()
	await process_frame
	check("Offline Esc menu pauses game", paused and p.is_frozen(), "paused %s frozen %s" % [paused, p.is_frozen()])
	p.pause_menu._request_leave()
	check("Leaving requires confirmation while keeping gameplay paused", p.pause_menu._confirming and paused, "")
	p.pause_menu.close()         # Esc/B/Start first dismisses confirmation, without resuming play.
	check("Cancel leave keeps the pause menu open", not p.pause_menu._confirming and p.pause_menu.is_open() and paused, "")
	p.pause_menu.close()
	await process_frame
	check("Closing menu resumes game", not paused and not p.is_frozen(), "")
	Settings.bind("weapon_5", 0, "k:%d" % KEY_Z)
	check("Weapon HUD follows remapped keyboard binding", p.game_hud.weapon_binding_hint(4) == "Z", "")
	p.game_hud._using_pad = true
	check("Weapon HUD follows gamepad bindings", p.game_hud.weapon_binding_hint(4) == Settings.pad_label_of(Settings.pad_binding_of("weapon_5")[0]), "")
	check("Unbound gamepad weapon does not show a keyboard number", p.game_hud.weapon_binding_hint(0) == "—", "")

	await _interface_and_binding_safety()

	# Restore the user's original configuration.
	if _had_file:
		var f := FileAccess.open(Settings.PATH, FileAccess.WRITE)
		f.store_buffer(_backup)
		f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.PATH))
	print("ALL PASS (0 failed)" if fails == 0 else "FAILURES (%d failed)" % fails)
	quit(1 if fails else 0)


## Without a settings file the game asks once; a file from before the page existed counts as answered.
func _first_start() -> void:
	OS.set_environment("AHOQK_SETUP", "ask")
	DirAccess.remove_absolute(Settings.PATH)
	Settings.load_all(true)
	check("A computer without settings is asked", Settings.needs_setup(), "")
	Settings.save_all()                                      # Settings can be written before the player has confirmed.
	Settings.load_all(true)
	check("Closing the game halfway asks again", Settings.needs_setup(), "")
	Settings.setup_done = true
	Settings.resolution = Vector2i(1600, 900)
	Settings.save_all()
	Settings.resolution = Vector2i.ZERO
	Settings.load_all(true)
	check("The answer is remembered", not Settings.needs_setup() and Settings.resolution == Vector2i(1600, 900), str(Settings.resolution))
	var old := ConfigFile.new()
	old.set_value("mouse", "sensitivity", 5.0)
	old.save(Settings.PATH)
	Settings.load_all(true)
	check("Older settings files are not asked", not Settings.needs_setup() and Settings.resolution == Vector2i.ZERO, "")
	OS.set_environment("AHOQK_SETUP", "skip")


## Presentation preferences persist without changing bindings, and binding edits can be safely cancelled or undone.
func _interface_and_binding_safety() -> void:
	const Pages := preload("res://ui/settings_ui.gd")
	var old_keys: Dictionary = Settings.bindings.duplicate(true)
	var old_pad: Dictionary = Settings.pad_bindings.duplicate(true)
	Settings.pad_scheme = 0
	check("Auto labels recognize controller families", Settings.prompt_scheme("Sony DualSense Wireless Controller") == 2
			and Settings.prompt_scheme("Nintendo Switch Pro Controller") == 3 and Settings.prompt_scheme("Xbox Controller") == 1, "")
	Settings.pad_scheme = 2
	check("PlayStation labels use accessible names", Settings.pad_label_of("j:0") == Lang.t("Cross")
			and Settings.pad_label_of("t:r") == "R2" and Settings.pad_label_of(Settings.PAD_FIXED) == "Options", "")
	Settings.pad_scheme = 3
	check("Nintendo labels describe the same physical inputs", Settings.pad_label_of("j:0") == "B"
			and Settings.pad_label_of("j:1") == "A" and Settings.pad_label_of("t:r") == "ZR", "")
	check("Changing prompt families never changes bindings", Settings.pad_bindings == old_pad, "")
	Settings.ui_large = true
	Settings.pad_scheme = 2
	Settings.save_all()
	Settings.ui_large = false
	Settings.pad_scheme = 0
	Settings.load_all(true)
	check("Interface size and button family persist", Settings.ui_large and Settings.pad_scheme == 2, "")
	var scale_before: float = root.scaling_3d_scale
	Settings.apply_interface()
	for i in 3:
		await process_frame
	check("Large interface applies 125 percent canvas scale", is_equal_approx(root.content_scale_factor, 1.25), str(root.content_scale_factor))
	check("Large interface preserves the configured 3D scale", is_equal_approx(root.scaling_3d_scale, scale_before), "")
	var pages: Node = p.pause_menu.find_child("SettingsPages", true, false)
	pages._category.selected = 3
	pages._category.item_selected.emit(3)
	check("Only the chosen settings category is visible", pages._sections[3].visible and not pages._sections[0].visible, "")
	var size: Button = pages.find_child("InterfaceSize", true, false)
	size.selected = 1
	size.step(-1)
	check("The size choice applies immediately", not Settings.ui_large and root.content_scale_factor == 1.0, "")
	var panel := preload("res://ui/keybind_panel.gd").new()
	panel.initial_pad = true
	root.add_child(panel)
	for i in 3:
		await process_frame
	check("Bindings show primary and secondary column headings", panel._grid.get_child(1).text == Lang.t("Primary")
			and panel._grid.get_child(2).text == Lang.t("Secondary"), "")
	Settings.reset_pad_bindings()
	panel._listen("jump", 0)
	var button := InputEventJoypadButton.new()
	button.pressed = true
	button.button_index = JOY_BUTTON_RIGHT_SHOULDER
	panel._input(button)
	check("Conflicting controller binding swaps both actions", Settings.pad_binding_of("jump")[0] == "j:%d" % JOY_BUTTON_RIGHT_SHOULDER
			and Settings.pad_binding_of("weapon_next")[0] == "t:l", "")
	panel._undo_change()
	check("Undo restores both sides of a binding swap", Settings.pad_binding_of("jump")[0] == "t:l"
			and Settings.pad_binding_of("weapon_next")[0] == "j:%d" % JOY_BUTTON_RIGHT_SHOULDER, "")
	Settings.pad_bind("fire", 0, "j:%d" % JOY_BUTTON_X)
	var custom: Dictionary = Settings.pad_bindings.duplicate(true)
	panel._request_reset()
	for i in 3:
		await process_frame
	check("Reset requires confirmation and defaults to Cancel", panel._reset.visible and panel._reset.get_cancel_button().has_focus()
			and Settings.pad_bindings == custom, "")
	panel._reset.get_cancel_button().pressed.emit()
	check("Cancelling reset preserves customized bindings", Settings.pad_bindings == custom, "")
	panel._request_reset()
	panel._reset.get_ok_button().pressed.emit()
	check("Confirmed reset affects only the current binding page", Settings.pad_bindings.is_empty() and Settings.bindings == old_keys, "")
	panel._undo_change()
	check("Undo can recover bindings after restoring defaults", Settings.pad_bindings == custom, "")
	panel.free()
	Settings.bindings = old_keys
	Settings.pad_bindings = old_pad
	Settings.pad_scheme = 0
	Settings.ui_large = false
	Pages.last_category = 0
	Settings.save_all()
	Settings.apply_bindings()
	Settings.notify_interface()
