extends Node3D
## Remote weapon visuals/audio, attached as NetGame/ShotFx.
##
## This component mirrors effects. Remote bullet impacts and projectiles come from the server:
##   send_fire -> _fire on other peers for impacts, rail/lightning trails, and projectiles.
##   send_resolved_projectile / send_explosion mirror the server flight and impact.
## Mirrored effects never deal damage.
## Claimed shooter identities must belong to the sending transport peer; see _shooter_of.

const Projectile := preload("res://weapons/projectile.gd")
const WeaponView := preload("res://weapons/weapon_view.gd")
const BEAM_HOLD := 0.1             # Hide lightning when no update arrives within this interval.

var game: Node                     # NetGame
var _visual_proj := {}             # "shooter:id" -> visual projectile.
var _predicted := {}                # "shooter:id" -> [node, weapon, predicted impact, expiry].
var _beams := {}                   # Shooter ID -> [line, remaining seconds, start, end].


## Discard every old-round flight on this peer before players enter their new lives.
func reset_match() -> void:
	for projectile in get_tree().get_nodes_in_group("projectiles"):
		if game.is_ancestor_of(projectile):
			projectile.set_physics_process(false)
			projectile.queue_free()
	_visual_proj.clear()
	_predicted.clear()
	for beam: Array in _beams.values():
		beam[0].queue_free()
	_beams.clear()


## Broadcast a shot, carrying the seat identity separately from its transport peer.
func send_fire(weapon: int, a: Vector3, b: Vector3, points: PackedVector3Array, proj_id: int, shooter := 0) -> void:
	_fire.rpc(shooter, weapon, a, b, points, proj_id)


## Broadcast the projectile's explosion point.
func send_explosion(proj_id: int, pos: Vector3, shooter := 0) -> void:
	if multiplayer.is_server():
		_explosion.rpc(shooter, proj_id, pos)


func send_resolved_bullets(shooter: int, weapon: int, origin: Vector3, points: PackedVector3Array,
		shot_id: int, damage: float) -> void:
	_resolved_bullets.rpc(shooter, weapon, origin, points, shot_id, damage)


@rpc("authority", "call_local", "reliable")
func _resolved_bullets(shooter_id: int, weapon: int, origin: Vector3, points: PackedVector3Array,
		shot_id: int, damage: float) -> void:
	var shooter: Node = game.player_node(shooter_id)
	if shooter and shooter.is_local():
		var d: Dictionary = WeaponDefs.LIST[weapon]
		for point in points:
			Fx.impact(self, point, d.color, 0.06, origin)
		if damage > 0.0:
			shooter.get_node("Weapons").confirm_remote_hit(d.id, shot_id, damage)
		return
	_draw_fire(shooter_id, weapon, origin, Vector3.ZERO, points, 0)


## Deliver confirmed non-bullet hits only to the firing client.
func send_confirmed_hit(shooter: int, weapon: int, shot_id: int, damage: float) -> void:
	_confirmed_hit.rpc_id(game.owner_of(shooter), weapon, shot_id, damage, shooter)


@rpc("authority", "call_remote", "reliable")
func _confirmed_hit(weapon: int, shot_id: int, damage: float, id := 0) -> void:
	var player: Node = game.local_player(id)
	if player:
		player.get_node("Weapons").confirm_remote_hit(WeaponDefs.LIST[weapon].id, shot_id, damage)


func send_resolved_projectile(shooter: int, weapon: int, origin: Vector3, direction: Vector3, proj_id: int) -> void:
	_resolved_projectile.rpc(shooter, weapon, origin, direction, proj_id)


@rpc("authority", "call_local", "reliable")
func _resolved_projectile(shooter: int, weapon: int, origin: Vector3, direction: Vector3, proj_id: int) -> void:
	_draw_fire(shooter, weapon, origin, direction, PackedVector3Array(), proj_id)


## Keep the shooter's immediate flight and self-knockback while waiting for authority.
func track_prediction(projectile: Node) -> void:
	_predicted["%d:%d" % [game.id_of(projectile.shooter), projectile.net_id]] = [weakref(projectile), projectile.def, Vector3.INF,
		game.now() + projectile.life + 3.0]


func predicted_impact(proj_id: int, pos: Vector3, shooter: int) -> void:
	var key := "%d:%d" % [shooter, proj_id]
	if _predicted.has(key):
		_predicted[key][2] = pos


## Test helper: count live visual projectiles.
func visual_projectile_count() -> int:
	var n := 0
	for p in _visual_proj.values():
		if is_instance_valid(p):
			n += 1
	return n


func _process(delta: float) -> void:
	if not _predicted.is_empty():
		var now: float = game.now()
		for id in _predicted.keys():
			if _predicted[id][3] <= now:
				_predicted.erase(id)
	for id in _beams.keys():
		var e: Array = _beams[id]
		e[1] -= delta
		var shooter: Node = game.player_node(id)
		if shooter == null:
			e[0].queue_free()
			_beams.erase(id)
			continue
		if e[1] <= 0.0:
			e[0].visible = false
			continue
		var hand: Vector3 = shooter.get_node("Net").muzzle()     # Updates come at 20 Hz; keep the beam on the moving gun.
		if hand != Vector3.INF and hand.distance_to(e[2]) < 1.5:
			Fx.set_line(e[0], hand, e[3])


