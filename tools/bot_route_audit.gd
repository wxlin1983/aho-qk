extends SceneTree
## Audit routes highlighted by long bot matches using real player physics and fresh bots.
## Unlike navigation connectivity, success requires a grounded arrival on the destination level.
##   bash tests/with_test_data.sh godot --headless --fixed-fps 120 -s tools/bot_route_audit.gd -- hydro2 dock2 crusher2
##   Use -- cold for the teleporter loops, or -- map=<id> [port=N] for every route of one map (tools/map_build.sh).

var port := 28180
const LIMIT := 60.0
const HEADINGS := [0.0, 2.1, -2.1]
## Planned route loops; run with -- cold after generating the matching scenes and gate models.
const COLD_CASES := {
	"foundry2": [
		["casting-to-balcony-foot", Vector3(-8, 0, 37.5), Vector3(-22, 0, -18), true],
		["balcony-foot-to-casting", Vector3(-23, 0, -25), Vector3(-5, 0, 38.5), true,
				AABB(Vector3(-12.7, -0.2, 39.5), Vector3(1.4, 2.0, 3.0))],
		["casting-rear-to-service-loop", Vector3(-10, 0, 41), Vector3(-22, 0, 33), false,
				AABB(Vector3(-12.7, -0.2, 39.5), Vector3(1.4, 2.0, 3.0))],
		["service-loop-to-casting-rear", Vector3(-22, 0, 33), Vector3(-10, 0, 41), false,
				AABB(Vector3(-12.7, -0.2, 39.5), Vector3(1.4, 2.0, 3.0))],
	],
	"hydro2": [
		["seedling-to-pump", Vector3(-20, 9, -31), Vector3(1, -1, -13), true],
		["pump-to-seedling", Vector3(-3, -1, -10), Vector3(0, 9, -32), true],
	],
	"crusher2": [
		["east-roof-to-west", Vector3(26, 8, 3), Vector3(-26, 8, 2), true],
		["west-roof-to-east", Vector3(-26, 8, 3), Vector3(26, 8, 2), true],
		["west-tunnel-to-east-roof", Vector3(-28, -4.5, 22.5), Vector3(24, 8, -10), true],
		["east-tunnel-to-west-roof", Vector3(28, -4.5, 22.5), Vector3(-24, 8, -8), true],
	],
	"tower2": [
		["shaft-to-south-deck", Vector3(24.6, 0, -3), Vector3(-6, 12, 18), true],
		["south-deck-to-rail", Vector3(-8, 12, 19), Vector3(9.5, 12, -16.5), false],
	],
}
const CASES := {
	"hydro2": [
		["east-stair-north", Vector3(12, 3, -17), Vector3(7, 6, -13)],
		["east-stair-south", Vector3(12, 3, -8), Vector3(7, 6, -13)],
		["stuck-to-stair", Vector3(10.501, 3.05, -15.65), Vector3(7, 6, -13)],
		["north-room-from-terrace", Vector3(4, 9, -25.5), Vector3(2, 9, -33)],
		["north-room-return", Vector3(2, 9, -33), Vector3(4, 9, -25.5)],
	],
	"dock2": [
		["east-bank-to-platform", Vector3(26, 0.5, 16), Vector3(31, 3, 10)],
		["east-platform-to-bank", Vector3(31, 3, 10), Vector3(26, 0.5, 16)],
		["west-bank-to-platform", Vector3(-26, 0.5, 16), Vector3(-31, 3, 10)],
		["west-platform-to-bank", Vector3(-31, 3, 10), Vector3(-26, 0.5, 16)],
	],
	"crusher2": [
		["east-roof-north", Vector3(26, 8, 4), Vector3(26, 8, -18)],
		["west-roof-north", Vector3(-26, 8, 4), Vector3(-26, 8, -18)],
		["east-roof-from-floor", Vector3(26, 0, -8), Vector3(26, 8, -18)],
	],
}
var fails := 0
var count := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var ids := OS.get_cmdline_user_args()
	var cases := CASES
	for a in ids.duplicate():
		if a.begins_with("port="):
			port = int(a.trim_prefix("port="))
			ids.remove_at(ids.find(a))
	if not ids.is_empty() and ids[0].begins_with("map="):
		var id := ids[0].trim_prefix("map=")
		cases = {id: CASES.get(id, []) + COLD_CASES.get(id, [])}
		ids = PackedStringArray([id] if not cases[id].is_empty() else [])
		if ids.is_empty():
			print("ALL PASS (0 routes)")
			quit()
			return
	elif not ids.is_empty() and ids[0] == "cold":
		ids.remove_at(0)
		cases = COLD_CASES
	if ids.is_empty():
		ids = PackedStringArray(cases.keys())
	for map_id in ids:
		if not cases.has(map_id):
			printerr("Unknown route audit map: ", map_id)
			quit(2)
			return
		var game: Node = load("res://game.tscn").instantiate()
		root.add_child(game)
		current_scene = game
		if game.host(port, false, "", {"map": map_id, "fraglimit": 0, "timelimit": 0}) != OK:
			quit(2)
			return
		game.get_node("LanDiscovery").queue_free()
		game.bots.add_bot(3)
		for i in 600:
			if game.bots.nav.baked:
				break
			await physics_frame
		if not game.bots.nav.baked:
			printerr("Navigation not ready: ", map_id)
			quit(2)
			return
		for test: Array in cases[map_id]:
			for heading: float in HEADINGS:
				await _route(game, map_id, test, heading)
		game.bots.remove_all()
		game.multiplayer.multiplayer_peer.close()
		game.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		game.free()
		current_scene = null
		for i in 4:
			await physics_frame
	print("ALL PASS (%d routes)" % count if fails == 0 else "FAILURES (%d/%d routes)" % [fails, count])
	quit(1 if fails else 0)


