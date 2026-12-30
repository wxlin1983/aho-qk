extends CanvasLayer
## Multiplayer HUD.
##   Upper left: kill feed using player colors.
##   Upper right: player/leader scores and rank.
##   Above center: kill confirmation and current rank.
##   Center: death overlay.
##   Tab: ranked scores. Split screen keeps four columns and moves personal stats to intermission.
##   Top center: clock/phase and rules; center: countdown, announcements, intermission.

const FEED_TIME := 5.0
const FEED_MAX := 5
const Scoreboard := preload("res://ui/scoreboard.gd")

var game: Node
## HUD owner ID; zero means 1P, split screen creates one per local human.
var me_id := 0
var _fire_was := true              # Require release before accepting fire to respawn.

var _feed: Array = []              # [label, remaining seconds], oldest first.
var _feed_box: VBoxContainer       # One label per line: a kill lays out only the new line, not the whole feed.
var _frag_name := ""
var _frag_time := 0.0
var _team_kill := false
var _frag_label: Label
var _frag_sub: Label
var _score_team := -1
var _score_box: HBoxContainer
var _my_score: Label
var _my_title: Label
var _lead_score: Label
var _lead_title: Label
var _rank_label: Label
var board: VBoxContainer          # ui/scoreboard.gd
var _death_label: Label
var _timer_label: Label
var _rules_label: Label
var _announce_label: Label
var _announce_time := 0.0
var _big_label: Label
var _big_sub: Label
var _beeped := 0                  # Last countdown second beeped; -100 marks the intermission sound as played.


func _ready() -> void:
	layer = 5
	Settings.ensure_input()          # Tab scoreboard; binding is configurable.

	_feed_box = VBoxContainer.new()
	_feed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feed_box.position = Vector2(24, 18)
	_feed_box.size = Vector2(250 if game.split else 620, 10)
	_feed_box.add_theme_constant_override("separation", 0)
	add_child(_feed_box)
	for i in FEED_MAX:
		_feed_box.add_child(_feed_line())

	_build_score_box()

	_frag_label = _label(28 if game.split else 34, Color(1, 0.84, 0.42))
	_center_band(_frag_label, -200, -155)
	_frag_sub = _label(20, Color(0.95, 0.95, 0.97))
	_center_band(_frag_sub, -152, -124)

	_death_label = _label(26 if game.split else 36, Color(1, 0.45, 0.4))
	_center_band(_death_label, 40, 140)

	_timer_label = _label(30, Color(1, 1, 1))
	_top_band(_timer_label, 14, 52)
	_rules_label = _label(15, Color(0.79, 0.81, 0.85))
	_top_band(_rules_label, 50, 72)
	_announce_label = _label(30, Color(1, 0.84, 0.42))
	_center_band(_announce_label, -290, -246)
	_big_label = _label(34 if game.split else 44, Color(1, 1, 1))
	_big_sub = _label(20, Color(0.88, 0.9, 0.93))

	board = Scoreboard.new()
	add_child(board)
	board.setup(game)


