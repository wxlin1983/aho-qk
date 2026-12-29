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
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.11, 0.14, 0.96)
	sb.set_content_margin_all(24)
	_panel.add_theme_stylebox_override("panel", sb)
	center.add_child(_panel)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(440, 0)
	v.add_theme_constant_override("separation", 10)
	_panel.add_child(v)
	_build(v)
	Input.joy_connection_changed.connect(_on_pad_changed)


## Preserve the confirmation state while rebuilding translated controls.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _shown_lang != "" and _shown_lang != Lang.current:
		_rebuild.call_deferred()


func _rebuild() -> void:
	if not is_inside_tree() or _shown_lang == Lang.current:
		return
	var confirming := _confirming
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
	elif visible:
		(box.find_child("Language", true, false) as Control).grab_focus()


func _build(v: VBoxContainer) -> void:
	_shown_lang = Lang.current
	_settings = v
	var title := Label.new()
	title.text = Lang.t("Paused") if player.online_game() == null else Lang.t("Menu (the match continues)")
	title.add_theme_font_size_override("font_size", 26)
	v.add_child(title)
	SettingsUI.build(v, func() -> void: player.apply_view_settings())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	var back := Button.new()
	back.text = Lang.t("Quit to main menu")
	back.custom_minimum_size = Vector2(0, 40)
	W.style_button(back, false)
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back.pressed.connect(_request_leave)
	row.add_child(back)
	var resume := W.primary_button(Lang.t("Resume"), close, Vector2(0, 40))
	resume.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(resume)
	_resume = resume
	_pad_hint = W.dim(Lang.t("D-pad: Select    Left/Right: Change    A: OK    B: Resume"))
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
func open() -> void:
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if player.online_game() == null:
		get_tree().paused = true
	if not Input.get_connected_joypads().is_empty():
		_resume.grab_focus()           # Gamepad D-pad/left stick selects, A activates, B/Start closes.


## Close and resume gameplay.
func close() -> void:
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
	if get_tree().get_first_node_in_group("keybind_panel"):
		return                         # Start must not resume play behind the open key panel.
	if visible and (event.is_action_pressed("ui_cancel")
			or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START
				and get_tree().paused)):           # Online play is unpaused; player._pad_tick handles Start toggling.
		get_viewport().set_input_as_handled()
		close()
