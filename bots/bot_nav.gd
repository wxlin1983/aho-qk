extends Node
## Bake navigation from Level CSG and StaticBody3D colliders at startup, then add traversal links.
## Walking connectivity comes from the navmesh; drops, pads, and upward jumps need links.
##
## Link sources:
##   Drops: probe outward from navmesh boundaries and link to suitable floors below.
##   Jump pads: simulate the maps/jump_pad.gd apex trajectory to find a landing point.
##   Upward jumps: authored NavLinks markers with an End child and bidirectional metadata.
##   Gap jumps: a NavLinks marker whose straight line crosses a void or hazard; bots run up and jump at the edge.
##
##   path(from, to): route waypoints.
##   reachable(to): test connectivity from the map's main area before selecting a pickup.
##   random_point(): roaming destination.
##   queue_goal_scoring(brain): share path queries for goal decisions between physics steps.
##   gap(a, b), pad_link(p): what kind of link a bot is on (bot_brain.gd "Air control").

const AGENT_RADIUS := 0.5             # Player width is 30u = 0.94 m; align the radius to cell size.
const BODY_WIDTH := 0.92              # A little less than the player's 0.94 m, for touching surfaces.
const AGENT_HEIGHT := 1.2             # Crouched height is 40u = 1.25 m so bots can route through tunnels.
const MAX_CLIMB := 0.5                # STEPSIZE 18u, aligned to cell height.
const CELL := 0.25
const CELL_H := 0.1
const GRAVITY := 800.0 / 32.0         # g_gravity in m/s^2, used for pad trajectories.

const INSIDE_PROBE := 0.6              # Height above the floor tested for solids: over any step, under AGENT_HEIGHT.
const DROP_MIN := 0.8                 # Minimum vertical drop in meters.
const DROP_MAX := 10.0
const DROP_SAMPLE := 2.0              # Boundary probe spacing.
const DROP_PROBE := AGENT_RADIUS + 0.5   # Probe distance beyond boundaries, which are already inset by AGENT_RADIUS.

const VOID_DEPTH := 12.0              # No floor within this depth (m) counts as a void, as in bot_terrain.gd deadly_below.
const JUMP_SPEED := 270.0 / 32.0      # JUMP_VELOCITY and g_speed in m/s, for the reach of a gap jump.
const RUN_SPEED := 320.0 / 32.0

var baked := false                     # Bake readiness; CSG needs a frame before geometry is available.
var map: RID
var region: RID
var navmesh: NavigationMesh
var link_info: Array = []              # [start, end, kind] for tests and diagnostics.
var _gaps: Array = []                  # [start, end] of authored links across a void, in both directions if allowed.
var _links: Array[RID] = []
var _anchor := Vector3(0, 0, 10)       # First spawn point represents the main connected area.
var _space: PhysicsDirectSpaceState3D
var _exclude: Array[RID] = []
var _portals: Array = []               # [gate, exit], isolated from ordinary walking queries on layer 2.
var _portal_walks := {}                # Cached walking paths from each exit to every other gate.
var _scoring: Array = []               # Brains with goal candidates to score, served in order.
var _portal_costs: Array = []          # Shortest static exit-to-exit costs, including subsequent portal traversals.


## Run before the brains (priority -1), so that a decision made here already counts in this step.
func _ready() -> void:
	process_physics_priority = -2


