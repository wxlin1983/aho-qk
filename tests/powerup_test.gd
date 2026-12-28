extends SceneTree
## Powerups and items dropped on death: godot --headless -s tests/powerup_test.gd.
## Runs a listen server with one human and one idle bot in this process, then the offline practice map.

const PORT := 27993
const BotBrain := preload("res://bots/bot_brain.gd")

var fails := 0
var game: Node
var me: Node
var bot: Node
var sync: Node
var pw: Node


func _initialize() -> void:
	_run.call_deferred()


func check(name: String, ok: bool, detail := "") -> void:
	print("%s  %s  (%s)" % ["PASS" if ok else "FAIL", name, detail])
	if not ok: fails += 1


func frames(sec: float) -> void:
	for i in roundi(sec * Engine.physics_ticks_per_second):
		await physics_frame


func heal(id: int, health := 100.0, armor := 0.0) -> void:
	game.roster[id].health = health
	game.roster[id].armor = armor
	game.send_health(id)


## Health lost by a player when the given hit is reported.
func hit(victim: Node, attacker: Node, amount: float, weapon: String, splash := false) -> float:
	var id: int = game.id_of(victim)
	heal(id)
	victim.take_damage(amount, attacker, Vector3.RIGHT, weapon, splash)
	return 100.0 - game.roster[id].health


func respawn(p: Node) -> void:
	game.respawn_player(game.id_of(p))
	await frames(0.1)


