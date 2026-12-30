extends CanvasLayer
## Keyboard/mouse and gamepad rebinding panel with primary/secondary slots; click then press a new input.
##   Keyboard/mouse: Esc cancels, Backspace clears.
##   Gamepad: press a button/trigger; fixed Start cancels; X clears the focused slot outside capture.
##   Conflicting bindings swap; D-pad selects, A edits, B closes.

var initial_pad: Variant = null
var _pad := false                       # Whether the gamepad binding page is shown.
var _tab_keys: Button
var _tab_pad: Button
var _hint: Label
var _grid: GridContainer
var _scroll: ScrollContainer
var _panel: PanelContainer
var _reset: ConfirmationDialog
var _undo: Button
var _snapshots := {}
var _return_focus: Control
var _msg: Label
var _listen_action := ""
var _listen_slot := -1
var _buttons := {}                      # "action:slot" -> Button


func _ready() -> void:
	_return_focus = get_viewport().gui_get_focus_owner()
	layer = 50
	add_to_group("keybind_panel")          # player.gd leaves Start to this panel while it is open.
	process_mode = Node.PROCESS_MODE_ALWAYS
	Settings.ensure_input()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := PanelContainer.new()
	_panel = panel
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.11, 0.14, 0.98)
	sb.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)

	var title := Label.new()
	title.text = Lang.t("Key bindings")
	title.add_theme_font_size_override("font_size", 26)
	v.add_child(title)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	v.add_child(tabs)
	_tab_keys = _tab_button(Lang.t("Keyboard and mouse"), false)
	tabs.add_child(_tab_keys)
	_tab_pad = _tab_button(Lang.t("Controller"), true)
	_tab_pad.name = "TabPad"
	tabs.add_child(_tab_pad)
	_hint = Label.new()
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size = Vector2(620, 0)
	_hint.add_theme_font_size_override("font_size", 13)
	_hint.add_theme_color_override("font_color", Color(0.6, 0.63, 0.68))
	v.add_child(_hint)

	var scroll := ScrollContainer.new()
	_scroll = scroll
	scroll.custom_minimum_size = Vector2(620, 520)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	v.add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 6)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_grid)

	_msg = Label.new()
	_msg.add_theme_color_override("font_color", Color(1, 0.84, 0.42))
	_msg.custom_minimum_size = Vector2(620, 40)
	_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_msg)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 12)
	v.add_child(bottom)
	var reset := Button.new()
	reset.text = Lang.t("Restore all defaults")
	reset.pressed.connect(_request_reset)
	bottom.add_child(reset)
	_undo = Button.new()
	_undo.text = Lang.t("Undo last change")
	_undo.name = "UndoBinding"
	_undo.disabled = true
	_undo.pressed.connect(_undo_change)
	bottom.add_child(_undo)
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(fill)
	var done := Button.new()
	done.text = Lang.t("Done")
	done.custom_minimum_size = Vector2(120, 36)
	done.pressed.connect(queue_free)
	bottom.add_child(done)
	_reset = preload("res://ui/guarded_confirmation.gd").new()
	_reset.name = "ResetBindings"
	_reset.add_theme_stylebox_override("panel", preload("res://ui/menu_widgets.gd").panel_style(Color(0.1, 0.11, 0.14, 0.98), Color(0.6, 0.75, 1.0)))
	_reset.confirmed.connect(_confirm_reset)
	add_child(_reset)
	get_tree().root.size_changed.connect(_fit_height)
	get_tree().root.get_node("App").interface_changed.connect(_interface_changed)
	get_tree().get_first_node_in_group("pad_navigation").device_changed.connect(_interface_changed)
	_show_page(bool(initial_pad) if initial_pad != null else not Input.get_connected_joypads().is_empty())
	_fit_height()


