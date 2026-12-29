extends RefCounted
## Human gamepad look and aim assistance; movement and bot commands stay in player.gd.

var player: CharacterBody3D
var _assist := 1.0
var _turn_boost := 0.0


func _init(owner_player: CharacterBody3D) -> void:
	player = owner_player


## Gamepad deflection controls angular velocity via Settings.pad_speed and accelerates at full deflection.
## Integrate look each render frame in _process, unlike discrete mouse deltas.
func update(delta: float) -> void:
	if player.pad == null or player.dead or player.is_frozen():
		return
	var v: Vector2 = player.pad.look()
	if v == Vector2.ZERO:
		_turn_boost = 0.0
		return
	_turn_boost = _turn_boost + delta if absf(v.x) > 0.9 else 0.0
	var boost := 1.0 + clampf((_turn_boost - 0.25) / 0.3, 0.0, 1.0) * 0.8     # After 0.25 s fully deflected, ramp to 1.8x over 0.3 s.
	var rate := deg_to_rad(Settings.pad_speed) * _aim_assist(delta)
	var dy := -v.y if Settings.pad_invert_y else v.y
	player.head.rotate_y(-v.x * rate * boost * delta)
	player.camera.rotation.x = clampf(player.camera.rotation.x - dy * rate * Settings.PAD_PITCH_SCALE * delta,
			deg_to_rad(-89.0), deg_to_rad(89.0))


## Gamepad aim assist slows turning near visible enemies without pulling the crosshair.
## Return a smoothly changing turn multiplier to avoid sudden stalls.
func _aim_assist(delta: float) -> float:
	var target := 1.0
	if Settings.aim_assist and enemy_under_crosshair():
		target = AIM_ASSIST_SLOW
	_assist = lerpf(_assist, target, 1.0 - exp(-delta / 0.06))
	return _assist


const AIM_ASSIST_SLOW := 0.45         # Turn multiplier while aiming at an enemy.
const AIM_ASSIST_RADIUS := 1.0        # Meters: target body plus margin; angular tolerance shrinks with distance.
const AIM_ASSIST_RANGE := 45.0        # Maximum assistance range in meters.


## Find visible enemies near the crosshair, including players, bots, and practice dummies.
func enemy_under_crosshair() -> bool:
	var eye: Vector3 = player.camera.global_position
	var fwd: Vector3 = -player.camera.global_basis.z
	var best: Node3D = null
	var best_d := INF
	for n in player.get_tree().get_nodes_in_group("damageable"):
		if n == player or not n is Node3D or n.get("dead") == true or not n.has_method("get_damage_origin"):
			continue
		var game: Node = player.get_node("Net").net_game
		if game != null and n.get("team_id") != null and game.same_team(game.id_of(player), game.id_of(n)):
			continue
		var c: Vector3 = n.get_damage_origin() + Vector3.UP * 0.3
		var to := c - eye
		var d := to.length()
		if d < 0.5 or d > AIM_ASSIST_RANGE or d > best_d:
			continue
		var along := to.dot(fwd)
		if along <= 0.0:
			continue
		var off := (to - fwd * along).length()        # Distance from the aim ray to target center.
		if off < AIM_ASSIST_RADIUS:
			best = n
			best_d = d
	if best == null:
		return false
	var q := PhysicsRayQueryParameters3D.create(eye, best.get_damage_origin() + Vector3.UP * 0.3, Damage.HIT_MASK)
	q.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or hit.collider == best
