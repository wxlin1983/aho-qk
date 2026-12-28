extends SceneTree
## Network combat test client launched by tests/net_test.sh.
##   --role shooter|target  --name X  --port P  [--host]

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
	print("%s %s" % [args.get("name", "?"), s])

func players() -> Array:
	return game.players.get_children().filter(func(n): return n is CharacterBody3D)

func find(pname: String) -> Node:
	for p in players():
		if p.display_name == pname:
			return p
	return null

func score_of(pname: String) -> Dictionary:
	for e in game.scores:
		if e.name == pname:
			return e
	return {}

func _run() -> void:
	game = load("res://game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	var port := int(args.get("port", "27960"))
	if args.has("host"):
		game.host(port, true, args.name, {"map": "arena", "fraglimit": 0, "timelimit": 0})
	else:
		game.join("127.0.0.1", port, args.name)
	var t := 0.0
	while game.get_local_player() == null or players().size() < 2:
		await wait(0.1); t += 0.1
		if t > 10.0:
			out("FAIL setup"); quit(1); return
	await wait(0.5)
	if args.role == "shooter":
		await _shooter()
	else:
		await _target()
	quit(0)

# ---------------------------------------------------------------- Shooter

func aim(me: Node, at: Vector3) -> void:
	var d: Vector3 = at - me.camera.global_position
	me.head.rotation.y = atan2(-d.x, -d.z)
	me.camera.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())

func _shooter() -> void:
	var me: Node = game.get_local_player()
	var w = me.get_node("Weapons")
	w.require_capture = false
	var target: Node = find("B")
	await CombatInput.equip(game, me, "rl")
	await CombatInput.equip(game, me, "rg")
	await CombatInput.equip(game, me, "rl")
	# Move 5 m in front of B; movement is client-owned.
	me.global_position = target.global_position + Vector3(0, 0, 5)
	me.velocity = Vector3.ZERO
	await wait(0.6)

	# Fire a rocket away first so B can observe a visual projectile.
	await CombatInput.equip(game, me, "rl")
	aim(me, me.global_position + Vector3(0, 1.5, 40))
	CombatInput.fire(w)
	await wait(0.6)

	await CombatInput.equip(game, me, "rg")
	aim(me, target.global_position + Vector3(0, 1.0, 0))
	CombatInput.fire(w)
	out("RAIL1 immediate_hits=%d" % w.stat("rg").hits)
	await wait(1.65)
	target = find("B")
	aim(me, target.global_position + Vector3(0, 1.0, 0))
	CombatInput.fire(w)
	out("RAIL2")
	await wait(1.0)
	out("RAIL_CONFIRMED shots=%d hits=%d" % [w.stat("rg").shots, w.stat("rg").hits])
	var bs: Dictionary = score_of("B")
	out("PROXY_DEAD %s" % target.dead)
	out("PROXY_HIDDEN %s" % (not target.get_node("Model").visible and target.collision_layer == 0))
	var death_pos: Vector3 = target.global_position

	# Fire at the feet to test half self-damage and rocket-jump knockback.
	await CombatInput.equip(game, me, "rl")
	me.camera.rotation.x = -PI / 2 + 0.01
	var hp0: float = me.health
	CombatInput.fire(w)
	var vy: float = me.velocity.y
	await wait(0.5)
	out("ROCKETJUMP vy=%.1f hp_before=%.1f hp_after=%.1f" % [vy * 32.0, hp0, me.health])

	# Fall 14 m (~850 ups, EV_FALL_FAR); authoritative health should drop by 10.
	await wait(1.0)
	var hp_fall: float = me.health
	me.global_position += Vector3(0, 14, 0)
	me.velocity = Vector3.ZERO
	await wait(2.2)
	out("FALL hp_before=%.1f hp_after=%.1f" % [hp_fall, me.health])

	# Wait five seconds for B's automatic respawn.
	t_wait = 0.0
	while target.dead and t_wait < 8.0:
		await wait(0.1); t_wait += 0.1
	await wait(0.5)
	out("PROXY_RESPAWNED %s visible=%s moved=%.1f" % [not target.dead,
			target.get_node("Model").visible, target.global_position.distance_to(death_pos)])
	var a: Dictionary = score_of("A")
	bs = score_of("B")
	out("SCORES A=%d/%d B=%d/%d" % [a.frags, a.deaths, bs.frags, bs.deaths])
	await CombatInput.equip(game, me, "sg")
	me.global_position = target.global_position + Vector3(0, 0, 1.75)
	me.velocity = Vector3.ZERO
	await wait(0.3)
	aim(me, target.global_position + Vector3(0, 1.0, 0))
	CombatInput.fire(w)
	await wait(0.4)
	if not is_instance_valid(w):
		return
	var shotgun: Dictionary = w.stat("sg")
	out("SHOTGUN shots=%d hits=%d" % [shotgun.shots, shotgun.hits])
	await wait(2.0)

var t_wait := 0.0

# ---------------------------------------------------------------- Victim

func _target() -> void:
	var me: Node = game.get_local_player()
	var last_hp: float = me.health
	var saw_proj := false
	var proj_cleared := false
	var t := 0.0
	var hit_pos := Vector3.INF
	var died := false
	var death_pos := Vector3.ZERO
	while t < 20.0:
		await physics_frame
		t += 1.0 / 120.0
		var n: int = game.shot_fx.visual_projectile_count()
		if n > 0:
			saw_proj = true
		elif saw_proj:
			proj_cleared = true
		if me.health != last_hp:
			out("HEALTH %.1f" % me.health)
			if hit_pos == Vector3.INF and last_hp - me.health >= 50.0:   # Detect actual damage rather than natural spawn-health decay from 125 to 100.
				out("HIT %.1f -> %.1f" % [last_hp, me.health])
				hit_pos = me.global_position
				_report_push(me, hit_pos)
			last_hp = me.health
		if me.dead and not died:
			died = true
			death_pos = me.global_position
			out("DIED killer='%s'" % game.killer_text)
			game.player_respawned.connect(func(id: int):
				if id == game.id_of(me):
					out("RESPAWN hp=%.1f moved=%.1f" % [me.health, me.global_position.distance_to(death_pos)])
					if not game.multiplayer.is_server():
						# Fire in the respawn callback, before the next movement update.
						me.camera.rotation.x = 1.4
						var weapons: Node = me.get_node("Weapons")
						CombatInput.fire(weapons)
						# Exercise the server check with a repeat before the client cooldown.
						weapons.fire()
			)
		if died and not me.dead and me.health != 125.0:
			out("POST_RESPAWN hp=%.1f" % me.health)
			break
	out("SAW_PROJ %s CLEARED %s" % [saw_proj, proj_cleared])
	var a: Dictionary = score_of("A")
	var b: Dictionary = score_of("B")
	out("SCORES A=%d/%d B=%d/%d" % [a.get("frags", -9), a.get("deaths", -9), b.get("frags", -9), b.get("deaths", -9)])
	for attempt in 30:
		if me.health <= 30.0:
			break
		await wait(0.1)
	out("SHOTGUN_DAMAGE %s" % (me.health <= 30.0))
	await wait(1.0)  # Let the shooter read its confirmed hit before the listen host exits.

func _report_push(me: Node, from: Vector3) -> void:
	await wait(0.3)
	out("PUSHED %.2f" % me.global_position.distance_to(from))
