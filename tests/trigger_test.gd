extends SceneTree
## Teleporter and hazard tests (maps/teleporter.gd, maps/hazard.gd) on Arena with nodes added at runtime:
## TeleportPlayer speed/facing/hold, telefrag credit and the server's exit check, lava damage with armor,
## lethal hazard scoring, bot navigation links and carving, and a bot walking through a teleporter.
##   godot --headless -s tests/trigger_test.gd

const PORT := 27987
const Teleporter := preload("res://maps/teleporter.gd")
const JumpPad := preload("res://maps/jump_pad.gd")
const Hazard := preload("res://maps/hazard.gd")
const VoidGuard := preload("res://maps/void_guard.gd")
const U := 32.0
const GATE := Vector3(-40, 0, 65)
const EXIT := Vector3(40, 0, 65)
const LAVA := Vector3(0, 0, 52)        # Box center on the floor.
const KILL := Vector3(14, 0, 52)
const PAD := Vector3(-14, 0, 52)

var game: Node
var me: CharacterBody3D
var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func check(name: String, ok: bool, detail: String) -> void:
	print("%s  %s  (%s)" % ["PASS" if ok else "FAIL", name, detail])
	if not ok: fails += 1


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func ups(b: CharacterBody3D) -> float:
	return Vector2(b.velocity.x, b.velocity.z).length() * U


## Put a player somewhere at rest, alive, with the given health and armor (server and node agree).
func place(b: CharacterBody3D, pos: Vector3, health := 100.0, armor := 0.0) -> void:
	var id := int(str(b.name))
	if game.roster[id].dead:
		game.respawn_player(id)
		await frames(2)
	game.roster[id].health = health
	game.roster[id].armor = armor
	b.health = health
	b.armor = armor
	b.global_position = pos
	b.velocity = Vector3.ZERO
	b.reset_physics_interpolation()
	await frames(1)


## Offline practice: teleport works, a lethal hazard respawns, lava follows the F4 self-damage switch.
func _offline() -> void:
	var arena: Node3D = load("res://maps/arena.tscn").instantiate()
	root.add_child(arena)
	var p: CharacterBody3D = arena.get_node("Player")
	var tele: Area3D = Teleporter.new()
	tele.destination = EXIT
	tele.exit_yaw = -PI / 2
	arena.add_child(tele)
	tele.global_transform = Transform3D(Basis(Vector3.UP, -PI / 2), GATE)
	var lava: Area3D = Hazard.new()
	lava.kind = "lava"
	lava.size = Vector3(4, 1.5, 4)
	arena.add_child(lava)
	lava.global_position = LAVA
	var kill: Area3D = Hazard.new()
	kill.size = Vector3(4, 3, 4)
	arena.add_child(kill)
	kill.global_position = KILL
	await frames(5)
	p.global_position = GATE + Vector3(0.2, 0.05, 0)
	await frames(3)
	check("Offline teleport", p.global_position.distance_to(EXIT) < 1.0, "pos=%s" % p.global_position)
	p.self_damage = false
	p.health = 100.0
	p.global_position = LAVA + Vector3(0, 0.05, 0)
	await frames(3)
	check("Offline lava off with F4 self-damage off", is_equal_approx(p.health, 100.0), "health=%.0f" % p.health)
	p.global_position = Vector3(0, 0.05, 30)
	await frames(90)
	p.self_damage = true
	p.global_position = LAVA + Vector3(0, 0.05, 0)
	await frames(3)
	check("Offline lava burns with self-damage on", is_equal_approx(p.health, 70.0), "health=%.0f" % p.health)
	p.global_position = KILL + Vector3(0, 0.05, 0)
	await frames(3)
	check("Offline lethal hazard respawns", p.global_position.distance_to(KILL) > 5.0 and is_equal_approx(p.health, 100.0),
			"pos=%s health=%.0f" % [p.global_position, p.health])
	var guard := VoidGuard.new()
	guard.floor_y = -64.0
	arena.add_child(guard)
	p.self_damage = false
	await frames(65)             # The previous lethal hazard has a 500 ms report debounce.
	p.global_position = Vector3(0, -100, 0)
	p.velocity = Vector3(0, -200, 0)
	await frames(30)
	check("Offline out-of-map fall respawns with self damage disabled", p.global_position.y > -10,
			"position=%s" % p.global_position)
	arena.queue_free()
	await frames(2)


