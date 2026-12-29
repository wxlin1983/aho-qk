extends SceneTree
## Team scoring, friendly-fire boundaries, targeting and menu rule propagation.

const Teams := preload("res://net/team_rules.gd")
const MenuValues := preload("res://ui/menu_values.gd")
const Scoreboard := preload("res://ui/scoreboard.gd")
const A := 1000000
const B := 1000001
const C := 1000002
const D := 1000003
var game: Node
var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func check(label: String, ok: bool, detail: Variant = "") -> void:
	print("%s  %s  (%s)" % ["PASS" if ok else "FAIL", label, detail])
	if not ok: fails += 1


func frames(n := 3) -> void:
	for i in n: await physics_frame


func _run() -> void:
	if "--bots-only" in OS.get_cmdline_user_args():
		await _bot_matches()
		print("ALL PASS" if fails == 0 else "FAILURES (%d)" % fails)
		quit(1 if fails else 0)
		return
	game = load("res://game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	check("Team server starts", game.host(27983, false, "", {"map": "arena", "mode": "tdm", "fraglimit": 10, "timelimit": 300}) == OK)
	game.set_process(false)
	for id in [A, B, C, D]:
		game.add_entry(id, "Seat%d" % id, true, 3)
		game.player_node(id).get_node("Brain").set_physics_process(false)
		game.player_node(id).set_physics_process(false)
	await frames()
	check("Four seats alternate into balanced teams", game.team_of(A) == 0 and game.team_of(C) == 0 and game.team_of(B) == 1 and game.team_of(D) == 1)
	check("Spawn colors and identities agree", game.player_node(C).team_id == 0 and game.player_node(D).color_index == 1)
	check("Unknown identities are never teammates", not game.same_team(999, 998))
	check("Rules and LAN listing include mode and friendly fire", game.rules_text().contains(Lang.t("Team deathmatch")) and game._discovery_info().mode == "tdm" and not game._discovery_info().friendly_fire)
	var flow: Node = game.match_flow
	flow.set_phase(game.Phase.PLAYING, 300)
	var ally: Node = game.player_node(C)
	game.roster[C].armor = 50.0
	var hp: float = game.roster[C].health
	var velocity: Vector3 = ally.velocity
	check("Friendly fire is disabled by default", not flow.friendly_fire)
	check("Allied hits are rejected", not game.apply_hit(A, ally, 80.0, Vector3.RIGHT, "rg", false))
	check("Allied splash is rejected", not game.apply_hit(A, ally, 100.0, Vector3.RIGHT, "rl", true))
	check("Allied hits change neither health, armor nor velocity", game.roster[C].health == hp and game.roster[C].armor == 50.0 and ally.velocity == velocity)
	game._kill(C, A, "telefrag")
	check("Friendly-fire-off also protects telefrags", not game.roster[C].dead and flow.team_scores == [0, 0])
	game.apply_hit(A, game.player_node(A), 20.0, Vector3.UP, "rl", true)
	check("Self damage remains enabled", game.roster[A].health < 125.0)
	flow.friendly_fire = true
	game.apply_hit(A, ally, 1000.0, Vector3.RIGHT, "rg", false)
	check("Enabling friendly fire permits damage", game.roster[C].dead)
	check("Team kill penalizes attacker and team", game.roster[A].frags == -1 and flow.team_scores == [-1, 0])
	game.respawn_player(C)
	game._kill(B, A, "rg")
	check("Enemy kill adds a personal and team point", game.roster[A].frags == 0 and flow.team_scores == [0, 0])
	game._kill(C, C, "hurt")
	check("Environment suicide costs a team point", game.roster[C].frags == -1 and flow.team_scores == [-1, 0])
	flow.set_phase(game.Phase.WARMUP, 0)
	game._kill(D, A, "rg")
	check("Warmup kills change no score", flow.team_scores == [-1, 0] and game.roster[A].frags == 0)
	flow._start_match()
	check("A new match clears team totals", flow.team_scores == [0, 0] and game.roster[A].frags == 0)
	# With only a teammate alive, a bot must neither target nor pursue that teammate.
	game.player_node(A).global_position = Vector3(0, 0.1, 10)
	game.player_node(C).global_position = Vector3(0, 0.1, 5)
	game.player_node(B).dead = true
	game.player_node(D).dead = true
	var brain: Node = game.player_node(A).get_node("Brain")
	brain._update_enemy(game, 0.1)
	check("Bots never select an ally as an enemy", brain._enemy == null)
	game.player_node(C).global_position = Vector3(5, 0.1, 5)
	game.player_node(B).dead = false
	game.player_node(B).global_position = Vector3(0, 0.1, 0)
	await frames()
	brain._update_enemy(game, 0.1)
	check("Bots still select visible enemies", brain._enemy == game.player_node(B))
	flow.team_scores = [3, 3]
	flow._time_up()
	check("A tied team time limit enters sudden death", flow.overtime and flow.phase == game.Phase.PLAYING)
	flow.team_scores = [3, 4]
	flow.check_frags()
	check("A team lead ends sudden death", flow.phase == game.Phase.INTERMISSION and flow.winner_team == 1 and game.won_match(B) and not game.won_match(A))
	flow._start_match()
	flow.team_scores = [9, 0]
	game._kill(B, A, "rg")
	check("Team frag limit uses combined points", flow.phase == game.Phase.INTERMISSION and flow.winner_team == 0 and game.roster[A].frags == 1)
	var before: Array = flow.team_scores.duplicate()
	game.roster.erase(A)
	game.broadcast_scores()
	check("Disconnecting cannot erase earned team points", flow.team_scores == before)
	flow.set_phase(game.Phase.WARMUP, 0)
	for entry: Dictionary in game.roster.values(): entry.team = 1
	flow.update(game.now())
	check("One populated team cannot start the match", flow.phase == game.Phase.WARMUP)
	check("New seats join the smaller team", Teams.assign(game.roster) == 0)
	_board(flow)
	flow.mode = "ffa"
	check("FFA ignores team identities", not game.same_team(B, D) and game.team_of(B) == -1)
	game.multiplayer.multiplayer_peer.close()
	game.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	game.free()
	await frames()
	await _menu()
	print("ALL PASS" if fails == 0 else "FAILURES (%d)" % fails)
	quit(1 if fails else 0)


## Players stand under their own team, ranked within it, with the leading team on top.
func _board(flow: Node) -> void:
	var board := Scoreboard.new()
	game.add_child(board)
	board.setup(game)
	var entry := func(id: int, team: int, frags: int) -> Dictionary:
		return {"id": id, "name": "P%d" % id, "color": team, "team": team, "frags": frags, "deaths": 0, "dead": false, "ping": 0}
	game.scores = [entry.call(1, 1, 9), entry.call(2, 0, 7), entry.call(3, 1, 4), entry.call(4, 0, 2)]
	flow.team_scores = [15, 13]
	board.show_board(true, 3, null)
	var red := Teams.label(Teams.RED)
	var blue := Teams.label(Teams.BLUE)
	check("The scoreboard groups players by team", _names(board) == [red, "● P2", "● P4", blue, "● P1", "● P3"], _names(board))
	check("Ranks count within the team", board._cells[board.table.columns * 6].text.begins_with("2"), board._cells[board.table.columns * 6].text)
	flow.team_scores = [15, 16]
	game.scores = game.scores.duplicate()
	board.show_board(true, 3, null)
	check("The leading team moves to the top", _names(board) == [blue, "● P1", "● P3", red, "● P2", "● P4"], _names(board))
	board.free()


## Second column below the header.
func _names(board: Node) -> Array:
	var out := []
	for i in range(board.table.columns + 1, board._cells_used, board.table.columns):
		out.append(board._cells[i].text)
	return out


func _menu() -> void:
	var saved := MenuValues.load_values()
	var persisted := saved.duplicate()
	persisted.match_mode = "tdm"
	persisted.friendly_fire = true
	MenuValues.save_values(persisted)
	var loaded := MenuValues.load_values()
	check("Team mode and friendly-fire preferences persist", loaded.match_mode == "tdm" and loaded.friendly_fire)
	for locale in ["zh_TW", "zh_CN", "en", "ja"]:
		for mode in ["bot", "host", "split"]:
			Lang.apply(locale)
			var menu: Node = load("res://menu.tscn").instantiate()
			root.add_child(menu)
			current_scene = menu
			menu._v.match_mode = "tdm"
			menu._v.friendly_fire = true
			menu._v.lan_split = true
			menu._mode = mode
			menu._step = 2
			menu._show()
			await frames()
			var option: OptionButton = menu.find_child("MatchMode", true, false)
			var friendly: CheckButton = menu.find_child("FriendlyFire", true, false)
			check("%s %s: team mode and friendly-fire choice reach rules" % [locale, mode], option.selected == 1 and friendly.visible and menu._rules().mode == "tdm" and menu._rules().friendly_fire)
			friendly.button_pressed = false
			check("%s %s: friendly fire can be turned off" % [locale, mode], not menu._rules().friendly_fire)
			var panel: Control = menu._page
			check("%s %s: team setup fits above the footer" % [locale, mode], panel.get_global_rect().end.y <= menu._next_btn.get_global_rect().position.y and root.get_visible_rect().encloses(menu._next_btn.get_global_rect()))
			if mode == "host":
				var port: Control = menu.find_child("Edit_port", true, false)
				port.grab_focus()
				await frames()
				var scroll: Control = menu.find_child("ConfirmScroll", true, false)
				check("%s: keyboard/controller focus scrolls the port into view" % locale, scroll.get_global_rect().encloses(port.get_global_rect()))
			var command: Dictionary = menu._arg_rules(["--mode", "tdm", "--friendly-fire"])
			check("Dedicated command-line options reach team rules", command.mode == "tdm" and command.friendly_fire)
			option.select(0)
			option.item_selected.emit(0)
			check("%s %s: FFA remains selectable" % [locale, mode], menu._rules().mode == "ffa" and not friendly.visible)
			menu.free()
			await frames()
	MenuValues.save_values(saved)
	Lang.apply("zh_TW")


## Optional real-time smoke test: eight unmodified bots play complete team matches.
## Run separately from the suite with -- --bots-only to avoid resource contention.
func _bot_matches() -> void:
	for friendly in [false, true]:
		game = load("res://game.tscn").instantiate()
		root.add_child(game)
		current_scene = game
		check("Eight-bot team server starts", game.host(27983, false, "", {"map": "arena", "mode": "tdm", "friendly_fire": friendly,
			"bots": 8, "botskill": 3, "fraglimit": 3, "timelimit": 0, "countdown": 0, "intermission": 120}) == OK)
		var events := {"enemy": 0, "allied": 0}
		game.killed.connect(func(victim: int, attacker: int, _weapon: String) -> void:
			if game.match_flow.counts_frags() and attacker != victim:
				var key := "allied" if game.same_team(victim, attacker) else "enemy"
				events[key] += 1)
		var deadline: float = game.now() + 65.0
		while game.now() < deadline and game.phase != game.Phase.INTERMISSION:
			await create_timer(0.2).timeout
		var counts := [0, 0]
		var totals := [0, 0]
		for entry: Dictionary in game.roster.values():
			counts[entry.team] += 1
			totals[entry.team] += entry.frags
		check("4v4 bots finish a team match (friendly=%s)" % friendly, game.phase == game.Phase.INTERMISSION and game.match_flow.winner_team in [0, 1] and counts == [4, 4], [game.phase, counts, events])
		check("4v4 bot kills and team ledger agree", events.enemy > 0 and totals == game.match_flow.team_scores, [totals, game.match_flow.team_scores])
		check("Friendly-fire-off never records a team kill", friendly or events.allied == 0, events)
		game.multiplayer.multiplayer_peer.close()
		game.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		game.free()
		await frames()
