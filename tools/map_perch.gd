extends SceneTree
## Find tops that only a rocket jump reaches. Every such place needs an ordinary way up or a player clip
## (docs/LEVEL_DESIGN.md "火箭跳").
##   godot --headless --fixed-fps 120 -s tools/map_perch.gd [-- <map id> ...]     (default: every deathmatch map)
## Candidates are the pieces of the navmesh that no route reaches. Real players (player.gd) are launched at them from
## floors people do reach, first with an ordinary jump, then with the lift of a rocket jump. What a jump reaches
## counts as a floor for the next round. PERCH = a rocket jump lands there and nothing else does; exit code 1.
## Small low tops (crates, machines) are printed as "small" and do not fail.
## Not covered: tops narrower than a player (no navmesh), jumps off a pad, and more than one rocket in a flight.

const PLAYER := preload("res://player/player.tscn")
const BotNav := preload("res://bots/bot_nav.gd")
const Exceptions := preload("res://tools/map_exceptions.gd")
const BATCH := 150
const GRAVITY := 25.0
const JUMP_SPEED := 270.0 / 32.0           # Take-off speed in m/s.
const ROCKET_APEX := 11.2                  # docs/LEVEL_DESIGN.md, measured by tools/level_metrics.gd.
const MAX_SPEED := 14.0                    # Fastest take-off along the ground worth trying, m/s.
const REACH := 14.0
const TARGETS := 10                        # Landing points tried on one piece, and launch points for each.
const LAUNCHES := 8
const TICKS := 260                         # Longest flight.
const MIN_AREA := 1.5                      # m2 of navmesh, which is already inset by half a player.
const LOW := 3.0                           # A top no higher than this over the floor beside it is only cover...
const SMALL := 30.0                        # ...if it is also smaller than this.

enum {DROP, JUMP, ROCKET}

var _nav: Node
var _verts: PackedVector3Array


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var ids := OS.get_cmdline_user_args()
	var found := 0
	for info in MapList.LIST:
		if ids.is_empty() or info.id in ids:
			found += await _scan(info)
	print("%s (%d)" % ["CLEAN" if found == 0 else "PERCHES", found])
	quit(1 if found else 0)


func _scan(info: Dictionary) -> int:
	var m: Node3D = load(info.scene).instantiate()
	root.add_child(m)
	_nav = BotNav.new()
	root.add_child(_nav)
	await _nav.build(m)
	_verts = _nav.navmesh.get_vertices()
	var floors: Array[Vector3] = []
	var pieces: Array[Dictionary] = _pieces(floors)
	var players: Array[CharacterBody3D] = []
	for i in BATCH:
		var p: CharacterBody3D = PLAYER.instantiate()
		m.add_child(p)
		p.collision_layer = 0
		p.set_process(false)
		for c in p.get_children():         # Weapons, HUD and sounds only cost time here.
			if not c is CollisionShape3D and c.name != "Head":
				c.process_mode = Node.PROCESS_MODE_DISABLED
		players.append(p)
	for round in 3:                        # Stepping off a floor above and ordinary jumps, also from one top to the next.
		if await _launch(players, pieces, floors, DROP) + await _launch(players, pieces, floors, JUMP) == 0:
			break
	for round in 2:                        # The second round starts from the tops of the first.
		if await _launch(players, pieces, floors, ROCKET) == 0:
			break
	var known := Exceptions.new(info.id, "perch")
	var open := 0
	for p in pieces:
		if p.by != "rocket":
			continue
		var why := known.accepted("PERCH", p.land)
		var low: bool = p.rise <= LOW and p.area < SMALL
		open += 1 if why.is_empty() and not low else 0
		print("  %s at %.1v, %.0f m2, %.1f m up from %.1v, box %.1v to %.1v, on %s%s" % ["ok" if why else "small" if low else "PERCH",
				p.land, p.area, p.rise, p.from, p.box.position, p.box.end, p.on, "  [%s]" % why if why else ""])
	known.report_unused()
	print("%s: %d tops off the routes, %d by an ordinary jump, %d by rocket" % [info.id, pieces.size(),
			pieces.filter(func(p: Dictionary) -> bool: return p.by == "jump").size(),
			pieces.filter(func(p: Dictionary) -> bool: return p.by == "rocket").size()])
	_nav.free()
	m.free()
	await process_frame
	return open


