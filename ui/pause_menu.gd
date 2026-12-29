extends CanvasLayer
## Esc settings panel: sensitivity, FOV, volume, bindings, and return to menu.
## Pause the tree offline; online only block the local player's movement and firing.

const W := preload("res://ui/menu_widgets.gd")

var player: Node
var _panel: Control
var _resume: Button
var _pad_hint: Label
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


## Rebuild in place when the settings rows change the language.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _shown_lang != "" and _shown_lang != Lang.current:
		_rebuild.call_deferred()


func _rebuild() -> void:
	var box: VBoxContainer = _panel.get_child(0)
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	_build(box)
	if visible:
		(box.find_child("Language", true, false) as Control).grab_focus()


func _build(v: VBoxContainer) -> void:
	_shown_lang = Lang.current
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
	back.pressed.connect(func() -> void:
		close()
		player.call("_leave_game"))
	row.add_child(back)
	var resume := Button.new()
	resume.text = Lang.t("Resume")
	W.style_button(resume, false)
	resume.custom_minimum_size = Vector2(0, 40)
	resume.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	resume.pressed.connect(close)
	row.add_child(resume)
	_resume = resume
	_pad_hint = W.dim(Lang.t("D-pad: Select    A: OK    B: Resume"))
	_pad_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_pad_hint)
	_on_pad_changed(0, false)



func _on_pad_changed(_device: int, connected: bool) -> void:
	_pad_hint.visible = not Input.get_connected_joypads().is_empty()
	if visible and connected and get_viewport().gui_get_focus_owner() == null:
		_resume.grab_focus()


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
