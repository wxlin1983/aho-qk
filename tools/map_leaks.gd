extends SceneTree
## Find seams in the model through which players see the outside: two bevelled blocks that meet in a corner leave a slit.
##   godot --headless -s tools/map_leaks.gd [-- <map id> ...]     (default: every map and practice level; about a minute each)
## From every standable spot close to a wall it looks in all directions. A LEAK is a view that misses every visible mesh
## although a collider (wall, floor) stands in its way, and whose neighbors a fraction of a degree away miss as well (a
## single miss is a ray that ran exactly along an edge). It only counts as a seam with opaque surface close by on both
## sides: elsewhere the collider is simply larger than what is seen. Reported at the collider. Exit code 1.
## Not covered: slits that only show from farther away or from the air, and views that end on another room's outside.

const BotNav := preload("res://bots/bot_nav.gd")
const Exceptions := preload("res://tools/map_exceptions.gd")
const VIS_LAYER := 1 << 19
const STEP := 0.5
const EYE := 1.56
const NEAR := 1.1                          # Only spots with a wall this close.
const FAR := 300.0
const JITTER := 0.002                      # Radians between a miss and the views that have to confirm it.
const BESIDE := 0.05                       # Radians to either side where a seam has its walls ...
const DEPTH := 1.0                         # ... at most this much nearer or farther than the collider.
const CLUSTER := 1.5

var space: PhysicsDirectSpaceState3D
var ray := PhysicsRayQueryParameters3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var ids := OS.get_cmdline_user_args()
	var found := 0
	for info in MapList.LIST + MapList.PRACTICE:
		if ids.is_empty() or info.id in ids:
			found += await _scan(info)
	print("%s (%d)" % ["CLEAN" if found == 0 else "LEAKS", found])
	quit(1 if found else 0)


func _scan(info: Dictionary) -> int:
	var m: Node3D = load(info.scene).instantiate()
	root.add_child(m)
	var nav: Node = BotNav.new()
	m.add_child(nav)
	await nav.build(m)
	for mi: MeshInstance3D in m.get_node("Level").find_children("*", "MeshInstance3D", true, false):
		var shape := mi.mesh.create_trimesh_shape() if mi.mesh else null
		if shape == null:
			continue
		shape.backface_collision = true
		var cs := CollisionShape3D.new()
		cs.shape = shape
		var body := StaticBody3D.new()
		body.collision_layer = VIS_LAYER
		body.add_child(cs)
		var mat := mi.get_active_material(0) as BaseMaterial3D
		body.set_meta("opaque", mat == null or mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED)
		m.add_child(body)
		body.global_transform = mi.global_transform
	for i in 4:
		await physics_frame
	space = m.get_world_3d().direct_space_state
	var dirs: Array[Vector3] = []
	for pitch in range(-63, 64, 7):
		for yaw in 120:
			dirs.append(Vector3.FORWARD.rotated(Vector3.RIGHT, deg_to_rad(pitch)).rotated(Vector3.UP, deg_to_rad(yaw * 3 + 1.3)))
	var body := PhysicsShapeQueryParameters3D.new()
	body.shape = BoxShape3D.new()
	(body.shape as BoxShape3D).size = Vector3(0.98, 1.6, 0.98)
	body.collision_mask = 1
	var leaks: Array[Dictionary] = []          # {at, from, views, who}
	var spots := 0
	for xi in range(-100, 101):
		for zi in range(-130, 101):
			var top := 17.0
			for layer in 6:
				var from := Vector3(xi * STEP + 0.02, top, zi * STEP + 0.02)
				var hit := _look(from, Vector3.DOWN, top + 8.0, 1)
				if hit.is_empty():
					break
				var floor_pos: Vector3 = hit.position
				top = floor_pos.y - 0.5
				body.transform.origin = floor_pos + Vector3.UP * 0.9
				if hit.normal.y < 0.7 or not space.intersect_shape(body, 1).is_empty() or not _near_wall(floor_pos) or not nav.reachable(floor_pos):
					continue
				spots += 1
				_look_around(floor_pos + Vector3.UP * EYE, dirs, leaks)
	leaks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.views > b.views)
	print("%s: %d spots by a wall, %d leaking seams" % [info.id, spots, leaks.size()])
	var known := Exceptions.new(info.id, "leaks")
	var open := 0
	for l in leaks:
		var why := known.accepted("LEAK", l.at)
		open += 1 if why.is_empty() else 0
		print("  %s (%.1f, %.1f, %.1f) at %s: %d views, e.g. from (%.1f, %.1f, %.1f)%s" % ["LEAK" if why.is_empty() else "ok  ",
				l.at.x, l.at.y, l.at.z, l.who, l.views, l.from.x, l.from.y, l.from.z, "" if why.is_empty() else "  [%s]" % why])
	known.report_unused()
	m.queue_free()
	await process_frame
	return open


func _look_around(eye: Vector3, dirs: Array[Vector3], leaks: Array[Dictionary]) -> void:
	for d in dirs:
		if not _look(eye, d, FAR, VIS_LAYER).is_empty():
			continue
		var wall := _look(eye, d, FAR, 1)
		if wall.is_empty() or String(wall.collider.name).begins_with("Clip") or String(wall.collider.name).begins_with("Glass"):
			continue                           # Open to space on purpose.
		var side := d.cross(Vector3.UP).normalized()
		var up := side.cross(d)
		var misses := 0
		for o: Vector3 in [side, -side, up, -up]:
			if _look(eye, (d + o * JITTER).normalized(), FAR, VIS_LAYER).is_empty():
				misses += 1
		if misses < 2:                         # Along a slit both views in its direction miss too.
			continue
		var depth := eye.distance_to(wall.position)
		if not (_solid(eye, d, side, depth) and _solid(eye, d, -side, depth)) and not (_solid(eye, d, up, depth) and _solid(eye, d, -up, depth)):
			continue
		var known := leaks.filter(func(l: Dictionary) -> bool: return l.at.distance_to(wall.position) < CLUSTER)
		if known.is_empty():
			leaks.append({"at": wall.position, "from": eye, "views": 1, "who": String(wall.collider.name).rstrip("0123456789-")})
		else:
			known[0].views += 1


func _solid(eye: Vector3, d: Vector3, to: Vector3, depth: float) -> bool:
	var hit := _look(eye, (d + to * BESIDE).normalized(), depth + DEPTH, VIS_LAYER)
	return not hit.is_empty() and hit.collider.get_meta("opaque") and eye.distance_to(hit.position) > depth - DEPTH


func _near_wall(p: Vector3) -> bool:
	for k in 8:
		if not _look(p + Vector3.UP, Vector3.RIGHT.rotated(Vector3.UP, k * PI / 4), NEAR, 1).is_empty():
			return true
	return false


func _look(from: Vector3, dir: Vector3, reach: float, mask: int) -> Dictionary:
	ray.from = from
	ray.to = from + dir * reach
	ray.collision_mask = mask
	return space.intersect_ray(ray)
