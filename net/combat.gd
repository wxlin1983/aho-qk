extends Node
## Server-side hits and projectiles, attached as NetGame/Combat.
##
## The firing client sends the muzzle and aim. The server generates bullet spread and reports impacts.
## It accepts the aim only when the muzzle is next to the shooter's replicated eye, then traces or
## launches the projectile itself and applies WeaponDefs damage. Clients no longer choose the amount.
##
## Projectile ids are monotonic for the whole connection. A respawn keeps the weapon node, so the last
## accepted id must not be cleared with the loadout or a rocket still in flight could reuse an id.
##
## Environment damage and telefrags stay on the reporter path in net_game.gd.

const Projectile := preload("res://weapons/projectile.gd")
const U := 32.0
const MUZZLE_SLACK := 2.0         # Meters the reported muzzle may sit from the latest movement sample.
const Weapons := preload("res://weapons/weapon_manager.gd")
const TIMING_GRACE_TICKS := 1.0    # Allow one physics step of client cooldown rounding.
const Teleporter := preload("res://maps/teleporter.gd")
const MELEE_PROBE_INTERVAL := 0.05


var game: Node


## The server owns a separate lifetime inventory for remote shooters.
func reset_loadout(entry: Dictionary) -> void:
	var mg := WeaponDefs.index_of("mg")
	entry.combat_ammo = {mg: 100, WeaponDefs.index_of("gauntlet"): -1}
	entry.combat_owned = {mg: true, WeaponDefs.index_of("gauntlet"): true}
	entry.combat_weapon = mg
	entry.combat_ready = -INF
	entry.combat_last_input_tick = -1
	entry.combat_melee_probe = -INF
	# combat_last_projectile stays. The client's projectile sequence is not reset on respawn.


func grant(entry: Dictionary, item: Dictionary) -> void:
	if item.type not in ["weapon", "ammo"]:
		return
	var weapon := WeaponDefs.index_of(item.weapon)
	if item.type == "weapon":
		entry.combat_owned[weapon] = true
	entry.combat_ammo[weapon] = Weapons.pickup_ammo(entry.combat_ammo.get(weapon, 0), item)


func can_take_ammo(entry: Dictionary, item: Dictionary) -> bool:
	var amount: int = entry.combat_ammo.get(WeaponDefs.index_of(item.weapon), 0)
	return amount >= 0 and amount < ItemDefs.MAX_AMMO


func request_weapon(weapon: int, life_id: int, id := 0) -> void:
	_select_weapon.rpc_id(1, weapon, life_id, Engine.get_physics_frames(), id)


@rpc("any_peer", "call_remote", "reliable")
func _select_weapon(weapon: int, life_id: int, tick: int, claimed := 0) -> void:
	if not multiplayer.is_server():
		return
	var id: int = game.owned_sender(claimed)
	if not game.roster.has(id):
		return
	var entry: Dictionary = game.roster[id]
	if entry.life_id != life_id or entry.dead or game.match_flow.frozen() or entry.combat_weapon == weapon:
		return
	var player: Node = game.player_node(id)
	if player == null or weapon < 0 or weapon >= WeaponDefs.LIST.size():
		return
	var time := float(tick) / Engine.physics_ticks_per_second
	if not has_weapon_ammo(entry, weapon) or not _track_input(entry, player.get_node("Net"), tick) \
			or time + TIMING_GRACE_TICKS / Engine.physics_ticks_per_second < float(entry.combat_ready):
		Log.debug("net", "Weapon change rejected: player=%s weapon=%d selected=%d" % [entry.name, weapon, entry.combat_weapon])
		var held: int = entry.combat_ammo.get(weapon, 0) if entry.combat_owned.has(weapon) else 0
		_weapon_denied.rpc_id(game.owner_of(id), life_id, weapon, entry.combat_weapon, held, id)
		return
	entry.combat_weapon = weapon
	entry.combat_ready = maxf(time, entry.combat_ready) + Weapons.DROP_TIME + Weapons.RAISE_TIME


## Without this answer the client would keep firing a weapon that the server never selected.
@rpc("authority", "call_remote", "reliable")
func _weapon_denied(life_id: int, weapon: int, selected: int, server_ammo: int, id := 0) -> void:
	var player: Node = game.local_player(id)
	if player and not player.dead and player.get_node("Net").life_id == life_id:
		player.get_node("Weapons").weapon_denied(weapon, selected, server_ammo)


func has_weapon_ammo(entry: Dictionary, weapon: int) -> bool:
	return entry.combat_owned.has(weapon) and entry.combat_ammo.get(weapon, 0) != 0


