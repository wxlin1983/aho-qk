extends SceneTree
## Bot tests: navigation, crouching, jump links/pads, strafe gain, kills, and skill differences.
##   godot --headless -s tests/bot_test.gd

const PORT := 27988
var game: Node
var fails := 0

func _initialize() -> void:
	_run.call_deferred()

func check(name: String, ok: bool, detail: String) -> void:
	print("%s  %s  (%s)" % ["PASS" if ok else "FAIL", name, detail])
	if not ok: fails += 1

func bot_node(id: int) -> CharacterBody3D:
	return game.players.get_node_or_null(str(id))

func clear_bots() -> void:
	game.bots.remove_all()
	await physics_frame
	await physics_frame

## Send a bot to goal and return elapsed seconds, or -1 if unreachable.
func go_to(b: CharacterBody3D, from: Vector3, goal: Vector3, limit: float) -> float:
	b.global_position = from
	b.velocity = Vector3.ZERO
	var brain: Node = b.get_node("Brain")
	brain.forced_goal = goal
	brain._rethink = 0.0
	brain._path = PackedVector3Array()
	var t := 0.0
	while t < limit:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		if b.global_position.distance_to(goal) < 1.6:
			return t
	print("    Stopped at %s" % b.global_position)
	return -1.0

func _run() -> void:
	game = load("res://game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	check("Host starts", game.host(PORT, false, "", {"map": "arena", "fraglimit": 0, "timelimit": 0}) == OK, "port %d" % PORT)

	# ---- Navigation with one bot.
	var id: int = game.bots.add_bot(4)
	await create_timer(0.5).timeout
	var b := bot_node(id)
	check("Bot spawned", b != null and b.is_bot and b.has_node("Brain"), "id %d" % id)
	check("navmesh", game.bots.nav != null and game.bots.nav.navmesh.get_polygon_count() > 50,
			"polygons=%d" % game.bots.nav.navmesh.get_polygon_count())
	var cases := [
		["Walk to ground rockets", Vector3(0, 0.1, 30), Vector3(0, 0, -35), 15.0],
		["Crouch through tunnel to lightning", Vector3(-40, 0.1, 10), Vector3(-30, 0, 10), 10.0],
		["Walk ramp to platform 1 red armor", Vector3(0, 0.1, 0), Vector3(-20, 4.5, -33), 20.0],
		["Jump onto box 1 health", Vector3(10, 0.1, 5), Vector3(10, 1, -10), 10.0],
		["Jump from box 1 to box 2 yellow armor", Vector3(10, 0.1, 5), Vector3(18, 2, -16), 15.0],
		["Jump pad to tower Mega", Vector3(30, 0.1, 0), Vector3(30, 8, -40), 15.0],
	]
	for c in cases:
		var t := await go_to(b, c[1], c[2], c[3])
		check(c[0], t >= 0.0, "%.1f seconds" % t)

	# ---- Strafe jumping on a long straight must exceed 320 ups.
	var brain: Node = b.get_node("Brain")
	b.global_position = Vector3(-70, 0.1, 65)
	b.velocity = Vector3.ZERO
	brain.forced_goal = Vector3(70, 0, 65)
	brain._path = PackedVector3Array()
	brain._rethink = 0.0
	var top := 0.0
	var sj := 0
	for i in 120 * 6:
		await physics_frame
		top = maxf(top, Vector2(b.velocity.x, b.velocity.z).length() * 32.0)
		if brain.strafe_jumping:
			sj += 1
		if b.global_position.x > 62.0:
			break
	check("Strafe jump on long straight", top > 400.0 and sj > 60, "top_speed=%.0f ups strafe_frames=%d" % [top, sj])
	brain.forced_goal = Vector3.INF

	# ---- Four bots in free combat.
	for i in 3:
		game.bots.add_bot(3)
	# 45 s: since the round-3 aim tuning (tracking lag), four skill-3 bots score about 2-6 kills in 30 s.
	await create_timer(45.0).timeout
	var frags := 0
	for e in game.scores:
		frags += int(e.frags)
	check("Bots score kills", frags >= 3, "kills_in_45_seconds=%d" % frags)

	# ---- Skill 1 versus 5 with identical machineguns.
	await clear_bots()
	var weak: int = game.bots.add_bot(1)
	var strong: int = game.bots.add_bot(5)
	await create_timer(0.3).timeout
	var acc := {}
	for pid in [weak, strong]:
		bot_node(pid).get_node("Weapons").stats.clear()
	await create_timer(40.0).timeout
	for pid in [weak, strong]:
		var a: Array = bot_node(pid).get_node("Weapons").total_accuracy()
		acc[pid] = float(a[1]) / maxf(float(a[0]), 1.0)
		print("    Skill %d: shots=%d hits=%d" % [1 if pid == weak else 5, a[0], a[1]])
	var fw: int = game.roster[weak].frags
	var fs: int = game.roster[strong].frags
	check("Skill 5 is more accurate than skill 1", acc[strong] > acc[weak] * 1.3,
			"accuracy %.0f%% vs %.0f%% kills %d vs %d" % [acc[strong] * 100, acc[weak] * 100, fs, fw])
	check("Skill 5 scores more kills", fs > fw, "%d vs %d" % [fs, fw])

	await _foundry()
	print("ALL PASS" if fails == 0 else "FAILED (%d)" % fails)
	quit(fails)


## Foundry multi-level routes and four-bot combat.
func _foundry() -> void:
	game.multiplayer.multiplayer_peer.close()
	game.queue_free()
	for i in 5:
		await process_frame
	game = load("res://game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	check("Foundry: host starts", game.host(PORT + 1, false, "", {"map": "foundry2", "fraglimit": 0, "timelimit": 0}) == OK, "")
	var b := bot_node(game.bots.add_bot(4))
	await create_timer(0.8).timeout
	var routes := [
		["Foundry: south ground to crown Mega", Vector3(0, 0.1, 26), Vector3(0, 9, 7), 25.0],
		["Foundry: west ground to tunnel red armor", Vector3(-22, 0.1, -8), Vector3(16, -4, 26), 25.0],
		["Foundry: east ground to balcony rail", Vector3(22, 0.1, 13), Vector3(-27, 6, -26), 25.0],
		["Foundry: west ground to east rockets", Vector3(-22, 0.1, -8), Vector3(25, 3, 4), 20.0],
		["Foundry: balcony to casting-room shotgun", Vector3(0, 6.1, -27), Vector3(-4, 0, 36.9), 25.0],
		["Foundry: channel pit to north yellow armor", Vector3(-3, -3.9, 10), Vector3(22, 0, -26), 20.0],
		# The ledge is too narrow for the navmesh; the nearest floor used to be a fake one inside the tower.
		["Foundry: off the tower ledge, east side", Vector3(7.5, -1.95, 2), Vector3(25, 3, 4), 15.0],
		["Foundry: off the tower ledge, west side", Vector3(-7.75, -1.95, 0), Vector3(25, 3, 4), 20.0],
	]
	for r in routes:
		var t := await go_to(b, r[1], r[2], r[3])
		check(r[0], t >= 0.0, "%.1f seconds" % t)
	b.get_node("Brain").forced_goal = Vector3.INF
	for i in 3:
		game.bots.add_bot(3)
	# Usually 3-8 kills in 30 s, but an unlucky run stays below 3; wait up to a minute.
	var frags := 0
	var waited := 0
	while frags < 3 and waited < 60:
		await create_timer(1.0).timeout
		waited += 1
		frags = 0
		for e in game.scores:
			frags += int(e.frags)
	check("Foundry: bots score kills", frags >= 3, "kills=%d seconds=%d" % [frags, waited])
