extends CanvasLayer
## Keep connection progress and cancellation visible until the local player is ready.

const W := preload("res://ui/menu_widgets.gd")
var game: Node
var address := ""
var _status: Label
var cancel_button: Button


func _ready() -> void:
	layer = 35
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.06, 0.07, 0.09)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", W.panel_style(W.C_PANEL, W.C_ACCENT))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 440
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)
	box.add_child(W.title(Lang.t("Join a room"), false))
	var destination := W.dim(address)
	destination.custom_minimum_size.x = 440
	box.add_child(destination)
	_status = W.section(Lang.t("Connecting..."))
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = 440
	box.add_child(_status)
	box.add_child(W.dim(Lang.t("Waiting for the server. Cancel to return to the room list.")))
	cancel_button = W.button(Lang.t("Cancel connection"), _cancel)
	box.add_child(cancel_button)
	game.status_changed.connect(_show_status)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	cancel_button.grab_focus()


func _show_status(message: String) -> void:
	_status.text = message


func _process(_delta: float) -> void:
	if game.get_local_player() != null:
		queue_free()


func _cancel() -> void:
	game.cancel_join()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_cancel()