## Await CSG geometry, bake Level navigation, and add links; baked becomes true when ready.
func build(level_root: Node3D) -> void:
	var level := level_root.get_node_or_null("Level")
	if level == null:
		level = level_root
	var csgs := level.find_children("*", "CSGShape3D", true, false).filter(
			func(n): return n.is_root_shape() and n.use_collision and not str(n.name).begins_with("Glass"))   # Windows must not become walkable floors.
	for i in 30:                         # CSG geometry becomes available on the next frame.
		if csgs.all(func(n): return not n.get_meshes().is_empty()):
			break
		await get_tree().process_frame
	await get_tree().physics_frame       # Wait for collision shapes before probing boundaries with rays.
	var t0 := Time.get_ticks_msec()
	navmesh = NavigationMesh.new()
	navmesh.agent_radius = AGENT_RADIUS
	navmesh.agent_height = AGENT_HEIGHT
	navmesh.agent_max_climb = MAX_CLIMB
	navmesh.agent_max_slope = 45.0
	navmesh.cell_size = CELL
	navmesh.cell_height = CELL_H
	var src := NavigationMeshSourceGeometryData3D.new()
	# Use CSG collision faces on the CPU without reading meshes through RenderingServer.
	for n in csgs:
		var shape: ConcavePolygonShape3D = n.bake_collision_shape()
		if shape and not shape.get_faces().is_empty():
			src.add_faces(shape.get_faces(), n.global_transform)
	_add_static_colliders(level, src)
	_add_hazard_obstructions(src)
	NavigationServer3D.bake_from_source_geometry_data(navmesh, src)
	_space = level_root.get_world_3d().direct_space_state
	_exclude_players()
	_remove_solid_interiors()

	map = NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(map, CELL)
	NavigationServer3D.map_set_cell_height(map, CELL_H)
	NavigationServer3D.map_set_up(map, Vector3.UP)
	NavigationServer3D.map_set_active(map, true)
	region = NavigationServer3D.region_create()
	NavigationServer3D.region_set_map(region, map)
	NavigationServer3D.region_set_navigation_mesh(region, navmesh)
	var spawns := level_root.get_node_or_null("SpawnPoints")
	if spawns and spawns.get_child_count() > 0:
		_anchor = spawns.get_child(0).global_position
	# Wait for asynchronous navigation synchronization before nearest-point queries (usually 1-3 physics frames).
	var t_bake := Time.get_ticks_msec() - t0
	for i in 120:
		if NavigationServer3D.map_get_iteration_id(map) > 0 and closest(_anchor).distance_to(_anchor) < 2.0:
			break
		await get_tree().physics_frame
	t0 = Time.get_ticks_msec() - t_bake
	_exclude_players()                   # Again: players may have joined during the wait.
	_add_manual_links(level_root)
	_add_pad_links(level_root)
	_add_teleport_links()
	_add_drop_links()
	# Wait for links to synchronize too, so immediate path queries can use them.
	var iteration := NavigationServer3D.map_get_iteration_id(map)
	for i in 120:
		await get_tree().physics_frame
		if NavigationServer3D.map_get_iteration_id(map) > iteration:
			break
	for i in _portals.size():
		for j in _portals.size():
			if i != j:
				_portal_walks[Vector2i(i, j)] = _walk(_portals[i][1], _portals[j][0])
	for i in _portals.size():
		var row := []
		for j in _portals.size():
			var leg: PackedVector3Array = _portal_walks.get(Vector2i(i, j), PackedVector3Array())
			row.append(0.0 if i == j else travel_distance(leg) + 0.25 if not leg.is_empty() else INF)
		_portal_costs.append(row)
	for k in _portals.size():
		for i in _portals.size():
			for j in _portals.size():
				_portal_costs[i][j] = minf(_portal_costs[i][j], _portal_costs[i][k] + _portal_costs[k][j])
	baked = true
	var kinds := {}
	for l in link_info:
		kinds[l[2]] = kinds.get(l[2], 0) + 1
	Log.info("bot", "Navigation baked: polygons=%d links=%s duration_ms=%d" % [navmesh.get_polygon_count(), kinds,
			Time.get_ticks_msec() - t0])


## Geometry probes must not see players.
func _exclude_players() -> void:
	_exclude.clear()
	for body in get_tree().get_nodes_in_group("damageable"):
		if body is CollisionObject3D:
			_exclude.append(body.get_rid())


