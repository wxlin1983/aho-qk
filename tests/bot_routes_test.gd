extends SceneTree
## Real-bot regression coverage for authored ledge and gap links in the shipped maps.
## Uses fresh bots and three headings; a connected navmesh alone cannot prove the jump is traversable.
##   godot --headless --fixed-fps 120 -s tests/bot_routes_test.gd

const PORT := 27984
const HEADINGS := [0.0, 2.1, -2.1]
const LIMIT := 20.0
var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func check(label: String, ok: bool, detail: String) -> void:
	print("%s  %s  (%s)" % ["PASS" if ok else "FAIL", label, detail])
	if not ok:
		fails += 1


func _run() -> void:
	for map_id in ["crusher2", "hydro2", "mooring"]:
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
		for link in game.map.get_node("NavLinks").get_children():
			cases.append([String(link.name), link.global_position, link.get_node("End").global_position])
		if map_id == "crusher2":
			for side in [-1.0, 1.0]:
				cases.append(["full-climb-%s" % side, Vector3(side * 11.2, -3, 8.25), Vector3(side * 6, 0, 8.25)])
				# Along the belt onto the crate, then a right-angle jump to the rim: arriving fast used to overshoot it.
				for z in [10.0, 6.0]:
					cases.append(["belt-climb-%s-%s" % [side, z], Vector3(side * 8.9, -2.2, z), Vector3(side * 6, 0, 8.25)])
		for test: Array in cases:
			for heading: float in HEADINGS:
				await _route(game, map_id, test, heading)
	game.bots.remove_all()
	game.multiplayer.multiplayer_peer.close()
	game.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	game.free()
	current_scene = null
	for i in 4:
		await physics_frame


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
	check("%s: excessive rise is rejected" % map_id, not brain._solid_ascent(from, goal + Vector3.UP * 4.0), "height guard")
	if map_id == "mooring":
		check("%s: gap keeps normal flight handling" % test[0], not brain._solid_ascent(from, goal), "no solid ascent bypass")
