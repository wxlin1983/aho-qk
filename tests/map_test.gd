extends SceneTree
## Validate every map registered in maps/map_list.gd:
##   enough grounded, unblocked spawns and valid floor pickups;
##   reachable pickups/return paths, no bot floor inside solids, and actual jump-pad landings matching bot predictions;
##   a baked lightmap that still covers every mesh of the model;
##   a planet lit by the same star as the map;
##   a NOTE (not a failure) when the model changed since the bake (tools/lightmap_stamp.gd).
##   godot --headless -s tests/map_test.gd [-- <map id> ...]     (default: every map)

const SPAWN_VIEW := 4.0                # Meters of free sight a fresh player needs (median of five rays ahead).
const BotNav := preload("res://bots/bot_nav.gd")
const PLAYER_SCENE := preload("res://player/player.tscn")
const Stamp := preload("res://tools/lightmap_stamp.gd")
var fails := 0


var _stamp_checked := false


## Moving one vertex inside a mesh changes neither its bounds nor its counts, but the lightmap no longer fits.
func _check_stamp() -> void:
	var stamps := []
	for order: Array in [[0, 1, 2, 3], [0, 2, 1, 3], [0, 1, 2, 4]]:
		var points := [Vector3.ZERO, Vector3(4, 0, 0), Vector3(0, 0, 4), Vector3(1, 0, 1), Vector3(1.1, 0, 1)]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array(order.map(func(k: int) -> Vector3: return points[k]))
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_POINTS, arrays)
		var model := Node3D.new()
		var part := MeshInstance3D.new()
		part.name = "Part"
		part.mesh = mesh
		model.add_child(part)
		stamps.append(Stamp.signature(model))
		model.free()
	check("Lightmap stamp notices a move inside a mesh, not vertex order", stamps[0] == stamps[1] and stamps[0] != stamps[2], "")


func _initialize() -> void:
	_run.call_deferred()


func check(name: String, ok: bool, detail: String) -> void:
	print("%s  %s  (%s)" % ["PASS" if ok else "FAIL", name, detail])
	if not ok: fails += 1


func _run() -> void:
	var only := OS.get_cmdline_user_args()
	for id in only:
		check("%s is registered" % id, not MapList.find(id).is_empty(), "")
	for info in MapList.LIST + MapList.TEST_MAPS:
		if only.is_empty() or info.id in only:
			await _check_map(info)
	print("ALL PASS (0 failed)" if fails == 0 else "FAILURES (%d failed)" % fails)
	quit(fails)


