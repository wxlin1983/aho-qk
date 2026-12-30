extends SceneTree
## Real ENet team-mode checks using the shared remote split-seat controls.
const Probe := preload("res://tests/net/lan_split_probe.gd")
var game: Node
var probe: Node
var args := {}
var fails := 0
var sequence := 0


func _initialize() -> void:
	var input := OS.get_cmdline_user_args()
	for i in range(0, input.size(), 2): args[input[i].trim_prefix("--")] = input[i + 1]
	run.call_deferred()


func wait(seconds := 0.2) -> void:
	await create_timer(seconds).timeout


func check(label: String, ok: bool, detail: Variant = "") -> void:
	print("%s TEAM_NET %s (%s)" % ["PASS" if ok else "FAIL", label, detail])
	if not ok: fails += 1


func command(id: int, operation: String, values: Array) -> Variant:
	sequence += 1
	var token := str(sequence)
	probe.action.rpc_id(game.owner_of(id), token, operation, values)
	for i in 100:
		if probe.replies.has(token): return probe.replies[token]
		await wait(0.05)
	check("remote command completed", false, operation)
	return {}


func freeze_bots() -> void:
	for p in game.players.get_children():
		if p.is_bot:
			p.get_node("Brain").set_physics_process(false)
			p.set_physics_process(false)


func run() -> void:
	game = load("res://game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	probe = Probe.new()
	probe.name = "LanSplitProbe"
	probe.game = game
	game.add_child(probe)
	if args.role in ["client", "late"]:
		game.join("127.0.0.1", int(args.port), "Late" if args.role == "late" else "Remote",
			{"split": args.role != "late", "guest_name": "Remote2", "pads": [-2, -2]})
		await wait(55)
		quit(0)
		return
	var friendly: bool = args.friendly == "yes"
	check("server starts", game.host(int(args.port), args.listen == "yes", "Host", {"map": "arena", "mode": "tdm", "friendly_fire": friendly,
		"fraglimit": 0, "timelimit": 0, "bots": 8}) == OK)
	game.set_process(false)
	game.players.child_entered_tree.connect(func(_p): freeze_bots.call_deferred())
	freeze_bots()
	var guest := 0
	for i in 150:
		for id in game.roster:
			if game.is_guest(id) and game.owner_of(id) != 1: guest = id
		if guest: break
		await wait(0.1)
	check("remote split pair takes two bot seats", guest != 0 and game.roster.size() == 8 and game.players.get_child_count() == 8)
	if guest:
		await cases(guest, friendly)
	print("ALL PASS TEAM_NET" if fails == 0 else "FAILURES TEAM_NET")
	game.multiplayer.multiplayer_peer.close()
	game.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	game.free()
	await wait(0.1)
	quit(1 if fails else 0)


func cases(guest: int, friendly: bool) -> void:
	var counts := [0, 0]
	var ally := 0
	var enemy := 0
	for id in game.roster:
		counts[game.team_of(id)] += 1
		if game.roster[id].bot:
			if game.same_team(guest, id): ally = id
			else: enemy = id
	check("eight seats stay balanced", counts == [4, 4], counts)
	await wait(0.5)
	var state: Dictionary = await command(guest, "state", [guest])
	check("welcome replicates mode and friendly-fire choice", state.mode == "tdm" and state.friendly_fire == friendly)
	check("remote second seat receives its team", state.team == game.team_of(guest) and state.score_teams.count(0) == 4 and state.score_teams.count(1) == 4)
	# Exercise the real joining client's prediction branch, independently of server damage.
	var predicted: Dictionary = await command(guest, "predict_hit", [guest, ally])
	check("client allied knockback respects friendly fire", predicted.knockback > 0.0 if friendly else predicted.knockback == 0.0, predicted)
	predicted = await command(guest, "predict_hit", [ally, guest])
	check("client allied hit credit respects friendly fire", predicted.hits == (1 if friendly else 0), predicted)
	predicted = await command(guest, "predict_hit", [guest, guest])
	check("client self knockback remains enabled", predicted.knockback > 0.0, predicted)
	predicted = await command(guest, "predict_hit", [guest, enemy])
	check("client enemy knockback remains enabled", predicted.knockback > 0.0, predicted)
	predicted = await command(guest, "predict_hit", [enemy, guest])
	check("client enemy hit credit remains enabled", predicted.hits == 1, predicted)
	# Only the remote 2P shoots. Moving server-owned bots needs no remote fixture.
	await command(guest, "equip", [guest, "rg"])
	for p in game.players.get_children():
		if p.is_bot or game.is_server_local(game.id_of(p)) or game.id_of(p) == 1:
			p.global_position = Vector3(30, 0.1, 30)
		elif game.id_of(p) != guest:
			await command(game.id_of(p), "place", [game.id_of(p), Vector3(25, 0.1, 25)])
	game.player_node(ally).global_position = Vector3(0, 0.1, 0)
	await command(guest, "place", [guest, Vector3(0, 0.1, 12)])
	await command(guest, "shoot", [guest, ally])
	check("remote allied rail respects friendly fire", game.roster[ally].health < 125.0 if friendly else game.roster[ally].health == 125.0, game.roster[ally].health)
	if friendly:
		await wait(1.6)
		await command(guest, "shoot", [guest, ally])
		check("remote team kill penalizes its own team", game.roster[ally].dead and game.roster[guest].frags == -1 and game.match_flow.team_scores[game.team_of(guest)] == -1, [game.roster[ally].dead, game.roster[guest].frags, game.match_flow.team_scores])
	# The enemy hit is legal in either configuration.
	game.player_node(ally).global_position = Vector3(30, 0.1, 30)
	game.player_node(enemy).global_position = Vector3(0, 0.1, 0)
	await wait(1.6)
	await command(guest, "shoot", [guest, enemy])
	check("remote enemy rail still deals damage", game.roster[enemy].health < 125.0, game.roster[enemy].health)
	game.match_flow.fraglimit = 1
	game.match_flow.team_scores = [0, 0]
	game._kill(enemy, guest, "rg")
	await wait()
	state = await command(guest, "state", [guest])
	check("team result and totals replicate to remote 2P", state.winner_team == game.team_of(guest) and state.won and state.team_scores[game.team_of(guest)] == 1, state)
	var totals: Array = game.match_flow.team_scores.duplicate()
	print("TEAM_LATE_READY")
	var late := 0
	for i in 150:
		for id in game.roster:
			if game.roster[id].name == "Late": late = id
		if late: break
		await wait(0.1)
	check("late join retains the eight-seat cap and earned points", late != 0 and game.roster.size() == 8 and game.match_flow.team_scores == totals)
	if late:
		await wait(0.4)
		var joined: Dictionary = await command(late, "state", [late])
		check("late join receives teams, totals and winning side", joined.team == game.team_of(late) and joined.team_scores == totals and joined.winner_team == game.team_of(guest) and joined.friendly_fire == friendly)
	await command(guest, "seed_round_projectiles", [guest])
	state = await command(guest, "state", [guest])
	check("joining peer has live flights before match reset", state.projectiles == 2 and state.predictions == 1 and state.visual_projectiles == 1, state)
	game.match_flow._start_match()
	await wait()
	state = await command(guest, "state", [guest])
	check("next match clears replicated team totals", state.team_scores == [0, 0] and state.winner_team == -1)
	check("next match clears joining peer flights and prediction indexes", state.projectiles == 0 and state.predictions == 0 and state.visual_projectiles == 0, state)