func _label(size: int, col: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func _center_band(l: Label, top: float, bottom: float) -> void:
	l.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.anchor_left = 0
	l.anchor_right = 1
	l.offset_left = 20
	l.offset_right = -20
	l.offset_top = top
	l.offset_bottom = bottom


func _top_band(l: Label, top: float, bottom: float) -> void:
	l.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.anchor_left = 0
	l.anchor_right = 1
	l.offset_left = 20
	l.offset_right = -20
	l.offset_top = top
	l.offset_bottom = bottom


func _box_style(col: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_content_margin_all(6)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	return sb


func _build_score_box() -> void:
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	col.offset_left = -400
	col.offset_right = -24
	col.offset_top = 20
	col.alignment = BoxContainer.ALIGNMENT_BEGIN
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)
	_score_box = HBoxContainer.new()
	_score_box.alignment = BoxContainer.ALIGNMENT_END
	_score_box.add_theme_constant_override("separation", 6)
	col.add_child(_score_box)
	var mine := _score_cell(Color(0.95, 0.7, 0.29, 0.92), Color(0.1, 0.07, 0.02))
	_my_title = mine[0]
	_my_score = mine[1]
	var lead := _score_cell(Color(0.08, 0.09, 0.11, 0.6), Color(1, 1, 1))
	_lead_title = lead[0]
	_lead_score = lead[1]
	_rank_label = Label.new()
	_rank_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_rank_label.add_theme_font_size_override("font_size", 16)
	_rank_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_rank_label.add_theme_constant_override("outline_size", 5)
	col.add_child(_rank_label)


func _score_cell(bg: Color, fg: Color) -> Array:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box_style(bg))
	p.custom_minimum_size = Vector2(76, 0)
	_score_box.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -4)
	p.add_child(v)
	var t := Label.new()
	t.add_theme_font_size_override("font_size", 12)
	t.add_theme_color_override("font_color", fg if fg.v < 0.5 else Color(0.79, 0.81, 0.85))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var n := Label.new()
	n.add_theme_font_size_override("font_size", 30)
	n.add_theme_color_override("font_color", fg)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(n)
	return [t, n]


# ---------------------------------------------------------------- Events

## Feed lines for environment deaths, keyed by the cause that _died sends (CG_Obituary: cratered, back flip into
## the lava, was in the wrong place).
const ENV_FEED := {"falling": "fell to their death", "lava": "fell into the lava", "hurt": "was in the wrong place"}


## Append a death to the feed and show local kill confirmation when appropriate.
func on_kill(victim: int, attacker: int, weapon: String) -> void:
	var vn := _tag(victim)
	var wname: String = game.weapon_name(weapon)
	if attacker == victim:
		var line := Lang.t("took their own life")
		if ENV_FEED.has(weapon):
			line = Lang.t(ENV_FEED[weapon])
		elif wname != "":
			line = Lang.t("was blown up by their own %s") % wname
		feed("%s [color=#d7dbe3]%s[/color]" % [vn, line])
	else:
		# Avoid unsupported arrow glyphs; repeated system-font fallback can stall layout by about 30 ms.
		feed("%s [color=#d7dbe3]→ %s →[/color] %s" % [_tag(attacker), wname, vn])
	var me: int = _me()
	if attacker == me and victim != me:
		_team_kill = game.same_team(attacker, victim)
		_frag_name = game.name_of(victim)
		_frag_time = 2.0
		if not _team_kill:
			Sfx.play("frag", -3.0)


func _tag(id: int) -> String:
	var col: Color = game.color_of(id).lightened(0.25)
	var player_name: String = game.name_of(id)
	if game.split and player_name.length() > 5:
		player_name = player_name.left(4) + "…"
	return "[b][color=#%s]%s[/color][/b]" % [col.to_html(false), player_name.replace("[", "[lb]")]


## Append a BBCode line at upper left.
func feed(bbcode: String) -> void:
	if _feed.size() == FEED_MAX:
		_feed.pop_front()
	# The box always holds FEED_MAX lines: reuse the first, which is hidden or the oldest, as the newest.
	var line: RichTextLabel = _feed_box.get_child(0)
	_feed_box.move_child(line, -1)
	line.text = bbcode
	line.visible = true
	_feed.append([line, FEED_TIME])


func _feed_line() -> RichTextLabel:
	var line := RichTextLabel.new()
	line.visible = false
	line.bbcode_enabled = true
	line.fit_content = true
	line.scroll_active = false
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_font_size_override("normal_font_size", 16 if game.split else 19)
	line.add_theme_font_size_override("bold_font_size", 16 if game.split else 19)
	line.add_theme_constant_override("outline_size", 6)
	line.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	return line


## Server announcement such as match start, remaining frags, or sudden death.
func announce(text: String, event := "") -> void:
	_announce_label.text = text
	_announce_time = 2.5
	if self != game.hud:
		return                            # Both views share one audio output.
	if event == "match_started":
		Sfx.play("beep_go")
	elif event == "sudden_death":
		Sfx.play("overtime")
	else:
		Sfx.play("beep_alert")


