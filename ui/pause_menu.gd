extends CanvasLayer
## Esc settings panel: sensitivity, FOV, volume, bindings, and return to menu.
## Pause the tree offline; online only block the local player's movement and firing.

const W := preload("res://ui/menu_widgets.gd")

var player: Node
var _panel: Control
var _resume: Button
var _pad_hint: Label
var _settings: VBoxContainer
var _confirmation: VBoxContainer
var _leave_message: Label
var _keep_playing: Button
var _confirming := false
var _shown_lang := ""
var _opener: Node
var _help_panel: VBoxContainer
var _scope: Label


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP     # Consume clicks outside the panel to avoid firing or capturing the mouse.
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", W.dialog_style())
	center.add_child(_panel)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(440, 0)
	v.add_theme_constant_override("separation", 10)
	_panel.add_child(v)
	_build(v)
	Input.joy_connection_changed.connect(_on_pad_changed)
	get_tree().root.get_node("App").interface_changed.connect(_update_prompt)
	get_tree().get_first_node_in_group("pad_navigation").device_changed.connect(_update_prompt)


## Preserve the confirmation state while rebuilding translated controls.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _shown_lang != "" and _shown_lang != Lang.current:
		_rebuild.call_deferred()


func _rebuild() -> void:
	if not is_inside_tree() or _shown_lang == Lang.current:
		return
	var confirming := _confirming
	var helping := is_instance_valid(_help_panel) and _help_panel.visible
	var focused := get_viewport().gui_get_focus_owner()
	var kept := str(focused.name) if focused and _panel.is_ancestor_of(focused) else ""
	_help_panel = null
	for child in _panel.get_children():
		_panel.remove_child(child)
		child.queue_free()
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(440, 0)
	box.add_theme_constant_override("separation", 10)
	_panel.add_child(box)
	_build(box)
	if confirming:
		_request_leave()
	elif helping:
		_show_help()
	elif visible:
		# Stay on the language row: the next press left or right must pick another language, not another category.
		var target := box.find_child(kept, true, false) as Control if kept != "" else null
		(target if target else box.find_child("SettingsCategory", true, false) as Control).grab_focus()


func _build(v: VBoxContainer) -> void:
	_shown_lang = Lang.current
	_settings = v
	v.add_child(W.title(Lang.t("Paused") if player.online_game() == null else Lang.t("Menu (the match continues)"), false))
	_scope = W.dim("")
	_scope.custom_minimum_size.x = 440
	v.add_child(_scope)
	_update_scope()
	SettingsUI.build(v, _apply_settings)
	var help := W.button(Lang.t("Controls help"), _show_help)
	help.name = "ControlsHelp"
	v.add_child(help)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	var back := W.button(Lang.t("Quit to main menu"), _request_leave)
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(back)
	var resume := W.primary_button(Lang.t("Resume"), close, Vector2(0, 40))
	resume.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(resume)
	_resume = resume
	_pad_hint = W.dim(Settings.pad_hint(Lang.t("D-pad: Select    Left/Right: Change    {accept}: OK    {cancel}: Resume")))
	_pad_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_pad_hint)
	_confirmation = VBoxContainer.new()
	_confirmation.custom_minimum_size.x = 440
	_confirmation.add_theme_constant_override("separation", 16)
	_confirmation.visible = false
	_panel.add_child(_confirmation)
	_confirmation.add_child(W.title(Lang.t("Leave the match?"), false))
	_leave_message = W.dim("")
	_leave_message.custom_minimum_size.x = 440
	_confirmation.add_child(_leave_message)
	_keep_playing = W.button(Lang.t("Cancel, stay in game"), _cancel_leave)
	_keep_playing.name = "CancelLeave"
	_confirmation.add_child(_keep_playing)
	var leave_button := W.button(Lang.t("Confirm leave"), _confirm_leave)
	leave_button.name = "ConfirmLeave"
	_confirmation.add_child(leave_button)
	_on_pad_changed(0, false)


## Describe the actual transport scope before ending a shared local session or a hosted room.
func _request_leave() -> void:
	var game: Node = player.online_game()
	var message := Lang.t("End this practice session and return to the main menu. Settings will be kept.")
	if game:
		if game.multiplayer.is_server():
			message = Lang.t("You are the host. Leaving closes the room and disconnects all players.")
		elif game.split:
			message = Lang.t("Both 1P and 2P on this computer will leave. Other players keep playing.")
		else:
			message = Lang.t("You will leave the room. Other players keep playing.")
	_leave_message.text = message
	_confirming = true
	_settings.visible = false
	_confirmation.visible = true
	_keep_playing.grab_focus()


func _cancel_leave() -> void:
	_confirming = false
	_confirmation.visible = false
	_settings.visible = true
	_resume.grab_focus()


func _confirm_leave() -> void:
	_cancel_leave()
	close()
	player.call("_leave_game")