func _run() -> void:
	await _offline()
	game = load("res://game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	check("Host starts", game.host(PORT, true, "tester", {"map": "arena", "fraglimit": 0, "timelimit": 0}) == OK,
			"port %d" % PORT)
	await create_timer(0.3).timeout
	me = game.get_local_player()
	check("Local player", me != null, "")

	# Gate walks east (+x) at (-40, 0, 65); exit faces east at (40, 0, 65). Godot yaw for +x is -PI/2.
	var tele: Area3D = Teleporter.new()
	tele.name = "TeleTest"
	tele.destination = EXIT
	tele.exit_yaw = -PI / 2
	game.map.add_child(tele)
	tele.global_transform = Transform3D(Basis(Vector3.UP, -PI / 2), GATE)
	# A chain that goes away from the destination first must still beat the direct walking route.
	for row: Array in [[Vector3(-40, 0, 30), Vector3(40, 0, -30)], [Vector3(40, 0, -23), Vector3(-40, 0, -25)]]:
		var chain := Teleporter.new()
		chain.destination = row[1]
		game.map.add_child(chain)
		chain.global_position = row[0]
	var lava: Area3D = Hazard.new()
	lava.name = "LavaTest"
	lava.kind = "lava"
	lava.size = Vector3(4, 1.5, 4)
	game.map.add_child(lava)
	lava.global_position = LAVA
	var kill: Area3D = Hazard.new()
	kill.name = "KillTest"
	kill.kind = "kill"
	kill.size = Vector3(4, 3, 4)
	game.map.add_child(kill)
	kill.global_position = KILL
	await frames(2)

	# ---- TeleportPlayer: walk into the gate from 3 m west.
	await place(me, GATE + Vector3(-2, 0.05, 0))
	me.head.rotation = Vector3(0, PI / 2, 0)        # Look west: the exit must override the view.
	me.camera.rotation = Vector3(0.4, 0, 0)
	me.velocity = Vector3(320.0 / U, 0, 0)
	var jumped := false
	for i in 60:
		await physics_frame
		if me.global_position.x > 30.0:
			jumped = true
			break
	check("Teleport moves to the exit", jumped and me.global_position.distance_to(EXIT) < 1.0,
			"pos=%s" % me.global_position)
	check("Teleport speed 400 ups", absf(ups(me) - 400.0) < 8.0, "%.0f ups" % ups(me))
	var fwd: Vector3 = -me.head.global_transform.basis.z
	check("Teleport faces exit_yaw, level pitch", fwd.dot(Vector3.RIGHT) > 0.99 and absf(me.camera.rotation.x) < 0.01,
			"forward=%s pitch=%.2f" % [fwd, me.camera.rotation.x])
	check("Teleport velocity along exit facing", me.velocity.normalized().dot(Vector3.RIGHT) > 0.99, "vel=%s" % me.velocity)
	await frames(10)                                   # ~83 ms: inside the 160 ms no-friction hold.
	check("No ground friction during the 160 ms hold", ups(me) > 390.0, "%.0f ups" % ups(me))
	await frames(60)
	check("Friction resumes after the hold", ups(me) < 300.0, "%.0f ups" % ups(me))

	# ---- Lava: 30 per hit, every 0.7 s, armor absorbs 2/3.
	await place(me, LAVA + Vector3(0, 0.05, 0))
	await frames(3)
	check("Lava burns 30 on contact", is_equal_approx(game.roster[1].health, 70.0), "health=%.0f" % game.roster[1].health)
	await frames(int(0.75 * 120))
	check("Lava burns again after 0.7 s", is_equal_approx(game.roster[1].health, 40.0), "health=%.0f" % game.roster[1].health)
	await place(me, Vector3(0, 0.05, 30))
	await frames(int(0.75 * 120))                      # Let this player's burn timer run out.
	await place(me, LAVA + Vector3(0, 0.05, 0), 100.0, 100.0)
	await frames(3)
	check("Armor absorbs lava like weapon damage", is_equal_approx(game.roster[1].health, 90.0)
			and is_equal_approx(game.roster[1].armor, 80.0), "health=%.0f armor=%.0f" % [game.roster[1].health, game.roster[1].armor])
	await place(me, Vector3(0, 0.05, 30))
	await frames(int(0.75 * 120))
	var lf: int = game.roster[1].frags
	await place(me, LAVA + Vector3(0, 0.05, 0), 25.0)
	await frames(3)
	check("Dying in lava costs a frag", game.roster[1].dead and game.death_text(1) == "你掉進熔漿了"
			and game.roster[1].frags == lf - 1, "dead=%s text=%s frags %d -> %d" % [game.roster[1].dead,
			game.death_text(1), lf, game.roster[1].frags])

	# ---- Lethal hazard: kills through any health and armor, scores as a suicide.
	await place(me, Vector3(0, 0.05, 30), 200.0, 200.0)
	var f0: int = game.roster[1].frags
	var d0: int = game.roster[1].deaths
	await place(me, KILL + Vector3(0, 0.05, 0), 200.0, 200.0)
	await frames(3)
	check("Lethal hazard kills at 200/200", game.roster[1].dead, "dead=%s" % game.roster[1].dead)
	check("Lethal hazard scores -1", game.roster[1].frags == f0 - 1, "frags %d -> %d" % [f0, game.roster[1].frags])
	check("Lethal hazard death text", game.death_text(1) == "你掉進危險區了", game.death_text(1))
	await frames(30)
	check("One kill per hazard death", game.roster[1].deaths == d0 + 1 and game.roster[1].frags == f0 - 1,
			"deaths %d -> %d frags=%d" % [d0, game.roster[1].deaths, game.roster[1].frags])

	# Respawning after the repeat guard (0.5 s) must not kill again through a stale overlap.
	await create_timer(0.6).timeout
	game.respawn_player(1)
	await frames(10)
	check("Respawn after a hazard death stays alive", not game.roster[1].dead and game.roster[1].deaths == d0 + 1,
			"dead=%s deaths %d -> %d" % [game.roster[1].dead, d0, game.roster[1].deaths])

	# ---- Dying on a jump pad or in a gate must not launch or teleport the next life (the signal comes late).
	var pad: Area3D = JumpPad.new()
	pad.apex = PAD + Vector3(0, 8, -6)
	game.map.add_child(pad)
	pad.global_position = PAD
	await place(me, PAD + Vector3(0, 0.05, 1.8))
	me.velocity = Vector3(0, 0, -10)
	var top := 0.0
	for i in 60:
		await physics_frame
		top = maxf(top, me.velocity.y)
	check("Jump pad launches", top > 15.0, "up=%.1f m/s" % top)
	for spot: Vector3 in [PAD, GATE]:
		await place(me, Vector3(0, 0.05, 30))
		game._kill(1, 1, "rl")
		await frames(3)
		me.global_position = spot + Vector3(0, 0.05, 0)
		await frames(90)
		game.respawn_player(1)
		var born := me.global_position
		var fastest := 0.0
		for i in 20:
			await physics_frame
			fastest = maxf(fastest, me.velocity.length() * U)
		check("New life is not caught by the old %s" % ("pad" if spot == PAD else "gate"),
				fastest < 320.0 and me.global_position.distance_to(born) < 2.0, "%.0f ups, moved %.1f m" % [
				fastest, me.global_position.distance_to(born)])
	pad.free()

	# ---- Bot navigation: links and carving (navigation bakes when the first bot joins).
	var bid: int = game.bots.add_bot(4)
	var nav: Node = game.bots.nav
	for i in 600:
		if nav.baked:
			break
		await physics_frame
	var bot: CharacterBody3D = game.players.get_node(str(bid))
	var tlinks: Array = nav.link_info.filter(func(l): return l[2] == "teleport")
	check("Navigation has teleport links", tlinks.size() == 3 and tlinks.any(func(l): return l[1].distance_to(EXIT) < 1.0),
			"links=%s" % [tlinks])
	var chain_route: PackedVector3Array = nav.path(Vector3(-40, 0, 35), Vector3(-40, 0, -15))
	var jumps := 0
	for i in range(1, chain_route.size()):
		if chain_route[i - 1].distance_to(chain_route[i]) > 60:
			jumps += 1
	check("Portal chain beats walking even when its first exit is farther away", jumps == 2 and nav.travel_distance(chain_route) < 30,
			"jumps=%d travel=%.1f" % [jumps, nav.travel_distance(chain_route)])
	check("Pickup shortlist distance includes portal chains", nav.estimate_distance(Vector3(-40, 0, 35), Vector3(-40, 0, -15)) < 30,
			"estimate=%.1f" % nav.estimate_distance(Vector3(-40, 0, 35), Vector3(-40, 0, -15)))
	var reverse: PackedVector3Array = nav.path(Vector3(-40, 0, -15), Vector3(-40, 0, 35))
	check("One-way portal chain cannot be traversed backwards", nav.travel_distance(reverse) > 45,
			"travel=%.1f" % nav.travel_distance(reverse))
	var near: Vector3 = nav.closest(LAVA)
	check("Lava is carved out of the navmesh", Vector2(near.x - LAVA.x, near.z - LAVA.z).length() > 2.0,
			"closest=%s" % near)
	var drops: Array = nav.link_info.filter(func(l): return l[2] == "drop" and nav._in_hazard(l[1]))
	check("No drop link lands in a hazard", drops.is_empty(), "%d" % drops.size())

	# ---- Telefrag: the bot stands on the exit when the local player teleports in.
	var brain: Node = bot.get_node("Brain")
	brain.forced_goal = EXIT
	await place(bot, EXIT + Vector3(0, 0.05, 0))
	var frags_before: int = game.roster[1].frags
	await place(me, GATE + Vector3(-1.5, 0.05, 0))
	me.velocity = Vector3(320.0 / U, 0, 0)
	await frames(20)
	check("Telefrag kills the player at the exit", game.roster[bid].dead, "bot dead=%s" % game.roster[bid].dead)
	check("Telefrag credits the teleporter", game.roster[1].frags == frags_before + 1,
			"frags %d -> %d" % [frags_before, game.roster[1].frags])

	# ---- The server rejects a telefrag far from any teleporter exit.
	await place(bot, Vector3(0, 0.05, 30))
	game.report_damage(bot, 100000.0, Vector3.ZERO, "telefrag", me)
	await frames(3)
	check("Telefrag away from an exit is rejected", not game.roster[bid].dead, "bot dead=%s" % game.roster[bid].dead)

	# ---- Bots die in hazards too (server-simulated).
	await place(bot, KILL + Vector3(0, 0.05, 0))
	await frames(3)
	check("Bot dies in a lethal hazard", game.roster[bid].dead, "dead=%s" % game.roster[bid].dead)

	# ---- A bot takes the teleporter when it is the short way.
	# The player waits beyond BotBrain.VIEW_RANGE: a bot that sees an enemy fights, and its dodging and jumping
	# carried it past the gate or the goal in about one run out of five.
	await place(me, Vector3(0, 0.05, -20))
	await place(bot, GATE + Vector3(-6, 0.05, 0))
	brain.forced_goal = EXIT + Vector3(6, 0, -4)
	brain._path = PackedVector3Array()
	brain._rethink = 0.0
	var max_step := 0.0
	var prev := bot.global_position
	var arrived := -1.0
	var fought := false
	for i in 120 * 8:
		await physics_frame
		max_step = maxf(max_step, bot.global_position.distance_to(prev))
		prev = bot.global_position
		fought = fought or brain._enemy != null
		if bot.global_position.distance_to(brain.forced_goal) < 1.6:
			arrived = i / 120.0
			break
	check("Bot walks through the teleporter", arrived >= 0.0 and arrived < 4.0 and max_step > 30.0,
			"arrived=%.1f s largest_step=%.1f m fought=%s" % [arrived, max_step, fought])

	# A fast body can skip a finite hazard Area3D; position checks must still end the life exactly once.
	var guard := VoidGuard.new()
	guard.floor_y = -64.0
	game.map.add_child(guard)
	brain.set_physics_process(false)
	var deaths_before: int = game.roster[bid].deaths
	await place(bot, Vector3(0, -100, 0))
	bot.velocity = Vector3(0, -200, 0)
	await frames(30)
	check("Out-of-map bot dies through normal hazard scoring", game.roster[bid].dead and game.roster[bid].deaths == deaths_before + 1,
			"dead=%s deaths=%d" % [game.roster[bid].dead, game.roster[bid].deaths])
	await frames(30)
	check("Boundary does not repeatedly score a dead bot", game.roster[bid].deaths == deaths_before + 1,
			"deaths=%d" % game.roster[bid].deaths)
	print("\n%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	game.leave()
	await create_timer(0.6).timeout                    # Let teleport effects finish so nothing leaks at exit.
	quit(1 if fails else 0)
