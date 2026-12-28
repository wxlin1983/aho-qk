class_name SettingsUI
extends RefCounted
## Shared settings rows for the menu and in-game pause panel.
##   SettingsUI.build(box,on_change) adds mouse/FOV/audio/display/gamepad/binding controls.
##   on_change applies updates immediately, e.g. player FOV.

const KeybindPanel := preload("res://ui/keybind_panel.gd")
const LABEL_W := 100.0


## Build shared settings controls inside box and call on_change after each update.
static func build(box: VBoxContainer, on_change := Callable()) -> void:
	Settings.load_all()
	var changed := func() -> void:
		Settings.save_all()
		if on_change.is_valid():
			on_change.call()

	# Sensitivity uses Q3/Quake Live units so existing player settings transfer directly.
	_slider_row(box, "靈敏度", 0.5, 15.0, 0.1, Settings.sensitivity,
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
			"和 Quake Live 的 cg_fov 相同（4:3 的水平角度，寬螢幕往兩邊多看到）")
	_slider_row(box, "音量", 0.0, 100.0, 5.0, Sfx.saved_volume(),
			func(v: float) -> String: return "%d%%" % roundi(v),
			func(v: float) -> void:
				Sfx.set_volume(v)
				var cfg := ConfigFile.new()
				cfg.load(Settings.PATH)
				cfg.set_value("audio", "volume", v)
				cfg.save(Settings.PATH))

	var checks := HBoxContainer.new()
	checks.add_theme_constant_override("separation", 18)
	box.add_child(checks)
	_check(checks, "滑鼠上下反轉", Settings.invert_y, func(on: bool) -> void:
		Settings.invert_y = on
		changed.call())
	_check(checks, "全螢幕", Settings.fullscreen, func(on: bool) -> void:
		Settings.fullscreen = on
		Settings.apply_display()
		changed.call())

	var fps_row := _row(box, "畫面更新")
	var opt := OptionButton.new()
	for n in Settings.FPS_NAMES:
		opt.add_item(n)
	opt.selected = Settings.fps_mode
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.tooltip_text = "120 fps：和 120Hz 物理一步對一張畫面（建議）"
	opt.item_selected.connect(func(i: int) -> void:
		Settings.fps_mode = i as Settings.FpsMode
		Settings.apply_display()
		changed.call())
	fps_row.add_child(opt)

	# Full-stick gamepad angular speed in degrees/s.
	_slider_row(box, "手把轉速", Settings.PAD_SPEED_MIN, Settings.PAD_SPEED_MAX, 10.0, Settings.pad_speed,
			func(v: float) -> String: return "%d°" % roundi(v),
			func(v: float) -> void:
				Settings.pad_speed = v
				changed.call(),
			"右搖桿推到底時每秒轉幾度（推到底一陣子會再加快，方便轉身）")
	var pad_checks := HBoxContainer.new()
	pad_checks.add_theme_constant_override("separation", 18)
	box.add_child(pad_checks)
	_check(pad_checks, "手把上下反轉", Settings.pad_invert_y, func(on: bool) -> void:
		Settings.pad_invert_y = on
		changed.call())
	_check(pad_checks, "瞄準輔助", Settings.aim_assist, func(on: bool) -> void:
		Settings.aim_assist = on
		changed.call())
	pad_checks.get_child(-1).tooltip_text = "手把的準星在敵人身上時轉速變慢（不會自動瞄準）"

	var kb := Button.new()
	kb.text = "按鍵設定…"
	kb.custom_minimum_size = Vector2(0, 36)
	kb.pressed.connect(func() -> void:
		var panel := KeybindPanel.new()
		box.get_tree().root.add_child(panel))
	box.add_child(kb)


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
	var c := CheckBox.new()
	c.text = label
	c.button_pressed = on
	c.toggled.connect(cb)
	row.add_child(c)
