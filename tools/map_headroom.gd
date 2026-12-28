extends SceneTree
## Find ramps and stairs that run under a slab: spots where a body stands with room at the hips but not at the head.
##   godot --headless -s tools/map_headroom.gd [-- <map id> ...]     (default: every map and practice level)
## Measuring straight up from the middle of a ramp misses them, because the body is a meter wide: a ramp whose edge lines
## up with the opening above looks clear, yet whoever walks on that side has half the body under the slab.
## HEAD = such a place, with the lowest free height found; exit code 1. Accepted ones: tools/map_exceptions.json.
## Only floors named Ramp* and Stair* (docs/MAP_PIPELINE.md) next to the bots' navmesh are tested.

const BotNav := preload("res://bots/bot_nav.gd")
const Exceptions := preload("res://tools/map_exceptions.gd")
const STEP := 0.25
const WIDTH := 0.96                        # Slightly under the body's 1 m, so touching is allowed.
const STAND := 1.75
const HIPS := Vector2(0.6, 0.9)            # Heights above the floor where the body must fit, or nobody stands there ...
const HEAD := 0.95                         # ... and from here up to STAND it must fit too.
const NAV_REACH := 1.2                     # The navmesh ends where a body no longer fits; look this far beyond it.
const CLUSTER := 2.5
const MIN_SPOTS := 3                       # Fewer are a grazed corner.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var ids := OS.get_cmdline_user_args()
	var found := 0
	for info in MapList.LIST + MapList.PRACTICE:
		if ids.is_empty() or info.id in ids:
			found += await _scan(info)
	print("%s (%d)" % ["CLEAN" if found == 0 else "LOW CEILINGS", found])
	quit(1 if found else 0)


func _scan(info: Dictionary) -> int:
	var m: Node3D = load(info.scene).instantiate()
	root.add_child(m)
	var nav: Node = BotNav.new()
	m.add_child(nav)
	await nav.build(m)
	for i in 4:
		await physics_frame
	var space := m.get_world_3d().direct_space_state
	var body := PhysicsShapeQueryParameters3D.new()
	body.shape = BoxShape3D.new()
	body.collision_mask = 1
	var places: Array[Dictionary] = []     # {at, free, spots, who}
	var spots := 0
	for xi in range(-200, 201):
		for zi in range(-520, 241):        # The training tube runs far north.
			var top := 17.0
			for layer in 7:
				var from := Vector3(xi * STEP + 0.03, top, zi * STEP + 0.03)
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, Vector3(from.x, -8.0, from.z), 1))
				if hit.is_empty():
					break
				var at: Vector3 = hit.position
				top = at.y - 0.5
				var floor_name := String(hit.collider.name)
				if hit.normal.y < 0.7 or not (floor_name.begins_with("Ramp") or floor_name.begins_with("Stair")):
					continue
				if nav.closest(at).distance_to(at) > NAV_REACH or not _blockers(space, body, at, HIPS.x, HIPS.y).is_empty():
					continue
				spots += 1
				var over := _blockers(space, body, at, HEAD, STAND)
				if over.is_empty():
					continue
				var free := HEAD
				while free < STAND and _blockers(space, body, at, HEAD, free + 0.05).is_empty():
					free += 0.05
				var known := places.filter(func(p: Dictionary) -> bool: return p.at.distance_to(at) < CLUSTER)
				if known.is_empty():
					places.append({"at": at, "free": free, "spots": 1, "who": over[0]})
				else:
					known[0].spots += 1
					if free < known[0].free:
						known[0].merge({"at": at, "free": free, "who": over[0]}, true)
	places = places.filter(func(p: Dictionary) -> bool: return p.spots >= MIN_SPOTS)
	var known := Exceptions.new(info.id, "headroom")
	var open := 0
	print("%s: %d spots on slopes, %d low places" % [info.id, spots, places.size()])
	for p in places:
		var why := known.accepted("HEAD", p.at)
		open += 1 if why.is_empty() else 0
		print("  %s (%.1f, %.1f, %.1f)  %.2f m free under %s, %d spots%s" % ["HEAD" if why.is_empty() else "ok  ", p.at.x, p.at.y, p.at.z,
				p.free, p.who, p.spots, "" if why.is_empty() else "  [%s]" % why])
	known.report_unused()
	m.queue_free()
	await process_frame
	return open


## Names of the colliders a body standing on p touches between two heights.
func _blockers(space: PhysicsDirectSpaceState3D, body: PhysicsShapeQueryParameters3D, p: Vector3, from: float, to: float) -> Array:
	(body.shape as BoxShape3D).size = Vector3(WIDTH, to - from, WIDTH)
	body.transform.origin = p + Vector3.UP * (from + to) * 0.5
	return space.intersect_shape(body, 2).map(func(r: Dictionary) -> String: return String(r.collider.name))
