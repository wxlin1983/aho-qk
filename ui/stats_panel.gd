extends VBoxContainer
## Personal stats under the scoreboard (ui/scoreboard.gd): cards for the four most-used weapons (accuracy, kills,
## hits/shots) and one line of items picked up. Four cards and the item line fit both the wide and the two-column
## split-screen layouts. Cards are reused like the scoreboard cells.

var weapons: GridContainer
var items: Label

var _cards := []                 # Reused weapon cards: [panel, title, big, small, shown spec].
var _cards_used := 0


## Plain label with a font size and color, as the scoreboard uses.
static func label(text: String, col: Color, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func setup(split: bool) -> void:
	add_theme_constant_override("separation", 10)
	add_child(HSeparator.new())
	weapons = GridContainer.new()
	weapons.columns = 2 if split else 4
	weapons.add_theme_constant_override("h_separation", 12)
	weapons.add_theme_constant_override("v_separation", 8)
	add_child(weapons)
	items = Label.new()
	items.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	items.add_theme_color_override("font_color", Color(0.79, 0.81, 0.85))
	add_child(items)


## Fill from player me's weapon stats and items_taken; hide what is empty.
func refresh(me: Node) -> void:
	_cards_used = 0
	var w: Node = me.get_node("Weapons")
	var used := []
	for d in WeaponDefs.LIST:
		if d.id != "gauntlet" and w.stats.has(d.id) and w.stats[d.id].shots > 0:
			used.append(d)
	used.sort_custom(func(a, b): return w.stats[a.id].shots > w.stats[b.id].shots)
	for d in used.slice(0, 4):
		var st: Dictionary = w.stats[d.id]
		_card(Lang.t(d.name), d.color, "%d%%" % roundi(100.0 * st.hits / st.shots),
				Lang.t("Kills %d · Hits %d/%d") % [st.kills, st.hits, st.shots])
	_hide_unused()
	weapons.visible = not used.is_empty()
	items.visible = not me.items_taken.is_empty()
	visible = weapons.visible or items.visible
	if items.visible:
		var keys: Array = me.items_taken.keys()
		keys.sort_custom(func(a, b): return me.items_taken[a] > me.items_taken[b])
		var parts := []
		for k in keys.slice(0, 3):
			parts.append("%s ×%d" % [ItemDefs.display_name(ItemDefs.find(k)), me.items_taken[k]])
		var total := 0
		for n in me.items_taken.values():
			total += n
		items.text = "%s　　%s" % [Lang.t("Items picked up: %d") % total, " · ".join(parts)]


## Hide the panel (split screen during play, or no local player).
func clear() -> void:
	_cards_used = 0
	_hide_unused()
	visible = false


func _hide_unused() -> void:
	for i in range(_cards_used, _cards.size()):
		_cards[i][0].visible = false


## Next weapon card, reused across redraws.
func _card(title: String, col: Color, big: String, small: String) -> void:
	var i := _cards_used
	_cards_used += 1
	if i == _cards.size():
		_cards.append(_new_card())
	var c: Array = _cards[i]
	c[0].visible = true
	var spec := [title, col, big, small]
	if c[4] == spec:
		return
	c[4] = spec
	c[1].text = title
	c[1].add_theme_color_override("font_color", col)
	c[2].text = big
	c[3].text = small


func _new_card() -> Array:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.05)
	sb.set_content_margin_all(10)
	sb.set_corner_radius_all(8)
	p.add_theme_stylebox_override("panel", sb)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	weapons.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	p.add_child(v)
	var row := HBoxContainer.new()
	v.add_child(row)
	var weapon := label("", Color.WHITE, 17)
	weapon.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(weapon)
	var accuracy := label("", Color.WHITE, 20)
	row.add_child(accuracy)
	var details := label("", Color(0.75, 0.78, 0.83), 14)
	details.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(details)
	return [p, weapon, accuracy, details, []]
