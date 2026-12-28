extends SceneTree
## Network split-screen test launched by tests/net_test.sh:
##   host: enable split logic headlessly, move 2P with fake input, and report health/scores.
##   client: observe 2P identity/model/motion and verify authoritative rail damage.
##   --port P

const PadInput := preload("res://core/pad_input.gd")
const CombatInput := preload("res://tests/net/combat_input.gd")

var args := {}
var game: Node


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		if a[i].begins_with("--"):
			args[a[i].substr(2)] = a[i + 1] if i + 1 < a.size() and not a[i + 1].begins_with("--") else "1"
	_run.call_deferred()


func wait(sec: float) -> void:
	await create_timer(sec).timeout


func out(s: String) -> void:
	print("%s %s" % [args.role.to_upper(), s])


func _run() -> void:
	game = load("res://game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	if args.role == "host":
		await _host()
	else:
		await _client()
	game.leave()
	await wait(0.2)
	quit()


func _host() -> void:
	game.host(int(args.port), true, "一號", {"map": "arena", "fraglimit": 0, "timelimit": 0, "split": true,
			"guest_name": "二號", "pads": [PadInput.NONE, PadInput.NONE]})
	await wait(0.5)
	var p2: Node = game.player_node(game.GUEST_ID)
	game.get_local_player().global_position = Vector3(30, 0.1, 30)    # Move 1P out of the rail line.
	p2.global_position = Vector3(0, 0.1, 20)
	p2.head.rotation.y = 0.0
	# After the client joins, move 2P forward for one second so the client observes motion.
	var t := 0.0
	while game.roster.size() < 3 and t < 15.0:
		await wait(0.1); t += 0.1
	await wait(1.0)
	p2.pad.fake = {"ly": -1.0}
	await wait(1.0)
	p2.pad.fake = {"ly": 0.0}
	out("P2_STOPPED %.2f %.2f %.2f" % [p2.global_position.x, p2.global_position.y, p2.global_position.z])
	t = 0.0
	while not p2.dead and t < 10.0:
		await wait(0.1); t += 0.1
	await wait(0.3)
	out("P2 hp=%.0f dead=%s guest_deaths=%d" % [p2.health, p2.dead, game.roster[game.GUEST_ID].deaths])
	await wait(1.5)


func _client() -> void:
	game.join("127.0.0.1", int(args.port), "三號")
	var t := 0.0
	while (game.get_local_player() == null or game.player_node(2_000_001) == null) and t < 10.0:
		await wait(0.1); t += 0.1
	var me: Node = game.get_local_player()
	var p2: Node = game.player_node(2_000_001)
	if p2 == null:
		out("NO_P2")
		return
	await wait(0.5)
	out("SEE_P2 name=%s model=%s local=%s" % [p2.display_name, p2.has_node("Model"), p2.is_local()])
	var start: Vector3 = p2.global_position
	await wait(2.5)
	out("P2_MOVED %.1f" % p2.global_position.distance_to(start))
	# Move 5 m in front of 2P and fire two rail shots.
	var w: Node = me.get_node("Weapons")
	w.require_capture = false
	await CombatInput.equip(game, me, "rg")
	me.global_position = p2.global_position + Vector3(0, 0, 5)
	me.velocity = Vector3.ZERO
	await wait(0.6)
	for i in 2:
		var d: Vector3 = p2.global_position + Vector3(0, 1.0, 0) - me.camera.global_position
		me.head.rotation.y = atan2(-d.x, -d.z)
		me.camera.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
		CombatInput.fire(w)
		await wait(1.6)
	var s: Dictionary = {}
	for e in game.scores:
		if e.name == "三號":
			s = e
	out("SCORE frags=%d" % s.get("frags", -1))
	out("P2_PROXY_DEAD %s" % p2.dead)