func _check_map(info: Dictionary) -> void:
	print("== %s (%s)" % [info.name, info.scene])
	var m: Node3D = load(info.scene).instantiate()
	# Ignore offline players and practice dummies.
	for n in m.get_children():
		if n.name == "Player" or n.get_script() == preload("res://player/target_dummy.gd"):
			m.remove_child(n)
			n.free()
	root.add_child(m)
	for i in 3:
		await physics_frame
	var space := m.get_world_3d().direct_space_state

	var lightmap := m.get_node_or_null("Lightmap") as LightmapGI
	if lightmap:                       # Stale after a model change until tools/bake_lightmap.sh runs again.
		var lit := {}
		for i in lightmap.light_data.get_user_count():
			lit[lightmap.get_node_or_null(lightmap.light_data.get_user_path(i))] = true
		var unlit := []
		for mi in m.get_node("Level/Model").find_children("*", "MeshInstance3D", true, false):
			if not lit.has(mi):
				unlit.append(mi.name)
		check("%s: lightmap matches the model" % info.id, unlit.is_empty() and not lit.has(null), "meshes=%d unlit=%s" % [lit.size(), unlit])
		if not _stamp_checked:
			_stamp_checked = true
			_check_stamp()
		var st := Stamp.status(info.id, m.get_node("Level/Model"))
		if st != "fresh":                # Linux cannot bake, so this is a reminder rather than a failure.
			print("NOTE  %s: lightmap %s; bake on the laptop: bash tools/bake_lightmap.sh %s" % [info.id,
					"is older than the model" if st == "stale" else "has no stamp", info.id])

	var world := m.get_node_or_null("WorldEnvironment") as WorldEnvironment
	var sky := world.environment.sky.sky_material as ShaderMaterial if world else null
	if sky:                            # Both come from one number in tools/make_maps.py unless somebody edits the scene.
		var star = sky.get_shader_parameter("star_dir")
		var off: float = rad_to_deg(star.angle_to(m.get_node("Sun").global_basis.z)) if star else 180.0
		check("%s: planet and shadows share one star" % info.id, off < 0.1 and sky.get_shader_parameter("planet_map") != null,
				"degrees apart=%.2f; python3 tools/make_maps.py %s writes both" % [off, info.id])

	var spawns: Array = m.get_node("SpawnPoints").get_children()
	var most: int = info.players.get_slice("~", 1).to_int()     # "4~8 人" -> 8; docs/LEVEL_DESIGN.md section 4.
	check("%s: spawns for %d players and two more" % [info.id, most], most > 1 and spawns.size() >= most + 2, "count=%d" % spawns.size())
	var bad := []
	for sp in spawns:
		var p: Vector3 = sp.global_position
		var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.2, p + Vector3.DOWN * 0.4))
		var box := BoxShape3D.new()
		box.size = Vector3(0.9, 1.6, 0.9)
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = box
		q.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * 0.95)
		if down.is_empty() or not space.intersect_shape(q, 1).is_empty():
			bad.append(sp.name)
	check("%s: spawns grounded and unobstructed" % info.id, bad.is_empty(), str(bad))

	var items: Array = m.get_node("Items").get_children()
	bad = []
	for it in items:
		var p: Vector3 = it.global_position
		var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.3, p + Vector3.DOWN * 0.3))
		var buried := true                                     # A ray starting inside a solid still finds ground.
		for side: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			var inside := PhysicsPointQueryParameters3D.new()
			inside.position = p + Vector3.UP * 0.4 + side * 0.1  # Touching a wall is fine; being enclosed is not.
			buried = buried and not space.intersect_point(inside, 1).is_empty()
		if ItemDefs.find(it.item_id).is_empty() or down.is_empty() or buried:
			bad.append(it.name)
	check("%s: valid grounded items" % info.id, bad.is_empty(), "items=%d invalid=%s" % [items.size(), bad])

	# Most spawns look at the map center; in a corridor that is a wall right in front of the eyes.
	var facing_wall := []
	for s: Node3D in spawns:
		var eye := s.global_position + Vector3.UP * 1.5
		var ahead := []
		for turn: float in [-25.0, -12.0, 0.0, 12.0, 25.0]:
			var to := eye - s.global_basis.z.rotated(Vector3.UP, deg_to_rad(turn)) * 60.0
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, to, 1))
			ahead.append(60.0 if hit.is_empty() else eye.distance_to(hit.position))
		ahead.sort()
		if ahead[2] < SPAWN_VIEW:
			facing_wall.append("%s %.1f m" % [s.name, ahead[2]])
	check("%s: spawns do not face a wall" % info.id, facing_wall.is_empty(), str(facing_wall))

	# Require item/spawn connectivity and return routes to avoid trapping bots.
	var nav: Node = BotNav.new()
	root.add_child(nav)
	await nav.build(m)
	var verts: PackedVector3Array = nav.navmesh.get_vertices()
	var buried_floor := 0
	for i in nav.navmesh.get_polygon_count():
		buried_floor += 1 if nav.inside_solid(nav.navmesh.get_polygon(i), verts) else 0
	check("%s: no bot floor inside solids" % info.id, buried_floor == 0, "polygons=%d inside=%d" % [
			nav.navmesh.get_polygon_count(), buried_floor])

	var anchor: Vector3 = spawns[0].global_position
	var unreachable := []
	var trapped := []
	for n in items + spawns:
		var p: Vector3 = n.global_position
		if n in items and not nav.reachable(p, anchor):
			unreachable.append(n.name)
		if not nav.reachable(anchor, p):
			trapped.append(n.name)              # Elevated spawns may be drop-only, but must allow escape.
	check("%s: bots can reach every item" % info.id, unreachable.is_empty(), str(unreachable))
	check("%s: return routes from every location" % info.id, trapped.is_empty(), str(trapped))

	# An upward 40 m ray from every spawn/pickup must hit a roof or enclosure, preventing rocket-jump escape.
	var open_sky := []
	for n in items + spawns:
		var p: Vector3 = n.global_position + Vector3.UP * 2.0
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(p, p + Vector3.UP * 40.0)).is_empty():
			open_sky.append(n.name)
	if info.id != "arena":
		check("%s: roof/enclosure contains rocket jumps" % info.id, open_sky.is_empty(), str(open_sky))

	# Which tops need a clip is up to tools/map_perch.gd; here only that it cannot stop shots.
	var clips: CollisionObject3D = m.get_node_or_null("PlayerClips")
	if clips:
		check("%s: player clips stop only players" % info.id, clips.collision_layer == Damage.CLIP_LAYER
				and clips.get_children().all(func(c: CollisionShape3D) -> bool: return c.shape.points.size() >= 6),
				"layer=%d clips=%d" % [clips.collision_layer, clips.get_child_count()])

	# Navigation leaves out authored links across a gap no running jump can cross (bot_nav.gd).
	var authored: Node = m.get_node_or_null("NavLinks")
	if authored and authored.get_child_count() > 0:
		var made: int = nav.link_info.filter(func(l): return l[2] == "manual").size()
		check("%s: bots can use every authored link" % info.id, made == authored.get_child_count(),
				"links=%d of %d" % [made, authored.get_child_count()])

	# Launch a real player to compare the landing against the bot trajectory.
	var pads: Array = m.find_children("*", "Area3D", true, false).filter(func(n): return "apex" in n)
	for pad in pads:
		var link: Array = []
		for l in nav.link_info:
			if l[2] == "jump_pad" and l[0].distance_to(pad.global_position) < 1.5:
				link = l
		if link.is_empty():
			check("%s: pad %s has a bot link" % [info.id, pad.name], false, "")
			continue
		var p: CharacterBody3D = PLAYER_SCENE.instantiate()
		m.add_child(p)
		p.global_position = pad.global_position + Vector3(0, 0.05, 0)
		p.velocity = Vector3.ZERO
		var landed := Vector3.INF
		var airborne := false
		for i in 120 * 5:
			await physics_frame
			if not p.is_on_floor():
				airborne = true
			elif airborne:
				landed = p.global_position
				break
		check("%s: pad %s landing" % [info.id, pad.name], landed != Vector3.INF and landed.distance_to(link[1]) < 2.5,
				"player_landing=%s predicted_landing=%s" % [landed, link[1]])
		p.queue_free()

	# Teleporters need a bot link and a reachable exit; hazards keep spawns and items >= 8 m away
	# (docs/LEVEL_DESIGN.md), or the smaller "clearance" a deliberate edge hazard carries (dock2 chasm).
	# Maps without them skip these checks.
	for t in m.find_children("*", "Area3D", true, false).filter(func(n): return n.is_in_group("teleporters")):
		var has_link: bool = nav.link_info.any(func(l): return l[2] == "teleport" and l[0].distance_to(t.global_position) < 0.1)
		check("%s: teleporter %s has a bot link" % [info.id, t.name], has_link, "")
		check("%s: teleporter %s exit reaches the map" % [info.id, t.name], nav.reachable(anchor, t.destination), "")
	for h in m.find_children("*", "Area3D", true, false).filter(func(n): return n.is_in_group("hazards")):
		var box: AABB = h.world_box()
		var clearance: float = h.get_meta("clearance", 8.0)
		var close := []
		for n in items + spawns:
			var q: Vector3 = n.global_position
			var c := Vector3(clampf(q.x, box.position.x, box.end.x), clampf(q.y, box.position.y, box.end.y),
					clampf(q.z, box.position.z, box.end.z))
			if q.distance_to(c) < clearance:
				close.append(n.name)
		check("%s: hazard %s keeps spawns and items >= %s m away" % [info.id, h.name, clearance], close.is_empty(), str(close))
	nav.queue_free()
	m.queue_free()
	await process_frame
