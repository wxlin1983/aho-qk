extends SceneTree
## Powerups and death drops across two peers: --role host|client --port P; launched by tests/net_test.sh.
## A client drops a weapon acquired from the map; both peers must see the same drops.

const CombatInput := preload("res://tests/net/combat_input.gd")

var args := {}
var game: Node


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in range(0, a.size() - 1, 2):
		args[a[i].substr(2)] = a[i + 1]
	_run.call_deferred()


func wait(sec: float) -> void:
	await create_timer(sec).timeout


func out(s: String) -> void:
	print("%s %s" % [String(args.role).to_upper(), s])


func drops() -> String:
	var l := []
	for d in game.item_sync.drops.values():
		l.append(d.item_id)
	l.sort()
	return ",".join(l)


func _run() -> void:
	game = load("res://game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	if args.role == "host":
		await _host()
	else:
		await _client()
	quit(0)


func _host() -> void:
	game.host(int(args.port), true, "H", {"map": "arena", "fraglimit": 0, "timelimit": 0})
	var t := 0.0
	while game.roster.size() < 2 and t < 15.0:
		await wait(0.1); t += 0.1
	var cid := 0
	for id in game.roster:
		if id != 1:
			cid = id
	await wait(1.5)
	game.get_local_player().global_position = Vector3(-30, 0.1, 30)
	game.powerups.give(cid, "quad", 25.0)
	await wait(1.0)
	game._kill(cid, 1, "rl")
	await wait(1.5)
	out("DROPS %s" % drops())
	for d in game.item_sync.drops.values():
		if d.item_id == "quad":
			out("QUAD_AT %.2f %.2f %.2f" % [d.global_position.x, d.global_position.y, d.global_position.z])
			game.get_local_player().global_position = d.global_position + Vector3(0, 0.05, 0)
	await wait(1.0)
	out("HOST_QUAD %s" % game.get_local_player().has_powerup("quad"))
	await wait(3.0)


func _client() -> void:
	game.join("127.0.0.1", int(args.port), "C")
	var t := 0.0
	while game.get_local_player() == null and t < 10.0:
		await wait(0.05); t += 0.05
	var me: Node = game.get_local_player()
	await wait(0.4)
	await CombatInput.equip(game, me, "rl")
	me.global_position = Vector3(0, 0.1, 30)
	t = 0.0
	while not me.has_powerup("quad") and t < 5.0:
		await wait(0.05); t += 0.05
	out("QUAD %s scale=%.0f" % [me.has_powerup("quad"), me.damage_scale()])
	t = 0.0
	while not me.dead and t < 5.0:
		await wait(0.05); t += 0.05
	await wait(1.0)
	out("DROPS %s quad=%s" % [drops(), me.has_powerup("quad")])
	for d in game.item_sync.drops.values():
		if d.item_id == "quad":
			out("QUAD_AT %.2f %.2f %.2f" % [d.global_position.x, d.global_position.y, d.global_position.z])
	await wait(1.6)
	out("AFTER %s host_quad=%s" % [drops(), game.player_node(1).has_powerup("quad")])
