extends SceneTree
## State kept across menus, death and intermission, and what shots may pass through:
##   godot --headless -s tests/session_test.gd
## Includes regressions from the December 2026 audits.

const PORT := 27985
const SfxLog := preload("res://audio/sfx.gd")
const KeybindPanel := preload("res://ui/keybind_panel.gd")
const Projectile := preload("res://weapons/projectile.gd")
const TargetDummy := preload("res://player/target_dummy.gd")

var game: Node
var me: Node
var fails := 0


## Stands in for NetGame/ShotFx to record the order of outgoing messages.
class ShotLog extends Node3D:
	var sent := []

	func send_fire(_w: int, _a: Vector3, _b: Vector3, _points: PackedVector3Array, _id: int, _shooter := 0) -> void:
		sent.append("fire")

	func send_explosion(_id: int, _pos: Vector3, _shooter := 0) -> void:
		sent.append("explosion")


func _initialize() -> void:
	_run.call_deferred()


func check(name: String, ok: bool, detail := "") -> void:
	print("%s  %s  (%s)" % ["PASS" if ok else "FAIL", name, detail])
	if not ok:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func _host(map: String, rules := {}) -> void:
	game = load("res://game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	var all := {"map": map, "fraglimit": 0, "timelimit": 0}
	all.merge(rules, true)
	check("Host starts on %s" % map, game.host(PORT, true, "A", all) == OK)
	await frames(20)
	me = game.get_local_player()
	me.get_node("Weapons").require_capture = false


func _close() -> void:
	game.multiplayer.multiplayer_peer.close()
	game.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	game.queue_free()
	for i in 5:
		await process_frame


func _run() -> void:
	_discovery()
	await _splash()
	await _host("arena")
	await _menus()
	await _bot_and_death()
	await _projectile_order()
	_accuracy()
	await _close()
	await _split()
	await _round_boundaries()
	await _intermission()
	await _practice_clock()
	print("ALL PASS" if fails == 0 else "FAILURES (%d failed)" % fails)
	quit(1 if fails else 0)


## LAN packets with unexpected types are ignored without a script error.
func _discovery() -> void:
	var room := '{"g":"aho-qk","v":%d,"id":"x","port":27960,"name":"R","players":2}'
	var good := LanDiscovery.parse((room % LanDiscovery.PROTOCOL).to_utf8_buffer())
	check("LAN advertisement is read", good.get("port") == 27960 and good.get("name") == "R" and good.get("players") == 2, str(good))
	check("Rooms of another version are not listed", LanDiscovery.parse((room % (LanDiscovery.PROTOCOL - 1)).to_utf8_buffer()).is_empty())
	var ours := '{"g":"aho-qk","v":%d,"port":' % LanDiscovery.PROTOCOL
	for text in ["[]", "5", '{"g":5}', '{"g":"aho-qk","v":{}}', ours + "[1]}", ours + "0}"]:
		check("LAN packet rejected: %s" % text, LanDiscovery.parse(text.to_utf8_buffer()).is_empty())


## CanDamage traces MASK_SOLID: only the map shields a target, not the players in front of it.
func _splash() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var front: Node3D = TargetDummy.new()
	var back: Node3D = TargetDummy.new()
	world.add_child(front)
	world.add_child(back)
	front.position = Vector3(0, 0, -1.5)
	back.position = Vector3(0, 0, -2.8)
	await frames(3)
	var from := Vector3(0, 0.75, -0.5)
	Damage.radius_damage(world, from, null, 100.0, 120.0)
	check("Splash reaches a player behind another", back.total_damage > 40.0, "front=%.0f back=%.0f" % [front.total_damage, back.total_damage])
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(4, 4, 0.1)
	wall.add_child(shape)
	world.add_child(wall)
	wall.position = Vector3(0, 1, -2.15)
	await frames(3)
	back.total_damage = 0.0
	Damage.radius_damage(world, from, null, 100.0, 120.0)
	check("A wall still blocks splash", back.total_damage == 0.0, "back=%.0f" % back.total_damage)
	world.free()


func _menus() -> void:
	var w: Node = me.get_node("Weapons")
	var rg := WeaponDefs.index_of("rg")
	var rl := WeaponDefs.index_of("rl")
	for i in [rg, rl]:
		w.owned[i] = true
		w.ammo[i] = 10
	w.current = rg
	w._cooldown = 1.5
	me.pause_menu.open()
	await frames(12)
	check("The menu does not skip the reload", absf(w._cooldown - 1.4) < 0.03, "cooldown=%.2f" % w._cooldown)
	await frames(180)
	check("Reload time passes in the menu", w._cooldown == 0.0, "cooldown=%.2f" % w._cooldown)

	me.pad.fake = {JOY_BUTTON_DPAD_UP: true, JOY_BUTTON_A: true}
	await frames(2)
	check("Pad menu navigation leaves weapon and jump alone", w._want < 0 and not me._jump_queued)
	me.pad.fake = {"lx": 0.0}
	await frames(2)
	var panel := KeybindPanel.new()
	root.add_child(panel)
	panel._show_page(true)
	panel._listen("fire", 0)
	me.pad.fake = {JOY_BUTTON_START: true}
	await frames(2)
	check("Start while rebinding keeps the pause menu open", me.pause_menu.is_open())
	panel.free()
	me.pad.fake = {"lx": 0.0}
	await frames(2)
	me.pad.fake = {JOY_BUTTON_START: true}
	await frames(2)
	check("Start closes the pause menu otherwise", not me.pause_menu.is_open())
	me.pad.fake = {}


## Wait until these bots have finished their goal decision; return the physics steps it took.
func _scored(brains: Array) -> int:
	for i in 120:
		if not brains.any(func(b: Node) -> bool: return b.is_scoring()):
			return i
		await physics_frame
	return -1


func _bot_and_death() -> void:
	var id: int = game.bots.add_bot(3)
	game._damage(id, NAN, Vector3.UP, "falling")
	game._damage(id, 5.0, Vector3(NAN, 0, 0), "falling")
	check("Damage that is not a number is ignored", is_finite(game.roster[id].health), "health=%s" % game.roster[id].health)
	while not game.bots.nav.baked:
		await physics_frame
	var bot: Node = game.player_node(id)
	var brain: Node = bot.get_node("Brain")
	brain.set_physics_process(false)

	# Collect an item, pursue an enemy, then collect the same item again.
	brain._choose_goal(game, game.bots.nav)
	await _scored([brain])
	var item: Node = brain._goal_item
	bot.armor = 100.0
	bot.get_node("Weapons").owned[WeaponDefs.index_of("rl")] = true
	bot.get_node("Weapons").ammo[WeaponDefs.index_of("rl")] = 10
	brain._enemy = me
	brain._choose_goal(game, game.bots.nav)
	check("Bot pursues a visible enemy", brain._goal == me.global_position)
	brain._enemy = null
	brain._choose_goal(game, game.bots.nav)
	await _scored([brain])
	check("Bot returns to an item after a pursuit", item != null and brain._goal_item != null
			and brain._goal == brain._goal_item.global_position, "goal=%s" % brain._goal)

	# Two bots deciding in the same step share one path query per step, and both still get a goal.
	var second: Node = game.player_node(game.bots.add_bot(3)).get_node("Brain")
	second.set_physics_process(false)
	for b: Node in [brain, second]:
		b._choose_goal(game, game.bots.nav)
	var queued: int = brain._candidates.size() + second._candidates.size()
	var steps := await _scored([brain, second])
	check("Bots share one goal path query per step", queued > 2 and steps >= queued and steps <= queued + 1,
			"candidates=%d steps=%d" % [queued, steps])
	check("Both bots get a goal", brain._goal_item != null and second._goal_item != null)
	brain._choose_goal(game, game.bots.nav)
	bot.get_node("Net").net_game = null       # As between leaving a match and the menu.
	await frames(3)
	check("A waiting decision is dropped when the match ends", brain.is_scoring() and game.bots.nav._scoring.is_empty())
	bot.get_node("Net").net_game = game
	brain._candidates.clear()

	SfxLog.record = true
	SfxLog.history.clear()
	bot._pain_at = -10000
	bot._crash_land(-900.0)
	check("A bot's pain sounds from the bot", SfxLog.history == ["@pain"], str(SfxLog.history))
	SfxLog.record = false

	# Gibs are decoration: shots pass through them.
	var gib := RigidBody3D.new()
	gib.collision_layer = CharacterModel.GIB_LAYER
	gib.freeze = true
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	gib.add_child(shape)
	game.add_child(gib)
	gib.global_position = Vector3(0, 60, 0)
	await frames(3)
	check("Shots pass through gibs", Damage.trace(me.get_world_3d(), Vector3(0, 60, 5), Vector3(0, 60, -5)).is_empty())
	gib.free()

	# Player clips (tools/layouts/clips.py) stop players and nothing else.
	var clip := StaticBody3D.new()
	clip.collision_layer = Damage.CLIP_LAYER
	var clip_shape := CollisionShape3D.new()
	clip_shape.shape = BoxShape3D.new()
	(clip_shape.shape as BoxShape3D).size = Vector3(4, 4, 1)
	clip.add_child(clip_shape)
	game.add_child(clip)
	clip.global_position = Vector3(0, 60, 0)
	await frames(3)
	check("Shots pass through player clips", Damage.trace(me.get_world_3d(), Vector3(0, 60, 5), Vector3(0, 60, -5)).is_empty())
	check("Player clips stop people and bots", [me, bot].all(func(p: CharacterBody3D) -> bool:
		return p.test_move(Transform3D(Basis(), Vector3(0, 59, 5)), Vector3(0, 0, -10))))
	clip.free()

	bot.global_position = me.global_position + Vector3(0, 0, 4)
	game._kill(1, 1, "rl")
	await frames(3)
	var chest: Vector3 = me.global_position + Vector3.UP
	var skip: Array[RID] = [bot.get_rid()]
	var hit := Damage.trace(me.get_world_3d(), chest + Vector3(0, 0, 3), chest, skip)
	check("A dead host does not block shots", hit.is_empty() or hit.collider != me)
	var key := InputEventKey.new()         # A wheel notch has no release that would clear the queue; same here.
	key.physical_keycode = KEY_SPACE
	key.pressed = true
	me._unhandled_input(key)
	var jumps := [0]
	var count := func(_ground: int) -> void: jumps[0] += 1
	me.jumped.connect(count)
	game.respawn_player(1)
	await frames(60)
	check("Jump pressed while dead is dropped", jumps[0] == 0, "jumps=%d" % jumps[0])
	check("The host collides again after respawning", me.collision_layer == 1, "layer=%d" % me.collision_layer)
	me._unhandled_input(key)
	await frames(3)
	check("Jump pressed alive still works", jumps[0] == 1, "jumps=%d" % jumps[0])
	me.jumped.disconnect(count)


## Peers match an explosion to a projectile they already know, so the shot must be sent first.
func _projectile_order() -> void:
	await frames(120)
	var real: Node = game.shot_fx
	var record := ShotLog.new()
	game.add_child(record)
	game.shot_fx = record
	var w: Node = me.get_node("Weapons")
	w.current = WeaponDefs.index_of("pg")
	me.camera.rotation.x = -PI / 2.0 + 0.01
	w.fire()
	check("A point-blank shot is sent before its explosion", record.sent == ["fire", "explosion"], str(record.sent))
	game.shot_fx = real
	record.free()
	me.camera.rotation.x = 0.0


## The list of counted shots is trimmed without forgetting the shot being resolved.
func _accuracy() -> void:
	var w: Node = me.get_node("Weapons")
	w.stats.clear()
	w._counted.clear()
	for shot in 300:
		w.begin_shot("sg", 100000 + shot)
		for pellet in 11:
			w.on_hit_other(10.0)
		w.end_shot()
	check("Each shotgun blast counts one hit", w.stat("sg").hits == 300, "hits=%d" % w.stat("sg").hits)
	check("Counted shots stay bounded", w._counted.size() <= 257, "size=%d" % w._counted.size())


func _split() -> void:
	await _host("arena", {"split": true, "guest_name": "P2", "pads": [-2, -2]})
	var guest: Node = game.player_node(game.GUEST_ID)
	guest.pad.fake = {JOY_BUTTON_START: true}
	await frames(2)
	guest.pad.fake = {"ly": -1.0, "rt": 1.0}
	var shots: int = guest.get_node("Weapons").shots_fired
	await frames(30)
	check("The shared menu holds 2P too", me.pause_menu.is_open() and guest.velocity.length() < 0.5
			and guest.get_node("Weapons").shots_fired == shots, "speed=%.1f" % guest.velocity.length())
	me.pause_menu.close()
	await frames(30)
	check("2P moves again after the menu closes", guest.velocity.length() > 5.0, "speed=%.1f" % guest.velocity.length())
	await _close()


func _intermission() -> void:
	await _host("dock2", {"fraglimit": 5, "timelimit": 600, "countdown": 5, "intermission": 60})
	var pit := AABB()
	for h in get_nodes_in_group("hazards"):
		if h.kind == "kill":
			pit = h.world_box()
	var bot: int = game.bots.add_bot(1)
	me.global_position = Vector3(pit.get_center().x, pit.end.y + 3.0, pit.get_center().z)
	me.velocity = Vector3(3, -5, 0)
	var at: Vector3 = me.global_position
	game.match_flow._end_match(bot)
	await frames(120)
	check("Nobody falls during intermission", at.distance_to(me.global_position) < 0.2, "moved=%.1f" % at.distance_to(me.global_position))
	var winner: String = game.name_of(bot)
	game._on_peer_disconnected(bot)
	await frames(3)
	check("The winner's name outlives a disconnect", game.match_flow.winner_name == winner and winner != "?", winner)
	game.match_flow.set_phase(game.Phase.COUNTDOWN, 30.0)
	await frames(240)
	check("The pit kills once the game goes on", me.dead)
	await _close()


## Offline powerups wait while the game is paused.
func _practice_clock() -> void:
	change_scene_to_file("res://maps/gunrange.tscn")
	await frames(30)
	var p: Node = current_scene.get_node("Player")
	p.pick_up(ItemDefs.find("quad"))
	var before: float = p.powerup_left("quad")
	p.pause_menu.open()
	await create_timer(1.5).timeout
	p.pause_menu.close()
	var after: float = p.powerup_left("quad")
	check("Pausing stops powerup timers", before > 28.0 and before - after < 0.2, "before=%.2f after=%.2f" % [before, after])
	await _practice_start_button(p)
	after = p.powerup_left("quad")
	await frames(120)
	check("Powerup timers run in play", after - p.powerup_left("quad") > 0.8, "left=%.2f" % p.powerup_left("quad"))


## Offline, Start reaches the pause menu as an event because the paused player does not read its pad.
func _practice_start_button(p: Node) -> void:
	p.pause_menu.open()
	var panel := KeybindPanel.new()
	root.add_child(panel)
	await _press_start()
	check("Start leaves practice paused behind the key panel", p.pause_menu.is_open() and paused)
	panel.free()
	await _press_start()
	check("Start resumes practice otherwise", not p.pause_menu.is_open() and not paused)


func _press_start() -> void:
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = JOY_BUTTON_START
		event.pressed = down
		Input.parse_input_event(event)
		await process_frame
		await process_frame


## New lives cannot be hit by countdown flights, and results cannot gain late pickups.
func _round_boundaries() -> void:
	await _host("arena")
	game.set_process(false)
	me.set_physics_process(false)
	game.match_flow.set_phase(game.Phase.COUNTDOWN, 30.0)
	var old := []
	for kind in ["local", "server", "visual", "predicted"]:
		var p := Projectile.new()
		p.setup(WeaponDefs.LIST[WeaponDefs.index_of("gl")], me, Vector3(0, 10, 10), Vector3.FORWARD)
		p.quiet = true
		p.resting = true
		p.net_id = old.size() + 1
		p.visual_only = kind == "visual"
		(game.shot_fx if kind == "visual" else game).add_child(p)
		if kind == "visual": game.shot_fx._visual_proj["1:3"] = p
		if kind == "predicted": game.shot_fx.track_prediction(p)
		old.append(p)
	var life: int = me.get_node("Net").life_id
	game.match_flow._start_match()
	check("Match start immediately cancels every kind of old projectile", old.all(func(p): return p.is_queued_for_deletion() and not p.is_physics_processing()))
	check("Match start clears visual and prediction indexes", game.shot_fx._visual_proj.is_empty() and game.shot_fx._predicted.is_empty())
	me.global_position = Vector3(0, 9.5, 10)
	# Even a pending physics callback must not let the old fuse damage the new life.
	for p in old:
		p.life = 0.0
		p.step(0.1)
	check("Old fuses cannot damage the next life", me.get_node("Net").life_id == life + 1 and me.health == 125.0, str(me.health))
	await frames(3)
	check("Old projectile nodes are released", old.all(func(p): return not is_instance_valid(p)))
	game.match_flow.set_phase(game.Phase.INTERMISSION, 60.0)
	var sync: Node = game.item_sync
	var idx: int = sync.index_of("weapon_rl")
	var item: Node = sync.item_at(idx)
	var weapons: Node = me.get_node("Weapons")
	var rl := WeaponDefs.index_of("rl")
	me.global_position = item.global_position
	await frames(3)
	sync._scan_pickups()
	sync._try_pickup(1, idx)
	check("Intermission rejects scanned and requested pickups", not weapons.owned[rl] and sync.is_available(idx) and me.items_taken.is_empty())
	check("Intermission contact keeps pickups visible without a pending request", item.available and item._pending == 0.0)
	for phase in [game.Phase.WARMUP, game.Phase.COUNTDOWN, game.Phase.PLAYING]:
		game.match_flow.set_phase(phase, 30.0)
		sync.reset_all()
		weapons.owned[rl] = false
		sync._scan_pickups()
		check("Pickups still work in phase %d" % phase, weapons.owned[rl] and not sync.is_available(idx))
	await _close()
