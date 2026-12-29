extends SceneTree
## Real-bot regression coverage for authored ledge and gap links in the shipped maps.
## Uses fresh bots and three headings; a connected navmesh alone cannot prove the jump is traversable.
##   godot --headless --fixed-fps 120 -s tests/bot_routes_test.gd

const PORT := 27984
const HEADINGS := [0.0, 2.1, -2.1]
const LIMIT := 20.0
const BEHIND_WALL := Vector3(10.9, 3.0, -19.7)
var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func check(label: String, ok: bool, detail: String) -> void:
	print("%s  %s  (%s)" % ["PASS" if ok else "FAIL", label, detail])
	if not ok:
		fails += 1


func _run() -> void:
	for map_id in ["crusher2", "hydro2", "mooring", "foundry2", "radiator2", "tower2"]:
		await _map(map_id)
	print("ALL PASS" if fails == 0 else "FAILURES (%d failed)" % fails)
	quit(1 if fails else 0)


func _map(map_id: String) -> void:
	var game: Node = load("res://game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	var started: bool = game.host(PORT, false, "", {"map": map_id, "fraglimit": 0, "timelimit": 0}) == OK
	check("%s: host starts" % map_id, started, "port=%d" % PORT)
	if not started:
		game.free()
		current_scene = null
		return
	game.get_node("LanDiscovery").queue_free()
	game.bots.add_bot(3)
	for i in 240:
		if game.bots.nav.baked:
			break
		await physics_frame
	check("%s: navigation ready" % map_id, game.bots.nav.baked, "waited for asynchronous bake")
	if game.bots.nav.baked:
		var cases := []
		var links: Node = game.map.get_node_or_null("NavLinks")
		for link in links.get_children() if links else []:
			cases.append([String(link.name), link.global_position, link.get_node("End").global_position])
		if map_id == "crusher2":
			for side in [-1.0, 1.0]:
				cases.append(["full-climb-%s" % side, Vector3(side * 11.2, -3, 8.25), Vector3(side * 6, 0, 8.25)])
				# Along the belt onto the crate, then a right-angle jump to the rim: arriving fast used to overshoot it.
				for z in [10.0, 6.0]:
					cases.append(["belt-climb-%s-%s" % [side, z], Vector3(side * 8.9, -2.2, z), Vector3(side * 6, 0, 8.25)])
		if map_id == "radiator2":
			# Up the trench stairs and round the corner of the catwalk: at full speed bots went over its edge.
			cases.append(["mega-from-floor", Vector3(0, 0, 10), Vector3(0, 6, -6)])
		if map_id == "tower2":
			# Down from the fourth floor onto the narrow lip with the Mega, without flying past it into the atrium.
			cases.append(["mega-from-deck", Vector3(13, 12, -17), Vector3(0, 8, 9.8)])
			# Off the third floor beside the stair wall, where most of the edge leaves too little room for a body.
			cases.append(["slit-by-the-stairs", Vector3(17.1, 8, -2.6), Vector3(8, 0, -19.4)])
		for test: Array in cases:
			for heading: float in HEADINGS:
				await _route(game, map_id, test, heading)
		if map_id == "hydro2":
			await _item_behind_wall(game)
		if map_id == "tower2":
			_circling(game)
		if map_id == "foundry2":
			await _round_the_gate_post(game)
		if map_id == "mooring":
			await _too_fast_for_the_ledge(game)
	game.bots.remove_all()
	game.multiplayer.multiplayer_peer.close()
	game.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	game.free()
	current_scene = null
	for i in 4:
		await physics_frame


## A bot that runs in circles is never slow, so the ordinary stuck check does not notice it.
func _circling(game: Node) -> void:
	var bot: CharacterBody3D = game.player_node(game.bots.add_bot(3))
	var brain: Node = bot.get_node("Brain")
	brain.set_physics_process(false)
	bot.set_physics_process(false)
	var center := Vector3(10, 12, -17)
	for radius: float in [0.6, 6.0]:
		var goal := Vector3(0, 8, 9.8)
		brain._goal = goal
		brain._stuck = 0.0
		brain._here = Vector3.INF
		for i in 480:
			brain._last_pos = bot.global_position
			bot.global_position = center + Vector3(radius, 0, 0).rotated(Vector3.UP, i / 120.0 * 8.0 / radius)
			brain._stuck_check(1.0 / 120.0, Vector3.FORWARD)
		check("circling within %.1f m gives up the goal: %s" % [radius, radius < 1.0], (brain._goal != goal) == (radius < 1.0), "")


## The way out of the casting room turns round a post of the teleporter frame. Bots that cut the corner used to hang on
## the post, hopping, until they gave up the goal.
func _round_the_gate_post(game: Node) -> void:
	game.bots.remove_all()
	await physics_frame
	await physics_frame
	var bot: CharacterBody3D = game.player_node(game.bots.add_bot(3))
	var brain: Node = bot.get_node("Brain")
	brain.forced_goal = Vector3(-13.9, 0.0, -11.8)
	for from: Vector3 in [Vector3(6.8, 0.05, 36.3), Vector3(6.8, 1.35, 36.3), Vector3(5.0, 1.35, 41.0)]:
		bot.global_position = from
		bot.velocity = Vector3.ZERO
		brain._path = PackedVector3Array()
		brain._repath = 0.0
		var steps := 0
		while steps < 480 and bot.global_position.distance_to(from) < 9.0:
			await physics_frame
			steps += 1
		check("foundry2: bot gets round the gate post from %s" % from, steps < 480, "seconds=%.1f at %s" % [
				steps / 120.0, bot.global_position])


## 4 m below the north edge of the deck lies a 4 m wide gallery, then the void. A bot at run speed flies over the gallery,
## one that walks lands on it; a hop that touches the deck's last half meter slides off as fast as it came.
func _too_fast_for_the_ledge(game: Node) -> void:
	game.bots.remove_all()                              # Alone: two bots would fight instead of following the path.
	await physics_frame
	await physics_frame
	var bot: CharacterBody3D = game.player_node(game.bots.add_bot(3))
	var brain: Node = bot.get_node("Brain")
	brain.set_physics_process(false)
	await physics_frame
	var edge := Vector3(4.9, 0.0, 3.4)
	check("mooring: running off the deck counts as deadly", brain.terrain.overshoots(edge, Vector3(0, 0, -10)), "")
	check("mooring: stepping off the deck does not", not brain.terrain.overshoots(edge, Vector3(0, 0, -4)), "")
	var hop := Vector3(0, bot.jump_speed / 32.0, -10)
	check("mooring: no hop that ends on the rim", not brain.terrain.stops_safely(brain.terrain.trace_flight(Vector3(4.9, 0.0, 10.4), hop).landing, hop), "")
	check("mooring: a hop with room to stop is fine", brain.terrain.stops_safely(brain.terrain.trace_flight(Vector3(4.9, 0.0, 14.0), hop).landing, hop), "")
	# The path to the plasma gun drops off the deck: its next waypoint lies right below the edge.
	brain.set_physics_process(true)
	brain.forced_goal = Vector3(4.0, -4.0, 2.0)
	for x: float in [4.6, 5.0, 5.4, 5.8]:
		bot.global_position = Vector3(x, 0.05, 8.0)
		bot.velocity = Vector3(0, 0, -10)
		bot.head.rotation.y = 0.0
		brain._path = PackedVector3Array()
		brain._repath = 0.0
		var steps := 0
		while steps < 480 and not bot.dead and bot.global_position.y > -6.0 \
				and bot.global_position.distance_to(brain.forced_goal) > 1.5:
			await physics_frame
			steps += 1
		check("mooring: bot drops from the deck onto the gallery at x=%s" % x, steps < 480 and not bot.dead \
				and bot.global_position.y > -6.0, "seconds=%.1f at %s" % [steps / 120.0, bot.global_position])


## A weapon dropped on the other side of the control room wall: the nearest navmesh point touches the wall from inside.
## The bot used to stand there until the drop expired.
func _item_behind_wall(game: Node) -> void:
	game.bots.remove_all()
	await physics_frame
	await physics_frame
	var sync: Node = game.item_sync
	for item: Node in sync.items:                       # Leave the drop as the only item worth a walk.
		sync._respawn_at[item.index] = INF
		item.set_available(false)
	sync._drop_added(sync.DROP_BASE + 900, "weapon_rl", BEHIND_WALL, Vector3.ZERO, 0)
	var bot: CharacterBody3D = game.player_node(game.bots.add_bot(3))
	var brain: Node = bot.get_node("Brain")
	bot.global_position = Vector3(14.0, 3.05, -21.5)
	var wanted := false
	var longest := 0
	var still := 0
	for i in int(8.0 * Engine.physics_ticks_per_second):
		await physics_frame
		wanted = wanted or is_instance_valid(brain._goal_item) and brain._goal_item.index >= sync.DROP_BASE
		still = still + 1 if wanted and Vector2(bot.velocity.x, bot.velocity.z).length() < 0.5 else 0
		longest = maxi(longest, still)
	var seconds := float(longest) / Engine.physics_ticks_per_second
	check("hydro2: bot gives up an item behind a wall", wanted and seconds < 2.0, "wanted=%s still=%.1f s at %s" % [
			wanted, seconds, bot.global_position])
	sync._respawn_at.clear()
	for item: Node in sync.items:
		item.set_available(true)


## Only a grounded arrival on the target level counts; passing underneath it is a failure.
func _route(game: Node, map_id: String, test: Array, heading: float) -> void:
	game.bots.remove_all()
	await physics_frame
	await physics_frame
	seed(713 + int((heading + 3.0) * 100))
	var id: int = game.bots.add_bot(3)
	var bot: CharacterBody3D = game.player_node(id)
	var brain: Node = bot.get_node("Brain")
	var from: Vector3 = test[1]
	var goal: Vector3 = test[2]
	bot.global_position = from + Vector3.UP * 0.05
	bot.velocity = Vector3.ZERO
	bot.head.rotation.y = heading
	brain.forced_goal = goal
	brain._rethink = 0.0
	brain._repath = 0.0
	brain._path = PackedVector3Array()
	var reached := false
	var ticks := 0
	while ticks < int(LIMIT * Engine.physics_ticks_per_second):
		await physics_frame
		ticks += 1
		if bot.is_on_floor() and bot.global_position.distance_to(goal) < 1.2 and absf(bot.global_position.y - goal.y) < 0.5:
			reached = true
			break
	check("%s: %s heading=%.1f" % [map_id, test[0], heading], reached,
			"seconds=%.2f final=%s" % [float(ticks) / Engine.physics_ticks_per_second, bot.global_position])
	check("%s: excessive rise is rejected" % map_id, not brain.terrain.solid_ascent(from, goal + Vector3.UP * 4.0), "height guard")
	if map_id == "mooring":
		check("%s: gap keeps normal flight handling" % test[0], not brain.terrain.solid_ascent(from, goal), "no solid ascent bypass")