## Reliable input is ordered per player; a bounded movement clock limits backdating.
func _track_input(entry: Dictionary, body: Node, tick: int) -> bool:
	if tick < int(entry.combat_last_input_tick) or not body.input_tick_is_recent(tick):
		return false
	entry.combat_last_input_tick = tick
	return true


## The teleporter RPC precedes any shot from its exit on the reliable channel.
func request_teleport(gate: Node3D, body: Node) -> void:
	body.teleport_id += 1
	_cross_teleporter.rpc_id(1, game.map.get_path_to(gate), body.life_id, body.teleport_id, game.id_of(body.get_parent()))


@rpc("any_peer", "call_remote", "reliable")
func _cross_teleporter(path: NodePath, life_id: int, teleport_id: int, claimed := 0) -> void:
	if not multiplayer.is_server():
		return
	var id: int = game.owned_sender(claimed)
	if not game.roster.has(id) or game.roster[id].dead or game.roster[id].life_id != life_id or game.match_flow.frozen():
		return
	var player: Node = game.player_node(id)
	if player == null:
		return
	var body: Node = player.get_node("Net")
	var gate := game.map.get_node_or_null(path) as Teleporter
	var position: Vector3 = body.latest_position()
	if teleport_id != body.teleport_id + 1 or gate == null or not game.map.is_ancestor_of(gate) \
			or not gate.can_confirm_crossing(position):
		Log.debug("net", "Teleport rejected: player=%s transition=%d" % [game.name_of(id), teleport_id])
		_teleport_denied.rpc_id(game.owner_of(id), life_id, body.teleport_id, position, id)
		return
	if not game.dedicated:
		Teleporter.effect(player, position, gate.destination)
	body.confirm_teleport(teleport_id, gate.destination + Vector3.UP / U, gate.exit_yaw)


@rpc("authority", "call_remote", "reliable")
func _teleport_denied(life_id: int, teleport_id: int, position: Vector3, id := 0) -> void:
	var player: Node = game.local_player(id)
	if player == null or player.dead:
		return
	var body: Node = player.get_node("Net")
	if body.life_id == life_id and body.teleport_id > teleport_id:
		body.confirm_teleport(teleport_id, position, player.head.rotation.y)


## Remote shooters ask the server to resolve a shot. The host and its bots already simulate locally.
func request_shot(weapon: int, origin: Vector3, forward: Vector3, shot_id: int, proj_id: int, body: Node) -> void:
	_resolve_shot.rpc_id(1, weapon, origin, forward, shot_id, proj_id, body.life_id, body.teleport_id,
		Engine.get_physics_frames(), game.id_of(body.get_parent()))


@rpc("any_peer", "call_local", "reliable")
func _resolve_shot(weapon: int, origin: Vector3, forward: Vector3, shot_id: int, proj_id: int, life_id: int,
		teleport_id: int, tick: int, claimed := 0) -> void:
	if multiplayer.is_server():
		_accept(game.owned_sender(claimed), weapon, origin, forward, shot_id, proj_id, life_id, teleport_id, tick)


func _accept(id: int, weapon: int, origin: Vector3, forward: Vector3, shot_id: int, proj_id: int, life_id: int,
		teleport_id: int, tick: int) -> void:
	if not game.roster.has(id) or weapon < 0 or weapon >= WeaponDefs.LIST.size():
		return
	var v: Dictionary = game.roster[id]
	if v.life_id != life_id or v.dead or game.match_flow.frozen():
		return
	if weapon != v.combat_weapon or not has_weapon_ammo(v, weapon):
		Log.debug("net", "Shot rejected: shooter=%s weapon=%d selected=%d" % [v.name, weapon, v.combat_weapon])
		return
	var shooter: Node = game.player_node(id)
	if shooter == null:
		return
	var body: Node = shooter.get_node("Net")
	if body.teleport_id != teleport_id or not _track_input(v, body, tick):
		Log.debug("net", "Shot rejected: shooter=%s invalid input timing or teleport state" % v.name)
		return
	var eye: Vector3 = body.latest_eye()
	if not origin.is_finite() or not forward.is_finite():
		return
	if origin.distance_to(eye) > MUZZLE_SLACK:
		Log.warn("net", "Shot rejected: shooter=%s muzzle is %.2f m from the eye" % [v.name, origin.distance_to(eye)])
		return
	var aim_length := forward.length_squared()
	if not is_finite(aim_length) or aim_length < 1e-8:
		return
	forward = forward.normalized()
	var d: Dictionary = WeaponDefs.LIST[weapon]
	if d.type == "projectile" and proj_id <= int(v.get("combat_last_projectile", 0)):
		return
	var time := float(tick) / Engine.physics_ticks_per_second
	if time + TIMING_GRACE_TICKS / Engine.physics_ticks_per_second < float(v.combat_ready):
		Log.debug("net", "Shot rejected: shooter=%s weapon=%s reload not complete" % [v.name, d.id])
		return
	var scale: float = ItemDefs.QUAD_FACTOR if game.powerups.has(id, "quad") else 1.0
	var damage := 0.0
	if d.type == "melee":
		if time < float(v.combat_melee_probe):
			return
		v.combat_melee_probe = time + MELEE_PROBE_INTERVAL
		var hit := _melee_trace(shooter, d, origin, forward)
		if hit.is_empty() or not hit.collider.has_method("take_damage"):
			return
		damage = _hit_damage(shooter, hit.collider, float(d.damage) * scale, forward, d.id)
	var reload: float = float(d.reload) / (ItemDefs.HASTE_FACTOR if game.powerups.has(id, "haste") else 1.0)
	Log.debug("net", "Shot accepted: shooter=%s weapon=%s" % [v.name, d.id])
	v.combat_ready = maxf(time, v.combat_ready) + reload
	if v.combat_ammo[weapon] > 0:
		v.combat_ammo[weapon] -= 1
	if d.type == "projectile":
		v.combat_last_projectile = proj_id
		game.shot_fx.send_resolved_projectile(id, weapon, origin, forward, proj_id)
		_launch(shooter, d, origin, forward, scale, proj_id)
	elif d.type != "melee":
		damage = _hitscan(shooter, d, origin, forward, scale, shot_id)
	if damage > 0.0:
		game.shot_fx.send_confirmed_hit(id, weapon, shot_id, damage)


