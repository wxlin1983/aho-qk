extends SceneTree
## Find spots where a player's view ends up inside visible geometry that has no collision.
##   godot --headless -s tools/map_clip.gd [-- <map id> ...]     (default: every map and practice level)
## CLIP = the view is inside while standing: fix it (add collision or move the part); exit code 1.
## JUMP = only near the top of a jump, under something without collision: minor, judge by eye. Run it after changing a map's shape (docs/MAP_PIPELINE.md).
##
## Every visible opaque mesh of the map model becomes a trimesh on a spare physics layer. Then every 0.25 m, on every
## floor a standing body fits on and bots can reach, a small sphere at eye height is tested against that layer, once
## standing and once at the top of a jump.
## Not covered: crouching, the weapon model, transparent materials, spots only a rocket jump reaches, and parts that
## stick out less than about 0.4 m, because the body keeps the eye that far from the wall.

const BotNav := preload("res://bots/bot_nav.gd")
const Exceptions := preload("res://tools/map_exceptions.gd")
const VIS_LAYER := 1 << 19
const STEP := 0.25                         # At 0.5 posts and whatever lines a wall slipped through.
const BODY := Vector3(0.98, 1.6, 0.98)     # Standing body, slightly shrunk so touching a wall is allowed.
const EYE := 1.56                          # Eye height above the floor (player.gd STAND_EYE, 50 units).
const JUMP := 1.39                         # Peak jump height (docs/MOVEMENT.md).
const EYE_RADIUS := 0.12
const MIN_SPOTS := 2                       # Fewer hits of one mesh on one floor are a grazed corner.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var ids := OS.get_cmdline_user_args()
	var found := 0
	for info in MapList.LIST + MapList.PRACTICE:
		if ids.is_empty() or info.id in ids:
			found += await _scan(info)
	print("%s (%d)" % ["CLEAN" if found == 0 else "CLIPPING", found])
	quit(1 if found else 0)


func _scan(info: Dictionary) -> int:
	var m: Node3D = load(info.scene).instantiate()
	root.add_child(m)
	var nav: Node = BotNav.new()
	m.add_child(nav)
	await nav.build(m)
	var compared := _add_visual_bodies(m.get_node("Level"), m)
	if compared == 0:                      # Never report a map as clean when nothing was compared.
		printerr("%s: no visible meshes under Level" % info.id)
		return 1
	for i in 4:
		await physics_frame
	var space := m.get_world_3d().direct_space_state
	var body := _query(BoxShape3D.new(), 1)
	(body.shape as BoxShape3D).size = BODY
	var eye := _query(SphereShape3D.new(), VIS_LAYER)
	(eye.shape as SphereShape3D).radius = EYE_RADIUS
	var hits := {}                         # "mesh, floor height" -> positions
	var spots := 0
	for xi in range(-200, 201):
		for zi in range(-520, 241):        # The training tube runs far north.
			var top := 17.0
			for layer in 7:
				var from := Vector3(xi * STEP + 0.07, top, zi * STEP + 0.07)
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, Vector3(from.x, -8.0, from.z), 1))
				if hit.is_empty():
					break
				var floor_pos: Vector3 = hit.position
				top = floor_pos.y - 0.5
				body.transform.origin = floor_pos + Vector3.UP * (BODY.y / 2.0 + 0.09)
				if hit.normal.y < 0.7 or not space.intersect_shape(body, 1).is_empty():
					continue
				spots += 1
				var heights := [EYE]
				body.transform.origin.y += JUMP
				if space.intersect_shape(body, 1).is_empty():
					heights.append(EYE + JUMP)
				var meshes := {}           # mesh -> hit while standing
				for h: float in heights:
					eye.transform.origin = floor_pos + Vector3.UP * h
					for r in space.intersect_shape(eye, 4):
						var hit_mesh := String(r.collider.get_meta("mesh"))
						meshes[hit_mesh] = meshes.get(hit_mesh, false) or h == EYE
				if meshes.is_empty() or not nav.reachable(floor_pos):
					continue
				for mesh: String in meshes:
					var key := "%s %s, floor %d m" % ["CLIP" if meshes[mesh] else "JUMP", mesh, roundi(floor_pos.y)]
					if not hits.has(key):
						hits[key] = []
					hits[key].append(floor_pos)
	var keys := hits.keys().filter(func(k: String) -> bool: return hits[k].size() >= MIN_SPOTS)
	keys.sort_custom(func(a: String, b: String) -> bool: return hits[a].size() > hits[b].size())
	var clips := keys.filter(func(k: String) -> bool: return k.begins_with("CLIP")).size()
	print("%s: %d meshes, %d standable spots, %d clipping parts, %d above jumps" % [info.id, compared, spots, clips,
			keys.size() - clips])
	var known := Exceptions.new(info.id, "clip")
	for key: String in keys:
		var at: Vector3 = hits[key][hits[key].size() / 2]
		var why := known.accepted("CLIP", at) if key.begins_with("CLIP") else ""
		clips -= 0 if why.is_empty() else 1
		print("  %s: %d spots, e.g. %v%s" % [key, hits[key].size(), at, "" if why.is_empty() else "  [%s]" % why])
	known.report_unused()
	m.queue_free()
	await process_frame
	return clips


func _query(shape: Shape3D, mask: int) -> PhysicsShapeQueryParameters3D:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = mask
	return q


## Return the number of meshes added.
func _add_visual_bodies(level: Node, m: Node3D) -> int:
	var n := 0
	for mi: MeshInstance3D in level.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var surface := mi.get_active_material(0)
		var mat := surface as BaseMaterial3D
		if (mat and mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED) or (surface and surface.resource_name == "water"):
			continue
		var shape := mi.mesh.create_trimesh_shape()
		if shape == null:
			continue
		shape.backface_collision = true
		var cs := CollisionShape3D.new()
		cs.shape = shape
		var body := StaticBody3D.new()
		body.collision_layer = VIS_LAYER
		body.collision_mask = 0
		body.set_meta("mesh", mi.name)
		body.add_child(cs)
		m.add_child(body)
		body.global_transform = mi.global_transform
		n += 1
	return n