## Connected parts of the navmesh without a route; floors gets launch points on the rest.
func _pieces(floors: Array[Vector3]) -> Array[Dictionary]:
	var nm: NavigationMesh = _nav.navmesh
	var island := {}                       # Vertex -> piece, merged as polygons share vertices.
	var polys := []
	for i in nm.get_polygon_count():
		var poly := nm.get_polygon(i)
		var mid := _middle(poly)
		if _nav.reachable(mid):
			floors.append_array(_points(poly).filter(_inside))
			continue
		polys.append(poly)
		var id := polys.size() - 1
		for v in poly:
			var other: int = island.get(v, id)
			if other != id:
				for k in island:
					if island[k] == other:
						island[k] = id
			island[v] = id
	var by_id := {}
	for poly: PackedInt32Array in polys:
		var id: int = island[poly[0]]
		if not by_id.has(id):
			by_id[id] = {"polys": [], "area": 0.0, "by": "", "points": [], "box": AABB(_verts[poly[0]], Vector3.ZERO)}
		var piece: Dictionary = by_id[id]
		piece.polys.append(poly)
		piece.points.append_array(_points(poly))
		for v in poly:
			piece.box = piece.box.expand(_verts[v])
		for k in range(1, poly.size() - 1):
			piece.area += (_verts[poly[k]] - _verts[poly[0]]).cross(_verts[poly[k + 1]] - _verts[poly[0]]).length() / 2.0
	var out: Array[Dictionary] = []
	for piece: Dictionary in by_id.values():
		if piece.area >= MIN_AREA:
			out.append(piece)
	return out


## Room for a body, and something overhead: navigation looks through glass, so it also has floor outside the windows.
func _inside(p: Vector3) -> bool:
	var space := root.get_world_3d().direct_space_state
	var body := PhysicsShapeQueryParameters3D.new()
	body.shape = BoxShape3D.new()
	(body.shape as BoxShape3D).size = Vector3(0.94, 1.5, 0.94)
	body.collision_mask = 1
	body.transform.origin = p + Vector3.UP * 1.1
	return space.intersect_shape(body, 1).is_empty() \
			and not space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP, p + Vector3.UP * 60.0, 1)).is_empty()


func _middle(poly: PackedInt32Array) -> Vector3:
	var c := Vector3.ZERO
	for v in poly:
		c += _verts[v] / poly.size()
	return c


## The middle of a polygon, and points toward its corners and along its sides if it is large.
func _points(poly: PackedInt32Array) -> Array[Vector3]:
	var mid := _middle(poly)
	var out: Array[Vector3] = [mid]
	for i in poly.size():
		var a := _verts[poly[i]]
		var b := _verts[poly[(i + 1) % poly.size()]]
		if a.distance_to(mid) > 1.5:
			out.append(a.lerp(mid, 0.1))
		var n := floori(a.distance_to(b) / 2.0)
		for k in range(1, n):
			out.append(a.lerp(b, float(k) / n).lerp(mid, 0.1))
	return out