func _tab_button(text: String, pad: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(120, 34)
	b.pressed.connect(func() -> void: _show_page(pad))
	return b


## Rebuild the binding grid when switching keyboard/mouse and gamepad pages.
func _show_page(pad: bool) -> void:
	var nav := get_tree().get_first_node_in_group("pad_navigation")
	if nav:
		nav.reset_navigation()
	_pad = pad
	_stop("")
	_tab_keys.button_pressed = not pad
	_tab_pad.button_pressed = pad
	_refresh_prompt()
	_undo.disabled = not _snapshots.has(_pad)
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	_buttons.clear()
	for text in [Lang.t("Action"), Lang.t("Primary"), Lang.t("Secondary")]:
		var heading := Label.new()
		heading.text = text
		_grid.add_child(heading)
	for a in _actions():
		var l := Label.new()
		l.text = Lang.t(a[1])
		l.custom_minimum_size = Vector2(180, 0)
		_grid.add_child(l)
		for slot in 2:
			var b := Button.new()
			b.name = "Slot_%s_%d" % [a[0], slot]
			b.custom_minimum_size = Vector2(200, 32)
			b.set_meta("binding_action", a[0])
			b.set_meta("binding_slot", slot)
			b.pressed.connect(_listen.bind(a[0], slot))
			_grid.add_child(b)
			_buttons["%s:%d" % [a[0], slot]] = b
	_refresh()
	if not Input.get_connected_joypads().is_empty():
		_buttons.values()[0].grab_focus.call_deferred()


func _actions() -> Array:
	return Settings.PAD_ACTIONS if _pad else Settings.ACTIONS


func _listen(action: String, slot: int) -> void:
	_listen_action = action
	_listen_slot = slot
	_refresh()
	_buttons["%s:%d" % [action, slot]].text = Lang.t("Press a controller button…") if _pad else Lang.t("Press a new key…")


func _input(event: InputEvent) -> void:
	if _reset.visible:
		return                    # The confirmation owns B/Esc; do not close the binding panel behind it.
	if not preload("res://ui/pad_nav.gd").accepts(self, event):
		get_viewport().set_input_as_handled()
		return
	if _listen_action == "":
		if _pad and event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_X:
			var focused := get_viewport().gui_get_focus_owner()
			if focused and _grid.is_ancestor_of(focused) and focused.has_meta("binding_action"):
				get_viewport().set_input_as_handled()
				var focused_action: String = focused.get_meta("binding_action")
				_remember()
				Settings.pad_unbind(focused_action, int(focused.get_meta("binding_slot")))
				_commit()
				_msg.text = Lang.t("Cleared the selected binding of \"%s\"") % Settings.pad_action_label(focused_action)
			return
		if (event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE) \
				or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B):
			get_viewport().set_input_as_handled()
			queue_free()
		return
	if _pad:
		_input_pad(event)
		return
	var code := ""
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_ESCAPE:
				_stop("")
				get_viewport().set_input_as_handled()
				return
			KEY_BACKSPACE, KEY_DELETE:
				_remember()
				Settings.unbind(_listen_action, _listen_slot)
				_stop("")
				_commit()
				get_viewport().set_input_as_handled()
				return
		code = Settings.encode(event)
	elif event is InputEventMouseButton and event.pressed:
		code = Settings.encode(event)
	if code == "":
		return
	get_viewport().set_input_as_handled()
	var action := _listen_action
	_remember()
	var swapped := Settings.bind(action, _listen_slot, code)
	_stop(action)
	_commit()
	if swapped != "":
		_msg.text = Lang.t("Updated \"%s\" and \"%s\". Undo restores both bindings.") % [_label_of(swapped), _label_of(action)]
	else:
		_msg.text = "%s → %s" % [_label_of(action), Settings.label_of(code)]


