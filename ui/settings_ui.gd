class_name SettingsUI
extends RefCounted
## Shared settings rows for the menu and in-game pause panel.
##   SettingsUI.build(box,on_change) adds mouse/FOV/audio/display/gamepad/binding controls.
##   on_change applies updates immediately, e.g. player FOV.

const KeybindPanel := preload("res://ui/keybind_panel.gd")
const Stepper := preload("res://ui/stepper.gd")
const W := preload("res://ui/menu_widgets.gd")
const LABEL_W := 100.0


## Build shared settings controls inside box and call on_change after each update.
static func build(box: VBoxContainer, on_change := Callable()) -> void:
	Settings.load_all()
	var changed := func() -> void:
		Settings.save_all()
		if on_change.is_valid():
			on_change.call()

	_language_row(box)
	# Sensitivity uses Q3/Quake Live units so existing player settings transfer directly.
	_slider_row(box, Lang.t("Sensitivity"), 0.5, 15.0, 0.1, Settings.sensitivity,
			func(v: float) -> String: return "%.1f" % v,
			func(v: float) -> void:
				Settings.sensitivity = v
				changed.call())
	# FOV follows Quake Live cg_fov.
	_slider_row(box, "FOV", Settings.FOV_MIN, Settings.FOV_MAX, 1.0, Settings.fov,
			func(v: float) -> String: return "%d" % roundi(v),
			func(v: float) -> void:
				Settings.fov = v
				changed.call(),
			Lang.t("Same as cg_fov in Quake Live (horizontal angle at 4:3; wider screens see more at the sides)"))
	_slider_row(box, Lang.t("Volume"), 0.0, 100.0, 5.0, Sfx.saved_volume(),
			func(v: float) -> String: return "%d%%" % roundi(v),
			func(v: float) -> void:
				Sfx.set_volume(v)
				var cfg := ConfigFile.new()
				cfg.load(Settings.PATH)
				cfg.set_value("audio", "volume", v)
				cfg.save(Settings.PATH))

	resolution_row(box, func() -> void:
		Settings.apply_display()
		changed.call())
	var checks := HBoxContainer.new()
	checks.add_theme_constant_override("separation", 18)
	box.add_child(checks)
	_check(checks, Lang.t("Invert mouse Y"), Settings.invert_y, func(on: bool) -> void:
		Settings.invert_y = on
		changed.call())
	_check(checks, Lang.t("Fullscreen"), Settings.fullscreen, func(on: bool) -> void:
		Settings.fullscreen = on
		Settings.apply_display()
		changed.call())

	var fps_row := _row(box, Lang.t("Frame rate"))
	var opt := Stepper.new()
	for n in Settings.FPS_NAMES:
		opt.add_item(Lang.t(n))
	opt.selected = Settings.fps_mode
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.tooltip_text = Lang.t("120 fps: one frame per 120 Hz physics step (recommended)")
	opt.item_selected.connect(func(i: int) -> void:
		Settings.fps_mode = i as Settings.FpsMode
		Settings.apply_display()
		changed.call())
	fps_row.add_child(opt)

	# Full-stick gamepad angular speed in degrees/s.
	_slider_row(box, Lang.t("Controller speed"), Settings.PAD_SPEED_MIN, Settings.PAD_SPEED_MAX, 10.0, Settings.pad_speed,
			func(v: float) -> String: return "%d°" % roundi(v),
			func(v: float) -> void:
				Settings.pad_speed = v
				changed.call(),
			Lang.t("Degrees turned per second with the right stick fully tilted (it speeds up further when held, for turning around)"))
	var pad_checks := HBoxContainer.new()
	pad_checks.add_theme_constant_override("separation", 18)
	box.add_child(pad_checks)
	_check(pad_checks, Lang.t("Invert controller Y"), Settings.pad_invert_y, func(on: bool) -> void:
		Settings.pad_invert_y = on
		changed.call())
	_check(pad_checks, Lang.t("Aim assist"), Settings.aim_assist, func(on: bool) -> void:
		Settings.aim_assist = on
		changed.call())
	pad_checks.get_child(-1).tooltip_text = Lang.t("Slows the controller while the crosshair is on an enemy (it never aims for you)")

	var kb := Button.new()
	kb.text = Lang.t("Key bindings…")
	kb.custom_minimum_size = Vector2(0, 36)
	kb.pressed.connect(func() -> void:
		var panel := KeybindPanel.new()
		box.get_tree().root.add_child(panel))
	box.add_child(kb)
	W.align_labels(box)


## The menu and the pause panel rebuild themselves when the language changes.
static func _language_row(box: VBoxContainer) -> void:
	var opt := Stepper.new()
	opt.name = "Language"
	opt.add_item(Lang.t("System default"))
	for id: String in Lang.LIST:
		opt.add_item(Lang.LIST[id])
	opt.selected = Lang.LIST.keys().find(Settings.language) + 1
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.item_selected.connect(func(i: int) -> void:
		Settings.language = "" if i == 0 else Lang.LIST.keys()[i - 1]
		Settings.save_all()
		Lang.apply(Settings.language))
	_row(box, Lang.t("Language")).add_child(opt)


## Also on the first-start page (menu.gd).
static func resolution_row(box: VBoxContainer, on_change: Callable) -> void:
	var screen := DisplayServer.screen_get_size()
	if screen.x <= 0:
		screen = Vector2i(1920, 1080)          # Headless.
	var sizes := Settings.resolutions(screen)
	var opt := Stepper.new()
	opt.name = "Resolution"
	for size in sizes:
		opt.add_item((Lang.t("%d × %d (this screen)") if size == screen else "%d × %d") % [size.x, size.y])
	var at := sizes.find(Settings.resolution)
	opt.selected = at if at >= 0 else sizes.size() - 1
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.tooltip_text = Lang.t("In fullscreen a lower resolution draws the 3D picture faster; text stays sharp")
	opt.item_selected.connect(func(i: int) -> void:
		Settings.resolution = sizes[i]
		on_change.call())
	_row(box, Lang.t("Resolution")).add_child(opt)


static func _row(box: VBoxContainer, label: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(LABEL_W, 0)
	row.add_child(l)
	box.add_child(row)
	return row


static func _slider_row(box: VBoxContainer, label: String, lo: float, hi: float, step: float, value: float,
		fmt: Callable, on_set: Callable, tip := "") -> HSlider:
	var row := _row(box, label)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.tooltip_text = tip
	row.add_child(s)
	var num := Label.new()
	num.custom_minimum_size = Vector2(52, 0)
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	num.text = fmt.call(value)
	row.add_child(num)
	s.value_changed.connect(func(v: float) -> void:
		num.text = fmt.call(v)
		on_set.call(v))
	return s


static func _check(row: HBoxContainer, label: String, on: bool, cb: Callable) -> void:
	var c := W.check_box(label, on)
	c.toggled.connect(cb)
	row.add_child(c)
