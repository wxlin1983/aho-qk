extends SceneTree
## Network match client; tests/net_test.sh uses short countdown/intermission durations.
##   --role a|b  --name X  --port P  --scenario limit|overtime

const CombatInput := preload("res://tests/net/combat_input.gd")

var args := {}
var game: Node
var said := []

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		if a[i].begins_with("--"):
			args[a[i].substr(2)] = a[i + 1] if i + 1 < a.size() and not a[i + 1].begins_with("--") else "1"
	_run.call_deferred()

func wait(sec: float) -> void:
	await create_timer(sec).timeout

func out(s: String) -> void:
	print("%s %s" % [args.get("name", "?"), s])

func players() -> Array:
	return game.players.get_children().filter(func(n): return n is CharacterBody3D)

func find(pname: String) -> Node:
	for p in players():
		if p.display_name == pname:
			return p
	return null

func score_of(pname: String) -> Dictionary:
	for e in game.scores:
		if e.name == pname:
			return e
	return {}

func wait_phase(ph: int, limit: float) -> bool:
	var t := 0.0
	while game.phase != ph and t < limit:
		await wait(0.05); t += 0.05
	return game.phase == ph

func _run() -> void:
	game = load("res://game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.announced.connect(func(t): said.append(t))
	game.join("127.0.0.1", int(args.port), args.name)
	var t := 0.0
	while game.get_local_player() == null:
		await wait(0.1); t += 0.1
		if t > 8.0:
			out("FAIL setup"); quit(1); return
	await wait(0.3)
	if args.role == "a":
		if args.scenario == "limit":
			await _a_limit()
		else:
			await _a_overtime()
	else:
		await _b()
	out("SAID %s" % "|".join(said))
	quit(0)

# ---------------------------------------------------------------- A: shooter

func aim(me: Node, at: Vector3) -> void:
	var d: Vector3 = at - me.camera.global_position
	me.head.rotation.y = atan2(-d.x, -d.z)
	me.camera.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())

## Kill B with two rail hits from its initial 125 health.
func kill_b(me: Node) -> bool:
	var w = me.get_node("Weapons")
	w.require_capture = false
	await CombatInput.equip(game, me, "rg")
	var b: Node = find("B")
	var t := 0.0
	while b.dead and t < 8.0:
		await wait(0.1); t += 0.1
	await wait(0.3)
	for i in 3:
		me.global_position = b.global_position + Vector3(0, 0, 5)
		me.velocity = Vector3.ZERO
		await wait(0.2)
		aim(me, b.global_position + Vector3(0, 1.0, 0))
		CombatInput.fire(w)
		# Watch closely because B requests respawn immediately.
		for k in 32:
			await wait(0.05)
			if b.dead:
				return true
	return false

func _a_limit() -> void:
	var me: Node = game.get_local_player()
	var P = game.Phase
	out("ALONE phase=%d" % game.phase)
	var ok: bool = await wait_phase(P.COUNTDOWN, 8.0)
	out("COUNTDOWN %s left=%.1f" % [ok, game.phase_left()])
	# Warmup kills do not score.
	var killed: bool = await kill_b(me)
	await wait(0.3)
	out("WARMUP_KILL killed=%s frags=%d deaths_b=%d" % [killed, score_of("A").frags, score_of("B").deaths])
	ok = await wait_phase(P.PLAYING, 10.0)
	await wait(0.5)
	var w = me.get_node("Weapons")
	var b: Node = find("B")
	out("START %s hp=%.0f rg_owned=%s current=%s stats=%d frags=%d b_alive=%s apart=%s" % [ok, me.health,
			w.owned[WeaponDefs.index_of("rg")], WeaponDefs.LIST[w.current].id, w.stats.size(),
			score_of("A").frags, not b.dead, me.global_position.distance_to(b.global_position) > 3.0])
	killed = await kill_b(me)
	await wait(0.3)
	out("KILL1 %s frags=%d phase=%d" % [killed, score_of("A").frags, game.phase])
	killed = await kill_b(me)
	ok = await wait_phase(P.INTERMISSION, 2.0)
	out("END %s winner_me=%s frags=%d" % [ok, game.winner_id == game.multiplayer.get_unique_id(), score_of("A").frags])
	# Intermission blocks movement and firing.
	await wait(0.3)
	var p0: Vector3 = me.global_position
	var shots: int = w.total_accuracy()[0]
	Input.action_press("move_forward")
	Input.action_press("fire")
	await wait(0.6)
	Input.action_release("move_forward")
	Input.action_release("fire")
	out("FROZEN moved=%.2f shots_delta=%d" % [me.global_position.distance_to(p0), w.total_accuracy()[0] - shots])
	ok = await wait_phase(P.COUNTDOWN, 6.0)
	out("NEXT %s" % ok)

func _a_overtime() -> void:
	var me: Node = game.get_local_player()
	var P = game.Phase
	var ok: bool = await wait_phase(P.PLAYING, 10.0)
	out("PLAYING %s timer=%.1f" % [ok, game.phase_left()])
	var t := 0.0
	while not game.overtime and t < 12.0:
		await wait(0.1); t += 0.1
	out("OVERTIME %s phase=%d" % [game.overtime, game.phase])
	var killed: bool = await kill_b(me)
	ok = await wait_phase(P.INTERMISSION, 2.0)
	out("OT_END killed=%s %s winner_me=%s" % [killed, ok, game.winner_id == game.multiplayer.get_unique_id()])

# ---------------------------------------------------------------- B: victim with immediate respawn requests

func _b() -> void:
	var t := 0.0
	var limit := float(args.get("time", "30"))
	while t < limit:
		var me: Node = game.get_local_player()
		if me and me.dead and game.respawn_wait() <= 0.0:
			game.request_respawn()
		await wait(0.1); t += 0.1
		if args.has("stop_after_end") and game.phase == game.Phase.INTERMISSION:
			await wait(0.5)
			break