## Colliders are hollow to the voxelizer, so the ground inside every pillar, crate and thick wall is baked as floor.
## Nobody gets in there, but it can be the floor nearest to a bot on a narrow ledge outside, which then walked into the
## wall for good (foundry2's smelting tower). Convex and box shapes only: a trimesh (arena's CSG) has no inside to query.
func _remove_solid_interiors() -> void:
	var verts := navmesh.get_vertices()
	var open: Array[PackedInt32Array] = []
	for i in navmesh.get_polygon_count():
		var poly := navmesh.get_polygon(i)
		if not inside_solid(poly, verts):
			open.append(poly)
	navmesh.clear_polygons()
	for poly in open:
		navmesh.add_polygon(poly)


## Whether every corner of a navmesh polygon lies in a solid. Corners are at the true floor height; the middle of a
## polygon on stairs can be well below them.
func inside_solid(poly: PackedInt32Array, verts: PackedVector3Array) -> bool:
	var q := PhysicsPointQueryParameters3D.new()
	q.exclude = _exclude
	for v in poly:
		q.position = verts[v] + Vector3.UP * INSIDE_PROBE
		if _space.intersect_point(q, 1).is_empty():
			return false
	return true


## Add StaticBody3D collision shapes under Level, e.g. -convcolonly boxes imported with a Blender-built
## map (docs/MAP_PIPELINE.md). Glass (windows) and Clip (roof/wall caps) must not become floors.
func _add_static_colliders(level: Node, src: NavigationMeshSourceGeometryData3D) -> void:
	var skipped := []
	for cs in level.find_children("*", "CollisionShape3D", true, false):
		var body := cs.get_parent()
		if not body is StaticBody3D or cs.disabled or cs.shape == null:
			continue
		var bname := str(body.name)
		if bname.begins_with("Glass") or bname.begins_with("Clip"):
			continue
		var faces := PackedVector3Array()
		if cs.shape is ConcavePolygonShape3D:
			faces = (cs.shape as ConcavePolygonShape3D).get_faces()
		elif cs.shape is ConvexPolygonShape3D:
			faces = _convex_faces((cs.shape as ConvexPolygonShape3D).points)
			if faces.is_empty():
				skipped.append(bname)
		elif cs.shape is BoxShape3D:
			faces = BoxMesh.new().get_faces()
			var size := (cs.shape as BoxShape3D).size
			for i in faces.size():
				faces[i] *= size
		if not faces.is_empty():
			src.add_faces(faces, cs.global_transform)
	if not skipped.is_empty():
		Log.debug("bot", "Colliders left out of navigation (over 32 points): %s" % [skipped])


## Carve hazard volumes (maps/hazard.gd) out of the navmesh, padded by the agent radius, so bots never path
## through a lava channel or onto the floor of a kill pit.
func _add_hazard_obstructions(src: NavigationMeshSourceGeometryData3D) -> void:
	for h in get_tree().get_nodes_in_group("hazards"):
		var box: AABB = h.world_box()
		var x0 := box.position.x - AGENT_RADIUS
		var x1 := box.end.x + AGENT_RADIUS
		var z0 := box.position.z - AGENT_RADIUS
		var z1 := box.end.z + AGENT_RADIUS
		var outline := PackedVector3Array([Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1)])
		# Up to just above the hazard top only: a walkway or grate bridge over it stays walkable.
		src.add_projected_obstruction(outline, box.position.y - 1.0, box.size.y + 1.1, true)


## True when p lies in or just above a hazard box (drop links must not land there).
func _in_hazard(p: Vector3) -> bool:
	for h in get_tree().get_nodes_in_group("hazards"):
		var box: AABB = h.world_box().grow(AGENT_RADIUS)
		if box.has_point(p):
			return true
	return false