## Resolve the shooter only if its replicated authority matches the sending connection.
func _shooter_of(claimed: int) -> int:
	var peer := multiplayer.get_remote_sender_id()
	var id := peer if claimed == 0 else claimed
	var p: Node = game.player_node(id)
	if p and p.get_multiplayer_authority() == peer:
		return id
	return 0


## Mirror a remote shot with non-damaging impacts/trails/projectiles.
## a is the origin, b the endpoint or flight direction, and points are pellet impacts.
@rpc("any_peer", "call_remote", "reliable")
func _fire(claimed: int, weapon: int, a: Vector3, b: Vector3, points: PackedVector3Array, proj_id: int) -> void:
	if weapon < 0 or weapon >= WeaponDefs.LIST.size():
		return
	if WeaponDefs.LIST[weapon].type in ["bullet", "projectile"] and multiplayer.get_remote_sender_id() != 1:
		return
	_draw_fire(_shooter_of(claimed), weapon, a, b, points, proj_id)


func _draw_fire(shooter_id: int, weapon: int, a: Vector3, b: Vector3, points: PackedVector3Array, proj_id: int) -> void:
	var shooter: Node = game.player_node(shooter_id)
	if shooter and not shooter.is_simulated():
		var weapons := shooter.get_node("Weapons")
		weapons.last_fire_weapon = weapon
		weapons.last_fire = Time.get_ticks_msec()
	if game.dedicated or weapon < 0 or weapon >= WeaponDefs.LIST.size():
		return
	if shooter == null or shooter.is_simulated():   # Locally simulated shooters already rendered the shot.
		return
	var d: Dictionary = WeaponDefs.LIST[weapon]
	if shooter.get_node("Weapons").quad_sound_due():
		Sfx.play_at("fire_quad", a, 0.0)
	Sfx.play_at("fire_" + d.id, a, 0.0, randf_range(0.97, 1.03))
	# Draw rail/lightning from the held muzzle; retain actual origins for projectile trajectories.
	var hand: Vector3 = shooter.get_node("Net").muzzle()
	var beam_from := hand if hand != Vector3.INF and hand.distance_to(a) < 1.5 else a
	if d.type != "beam" and d.type != "melee":
		Fx.muzzle_flash(self, beam_from, d.color, WeaponView.flash_radius(d) * 1.6)
	match d.type:
		"bullet":
			for pt in points:
				Fx.impact(self, pt, d.color, 0.06, a)
		"rail":
			Fx.trail(self, beam_from, b, d.color, 0.6)
			Fx.impact(self, b, d.color, 0.1, a)
		"beam":
			_show_beam(shooter_id, beam_from, b, d.color)
		"projectile":
			var p := Projectile.new()
			p.setup(d, shooter, a, b)
			p.visual_only = true
			p.net_id = proj_id
			add_child(p)
			p.prestep(0.05)                     # Advance slightly to compensate for network transit time.
			if p.is_inside_tree():
				_visual_proj["%d:%d" % [shooter_id, proj_id]] = p


@rpc("authority", "call_local", "reliable")
func _explosion(shooter_id: int, proj_id: int, pos: Vector3) -> void:
	var shooter: Node = game.player_node(shooter_id)
	if game.dedicated:
		return
	if shooter and shooter.is_simulated():
		if not multiplayer.is_server():
			_reconcile_prediction(proj_id, pos, shooter_id)
		return
	var key := "%d:%d" % [shooter_id, proj_id]
	var p = _visual_proj.get(key)
	_visual_proj.erase(key)
	if p != null and is_instance_valid(p):
		p.explode_visual(pos)
	else:
		Fx.explosion(self, pos, 120.0 / 32.0, Color(1, 0.6, 0.2))


func _reconcile_prediction(proj_id: int, pos: Vector3, shooter_id: int) -> void:
	var key := "%d:%d" % [shooter_id, proj_id]
	if not _predicted.has(key):
		return
	var entry: Array = _predicted[key]
	_predicted.erase(key)
	var projectile: Node = entry[0].get_ref()
	if projectile and not projectile.is_queued_for_deletion():
		projectile.explode(pos, null, Vector3.UP)
	elif entry[2] == Vector3.INF or pos.distance_to(entry[2]) > 1.0:
		var weapon: Dictionary = entry[1]
		Fx.explosion(self, pos, float(weapon.radius) / 32.0, weapon.color)


func _show_beam(id: int, a: Vector3, b: Vector3, color: Color) -> void:
	if not _beams.has(id):
		var line := Fx.make_line(self, color)
		line.top_level = true
		_beams[id] = [line, 0.0, a, b]
	var e: Array = _beams[id]
	e[1] = BEAM_HOLD
	e[2] = a
	e[3] = b
	e[0].visible = true
	Fx.set_line(e[0], a, b)