func _run() -> void:
	game = load("res://game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.host(PORT, true, "H", {"map": "arena", "fraglimit": 0, "timelimit": 0, "bots": 1, "botskill": 5})
	while game.players.get_child_count() < 2:
		await physics_frame
	me = game.get_local_player()
	for p in game.players.get_children():
		if p.is_bot:
			bot = p
	bot.get_node("Brain").set_physics_process(false)
	sync = game.item_sync
	pw = game.powerups
	var w: Node = me.get_node("Weapons")
	w.require_capture = false
	await frames(0.3)
	var bot_id: int = game.id_of(bot)
	bot.global_position = Vector3(-12, 0.1, 40)

	# Map pickup.
	var idx: int = sync.index_of("quad")
	var item: Node = sync.item_at(idx)
	var first: float = sync.respawn_left(idx)
	check("Powerup is absent at the start and appears after 30-60 s", not item.available and first > 29.0 and first <= 60.0, "%.1f s" % first)
	sync._respawn_at[idx] = 0.0
	await frames(0.1)
	check("Powerup appears", item.available)
	me.global_position = item.global_position + Vector3(0, 0.05, 0)
	await frames(0.2)
	check("Quad lasts 30 s and respawns after 120 s", me.has_powerup("quad") and me.powerup_left("quad") > 28.5
			and absf(sync.respawn_left(idx) - 120.0) < 1.0 and pw.has(1, "quad"), "left=%.1f respawn=%.1f" % [me.powerup_left("quad"), sync.respawn_left(idx)])
	me.global_position = Vector3(0, 0.1, 30)

	# Quad: three times the damage from the shooter's own hit and on the server.
	w.current = WeaponDefs.index_of("mg")
	heal(bot_id)
	w._hurt(bot, 7.0, Vector3.RIGHT)
	check("Quad triples damage", absf(game.roster[bot_id].health - 79.0) < 0.1, "health=%.1f" % game.roster[bot_id].health)
	heal(bot_id, 200.0, 200.0)
	bot.take_damage(300.0, me, Vector3.RIGHT, "rl")
	check("Server accepts a 300 damage quad rocket", absf(400.0 - game.roster[bot_id].health - game.roster[bot_id].armor - 300.0) < 1.5, "")
	pw.clear(1)
	await frames(0.05)
	check("Quad ends", not me.has_powerup("quad") and me.damage_scale() == 1.0)
	game.roster[1].quad_end = -INF
	heal(bot_id, 200.0, 200.0)
	bot.take_damage(300.0, me, Vector3.RIGHT, "rl")
	check("Without quad the report is clamped to 200", absf(400.0 - game.roster[bot_id].health - game.roster[bot_id].armor - 200.0) < 1.5, "")

	# Haste: real run speed and machinegun cadence.
	var plain := await _run_and_fire(w)
	pw.give(1, "haste", 30.0)
	var fast := await _run_and_fire(w)
	check("Haste runs at 416 ups", absf(plain[0] - 320.0) < 3.0 and absf(fast[0] - 416.0) < 4.0, "%.0f -> %.0f" % [plain[0], fast[0]])
	check("Haste fires 1.3 times as fast", absf(float(fast[1]) / plain[1] - 1.3) < 0.08, "%d -> %d" % [plain[1], fast[1]])
	pw.clear(1)

	# Regeneration.
	pw.give(1, "regen", 30.0)
	heal(1, 50.0)
	game._decay_vitals()
	var h1: float = game.roster[1].health
	heal(1, 99.0)
	game._decay_vitals()
	var h2: float = game.roster[1].health
	game._decay_vitals()
	var h3: float = game.roster[1].health
	heal(1, 198.0)
	game._decay_vitals()
	check("Regeneration adds 15 up to 110, then 5 up to 200", h1 == 65.0 and h2 == 110.0 and h3 == 115.0 and game.roster[1].health == 200.0, "%s %s %s" % [h1, h2, h3])
	pw.clear(1)
	game._decay_vitals()
	check("Decay resumes afterwards", game.roster[1].health == 199.0)

	# Battle suit.
	pw.give(1, "battlesuit", 30.0)
	me.velocity = Vector3.ZERO
	var direct := hit(me, bot, 40.0, "mg")
	me.velocity = Vector3.ZERO
	var splash := hit(me, me, 80.0, "rl", true)
	check("Battle suit halves direct hits", direct == 20.0, "lost=%.1f" % direct)
	check("Battle suit ignores splash but keeps the push", splash == 0.0 and me.velocity.length() > 5.0, "lost=%.1f speed=%.1f" % [splash, me.velocity.length()])
	game._damage(1, 10.0, Vector3.ZERO, "falling", 1)
	game._damage(1, 30.0, Vector3.ZERO, "lava", 1)
	check("Battle suit ignores falling and lava", game.roster[1].health == 100.0)
	pw.clear(1)

	# Invisible players and bots.
	pw.give(1, "invis", 30.0)
	w.last_fire = -10000
	var brain: Node = bot.get_node("Brain")
	var far: bool = brain._hidden(me, 15.0)
	var near: bool = brain._hidden(me, 2.0)
	w.last_fire = Time.get_ticks_msec()
	check("Bots miss a distant invisible player until they shoot", far and not near and not brain._hidden(me, 15.0))
	pw.clear(1)

	# Death drops.
	var rl := WeaponDefs.index_of("rl")
	me.global_position = Vector3(0, 0.1, 30)
	me.velocity = Vector3.ZERO
	w.owned[rl] = true
	w.ammo[rl] = 3
	w.current = rl
	pw.give(1, "quad", 20.0)
	pw.give(1, "haste", 10.0)
	game._kill(1, bot_id, "mg")
	await frames(1.5)
	var kinds := {}
	for d in sync.drops.values():
		kinds[d.item_id] = d
	check("Death drops the held weapon and both powerups", kinds.size() == 3 and kinds.has("weapon_rl") and kinds.has("quad") and kinds.has("haste"), str(kinds.keys()))
	check("Powerups leave the dead player", not me.has_powerup("quad") and not pw.has(1, "quad"))
	var landed := true
	for d in kinds.values():
		landed = landed and d.resting and absf(d.global_position.y) < 0.05 and d.global_position.distance_to(Vector3(0, 0, 30)) > 1.0
	check("Drops land on the floor away from the body", landed)
	var bw: Node = bot.get_node("Weapons")
	bw.owned[rl] = true
	bw.ammo[rl] = 12
	bot.global_position = kinds.weapon_rl.global_position
	await frames(0.1)
	check("Dropped weapon adds its full ammo", bw.ammo[rl] == 22, "ammo=%d" % bw.ammo[rl])
	bot.global_position = kinds.quad.global_position
	await frames(0.1)
	var left: float = bot.powerup_left("quad")
	check("Dropped quad keeps its remaining time", left > 16.0 and left <= 20.0, "left=%.1f" % left)
	bot.global_position = Vector3(-12, 0.1, 40)
	await frames(0.1)
	check("Collected drops are removed", sync.drops.size() == 1, "left=%d" % sync.drops.size())
	for i in sync._drop_ends:
		sync._drop_ends[i] = 0.0
	await frames(0.1)
	check("Old drops expire", sync.drops.is_empty())
	pw.clear(bot_id)

	await respawn(me)
	game._kill(1, bot_id, "mg")
	await frames(0.1)
	check("Machinegun is not dropped", sync.drops.is_empty())
	await respawn(me)
	w.owned[rl] = true
	w.ammo[rl] = 0
	w.current = rl
	game._kill(1, bot_id, "mg")
	await frames(0.1)
	check("Empty weapon is not dropped", sync.drops.is_empty())
	await respawn(me)
	w.owned[rl] = true
	w.ammo[rl] = 5
	w.current = rl
	pw.give(1, "quad", 20.0)
	game._kill(1, 1, "hurt")
	await frames(0.1)
	check("Lethal hazards leave no drops", sync.drops.is_empty())
	await respawn(me)
	w.owned[rl] = true
	w.ammo[rl] = 5
	w.current = rl
	game._kill(1, bot_id, "mg")
	await frames(0.1)
	var had: int = sync.drops.size()
	sync.reset_all()
	await frames(0.1)
	check("Match start clears drops and holds powerups again", had == 1 and sync.drops.is_empty() and not item.available)
	await respawn(me)

	# A bot walks to a dropped weapon by itself.
	bot.global_position = Vector3(0, 0.1, 22)
	bw.owned[rl] = false
	bw.ammo[rl] = 0
	me.global_position = Vector3(0, 0.1, 30)
	w.owned[rl] = true
	w.ammo[rl] = 5
	w.current = rl
	while not game.bots.nav.baked:
		await physics_frame
	game._kill(1, bot_id, "mg")
	await frames(1.0)
	bot.get_node("Brain").set_physics_process(true)
	for i in 120 * 6:
		await physics_frame
		if bw.owned[rl]:
			break
	check("Bot collects a dropped weapon", bw.owned[rl], bot.get_node("Brain")._intent)

	game.multiplayer.multiplayer_peer.close()
	game.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	game.queue_free()
	await frames(0.1)
	await _offline()
	print("ALL PASS (0 failed)" if fails == 0 else "FAILURES: %d" % fails)
	quit(fails)


## Ground speed in ups after running straight, and shots fired in two seconds.
func _run_and_fire(w: Node) -> Array:
	me.global_position = Vector3(-30, 0.1, 30)
	me.velocity = Vector3.ZERO
	me.head.rotation.y = 0.0
	w.current = WeaponDefs.index_of("mg")
	w.ammo[w.current] = 100
	await frames(0.3)
	var before: int = w.shots_fired
	Input.action_press("move_forward")
	Input.action_press("fire")
	await frames(1.0)
	var speed: float = Vector2(me.velocity.x, me.velocity.z).length() * 32.0
	Input.action_release("move_forward")
	await frames(1.0)
	Input.action_release("fire")
	await frames(0.2)
	return [speed, w.shots_fired - before]


func _offline() -> void:
	var main: Node3D = load("res://maps/arena.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await frames(0.2)
	var p: Node = main.get_node("Player")
	var quad: Node = null
	for n in main.get_node("Items").get_children():
		if n.item_id == "quad":
			quad = n
	check("Practice offers the quad at once", quad != null and quad.available)
	p.global_position = quad.global_position + Vector3(0, 0.05, 0)
	await frames(0.1)
	check("Practice quad works", p.damage_scale() == 3.0 and not quad.available)
	p.health = 50.0
	ItemDefs.extend_powerup(p.powerups, "regen", 30.0, p.powerup_clock())
	await frames(1.1)
	check("Practice regeneration works", p.health == 65.0, "health=%.0f" % p.health)
	p.respawn()
	check("Practice respawn clears powerups", not p.has_powerup("quad"))
