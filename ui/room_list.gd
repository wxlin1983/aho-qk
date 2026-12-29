extends VBoxContainer
## Join page of the menu (menu.gd): rooms found on the LAN, kept current as LanDiscovery reports changes, and a
## manual IP / port form. The menu owns the listener (it stays alive while the optional character page is open)
## and the saved values; this page only reports what the player asked for through its signals.

const W := preload("res://ui/menu_widgets.gd")
const MatchFlow := preload("res://net/match_flow.gd")

signal join_requested(ip: String, port: int)
signal identity_requested                # "Change name and character".
signal problem(message: String)          # Input the menu should show in its status line.

var list: VBoxContainer                  # One button per room.

var _values: Dictionary                  # The menu's saved values: name, character, ip, port.
var _discovery: LanDiscovery
var _hint: Label


## Build the page; values is the menu's dictionary (ip and port edits write into it).
func setup(values: Dictionary, discovery: LanDiscovery) -> void:
	_values = values
	_discovery = discovery
	name = "RoomList"
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 14)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	head.add_child(W.section(Lang.t("Rooms on the LAN")))
	_hint = W.dim("")
	_hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_hint)
	head.add_child(W.section("%s　·　%s" % [values.name, CharacterModel.name_of(values.character)]))
	var change := W.button(Lang.t("Change name and character"), func() -> void: identity_requested.emit(), Vector2(166, 42))
	change.name = "ChangeCharacter"
	head.add_child(change)
	add_child(head)
	var bg := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.25)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(10)
	bg.add_theme_stylebox_override("panel", sb)
	bg.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(bg)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	bg.add_child(scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	add_child(W.section(Lang.t("Join by address")))
	add_child(_address_row())
	_discovery.servers_changed.connect(refresh)
	refresh()


## Manual address: IP and port fields write into the saved values; submitting checks them before joining.
func _address_row() -> HBoxContainer:
	var addr := HBoxContainer.new()
	addr.add_theme_constant_override("separation", 12)
	addr.add_child(W.title("IP", false))
	var ip := LineEdit.new()
	ip.name = "Ip"
	ip.text = _values.ip
	ip.placeholder_text = Lang.t("Server IP")
	ip.text_changed.connect(func(value: String) -> void: _values.ip = value)
	ip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	addr.add_child(ip)
	addr.add_child(W.title("Port", false))
	var port := LineEdit.new()
	port.name = "Port"
	port.set_meta("numeric_entry", true)
	port.max_length = 5
	port.text = _values.port
	port.text_changed.connect(func(value: String) -> void: _values.port = value)
	port.custom_minimum_size = Vector2(100, 0)
	addr.add_child(port)
	var submit := func(_value := "") -> void:
		var address := ip.text.strip_edges()
		var number := port.text.strip_edges()
		if address.is_empty():
			problem.emit(Lang.t("Enter the server IP"))
			ip.grab_focus()
		elif not number.is_valid_int() or int(number) < 1 or int(number) > 65535:
			problem.emit(Lang.t("The port must be a whole number from 1 to 65535"))
			port.grab_focus()
		else:
			join_requested.emit(address, int(number))
	ip.text_submitted.connect(submit)
	port.text_submitted.connect(submit)
	addr.add_child(W.primary_button(Lang.t("Join"), submit, Vector2(120, 44)))
	return addr


## Redraw the rooms, disable full ones, and keep focus on the room that had it.
func refresh() -> void:
	var focused := ""
	for c in list.get_children():
		if c.has_focus():
			focused = c.get_meta("address", "")
		list.remove_child(c)
		c.queue_free()
	if _discovery.error != "":
		_hint.text = ""
		list.add_child(W.dim(_discovery.error))
		return
	var rooms := _discovery.sorted()
	_hint.text = Lang.t("Searching…") if rooms.is_empty() else Lang.t("Found: %d") % rooms.size()
	if rooms.is_empty():
		list.add_child(W.dim(Lang.t("None found yet. A new room shows up within 1 second.")))
		return
	for e in rooms:
		var b := Button.new()
		var full: bool = e.players >= e.max
		var bots: int = e.get("bots", 0)
		var address := "%s:%d" % [e.ip, e.port]
		b.set_meta("address", address)
		b.text = "%s　　%s　　%s%s · %s · %s　　%s" % [e.name, MapList.name_of(e.map), Lang.t("%d/%d players") % [e.players, e.max],
				" + %d Bot" % bots if bots > 0 else "", MatchFlow.format_rules(e.fraglimit, e.timelimit, e.cpm, e.get("mode", "ffa"), e.get("friendly_fire", false)),
				MatchFlow.phase_text(e.phase), address]
		if full:
			b.text = Lang.t("Full") + "　" + b.text
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.custom_minimum_size = Vector2(0, 44)
		b.disabled = full
		b.tooltip_text = b.text
		b.pressed.connect(func() -> void: join_requested.emit(e.ip, e.port))
		list.add_child(b)
		if not full and address == focused:
			# Wait until the row has its real position before follow_focus scrolls to it.
			b.grab_focus.call_deferred()
