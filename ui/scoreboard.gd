extends VBoxContainer
## Tab scoreboard for ui/net_hud.gd: heading (phase, map, player count, rules), the ranked table, and the personal
## weapon and item stats below it (ui/stats_panel.gd). Split screen keeps four columns and shows the stats only at
## intermission. Labels and cards are reused and touched only when their content changes: rebuilding the table
## every frame cost about 7 ms, so holding the scoreboard key dropped the game below 120 fps.

const W := preload("res://ui/menu_widgets.gd")
const NetBody := preload("res://net/net_body.gd")
const StatsPanel := preload("res://ui/stats_panel.gd")

var game: Node
var panel: PanelContainer
var head: Label
var rules: Label
var table: GridContainer
var stats: VBoxContainer         # stats_panel.gd

var _scroll: ScrollContainer
var _body: VBoxContainer
var _scroll_hint: Label
var _height_spec := []
var _scroll_position := 0.0
var _scores: Array               # The score array last drawn; NetGame replaces it on each broadcast.
var _phase := -1
var _cells: Array[Label] = []
var _cell_specs := []            # What each label in _cells currently shows.
var _cells_used := 0


## Language can change from the pause menu while the results remain visible behind it.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_instance_valid(_scroll_hint):
		_scroll_hint.text = Lang.t("Left stick or movement keys: scroll results")
		_phase = -1
		_height_spec = []


## The outer container follows the viewport. The panel can shrink again when stats disappear.
func setup(g: Node) -> void:
	game = g
	if game.split:
		set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		offset_left = 24
		offset_right = -24
	else:
		set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		offset_left = -520
		offset_right = 520
	offset_top = 90
	panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.055, 0.07, 0.9)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(20 if game.split else 28)
	sb.content_margin_left = 24 if game.split else 36
	sb.content_margin_right = sb.content_margin_left
	panel.add_theme_stylebox_override("panel", sb)
	panel.visible = false
	add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	var v := VBoxContainer.new()
	_body = v
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 12 if game.split else 18)
	_scroll.add_child(v)
	_scroll_hint = StatsPanel.label(Lang.t("Left stick or movement keys: scroll results"), Color(0.75, 0.78, 0.83), 14)
	_scroll_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_scroll_hint.visible = false
	column.add_child(_scroll_hint)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 12)
	v.add_child(heading)
	head = StatsPanel.label("", Color.WHITE, 24 if game.split else 28)
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	heading.add_child(head)
	rules = StatsPanel.label("", Color(0.75, 0.78, 0.83), 16)
	heading.add_child(rules)
	table = GridContainer.new()
	table.columns = 4 if game.split else 7
	table.add_theme_constant_override("h_separation", 28)
	table.add_theme_constant_override("v_separation", 6 if game.split else 10)
	v.add_child(table)
	stats = StatsPanel.new()
	stats.setup(game.split)
	v.add_child(stats)


## Show or hide the board; redraw only when it opens, the phase changes, or a new score array arrived.
func show_board(shown: bool, my_id: int, me: Node) -> void:
	if shown and (not panel.visible or _phase != game.phase or not is_same(_scores, game.scores)):
		_update(my_id, me)
	panel.visible = shown
	if shown:
		_fit_height()


## Bound long results to the logical viewport without shrinking the chosen text size.
func _fit_height() -> void:
	var needed := _body.get_combined_minimum_size().y
	var available := maxf(100.0, get_viewport_rect().size.y - offset_top - 24.0 - panel.get_theme_stylebox("panel").get_minimum_size().y)
	var hint: bool = game.phase == game.Phase.INTERMISSION and needed > available
	_scroll_hint.visible = hint
	# Wrapping settles after the container receives its width; include it in the cache key.
	var hint_height := _scroll_hint.get_combined_minimum_size().y if hint else 0.0
	var spec := [needed, available, hint, hint_height]
	if spec == _height_spec:
		return
	_height_spec = spec
	if hint:
		available = maxf(80.0, available - hint_height - 8.0)
	_scroll.custom_minimum_size.y = minf(needed, available)


## Each seat scrolls only its own results with the same movement input used in gameplay.
func scroll_results(delta: float, direction: float) -> void:
	if is_zero_approx(direction):
		_scroll_position = _scroll.scroll_vertical
		return
	var bar := _scroll.get_v_scroll_bar()
	_scroll_position = clampf(_scroll_position + direction * delta * 420.0, 0.0, maxf(0.0, bar.max_value - bar.page))
	_scroll.scroll_vertical = roundi(_scroll_position)


