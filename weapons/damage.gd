class_name Damage
extends RefCounted
## Shared damage helpers corresponding to Q3 G_RadiusDamage / CanDamage.
##
## Damageable nodes join the damageable group and provide:
##   take_damage(amount: float, attacker: Node, dir: Vector3, weapon: String, splash: bool)
##   get_damage_aabb() -> AABB in world coordinates.
##   get_damage_origin() -> Vector3 at the Q3 origin, 24u above the feet.

const U := 32.0
## Gibs (characters/character_model.gd) live on their own layer; shots and sight lines pass through them.
const GIB_LAYER := 1 << 7
## Invisible walls over tops that nobody should stand on (tools/layouts/clips.py) stop players and nothing else.
const CLIP_LAYER := 1 << 8
const HIT_MASK := 0xFFFFFFFF & ~GIB_LAYER & ~CLIP_LAYER


## Radius damage = damage * (1 - distance to nearest AABB point / radius).
## Direction = target origin - explosion + 24u upward, enabling rocket-jump lift.
static func radius_damage(ctx: Node, origin: Vector3, attacker: Node,
		damage: float, radius_u: float, ignore: Node = null, weapon := "") -> void:
	var radius := radius_u / U
	for n in ctx.get_tree().get_nodes_in_group("damageable"):
		if n == ignore or not is_instance_valid(n):
			continue
		var box: AABB = n.get_damage_aabb()
		var v := Vector3.ZERO
		for i in 3:
			if origin[i] < box.position[i]:
				v[i] = box.position[i] - origin[i]
			elif origin[i] > box.end[i]:
				v[i] = origin[i] - box.end[i]
		var dist := v.length()
		if dist >= radius:
			continue
		if not can_damage(ctx.get_world_3d(), origin, n):
			continue
		var points := damage * (1.0 - dist / radius)
		var dir: Vector3 = n.get_damage_origin() - origin
		dir.y += 24.0 / U
		n.take_damage(points, attacker, dir, weapon, true)


## Check that no wall blocks the ray from explosion to target. Q3 CanDamage traces MASK_SOLID, so other players in
## between do not shield the target.
static func can_damage(world: World3D, origin: Vector3, target: Node) -> bool:
	var q := PhysicsRayQueryParameters3D.create(origin, target.get_damage_origin(), HIT_MASK)
	var hit := world.direct_space_state.intersect_ray(q)
	while not hit.is_empty() and hit.collider != target and hit.collider.has_method("get_damage_aabb"):
		q.exclude = q.exclude + [hit.rid]
		hit = world.direct_space_state.intersect_ray(q)
	return hit.is_empty() or hit.collider == target


## Return the intersect_ray result, or {} on a miss.
static func trace(world: World3D, from: Vector3, to: Vector3, exclude: Array[RID] = []) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, HIT_MASK)
	q.exclude = exclude
	return world.direct_space_state.intersect_ray(q)


## The same for the map alone: people and practice targets do not count as walls.
static func trace_map(world: World3D, from: Vector3, to: Vector3, exclude: Array[RID] = []) -> Dictionary:
	var skip := exclude.duplicate()
	for i in 8:
		var hit := trace(world, from, to, skip)
		if hit.is_empty() or not hit.collider.has_method("take_damage"):
			return hit
		skip.append(hit.rid)
	return {}
