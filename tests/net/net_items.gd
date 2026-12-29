extends SceneTree
## Network item test client: --role a|b|c --name X --port P; launched by tests/net_test.sh.

var args := {}
var game: Node
var me: Node
var w: Node

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		if a[i].begins_with("--"):
			args[a[i].substr(2)] = a[i + 1] if i + 1 < a.size() and not a[i + 1].begins_with("--") else "1"
	_run.call_deferred()

func wait(sec: float) -> void:
	await create_timer(sec).timeout

func out(s: String) -> void:
	print("%s %s" % [args.name, s])

func item(id: String) -> Node:
	return game.items[game.item_sync.index_of(id)]

func go(id: String, stay := 0.3) -> void:
	me.global_position = item(id).global_position + Vector3(0, 0.05, 0)
	me.velocity = Vector3.ZERO
	await wait(stay)
	me.global_position = Vector3(0, 0.1, 30)
	me.velocity = Vector3.ZERO
	await wait(0.2)

func owned_list() -> String:
	var l := []
	for i in w.owned.size():
		if w.owned[i]:
			l.append("%s:%d" % [WeaponDefs.LIST[i].id, w.ammo[i]])
	return ",".join(l)

func _run() -> void:
	game = load("res://game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.join("127.0.0.1", int(args.port), args.name)
	var t := 0.0
	while game.get_local_player() == null:
		await wait(0.1); t += 0.1
		if t > 10.0:
			out("FAIL setup"); quit(1); return
	me = game.get_local_player()
	w = me.get_node("Weapons")
	w.require_capture = false
	await wait(0.5)
	match args.role:
		"a": await _a()
		"b": await _b()
		"c":
			out("LATE rl=%s body=%s health=%s" % [item("weapon_rl").available, item("armor_body").available, item("health").available])
	quit(0)

func _a() -> void:
	out("LOADOUT %s current=%s" % [owned_list(), WeaponDefs.LIST[w.current].id])
	var waited := 0.0                            # B times the respawn from the pickup on, so it has to be there first.
	while game.players.get_child_count() < 2 and waited < 12.0:
		await wait(0.1); waited += 0.1
	await wait(1.0)
	await go("weapon_rl")
	await wait(0.6)
	out("GOT_RL %s current=%s" % [owned_list(), WeaponDefs.LIST[w.current].id])
	await go("ammo_rl")
	out("AMMO_RL %d" % w.ammo[WeaponDefs.index_of("rl")])
	await go("weapon_rg")
	await go("ammo_rg")
	out("RG %d" % w.ammo[WeaponDefs.index_of("rg")])
	await go("armor_body")
	var h0: float = me.health
	await go("health_mega")
	out("VITALS armor=%d health_gain=%d" % [me.armor, me.health - h0])
	await go("health")
	out("HEALTH25_AT_%d available=%s" % [me.health, item("health").available])

	# Splash 100 is halved for self-damage, then armor takes ceil(50 * 0.66) = 33 and health takes 17.
	# Sample health at the shot: Mega decay (1 per second above 100) before then is not rocket damage.
	var a0: float = me.armor
	me.global_position = Vector3(0, 0.1, 30)
	await wait(0.3)
	w.select(WeaponDefs.index_of("rl"))
	await wait(0.55)
	me.camera.rotation.x = -PI / 2 + 0.01
	h0 = me.health
	w.fire()
	await wait(0.4)
	out("ARMOR_ABSORB armor_lost=%d health_lost=%d" % [a0 - me.armor, h0 - me.health])

	# Picking up rail again with 20 rounds (>=10) grants only one extra round.
	await wait(4.0)
	await go("weapon_rg")
	out("RG_AGAIN %d" % w.ammo[WeaponDefs.index_of("rg")])

	# Switch automatically when ammo runs out.
	w.select(WeaponDefs.index_of("rg"))
	await wait(0.55)
	w.ammo[w.current] = 1
	me.camera.rotation.x = 1.2
	Input.action_press("fire")
	await wait(2.5)
	Input.action_release("fire")
	out("OUT_OF_AMMO rg=%d current=%s" % [w.ammo[WeaponDefs.index_of("rg")], WeaponDefs.LIST[w.current].id])
	print("A DONE")
	await wait(4.0)

func _b() -> void:
	var rl := item("weapon_rl")
	var t := 0.0
	while rl.available and t < 10.0:
		await wait(0.05); t += 0.05
	# Start when the weapon disappears. go() then spends 0.7 s standing on it; that is not respawn time.
	var gone := Time.get_ticks_msec() / 1000.0
	await go("weapon_rl", 0.5)
	out("CONTESTED owned_rl=%s available=%s" % [w.owned[WeaponDefs.index_of("rl")], rl.available])
	while not rl.available and Time.get_ticks_msec() / 1000.0 - gone < 8.0:
		await wait(0.05)
	out("RL_RESPAWN after=%.1f" % (Time.get_ticks_msec() / 1000.0 - gone))
	await go("weapon_rl")
	await wait(0.3)
	out("B_GOT_RL %s" % owned_list())
	await wait(3.0)
	out("SEES_BODY_TAKEN %s" % (not item("armor_body").available))
	await wait(8.0)