## Teleporters (maps/teleporter.gd): one-way link from the gate field to the exit. The start stays at the
## field center rather than the nearest navmesh point, so a bot keeps walking into the trigger instead of
## turning toward the exit early (bot_brain advances a waypoint 0.7 m before reaching it).
func _add_teleport_links() -> void:
	for t in get_tree().get_nodes_in_group("teleporters"):
		var start: Vector3 = t.global_position
		var on_mesh := closest(start)
		var end := closest(t.destination)
		if on_mesh.distance_to(start) > 1.5 or end.distance_to(t.destination) > 1.5:
			Log.warn("bot", "Teleporter outside navmesh: teleporter=%s gate_gap=%.1f exit_gap=%.1f" % [
					t.name, on_mesh.distance_to(start), end.distance_to(t.destination)])
			continue
		_add_link(start, end, false, "teleport", 0.01)   # Cost scales with link length; the jump is instant.
		_portals.append([start, end])


## Triangles of a small convex hull (imported boxes have 8 points): every point triple whose plane has all
## other points on one side. Coplanar faces come out as overlapping triangles, which the voxelizer merges.
static func _convex_faces(points: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	var n := points.size()
	if n < 4 or n > 32:
		return out
	for i in n:
		for j in range(i + 1, n):
			for k in range(j + 1, n):
				var a := points[i]
				var normal := (points[j] - a).cross(points[k] - a)
				if normal.length_squared() < 1e-8:
					continue
				var pos := false
				var neg := false
				for m in n:
					var d := normal.dot(points[m] - a)
					pos = pos or d > 1e-4
					neg = neg or d < -1e-4
				if pos and neg:
					continue
				# Emit both windings: Recast marks walkability from the triangle normal, and where spans
				# overlap it keeps the walkable area, so this is safe whichever convention applies.
				out.append_array([a, points[j], points[k], a, points[k], points[j]])
	return out


func _add_link(a: Vector3, b: Vector3, bidirectional: bool, kind: String, travel_cost := 1.0) -> void:
	var link := NavigationServer3D.link_create()
	NavigationServer3D.link_set_travel_cost(link, travel_cost)
	if kind == "teleport":
		NavigationServer3D.link_set_navigation_layers(link, 2)
	NavigationServer3D.link_set_map(link, map)
	NavigationServer3D.link_set_start_position(link, a)
	NavigationServer3D.link_set_end_position(link, b)
	NavigationServer3D.link_set_bidirectional(link, bidirectional)
	_links.append(link)
	link_info.append([a, b, kind])


## Authored NavLinks use a start Marker3D and an End child. A link across a void is left out when a running
## jump cannot reach the other side: bots would run at that edge for ever.
func _add_manual_links(root: Node) -> void:
	var links := root.get_node_or_null("NavLinks")
	if links == null:
		return
	for m in links.get_children():
		var end := m.get_node_or_null("End")
		if not (m is Node3D and end is Node3D):
			continue
		var a: Vector3 = m.global_position
		var b: Vector3 = end.global_position
		var both: bool = m.get_meta("bidirectional", false)
		var width := _void_width(a, b)
		if width > 0.0:
			if width > _jump_reach(a.y - b.y) or both and width > _jump_reach(b.y - a.y):
				Log.warn("bot", "Gap link too wide to jump: link=%s start=%s end=%s width=%.1f" % [m.name, a, b, width])
				continue
			_gaps.append([a, b])
			if both:
				_gaps.append([b, a])
		_add_link(a, b, both, "manual")


## Horizontal width of the void or hazard on the way from a to b, from the last floor to the next; 0 without one.
func _void_width(a: Vector3, b: Vector3) -> float:
	var top := maxf(a.y, b.y) + 0.5          # Above both floors: a ray that starts inside a slab misses it.
	var bottom := minf(a.y, b.y) - VOID_DEPTH
	var flat := Vector2(b.x - a.x, b.z - a.z).length()
	var n := maxi(1, ceili(flat / 0.25))
	var first := -1
	var last := -1
	for i in range(1, n):
		var p := a.lerp(b, float(i) / n)
		var hit := _ray(Vector3(p.x, top, p.z), Vector3(p.x, bottom, p.z))
		if hit.is_empty() or _in_hazard(hit.position):
			first = i if first < 0 else first
			last = i
	return (last - first + 2) * flat / n if first > 0 else 0.0


## Horizontal reach of a jump at run speed that comes down drop meters lower; negative when that is too high.
func _jump_reach(drop: float) -> float:
	var room := JUMP_SPEED * JUMP_SPEED + 2.0 * GRAVITY * drop
	return RUN_SPEED * (JUMP_SPEED + sqrt(room)) / GRAVITY if room >= 0.0 else -1.0


## True when a path's two waypoints are the ends of a gap link.
func gap(a: Vector3, b: Vector3) -> bool:
	return _gaps.any(func(g): return g[0].distance_to(a) < 1.0 and g[1].distance_to(b) < 1.0)


## [pad, landing] of the jump pad whose trigger is within reach of p; empty without one.
func pad_link(p: Vector3) -> PackedVector3Array:
	for l in link_info:
		if l[2] == "jump_pad" and l[0].distance_to(p) < 2.5:
			return PackedVector3Array([l[0], l[1]])
	return PackedVector3Array()


## Simulate pads using player.launch_to math and connect each pad to its landing point.
func _add_pad_links(root: Node) -> void:
	for pad in root.find_children("*", "Area3D", true, false):
		if not "apex" in pad:
			continue
		var start: Vector3 = pad.global_position
		var land := _simulate_launch(start, pad.apex)
		if land == Vector3.INF:
			Log.warn("bot", "Jump-pad landing not found: pad=%s" % pad.name)
			continue
		var end := closest(land)
		if end.distance_to(land) > 1.5:
			Log.warn("bot", "Jump-pad landing outside navmesh: pad=%s landing=%s" % [pad.name, land])
			continue
		_add_link(closest(start), end, false, "jump_pad")


## Return the landing point, or INF when none is found.
func _simulate_launch(from: Vector3, apex: Vector3) -> Vector3:
	var height := apex.y - from.y
	if height <= 0.0:
		return Vector3.INF
	var time := sqrt(height / (0.5 * GRAVITY))
	var v := (apex - from) / time
	v.y = time * GRAVITY
	var pos := from + Vector3.UP * 0.05
	var dt := 1.0 / 120.0
	for i in 120 * 6:
		var next := pos + v * dt
		v.y -= GRAVITY * dt
		if v.y < 0.0:
			var hit := _ray(pos, next)
			if not hit.is_empty() and hit.normal.y > 0.7:
				return hit.position
		pos = next
	return Vector3.INF


## Probe outward from boundary edges belonging to only one polygon and link to floors below.
func _add_drop_links() -> void:
	var verts := navmesh.get_vertices()
	var edge_count := {}
	var edge_poly := {}
	for pi in navmesh.get_polygon_count():
		var poly := navmesh.get_polygon(pi)
		for k in poly.size():
			var a: int = poly[k]
			var b: int = poly[(k + 1) % poly.size()]
			var key := Vector2i(mini(a, b), maxi(a, b))
			edge_count[key] = edge_count.get(key, 0) + 1
			edge_poly[key] = pi
	var made: Array = []
	for key in edge_count:
		if edge_count[key] != 1:
			continue
		var a: Vector3 = verts[key.x]
		var b: Vector3 = verts[key.y]
		var center := _poly_center(navmesh.get_polygon(edge_poly[key]), verts)
		var along := b - a
		along.y = 0.0
		if along.length() < 0.3:
			continue
		var out := Vector3(along.z, 0, -along.x).normalized()
		if out.dot((a + b) * 0.5 - center) < 0.0:
			out = -out                       # Point away from the polygon.
		var n := maxi(1, int(along.length() / DROP_SAMPLE))
		for i in n:
			var p := a.lerp(b, (i + 0.5) / n)
			var land := _probe_drop(p, out)
			if land == Vector3.INF or _in_hazard(land):
				continue
			var dup := false
			for m in made:
				if m[0].distance_to(p) < 1.5 and m[1].distance_to(land) < 2.0:
					dup = true
					break
			if not dup:
				made.append([p, land])
				_add_link(p, land, false, "drop")


func _poly_center(poly: PackedInt32Array, verts: PackedVector3Array) -> Vector3:
	var c := Vector3.ZERO
	for i in poly:
		c += verts[i]
	return c / poly.size()


## Find the landing point when stepping outward from boundary p; return INF if unsuitable.
func _probe_drop(p: Vector3, out: Vector3) -> Vector3:
	var eye := p + Vector3.UP * 0.6
	var q := eye + out * DROP_PROBE
	if not _ray(eye, q).is_empty():
		return Vector3.INF                   # The outward direction is blocked by a wall.
	var land := _drop_landing(p, q)
	if land == Vector3.INF:
		return land
	var spot := _room_past(p, out)
	if spot == Vector3.INF:
		return Vector3.INF
	var there := _drop_landing(p, spot + Vector3.UP * 0.6)
	return there if there != Vector3.INF else land


## The floor below q, a spot beyond the edge at p.
func _drop_landing(p: Vector3, q: Vector3) -> Vector3:
	var hit := _ray(q, q + Vector3.DOWN * (DROP_MAX + 0.6))
	if hit.is_empty() or hit.normal.y < 0.7:
		return Vector3.INF
	var drop: float = p.y - hit.position.y
	if drop < DROP_MIN:
		return Vector3.INF
	var land := closest(hit.position)
	if Vector2(land.x - hit.position.x, land.z - hit.position.z).length() > 1.2 or absf(land.y - hit.position.y) > 0.6:
		return Vector3.INF                   # Reject narrow or wall-adjacent landing surfaces.
	return land


## The nearest spot beyond boundary p where a player's body sinks past the edge, or INF. The rays have no width: tower2's
## third floor ends 0.8 m short of the stair wall except at one end, and bots aiming at the middle circled there for good.
func _room_past(p: Vector3, out: Vector3) -> Vector3:
	var box := BoxShape3D.new()
	box.size = Vector3(BODY_WIDTH, 0.6, BODY_WIDTH)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.exclude = _exclude
	var side := Vector3(-out.z, 0.0, out.x)
	for along: float in [0.0, 0.25, -0.25, 0.5, -0.5, 0.75, -0.75, 1.0, -1.0]:
		for beyond: float in [0.0, 0.25, -0.25, 0.5, 0.75]:
			var spot := p + out * (DROP_PROBE + beyond) + side * along
			q.transform.origin = spot + Vector3.DOWN * 0.3       # The edge itself is 0.2 m below the navmesh.
			if _space.intersect_shape(q, 1).is_empty():
				return spot
	return Vector3.INF


func _ray(a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b)
	q.exclude = _exclude
	return _space.intersect_ray(q)


func _exit_tree() -> void:
	for l in _links:
		NavigationServer3D.free_rid(l)
	if region.is_valid():
		NavigationServer3D.free_rid(region)
	if map.is_valid():
		NavigationServer3D.free_rid(map)


## Score one goal candidate per physics step for all bots together. A path query takes up to 0.5 ms: with every bot
## scoring all its candidates at once, a few bots deciding in the same step took more than half a 120 fps frame.
func _physics_process(_delta: float) -> void:
	while not _scoring.is_empty():
		var brain = _scoring[0]              # Untyped: the bot may have been removed while waiting.
		if is_instance_valid(brain) and brain.is_inside_tree() and brain.is_scoring() \
				and brain.player.online_game() != null:     # The match can end while a decision waits.
			brain.score_next_candidate(self)
			return
		_scoring.pop_front()


func queue_goal_scoring(brain: Node) -> void:
	if not brain in _scoring:
		_scoring.append(brain)


## Compare walking and portal chains explicitly: a Euclidean A* heuristic overestimates instant travel.
## The portal graph is tiny; fixed exit-to-gate walking legs are cached once after navigation synchronizes.
## No walk is shorter than the straight line, so legs that cannot beat the best route so far are not queried.
func path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var direct := _walk(from, to)
	if _portals.is_empty():
		return direct
	var best := direct
	var best_cost := travel_distance(direct) if not direct.is_empty() else INF
	var costs := []
	var routes: Array[PackedVector3Array] = []
	var pending := []
	for i in _portals.size():
		var leg := PackedVector3Array()
		if from.distance_to(_portals[i][0]) + 0.25 < best_cost:
			leg = _walk(from, _portals[i][0])
		costs.append(travel_distance(leg) + 0.25 if not leg.is_empty() else INF)
		routes.append(_through_portal(leg, i) if not leg.is_empty() else PackedVector3Array())
		pending.append(i)
	while not pending.is_empty():
		var next: int = pending[0]
		for i: int in pending:
			if costs[i] < costs[next]:
				next = i
		pending.erase(next)
		if costs[next] >= best_cost:
			break
		var finish := PackedVector3Array()
		if costs[next] + _portals[next][1].distance_to(to) < best_cost:
			finish = _walk(_portals[next][1], to)
		if not finish.is_empty():
			var total: float = costs[next] + travel_distance(finish)
			if total < best_cost:
				best_cost = total
				best = routes[next].duplicate()
				best.append_array(finish)
		for i: int in pending:
			var leg: PackedVector3Array = _portal_walks[Vector2i(next, i)]
			if leg.is_empty():
				continue
			var total: float = costs[next] + travel_distance(leg) + 0.25
			if total < costs[i]:
				costs[i] = total
				var route := routes[next].duplicate()
				route.append_array(leg)
				routes[i] = _through_portal(route, i)
	return best


## Layer 1 contains ordinary geometry, pads, ledges and drops, but no instant portal edges.
func _walk(from: Vector3, to: Vector3) -> PackedVector3Array:
	var route := NavigationServer3D.map_get_path(map, from, to, true, 1)
	if route.is_empty() or route[-1].distance_to(closest(to)) > 0.75:
		return PackedVector3Array()
	return route


func _through_portal(route: PackedVector3Array, index: int) -> PackedVector3Array:
	var out := route.duplicate()
	out.append(_portals[index][0])
	out.append(_portals[index][1])
	return out


## Physical travel length for goal scoring; instant portal jumps have only a small traversal allowance.
func travel_distance(route: PackedVector3Array) -> float:
	var length := 0.0
	for i in range(1, route.size()):
		var instant := false
		for portal in _portals:
			if route[i - 1].distance_to(portal[0]) < 0.01 and route[i].distance_to(portal[1]) < 0.01:
				instant = true
				break
		length += 0.25 if instant else route[i - 1].distance_to(route[i])
	return length


## Cheap portal-aware distance estimate for the pickup shortlist; only shortlisted goals need full path queries.
## Endpoint legs use straight distances, while the tiny static portal graph includes multi-portal chains.
func estimate_distance(from: Vector3, to: Vector3) -> float:
	var best := from.distance_to(to)
	for i in _portals.size():
		var approach: float = from.distance_to(_portals[i][0]) + 0.25
		for j in _portals.size():
			best = minf(best, approach + _portal_costs[i][j] + _portals[j][1].distance_to(to))
	return best


## Nearest navmesh point to p.
func closest(p: Vector3) -> Vector3:
	return NavigationServer3D.map_get_closest_point(map, p)


## Reachability requires a path ending sufficiently close to to from the main area.
func reachable(to: Vector3, from := Vector3.INF) -> bool:
	var a := _anchor if from == Vector3.INF else from
	var p := path(a, to)
	return not p.is_empty() and p[p.size() - 1].distance_to(to) < 1.5


## Choose a reachable random roaming point.
func random_point() -> Vector3:
	for i in 10:
		var p := NavigationServer3D.map_get_random_point(map, 1, false)
		if reachable(p):
			return p
	return _anchor