func _route(game: Node, map_id: String, test: Array, heading: float) -> void:
	game.bots.remove_all()
	await physics_frame
	await physics_frame
	seed(713 + int((heading + 3.0) * 100))
	var id: int = game.bots.add_bot(3)
	var bot: CharacterBody3D = game.player_node(id)
	var brain: Node = bot.get_node("Brain")
	bot.global_position = test[1] + Vector3.UP * 0.05
	bot.velocity = Vector3.ZERO
	bot.head.rotation.y = heading
	brain.forced_goal = test[2]
	brain._path = PackedVector3Array()
	brain._rethink = 0.0
	brain._repath = 0.0
	var reached := false
	var used_portal := false
	var passed_required := false
	var previous := bot.global_position
	var ticks := 0
	var contacts := {}
	while ticks < int(LIMIT * Engine.physics_ticks_per_second):
		await physics_frame
		ticks += 1
		used_portal = used_portal or previous.distance_to(bot.global_position) > 20.0
		previous = bot.global_position
		if test.size() > 4:
			passed_required = passed_required or test[4].has_point(bot.global_position + Vector3.UP * 0.3)
		if bot.is_on_floor() and bot.global_position.distance_to(test[2]) < 1.2 and absf(bot.global_position.y - test[2].y) < 0.5:
			reached = true
			break
		for i in bot.get_slide_collision_count():
			var hit: KinematicCollision3D = bot.get_slide_collision(i)
			if hit.get_collider() and absf(hit.get_normal().y) < 0.5:
				var key := String(hit.get_collider().name)
				contacts[key] = contacts.get(key, 0) + 1
	if test.size() > 3 and test[3]:
		reached = reached and used_portal
	if test.size() > 4:
		reached = reached and passed_required
	count += 1
	if not reached:
		fails += 1
	print("%s map=%s route=%s heading=%.1f seconds=%.2f portal=%s final=%s" % [
			"PASS" if reached else "FAIL", map_id, test[0], heading,
			float(ticks) / Engine.physics_ticks_per_second, used_portal, bot.global_position])
	if not reached:
		print("ROUTE_CONTACTS ", JSON.stringify(contacts))