## Keep the name column flexible so that deaths, scores and ping stay aligned for long names.
func _update(my_id: int, me: Node) -> void:
	if _phase != game.phase:
		_scroll_position = 0.0
		_scroll.scroll_vertical = 0
	_phase = game.phase
	_scores = game.scores
	var ending: bool = game.phase == game.Phase.INTERMISSION
	offset_top = 132 if ending else 90
	var title := Lang.t("Team deathmatch") if game.is_team_match() else Lang.t("Deathmatch")
	if ending:
		title = Lang.t("Final scores")
	elif game.phase in [game.Phase.WARMUP, game.Phase.COUNTDOWN]:
		title = Lang.t("Warmup")
	head.text = "%s　　%s · %s" % [title, MapList.name_of(game.map_id),
			Lang.n("%d player", "%d players", _scores.size()) % _scores.size()]
	rules.text = game.rules_text()
	if game.is_team_match():
		head.text = "%s %d : %d %s" % [game.Teams.label(0), game.match_flow.team_scores[0], game.match_flow.team_scores[1], game.Teams.label(1)]
	rules.visible = (not game.split or ending) and not (game.split and game.is_team_match())
	_cells_used = 0
	var header := [Lang.t("Rank"), Lang.t("Player"), Lang.t("Kills"), Lang.t("Deaths")]
	if not game.split:
		header.append_array(["K/D", Lang.t("Accuracy"), "ping"])
	for i in header.size():
		_cell(header[i], W.C_DIM, 14, i > 1)
	if game.is_team_match():
		var totals: Array = game.match_flow.team_scores
		for team: int in ([0, 1] if totals[0] >= totals[1] else [1, 0]):        # The leading team comes first.
			_team_row(team, totals[team], header.size())
			_rows(_scores.filter(func(e: Dictionary) -> bool: return int(e.get("team", -1)) == team), my_id)
	else:
		_rows(_scores, my_id)
	for i in range(_cells_used, _cells.size()):      # Rows of players who left.
		_cells[i].visible = false
	if (not game.split or ending) and me != null and me.has_node("Weapons"):
		stats.refresh(me)
	else:
		stats.clear()


## Name and points of a team above its players.
func _team_row(team: int, points: int, columns: int) -> void:
	var col: Color = NetBody.COLORS[team].lightened(0.3)
	for i in columns:
		_cell(game.Teams.label(team) if i == 1 else str(points) if i == 2 else "", col, 24, i > 1, true)


## One row per player, ranked within the list.
func _rows(entries: Array, my_id: int) -> void:
	for i in entries.size():
		var e: Dictionary = entries[i]
		var col: Color = NetBody.COLORS[int(e.color) % 8].lightened(0.3)
		var mine: bool = e.id == my_id
		var white := Color(1, 1, 1) if mine else Color(0.88, 0.9, 0.93)
		_cell(str(i + 1) + ("  " + Lang.t("You") if mine else ""), W.C_HIGHLIGHT if mine else white, 20, false, mine)
		_cell("● " + str(e.name) + (Lang.t(" (dead)") if e.dead else ""), col, 20, false, mine)
		_cell(str(e.frags), white, 20, true, mine)
		_cell(str(e.deaths), white, 20, true, mine)
		if not game.split:
			var kd := float(e.frags) / maxf(float(e.deaths), 1.0)
			_cell("%.2f" % kd, white, 20, true, mine)
			_cell("–" if int(e.get("acc", -1)) < 0 else "%d%%" % int(e.acc), white, 20, true, mine)
			_cell("BOT" if e.get("bot", false) else str(e.ping), white, 20, true, mine)


## Next scoreboard cell, reused across redraws.
func _cell(text: String, col: Color, size: int, right: bool, bold := false) -> void:
	var i := _cells_used
	_cells_used += 1
	if i == _cells.size():
		var added := Label.new()
		table.add_child(added)
		_cells.append(added)
		_cell_specs.append([])
	var l := _cells[i]
	l.visible = true
	var spec := [text, col, size, right, bold]
	var old: Array = _cell_specs[i]
	if spec == old:
		return
	_cell_specs[i] = spec
	l.text = text
	if not old.is_empty() and spec.slice(1) == old.slice(1):
		return
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT
	if text.begins_with("●"):
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.add_theme_constant_override("outline_size", 2 if bold else 0)
	l.add_theme_color_override("font_outline_color", col)
