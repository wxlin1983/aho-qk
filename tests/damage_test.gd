extends SceneTree
## Damage parity: godot --headless -s tests/damage_test.gd.
## Offline practice (player.gd take_damage / hazard_damage) and the server (net_game.gd _damage) each apply the
## G_Damage order (battle suit, self-damage half, armor absorption) on their own. This runs the same hits through
## both and compares the health and armor left, so a rule changed on one side only fails here.
## Offline runs with the F4 self-damage switch on: with it off, offline practice ignores self-damage by design.

const PORT := 27982

## name, start health, start armor, amount, weapon, splash, self hit, battle suit.
const CASES := [
	["machinegun hit", 100.0, 0.0, 7.0, "mg", false, false, false],
	["rocket hit into armor", 100.0, 50.0, 100.0, "rl", false, false, false],
	["armor runs out", 100.0, 10.0, 60.0, "rl", false, false, false],
	["big hit kills through armor", 50.0, 50.0, 199.0, "rail", false, false, false],
	["own rocket splash", 100.0, 0.0, 80.0, "rl", true, true, false],
	["own rocket splash into armor", 100.0, 100.0, 80.0, "rl", true, true, false],
	["odd self-damage halves to a fraction", 100.0, 0.0, 81.0, "rl", true, true, false],
	["battle suit halves a direct hit", 100.0, 0.0, 40.0, "mg", false, false, true],
	["battle suit blocks splash", 100.0, 0.0, 80.0, "rl", true, false, true],
	["battle suit and own direct rocket", 100.0, 50.0, 100.0, "rl", false, true, true],
	["one point under battle suit", 100.0, 0.0, 1.0, "mg", false, false, true],
	["fraction of a point", 100.0, 0.0, 0.4, "mg", false, false, false],
	["shard of armor left", 100.0, 1.0, 30.0, "sg", false, false, false],
]
## name, start health, start armor, weapon, amount, battle suit (environment damage, always self-inflicted).
## Offline, falling goes through _crash_land with a landing speed and lava through hazard_damage.
const ENV_CASES := [
	["lava burn", 100.0, 0.0, "lava", 30.0, false],
	["lava burn into armor", 100.0, 50.0, "lava", 30.0, false],
	["lava under battle suit", 100.0, 50.0, "lava", 30.0, true],
	["long fall ignores armor", 100.0, 50.0, "falling", 10.0, false],
	["medium fall", 100.0, 0.0, "falling", 5.0, false],
	["fall under battle suit", 100.0, 0.0, "falling", 10.0, true],
	["lava finishes a weak player", 20.0, 0.0, "lava", 30.0, false],
]
## Landing speed (ups, downward) that player.gd _crash_land turns into each falling damage.
const FALL_SPEED := {5.0: 700.0, 10.0: 800.0}

var fails := 0
var game: Node
var bot_id := 0


func _initialize() -> void:
	_run.call_deferred()


func check(name: String, ok: bool, detail := "") -> void:
	print("%s  %s  (%s)" % ["PASS" if ok else "FAIL", name, detail])
	if not ok: fails += 1


func frames(sec: float) -> void:
	for i in roundi(sec * Engine.physics_ticks_per_second):
		await physics_frame


func _run() -> void:
	var online := await _online_results()
	var offline := await _offline_results()
	for name in online:
		var a: Array = offline[name]
		var b: Array = online[name]
		check("%s: offline and server agree" % name, is_equal_approx(a[0], b[0]) and is_equal_approx(a[1], b[1]),
				"offline health=%s armor=%s, server health=%s armor=%s" % [a[0], a[1], b[0], b[1]])
	print("ALL PASS (0 failed)" if fails == 0 else "FAILURES: %d" % fails)
	quit(fails)


## Server: a listen server with one idle bot as the victim; the host human is the other attacker.
func _online_results() -> Dictionary:
	game = load("res://game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.host(PORT, true, "H", {"map": "arena", "fraglimit": 0, "timelimit": 0, "bots": 1, "botskill": 1})
	while game.players.get_child_count() < 2:
		await physics_frame
	for p in game.players.get_children():
		if p.is_bot:
			bot_id = game.id_of(p)
			p.get_node("Brain").set_physics_process(false)
			p.global_position = Vector3(-12, 0.1, 40)
	await frames(0.3)
	var out := {}
	for c in CASES:
		_prepare(c[1], c[2], c[7])
		game._damage(bot_id, c[3], Vector3.RIGHT, c[4], bot_id if c[6] else 1, c[5])
		out[c[0]] = _server_vitals()
	for c in ENV_CASES:
		_prepare(c[1], c[2], c[5])
		game._damage(bot_id, c[4], Vector3.ZERO, c[3], bot_id)
		out[c[0]] = _server_vitals()
	game.multiplayer.multiplayer_peer.close()
	game.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	game.queue_free()
	await frames(0.1)
	return out


func _prepare(health: float, armor: float, suit: bool) -> void:
	var v: Dictionary = game.roster[bot_id]
	v.dead = false
	v.health = health
	v.armor = armor
	game.powerups.clear(bot_id)
	if suit:
		game.powerups.give(bot_id, "battlesuit", 30.0)


## Health and armor after the hit; a kill reads as [0, 0] on both sides.
func _server_vitals() -> Array:
	var v: Dictionary = game.roster[bot_id]
	return [0.0, 0.0] if v.dead else [v.health, v.armor]


## Offline practice: the arena's own player as the victim, a bare node as the other attacker.
func _offline_results() -> Dictionary:
	var main: Node3D = load("res://maps/arena.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await frames(0.2)
	var p: Node = main.get_node("Player")
	p.self_damage = true
	var other := Node3D.new()
	main.add_child(other)
	var out := {}
	for c in CASES:
		_prepare_offline(p, c[1], c[2], c[7])
		p.take_damage(c[3], p if c[6] else other, Vector3.RIGHT, c[4], c[5])
		out[c[0]] = _offline_vitals(p, c[1])
	for c in ENV_CASES:
		_prepare_offline(p, c[1], c[2], c[5])
		if c[3] == "falling":
			p._crash_land(-FALL_SPEED[c[4]])
		else:
			p.hazard_damage(c[3], c[4])
		out[c[0]] = _offline_vitals(p, c[1])
	main.queue_free()
	await frames(0.1)
	return out


func _prepare_offline(p: Node, health: float, armor: float, suit: bool) -> void:
	p.respawn()
	p.health = health
	p.armor = armor
	p.velocity = Vector3.ZERO
	p.powerups.clear()
	if suit:
		ItemDefs.extend_powerup(p.powerups, "battlesuit", 30.0, p.powerup_clock())


## Offline death respawns at once with more health than any case starts with; read that as a kill, [0, 0].
func _offline_vitals(p: Node, start: float) -> Array:
	if p.health > start:
		return [0.0, 0.0]
	return [p.health, p.armor]