## Wait for a pad button/trigger; Start or Esc cancels, Backspace clears.
func _input_pad(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		if event.physical_keycode in [KEY_BACKSPACE, KEY_DELETE]:
			_remember()
			Settings.pad_unbind(_listen_action, _listen_slot)
			_stop("")
			_commit()
		elif event.physical_keycode == KEY_ESCAPE:
			_stop("")
			_refresh()
		return
	if event is InputEventMouseButton:
		get_viewport().set_input_as_handled()      # Ignore mouse rebinding on the pad page; cancel before selecting another slot.
		return
	var code := Settings.pad_encode(event)
	if code == "":
		if event is InputEventJoypadButton or event is InputEventJoypadMotion:
			get_viewport().set_input_as_handled()  # Consume releases/stick events to keep focus fixed while capturing.
		return
	get_viewport().set_input_as_handled()
	if code == Settings.PAD_FIXED:
		_stop("")
		_refresh()
		_msg.text = Lang.t("Cancelled")
		return
	var action := _listen_action
	_remember()
	var swapped := Settings.pad_bind(action, _listen_slot, code)
	_stop(action)
	_commit()
	_msg.text = (Lang.t("Updated \"%s\" and \"%s\". Undo restores both bindings.") % [Settings.pad_action_label(swapped), Settings.pad_action_label(action)]
			if swapped != "" else "%s → %s" % [Settings.pad_action_label(action), Settings.pad_label_of(code)])


func _stop(_action: String) -> void:
	_listen_action = ""
	_listen_slot = -1


func _commit() -> void:
	Settings.apply_bindings()
	Settings.save_all()
	_refresh()


func _refresh() -> void:
	for a in _actions():
		var list := Settings.pad_binding_of(a[0]) if _pad else Settings.binding_of(a[0])
		for slot in 2:
			var b: Button = _buttons["%s:%d" % [a[0], slot]]
			if slot >= list.size():
				b.text = "—"
			else:
				b.text = Settings.pad_label_of(list[slot]) if _pad else Settings.label_of(list[slot])


func _label_of(action: String) -> String:
	for a in Settings.ACTIONS:
		if a[0] == action:
			return Lang.t(a[1])
	return action


## Account for the smaller logical canvas in large-interface mode; the list alone scrolls.
func _fit_height() -> void:
	_scroll.custom_minimum_size.y = 0
	var overhead := _panel.get_combined_minimum_size().y
	_scroll.custom_minimum_size.y = clampf(get_viewport().get_visible_rect().size.y - 48.0 - overhead, 120.0, 480.0)


func _refresh_prompt() -> void:
	if not is_instance_valid(_hint):
		return
	_hint.text = (Settings.pad_hint(Lang.t("{accept}: Change · {delete}: Clear · {cancel}: Close · {menu}: Cancel capture · {previous}/{next}: Page"))
			if _pad else Lang.t("Click a slot, then press the new key or mouse button   ·   Esc: Cancel   ·   Backspace: Clear")) + " · " + Lang.t("A key already in use swaps with the other action")


## Keep one atomic snapshot per device page, including both sides of any automatic swap.
func _remember() -> void:
	_snapshots[_pad] = (Settings.pad_bindings if _pad else Settings.bindings).duplicate(true)
	_undo.disabled = false


func _undo_change() -> void:
	if not _snapshots.has(_pad):
		return
	if _pad:
		Settings.pad_bindings = _snapshots[_pad]
	else:
		Settings.bindings = _snapshots[_pad]
	_snapshots.erase(_pad)
	_undo.disabled = true
	_commit()
	_msg.text = Lang.t("Restored the bindings before the last change.")


func _request_reset() -> void:
	_reset.title = Lang.t("Restore controller bindings?") if _pad else Lang.t("Restore keyboard and mouse bindings?")
	_reset.dialog_text = Lang.t("Only this binding page will be reset. Other settings stay the same. You can undo this change.")
	_reset.ok_button_text = Lang.t("Restore all defaults")
	_reset.cancel_button_text = Lang.t("Cancel")
	_reset.popup_centered(Vector2i(540, 180))
	_reset.get_cancel_button().grab_focus.call_deferred()


func _confirm_reset() -> void:
	_remember()
	if _pad:
		Settings.reset_pad_bindings()
	else:
		Settings.reset_bindings()
	_commit()
	_msg.text = Lang.t("Controller bindings restored to defaults") if _pad else Lang.t("Key bindings restored to defaults")


func _exit_tree() -> void:
	if is_instance_valid(_return_focus) and _return_focus.is_visible_in_tree():
		_return_focus.grab_focus.call_deferred()


func _interface_changed() -> void:
	_refresh_prompt()
	_refresh()
	_fit_height()
	if _listen_action != "" and _buttons.has("%s:%d" % [_listen_action, _listen_slot]):
		_buttons["%s:%d" % [_listen_action, _listen_slot]].text = Lang.t("Press a controller button…") if _pad else Lang.t("Press a new key…")