## Launch players at every piece not reached yet; returns how many more are reached.
func _launch(players: Array[CharacterBody3D], pieces: Array[Dictionary], floors: Array[Vector3], how: int) -> int:
	var tries := []                        # [from, to, upward speed, forward speed, piece]
	for piece in pieces:
		if piece.by != "":
			continue
		var step := maxi(1, piece.points.size() / TARGETS)
		for t in range(0, piece.points.size(), step):
			_add_tries(tries, piece, piece.points[t], floors, how)
	var reached := {}
	while not tries.is_empty():
		var batch := []                    # Leave out what has been reached in the meantime.
		while batch.size() < BATCH and not tries.is_empty():
			var t: Array = tries.pop_back()
			if t[4].by == "":
				batch.append(t)
		var flying := {}
		for i in players.size():
			var p := players[i]
			p.velocity = Vector3.ZERO
			p.global_position = Vector3(0, 500, 0)
			p.process_mode = Node.PROCESS_MODE_INHERIT if i < batch.size() else Node.PROCESS_MODE_DISABLED
			if i < batch.size():
				var t: Array = batch[i]
				var dir := (Vector3(t[1].x, 0, t[1].z) - Vector3(t[0].x, 0, t[0].z)).normalized()
				p.global_position = t[0] + Vector3.UP * 0.05
				p.velocity = dir * t[3] + Vector3.UP * t[2]
				p.head.rotation.y = atan2(-dir.x, -dir.z)
				flying[i] = t
		if how != DROP:
			Input.action_press("move_forward")   # Holding forward carries a body over an edge it met on the way up.
		for tick in TICKS:
			await physics_frame
			for i: int in flying.keys():
				var p := players[i]
				if tick < 6 or not p.is_on_floor() or (how == DROP and p.global_position.y > flying[i][0].y - 0.6):
					continue
				var piece := _piece_at(pieces, p.global_position)
				if not piece.is_empty() and piece.by == "":
					var t: Array = flying[i]
					piece.by = "rocket" if how == ROCKET else "jump"
					piece.land = p.global_position
					piece.from = t[0]
					piece.rise = p.global_position.y - t[0].y
					var under := root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
							p.global_position + Vector3.UP * 0.5, p.global_position + Vector3.DOWN, 1))
					piece.on = String(under.collider.name) if under else "-"
					reached[piece] = true
				flying.erase(i)
				p.process_mode = Node.PROCESS_MODE_DISABLED
			if flying.is_empty():
				break
		Input.action_release("move_forward")
	for piece: Dictionary in reached:
		floors.append_array(piece.points)
	return reached.size()


func _add_tries(tries: Array, piece: Dictionary, to: Vector3, floors: Array[Vector3], how: int) -> void:
	var near := floors.filter(func(f: Vector3) -> bool:
		var rise := to.y - f.y
		return Vector2(f.x - to.x, f.z - to.z).length() < REACH and rise > -8.0 \
				and rise < (ROCKET_APEX if how == ROCKET else 2.0 if how == JUMP else -0.6))
	near.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return Vector2(a.x - to.x, a.z - to.z).length_squared() < Vector2(b.x - to.x, b.z - to.z).length_squared())
	var taken: Array[Vector3] = []
	for f: Vector3 in near:
		if taken.size() >= LAUNCHES:
			return
		if taken.any(func(q: Vector3) -> bool: return q.distance_to(f) < 1.5):
			continue
		taken.append(f)
		var rise := to.y - f.y
		var ups: Array = [JUMP_SPEED] if how == JUMP else [0.0]
		if how == ROCKET:
			ups = [sqrt(2.0 * GRAVITY * ROCKET_APEX), sqrt(2.0 * GRAVITY * clampf(rise + 1.0, 2.0, ROCKET_APEX))]
		for up: float in ups:
			var time := (up + sqrt(maxf(0.0, up * up - 2.0 * GRAVITY * rise))) / GRAVITY
			tries.append([f, to, up, minf(Vector2(f.x - to.x, f.z - to.z).length() / time, MAX_SPEED), piece])


func _piece_at(pieces: Array[Dictionary], at: Vector3) -> Dictionary:
	for piece in pieces:
		if not piece.box.grow(0.8).has_point(at):
			continue
		for poly: PackedInt32Array in piece.polys:
			for k in range(1, poly.size() - 1):
				var q := Geometry3D.get_closest_point_to_segment(at, _verts[poly[0]], _verts[poly[k]])
				var hit: Variant = Geometry3D.ray_intersects_triangle(at + Vector3.UP * 0.5, Vector3.DOWN, _verts[poly[0]], _verts[poly[k]], _verts[poly[k + 1]])
				if (hit != null and at.y - (hit as Vector3).y < 0.6) or q.distance_to(at) < 0.7 \
						or Geometry3D.get_closest_point_to_segment(at, _verts[poly[k]], _verts[poly[k + 1]]).distance_to(at) < 0.7:
					return piece
	return {}
