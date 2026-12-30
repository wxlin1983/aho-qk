extends RefCounted
## Shared look of the menu (menu.gd) and its page components (ui/room_list.gd): palette, labels, buttons and panel
## styles. Static functions only, so a page can build widgets without reaching into the menu.

const THUMB := "res://ui/thumbs/%s.png"
const C_DIM := Color(0.6, 0.63, 0.68)
const C_ACCENT := Color(0.6, 0.75, 1.0)
const C_PANEL := Color(0.17, 0.18, 0.22)
const C_SELECTED := Color(0.95, 0.7, 0.3)
const C_WARNING := Color(1, 0.6, 0.5)

static var _checks: Array[Texture2D] = []      # Icons of check_box(): empty, ticked.


static func section(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", C_ACCENT)
	return l


static func dim(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", C_DIM)
	return l


## World-building copy stays distinct from the shorter gameplay summary below it.
static func introduction(text: String) -> Label:
	var label := dim(text)
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", Color(0.84, 0.86, 0.9))
	label.add_theme_constant_override("line_spacing", 4)
	return label


static func title(text: String, selected: bool) -> Label:
	var t := Label.new()
	t.text = text + ("　✓" if selected else "")
	t.add_theme_font_size_override("font_size", 24)
	t.add_theme_color_override("font_color", C_SELECTED if selected else Color.WHITE)
	return t


## Give the leading labels of the rows in box one width: the widest text, so translations keep the columns straight.
## more: further containers whose rows belong to the same column.
static func align_labels(box: Container, more: Array = []) -> void:
	var labels: Array[Label] = []
	var width := 0.0
	for container: Container in [box] + more:
		for row in container.get_children():
			if row is HBoxContainer and row.get_child_count() > 1 and row.get_child(0) is Label:
				labels.append(row.get_child(0))
				width = maxf(width, row.get_child(0).get_combined_minimum_size().x)
	for label in labels:
		label.custom_minimum_size.x = width


static func spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


static func button(text: String, cb: Callable, size := Vector2(0, 40)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = size
	b.add_theme_stylebox_override("focus", panel_style(Color.TRANSPARENT, C_ACCENT))
	b.pressed.connect(cb)
	return b


static func primary_button(text: String, cb: Callable, size: Vector2) -> Button:
	var b := button(text, cb, size)
	b.add_theme_stylebox_override("normal", panel_style(C_ACCENT, Color.TRANSPARENT))
	b.add_theme_stylebox_override("hover", panel_style(C_ACCENT.lightened(0.2), Color.TRANSPARENT))
	b.add_theme_stylebox_override("pressed", panel_style(C_ACCENT.darkened(0.15), Color.TRANSPARENT))
	b.add_theme_stylebox_override("focus", panel_style(Color.TRANSPARENT, Color.WHITE))
	b.add_theme_stylebox_override("disabled", panel_style(C_PANEL, Color.TRANSPARENT))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, Color(0.08, 0.11, 0.17))
	b.add_theme_font_size_override("font_size", 20)
	return b


## Card and option buttons: panel colors, a gold edge when selected, an accent edge on hover and focus.
static func style_button(b: Button, selected: bool) -> void:
	b.set_meta("selected", selected)       # Focus the selected option after changing pages with a gamepad.
	var edge := C_SELECTED if selected else Color(0, 0, 0, 0)
	b.add_theme_stylebox_override("normal", panel_style(C_PANEL, edge))
	b.add_theme_stylebox_override("hover", panel_style(C_PANEL.lightened(0.08), C_SELECTED if selected else C_ACCENT))
	b.add_theme_stylebox_override("pressed", panel_style(C_PANEL.lightened(0.12), C_SELECTED))
	b.add_theme_stylebox_override("focus", panel_style(Color(0, 0, 0, 0), C_ACCENT))


static func panel_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(8)
	sb.set_border_width_all(3 if border.a > 0.0 else 0)
	sb.border_color = border
	sb.set_content_margin_all(10)
	return sb


## Let clicks fall through n and its children to the button underneath.
static func ignore_mouse(n: Node) -> void:
	if n is Control:
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in n.get_children():
		ignore_mouse(c)


## Keep the confirmed map legible even while another row is focused for preview.
static func mark_map(b: Button, selected: bool) -> void:
	b.text = str(b.get_meta("map_name")) + ("   " + Lang.t("Selected") if selected else "")
	style_button(b, selected)


## Large title/description button; selected characters get an orange border and check mark.
static func big_button(heading: String, desc: String, cb: Callable, selected := false) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(560, 76)
	style_button(b, selected)
	b.pressed.connect(cb)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 20
	box.offset_right = -20
	box.offset_top = 10
	box.offset_bottom = -10
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 2)
	b.add_child(box)
	box.add_child(title(heading, selected))
	box.add_child(dim(desc))
	ignore_mouse(box)
	# A Button ignores its children's size: grow with descriptions that wrap in some languages.
	var grow := func() -> void: b.custom_minimum_size.y = maxf(76.0, box.get_combined_minimum_size().y + 24.0)
	box.minimum_size_changed.connect(grow)
	return b


static func map_thumb(id: String, size: Vector2) -> TextureRect:
	var tr := TextureRect.new()
	tr.custom_minimum_size = size
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if ResourceLoader.exists(THUMB % id):
		tr.texture = load(THUMB % id)
	return tr


static func key_value(k: String, v: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var a := dim(k)
	a.autowrap_mode = TextServer.AUTOWRAP_OFF        # Its width sets the column; see align_labels.
	a.custom_minimum_size = Vector2(80, 0)
	row.add_child(a)
	var b := Label.new()
	b.text = v
	b.add_theme_font_size_override("font_size", 20)
	row.add_child(b)
	return row


## Check box whose empty square can be seen; Godot's own is as dark as our panels.
static func check_box(text: String, on: bool) -> CheckBox:
	if _checks.is_empty():
		for filled in [false, true]:
			var image := Image.create(22, 22, false, Image.FORMAT_RGBA8)
			image.fill(C_DIM)
			image.fill_rect(Rect2i(2, 2, 18, 18), Color(0.09, 0.1, 0.13))
			if filled:
				image.fill_rect(Rect2i(5, 5, 12, 12), C_ACCENT)
			_checks.append(ImageTexture.create_from_image(image))
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = on
	c.add_theme_icon_override("unchecked", _checks[0])
	c.add_theme_icon_override("checked", _checks[1])
	return c
