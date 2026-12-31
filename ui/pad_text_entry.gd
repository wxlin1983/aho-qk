extends PopupPanel
## Button-driven text entry for a focused menu field. Cancel leaves the field untouched.

const W := preload("res://ui/menu_widgets.gd")

var _field: LineEdit
var _entry: LineEdit
var _first: Button
var _numeric := false

func _init(field: LineEdit) -> void:
	_field = field
	_numeric = bool(field.get_meta("numeric_entry", false))
	name = "PadTextEntry"
	title = Lang.t("Enter text")
	transparent = true
	transparent_bg = true

func open() -> void:
	add_theme_stylebox_override("panel", W.dialog_style())
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 16
	box.offset_right = -16
	box.offset_top = 16
	box.offset_bottom = -16
	_entry = LineEdit.new()
	_entry.text = _field.text
	_entry.max_length = _field.max_length
	_entry.focus_mode = Control.FOCUS_NONE
	_entry.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_entry.caret_blink = false
	_entry.custom_minimum_size.y = 44
	W.style_field(_entry)
	box.add_child(_entry)
	var grid := GridContainer.new()
	grid.columns = 3 if _numeric else 10
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	box.add_child(grid)
	for character in ("1234567890" if _numeric else "1234567890abcdefghijklmnopqrstuvwxyz.:-_ "):
		var key := Button.new()
		key.text = Lang.t("Space") if character == " " else character
		key.custom_minimum_size = Vector2(56, 42)
		key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		key.add_theme_font_size_override("font_size", 22)
		W.style_button(key, false)
		grid.add_child(key)
		key.pressed.connect(_append.bind(character))
		if _first == null:
			_first = key
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	box.add_child(actions)
	for action in [
		[Lang.t("Delete"), _delete],
		[Lang.t("Clear"), func() -> void: _entry.clear()],
		[Lang.t("Cancel"), hide],
		[Lang.t("Done"), _apply],
	]:
		var size := Vector2(0, 46)
		var button := W.primary_button(action[0], action[1], size) if action[1] == _apply else W.button(action[0], action[1], size)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		actions.add_child(button)
	popup_hide.connect(_restore_focus)
	var hint := W.dim(Settings.pad_hint(Lang.t("{delete}: Delete    {clear}: Clear    {menu}: Done    {cancel}: Cancel")))
	hint.custom_minimum_size.x = 330 if _numeric else 610
	box.add_child(hint)
	popup_centered(Vector2i(390, 440) if _numeric else Vector2i(650, 420))
	_first.grab_focus.call_deferred()

func _delete() -> void:
	_entry.text = _entry.text.left(maxi(0, _entry.text.length() - 1))


func _input(event: InputEvent) -> void:
	if not preload("res://ui/pad_nav.gd").accepts(self, event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_X: _delete()
			JOY_BUTTON_Y: _entry.clear()
			JOY_BUTTON_START: _apply()
			_: return
		get_viewport().set_input_as_handled()


func _append(character: String) -> void:
	if _entry.max_length == 0 or _entry.text.length() < _entry.max_length:
		_entry.text += character

func _apply() -> void:
	if is_instance_valid(_field):
		_field.text = _entry.text
		_field.text_changed.emit(_field.text)
	hide()

func _restore_focus() -> void:
	if is_instance_valid(_field):
		_field.grab_focus.call_deferred()
	queue_free()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		hide()