## Clear warmup feedback at match start.
func on_match_start() -> void:
	for e in _feed:
		e[0].visible = false
	_feed.clear()
	_frag_time = 0.0


# ---------------------------------------------------------------- Per-frame updates

func _process(delta: float) -> void:
	for e in _feed:
		e[1] -= delta
	while not _feed.is_empty() and _feed[0][1] <= 0.0:
		_feed.pop_front()[0].visible = false

	var my_id: int = _me()
	var me: Node = game.player_node(my_id)
	var ending: bool = game.phase == game.Phase.INTERMISSION
	var show_board: bool = ending or (me.input_scoreboard() if me else Input.is_action_pressed("scoreboard"))
	_feed_box.visible = not show_board
	var rank := 0
	var frags := 0
	for i in game.scores.size():
		if game.scores[i].id == my_id:
			rank = i + 1
			frags = game.scores[i].frags

	# Refresh kill-confirmation rank after the latest scoreboard arrives.
	_frag_time = maxf(_frag_time - delta, 0.0)
	_frag_label.visible = _frag_time > 0.0 and not show_board
	_frag_sub.visible = _frag_label.visible and rank > 0
	if _frag_time > 0.0:
		_frag_label.text = (Lang.t("Team kill: %s") if _team_kill else Lang.t("You fragged %s")) % _frag_name
		_frag_sub.text = Lang.t("Rank %d · Kills %d") % [rank, frags]

	# Compare the player with the leader, or runner-up if leading.
	_score_box.get_parent().visible = rank > 0 and not show_board
	if rank > 0 and not show_board and not game.is_team_match():
		_my_title.text = Lang.t("You")
		_my_score.text = str(frags)
		var other: Dictionary = {}
		if rank == 1 and game.scores.size() > 1:
			other = game.scores[1]
			_lead_title.text = (Lang.t("Tied %s") if other.frags == frags else Lang.t("2nd %s")) % other.name
		elif rank > 1:
			other = game.scores[0]
			_lead_title.text = (Lang.t("Tied %s") if other.frags == frags else Lang.t("Leader %s")) % other.name
		_lead_score.get_parent().get_parent().visible = not other.is_empty()
		if not other.is_empty():
			if game.split and _lead_title.text.length() > 11:
				_lead_title.text = _lead_title.text.left(10) + "…"
			_lead_score.text = str(other.frags)
		_rank_label.text = Lang.t("Rank %d of %d") % [rank, game.scores.size()]

	if game.is_team_match() and rank > 0 and not show_board:
		var team: int = game.team_of(my_id)
		if team in [0, 1]:
			if _score_team != team:
				_score_team = team
				_my_score.get_parent().get_parent().add_theme_stylebox_override("panel", _box_style(game.NetBody.COLORS[team].darkened(0.5)))
				_lead_score.get_parent().get_parent().add_theme_stylebox_override("panel", _box_style(game.NetBody.COLORS[1 - team].darkened(0.5)))
				for label in [_my_title, _my_score, _lead_title, _lead_score]:
					label.add_theme_color_override("font_color", Color.WHITE)
			_my_title.text = game.Teams.label(team)
			_my_score.text = str(game.match_flow.team_scores[team])
			_lead_title.text = game.Teams.label(1 - team)
			_lead_score.text = str(game.match_flow.team_scores[1 - team])
			_lead_score.get_parent().get_parent().visible = true
			_rank_label.text = Lang.t("You are on %s") % game.Teams.label(team)

	# Death overlay.
	var dead: bool = me != null and me.dead and not ending
	_death_label.visible = dead and not show_board
	if dead:
		var wait: float = game.respawn_wait(my_id)
		_death_label.text = "%s\n%s" % [game.death_text(my_id),
				Lang.t("Respawn in %.1f s") % wait if wait > 0.0 else Lang.t("Press fire to respawn")]
		var fire: bool = me.input_fire() and not me.is_frozen()     # Clicks in the pause menu are not a respawn request.
		if wait <= 0.0 and fire and not _fire_was:
			game.request_respawn(my_id)
		_fire_was = fire

	board.show_board(show_board, my_id, me)
	if ending and me and (me._menu() == null or not me._menu().is_open()):
		board.scroll_results(delta, -me.input_move().y)
	_update_match(delta, my_id)


