extends SceneTree
## Network client that loses time, launched by tests/net_test.sh against a dedicated server.
##   --name X  --port P
## The server log tells which shots it accepted; the client only knows what it fired.

const STALL_MS := 1000             # Far beyond the 16 physics steps that the engine catches up.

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


## Hold fire through the real input path and return how many shots left the gun.
func burst(w: Node, sec: float) -> int:
	var before: int = w.shots_fired
	Input.action_press("fire")
	await wait(sec)
	Input.action_release("fire")
	await wait(0.3)                    # Let the server answer before the next step.
	return w.shots_fired - before


func _run() -> void:
	game = load("res://game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.join("127.0.0.1", int(args.get("port", "27960")), args.name)
	var t := 0.0
	while game.get_local_player() == null:
		await wait(0.1); t += 0.1
		if t > 10.0:
			print("FAIL setup"); quit(1); return
	await wait(0.5)
	var me: Node = game.get_local_player()
	var w: Node = me.get_node("Weapons")
	var mg := WeaponDefs.index_of("mg")
	var gauntlet := WeaponDefs.index_of("gauntlet")
	w.require_capture = false
	var fired: int = await burst(w, 0.6)
	# 1. The game freezes for a moment, for example while its window is dragged on Windows.
	OS.delay_msec(STALL_MS)
	await wait(0.4)
	var after: int = await burst(w, 0.6)
	print("Z STALL before=%d after=%d" % [fired, after])
	# 2. A weapon change reaches the server too late: repeat what the weapon code sends, with an old tick.
	w.select(gauntlet)
	await wait(0.8)
	w.current = mg
	w._select_model()
	game.combat._select_weapon.rpc_id(1, mg, me.get_node("Net").life_id, Engine.get_physics_frames() - 60)
	await wait(1.0)
	var late: int = await burst(w, 0.6)
	print("Z LATE_SWITCH weapon=%s fired=%d" % [w.def().id, late])
	# 3. The server never gave this weapon: keep the old one instead of asking again and again.
	var rg := WeaponDefs.index_of("rg")
	w.owned[rg] = true
	w.ammo[rg] = 10
	w.select(rg)
	await wait(1.5)
	print("Z NOT_OWNED weapon=%s ammo=%d" % [w.def().id, w.ammo[rg]])
	print("Z TOTAL fired=%d" % w.shots_fired)
	quit(0)