func _on_pad_changed(_device: int, connected: bool) -> void:
	_pad_hint.visible = not Input.get_connected_joypads().is_empty()
	if visible and connected and get_viewport().gui_get_focus_owner() == null:
		(_keep_playing if _confirming else _resume).grab_focus()


## Open, release the mouse, and pause offline play.
func open(opener: Node = null) -> void:
	_opener = opener if opener else player
	var nav := get_tree().get_first_node_in_group("pad_navigation")
	if nav:
		var device: int = _opener.pad.device if _opener.pad else -1
		if device < 0:
			for connected in Input.get_connected_joypads():
				if Input.is_joy_button_pressed(connected, JOY_BUTTON_START):
					device = connected
					break
		nav.claim(device)
	_update_scope()
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if player.online_game() == null:
		get_tree().paused = true
	_resume.grab_focus()           # Gamepad D-pad/left stick selects, A activates, B/Start closes.


## Close and resume gameplay.
func close() -> void:
	if is_instance_valid(_help_panel) and _help_panel.visible:
		_close_help()
		return
	if _confirming:
		_cancel_leave()
		return
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Whether the panel is open and blocking player input.
func is_open() -> bool:
	return visible


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if not preload("res://ui/pad_nav.gd").accepts(self, event):
		get_viewport().set_input_as_handled()
		return
	if get_tree().get_first_node_in_group("keybind_panel"):
		return                         # Start must not resume play behind the open key panel.
	if visible and (event.is_action_pressed("ui_cancel")
			or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START
				and get_tree().paused)):           # Online play is unpaused; player._pad_tick handles Start toggling.
		get_viewport().set_input_as_handled()
		if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START:
			var nav := get_tree().get_first_node_in_group("pad_navigation")
			if nav:
				nav.consume_start(event.device)
		close()


func _update_scope() -> void:
	_scope.text = Lang.t("Settings apply to both local players.") if get_tree().get_nodes_in_group("local_player").size() > 1 \
			else Lang.t("Settings apply to this player.")


## Display settings are global; keep all local cameras consistent, including split-screen 2P.
func _apply_settings() -> void:
	for local in get_tree().get_nodes_in_group("local_player"):
		local.camera.fov = Settings.vertical_fov()
	Settings.apply_display()


## A controller-reachable help page for the player who opened the shared menu.
func _show_help() -> void:
	var nav := get_tree().get_first_node_in_group("pad_navigation")
	if nav:
		for local in get_tree().get_nodes_in_group("local_player"):
			if local.pad and local.pad.device >= 0 and local.pad.device == nav.menu_device:
				_opener = local
	_settings.hide()
	_help_panel = VBoxContainer.new()
	_help_panel.custom_minimum_size.x = 440
	_help_panel.add_theme_constant_override("separation", 10)
	_panel.add_child(_help_panel)
	_help_panel.add_child(W.title(Lang.t("Controls help"), false))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(440, 330)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	_help_panel.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	for entry in preload("res://core/pad_input.gd").help(_opener.pad.device if _opener and _opener.pad else -1):
		var row := Label.new()
		row.text = "%s  ·  %s" % [entry[0], entry[1]]
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.custom_minimum_size = Vector2(440, 30)
		row.focus_mode = Control.FOCUS_ALL
		row.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		for state: Array in [["normal", Color.TRANSPARENT], ["focus", W.C_ACCENT]]:
			var style := W.panel_style(Color.TRANSPARENT, state[1])
			style.content_margin_top = 2
			style.content_margin_bottom = 2
			row.add_theme_stylebox_override(state[0], style)
		rows.add_child(row)
	if _opener and _opener.online_game() == null:
		var hop := W.check_box(Lang.t("Auto-hop"), _opener.auto_bhop)
		hop.toggled.connect(func(on: bool) -> void: _opener.auto_bhop = on)
		rows.add_child(hop)
		var damage := W.check_box(Lang.t("Self-damage (practice)"), _opener.self_damage)
		damage.toggled.connect(func(on: bool) -> void: _opener.self_damage = on)
		rows.add_child(damage)
		rows.add_child(W.button(Lang.t("Trainer display"), func() -> void:
			_opener.strafe_hud.cycle_mode()
			_opener._toast([Lang.t("Trainer: full"), Lang.t("Trainer: angle bar only"), Lang.t("Trainer: off")][_opener.strafe_hud.mode])))
		rows.add_child(W.button(Lang.t("Respawn (practice)"), func() -> void:
			_opener.respawn()
			_close_help()
			close()))
	var back := W.button(Lang.t("Back"), _close_help)
	_help_panel.add_child(back)
	rows.get_child(0).grab_focus()


func _close_help() -> void:
	_panel.remove_child(_help_panel)
	_help_panel.queue_free()
	_help_panel = null
	_settings.show()
	(_settings.find_child("ControlsHelp", true, false) as Control).grab_focus()


func _update_prompt() -> void:
	_pad_hint.text = Settings.pad_hint(Lang.t("D-pad: Select    Left/Right: Change    {accept}: OK    {cancel}: Resume"))