## Refresh phase/clock/rules and central countdown/intermission text.
##   Warmup shows missing players; final countdown beeps, low time turns yellow, sudden death red; beep intermission once.
func _update_match(delta: float, my_id: int) -> void:
	_announce_time = maxf(_announce_time - delta, 0.0)
	_announce_label.visible = _announce_time > 0.0 and not board.panel.visible
	_announce_label.modulate.a = clampf(_announce_time / 0.4, 0.0, 1.0)

	var P = game.Phase
	var left: float = game.phase_left()
	var ruled: bool = game.has_rules()
	_timer_label.visible = ruled and game.phase != P.INTERMISSION
	_rules_label.visible = _timer_label.visible
	_rules_label.text = game.MatchFlow.format_rules(game.fraglimit, game.timelimit, game.cpm) if game.is_team_match() else game.rules_text()
	_timer_label.add_theme_color_override("font_color", Color(1, 1, 1))
	_big_label.visible = false
	_big_sub.visible = false
	match game.phase:
		P.WARMUP:
			_beeped = 0
			_timer_label.text = Lang.t("Both teams need a player") if game.is_team_match() else Lang.t("Warmup")
			_rules_label.text = Lang.t("Waiting for players %d / %d") % [game.scores.size(), game.MIN_PLAYERS] + "　·　" + _rules_label.text
		P.COUNTDOWN:
			_timer_label.text = Lang.t("Warmup")
			var n := ceili(left)
			_big_label.visible = not board.panel.visible
			_big_sub.visible = not board.panel.visible
			_center_band(_big_label, -130, -72)
			_center_band(_big_sub, -72, -44)
			_big_label.text = str(n) if n <= 5 else Lang.t("The match is about to start")
			if self == game.hud and n != _beeped and n <= 3 and n > 0:
				Sfx.play("beep_count")
			_beeped = n
			_big_sub.text = Lang.t("Starts in %d s · warmup kills do not count") % n
			_big_label.add_theme_color_override("font_color", Color(1, 0.84, 0.42) if n <= 3 else Color.WHITE)
		P.PLAYING:
			_beeped = 0
			if game.overtime:
				_timer_label.text = Lang.t("Sudden death")
				_timer_label.add_theme_color_override("font_color", Color(1, 0.45, 0.4))
			elif game.timelimit > 0.0:
				var sec := ceili(left)
				_timer_label.text = "%d:%02d" % [sec / 60, sec % 60]
				if sec <= 60:
					_timer_label.add_theme_color_override("font_color", Color(1, 0.84, 0.42))
			else:
				_timer_label.text = ""
		P.INTERMISSION:
			_big_label.visible = true
			_big_sub.visible = true
			_top_band(_big_label, 22, 80)
			_top_band(_big_sub, 84, 112)
			var won: bool = game.won_match(my_id)
			if self == game.hud and _beeped != -100:
				_beeped = -100
				Sfx.play("win" if game.local_ids().any(func(id): return game.won_match(id)) else "lose")
			_big_label.text = Lang.t("You win!") if won else Lang.t("%s wins") % game.match_flow.winner_name
			if game.is_team_match():
				_big_label.text = Lang.t("%s wins") % game.Teams.label(game.match_flow.winner_team)
			_big_label.add_theme_color_override("font_color", Color(1, 0.84, 0.42) if won else Color.WHITE)
			_big_sub.text = Lang.t("Next match in %d s") % ceili(left)


func _me() -> int:
	return me_id if me_id != 0 else game.multiplayer.get_unique_id()