## Rebuild a no-roll camera basis. A vertical shot uses the replicated yaw.
static func bullet_right(forward: Vector3, head_right: Vector3) -> Vector3:
	var right := forward.cross(Vector3.UP)
	if right.is_zero_approx():
		right = head_right - forward * head_right.dot(forward)
	return right.normalized()


func _melee_trace(shooter: Node, d: Dictionary, origin: Vector3, forward: Vector3) -> Dictionary:
	var exclude: Array[RID] = [shooter.get_rid()]
	return Damage.trace(shooter.get_world_3d(), origin, origin + forward * (float(d.range) / U), exclude)


func _launch(shooter: Node, d: Dictionary, origin: Vector3, forward: Vector3, scale: float, proj_id: int) -> void:
	var p := Projectile.new()
	p.setup(d, shooter, origin, forward)
	p.damage_scale = scale
	p.net_id = proj_id
	p.quiet = true                         # The server relays the authoritative impact separately.
	game.add_child(p)
	p.prestep(Weapons.PRESTEP)


func _hitscan(shooter: Node, d: Dictionary, origin: Vector3, forward: Vector3, scale: float, shot_id: int) -> float:
	var world: World3D = shooter.get_world_3d()
	var exclude: Array[RID] = []
	if shooter is CollisionObject3D:
		exclude.append((shooter as CollisionObject3D).get_rid())
	var confirmed := 0.0
	var amount: float = float(d.damage) * scale
	match d.type:
		"bullet":
			var right := bullet_right(forward, shooter.head.global_basis.x)
			var up := right.cross(forward)
			var points := PackedVector3Array()
			var shooter_id: int = game.id_of(shooter)
			for dir in Weapons.bullet_dirs(d, forward, right, up, randi()):
				var hit := Damage.trace(world, origin, origin + dir * (8192.0 / U), exclude)
				if hit.is_empty():
					continue
				points.append(hit.position)
				confirmed += _hit_damage(shooter, hit.collider, amount, dir, d.id)
			game.shot_fx.send_resolved_bullets(shooter_id, WeaponDefs.index_of(d.id), origin, points, shot_id, confirmed)
			return 0.0  # Bullet feedback is already part of the impact RPC.
		"rail":
			var end := origin + forward * (float(d.range) / U)
			for i in int(d.pierce):
				var hit := Damage.trace(world, origin, end, exclude)
				if hit.is_empty():
					break
				if not hit.collider.has_method("take_damage"):
					break
				confirmed += _hit_damage(shooter, hit.collider, amount, forward, d.id)
				exclude.append(hit.rid)
		"beam":
			var end := origin + forward * (float(d.range) / U)
			var hit := Damage.trace(world, origin, end, exclude)
			if not hit.is_empty():
				confirmed = _hit_damage(shooter, hit.collider, amount, forward, d.id)
	return confirmed


## Only hits accepted against players count towards accuracy.
func _hit_damage(shooter: Node, target: Object, amount: float, dir: Vector3, weapon_id: String) -> float:
	if target.has_method("is_local"):
		return amount if game.apply_hit(game.id_of(shooter), target, amount, dir, weapon_id, false) else 0.0
	if target.has_method("take_damage"):
		target.take_damage(amount, shooter, dir, weapon_id)
	return 0.0
