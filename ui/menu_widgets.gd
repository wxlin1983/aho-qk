extends RefCounted
## Shared look of the menu (menu.gd) and its page components (ui/room_list.gd): palette, labels, buttons and panel
## styles. Static functions only, so a page can build widgets without reaching into the menu.

const C_DIM := Color(0.6, 0.63, 0.68)
const C_ACCENT := Color(0.6, 0.75, 1.0)
const C_PANEL := Color(0.17, 0.18, 0.22)
const C_SELECTED := Color(0.95, 0.7, 0.3)
const C_WARNING := Color(1, 0.6, 0.5)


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


static func title(text: String, selected: bool) -> Label:
	var t := Label.new()
	t.text = text + ("　✓" if selected else "")
	t.add_theme_font_size_override("font_size", 24)
	t.add_theme_color_override("font_color", C_SELECTED if selected else Color.WHITE)
	return t


## Give the leading labels of the rows in box one width: the widest text, so translations keep the columns straight.
static func align_labels(box: Container) -> void:
	var labels: Array[Label] = []
	var width := 0.0
	for row in box.get_children():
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
