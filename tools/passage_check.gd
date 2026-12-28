extends SceneTree
## Check maps against the passage sizes in docs/LEVEL_DESIGN.md ("通道尺寸"). Widths are net: between solids, at body height.
##   godot --headless -s tools/passage_check.gd [-- <map id> ...]     (default: every deathmatch map)
##   ROUTE  a passage under MIN_ROUTE with no wide way around within DETOUR, or one longer than LONG
##   GAP    a gap under MIN_GAP beside something people can walk around: push it to the wall or fill the gap
##   STAIR  something solid closer than CLEAR to a stair end, within the stair's width
##   DOOR   a post, cabinet, crate or rail closer than CLEAR to a doorway, within its width
##   LOW    a bridge or ceiling under HEADROOM within CLEAR before a box that has to be jumped onto
##   HEAD   LOW_AREA or more of floor where people hit the ceiling when they jump; short passes under a bridge are fine
##   SNAG   a flat face sticking out of a wall by up to 0.5 m: whoever runs along that wall stops dead
## Exit code 1 when anything is found. It does not know which gaps are deliberate, and cannot tell main routes (4 m) from
## side ones (2.5 m); those stay a matter of judgement.

const BotNav := preload("res://bots/bot_nav.gd")
const Exceptions := preload("res://tools/map_exceptions.gd")
const STAIRS := "res://tests/stair_ends.json"
const MIN_ROUTE := 2.5
const MIN_GAP := 2.0
const CLEAR := 2.5
const HEADROOM := 3.2                      # The head tops out at 3.14 m in a jump.
const LOW_AREA := 20.0                     # Square meters.
const DETOUR := 12.0                       # Meters.
const LONG := 4.0
const AREA := 10.0                         # Smaller wide spots (m2), like the corner behind a crate, lead nowhere.
const TOLERANCE := 0.05
const STEP := 0.25                         # Scan grid.
const REACH := 1.9                         # Solids are looked for this far to either side: passages up to 3.8 m.
const DOOR_MAX := 3.7
const STEP_UP := 0.5625                    # player.gd step_size, 18u.
const HEIGHTS := [0.7, 1.1, 1.5]           # Heights above the floor at which solids count; lower ones can be stepped over.
const MERGE := 1.5                         # Findings of one kind this close together are one place.

var space: PhysicsDirectSpaceState3D
var ray := PhysicsRayQueryParameters3D.new()
var body := PhysicsShapeQueryParameters3D.new()
var grid := {}                             # Vector2i -> Array of spots on that column, see _scan_floor.
var nooks := {}                            # Positions of wide spots in areas under AREA.
var found: Array[Dictionary] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	ray.collision_mask = 1
	body.shape = BoxShape3D.new()
	body.collision_mask = 1
	var stairs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(STAIRS))
	var ids := OS.get_cmdline_user_args()
	var total := 0
	for info in MapList.LIST:
		if ids.is_empty() or info.id in ids:
			total += await _check(info, stairs.get(info.id, []))
	print("%s (%d)" % ["CLEAN" if total == 0 else "TOO TIGHT", total])
	quit(1 if total else 0)


func _check(info: Dictionary, stairs: Array) -> int:
	var m: Node3D = load(info.scene).instantiate()
	root.add_child(m)
	var nav: Node = BotNav.new()
	m.add_child(nav)
	await nav.build(m)
	space = m.get_world_3d().direct_space_state
	grid.clear()
	found.clear()
	_scan_floor(nav)
	_find_nooks()
	_narrow()
	_low_ceilings()
	_doorways()
	for s: Dictionary in stairs:
		_stair_ends(s)
	_climbs_and_snags()
	var places := _merge()
	var counts := {}
	for p in places:
		counts[p.kind] = counts.get(p.kind, 0) + 1
	print("%s: %d places %s" % [info.id, places.size(), counts])
	var known := Exceptions.new(info.id, "passage")
	var open := 0
	for p in places:
		var why := known.accepted(p.kind, p.at)
		open += 1 if why.is_empty() else 0
		print("  %-5s (%.1f, %.1f, %.1f)  %s%s" % [p.kind if why.is_empty() else "ok", p.at.x, p.at.y, p.at.z, p.text,
				"" if why.is_empty() else "  [%s]" % why])
	known.report_unused()
	m.queue_free()
	await process_frame
	return open


# ---------------------------------------------------------------- Floor and widths

## Fill grid with every floor spot a 0.7 m wide body fits on and bots can get to. A spot is
## {p, width, axis, mid, a, b, lid}: the narrowest passage through it (INF if none), the direction across, its middle, the
## colliders on both sides, and the height of the ceiling (INF above HEADROOM). A passage has solids on two opposite sides
## and room to walk on both ways between them.
func _scan_floor(nav: Node) -> void:
	for xi in range(-200, 201):
		for zi in range(-200, 201):
			var top := 17.0
			for layer in 6:
				var from := Vector3(xi * STEP + 0.06, top, zi * STEP + 0.06)
				var hit := _ray(from, Vector3(from.x, -8.0, from.z))
				if hit.is_empty():
					break
				var f: Vector3 = hit.position
				top = f.y - 0.5
				if hit.normal.y < 0.7 or not _fits(f, 0.7) or nav.closest(f).distance_to(f) > 1.5 or not nav.reachable(f):
					continue
				var lid := _ray(f + Vector3.UP * 0.1, f + Vector3.UP * HEADROOM)
				if not lid.is_empty() and lid.position.y - f.y < 1.7:
					continue                   # The hidden top of a block just under the floor slab.
				var spot := {"p": f, "width": INF, "axis": Vector3.ZERO, "mid": f, "a": "", "b": "",
						"lid": INF if lid.is_empty() else lid.position.y - f.y, "lid_name": "" if lid.is_empty() else _label(lid.collider)}
				for k in 8:
					var axis := Vector3(cos(k * PI / 8), 0, sin(k * PI / 8))
					var one := _side(f, axis, REACH)
					if one[0] >= REACH:
						continue
					var two := _side(f, -axis, REACH)
					var width: float = one[0] + two[0]
					if two[0] >= REACH or width >= spot.width:
						continue
					var mid: Vector3 = f + axis * (one[0] - two[0]) * 0.5
					if _walkable(mid, _across(axis)) and _walkable(mid, -_across(axis)):
						spot.merge({"width": width, "axis": axis, "mid": mid, "a": one[1], "b": two[1]}, true)
				var column := Vector2i(xi, zi)
				if not grid.has(column):
					grid[column] = []
				grid[column].append(spot)


func _across(axis: Vector3) -> Vector3:
	return Vector3(-axis.z, 0, axis.x)


## Distance from p to the nearest solid along dir at body height, and the collider's name.
func _side(p: Vector3, dir: Vector3, reach: float) -> Array:
	var best := reach
	var who := ""
	for h: float in HEIGHTS:
		var from := p + Vector3.UP * h
		var hit := _ray(from, from + dir * reach)
		if not hit.is_empty() and from.distance_to(hit.position) < best:
			best = from.distance_to(hit.position)
			who = _label(hit.collider)
	return [best, who]


## Whether a 0.7 m wide body can go 1 m from p along dir.
func _walkable(p: Vector3, dir: Vector3) -> bool:
	if not _fits(p, 0.7):
		return false
	body.motion = dir
	return space.cast_motion(body)[0] > 0.99


## Whether a body of this width stands free on p. Leaves the query set up there.
func _fits(p: Vector3, width: float) -> bool:
	(body.shape as BoxShape3D).size = Vector3(width, 1.0, width)
	body.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * 1.15)
	body.motion = Vector3.ZERO
	return space.intersect_shape(body, 1).is_empty()


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	ray.from = from
	ray.to = to
	return space.intersect_ray(ray)


func _label(collider: Object) -> String:
	return String(collider.name).rstrip("0123456789-")


## Spots next to column on about the same level.
func _neighbors(column: Vector2i, y: float) -> Array:
	var out := []
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		for s: Dictionary in grid.get(column + d, []):
			if absf(s.p.y - y) < 0.6:
				out.append([column + d, s])
	return out


## Wide spots that only touch narrow ones and add up to less than AREA.
func _find_nooks() -> void:
	nooks.clear()
	var seen := {}
	for column: Vector2i in grid:
		for first: Dictionary in grid[column]:
			if first.width < MIN_ROUTE - TOLERANCE or seen.has(first.p):
				continue
			seen[first.p] = true
			var area := [[column, first]]
			var i := 0
			while i < area.size():
				for n in _neighbors(area[i][0], area[i][1].p.y):
					if n[1].width >= MIN_ROUTE - TOLERANCE and not seen.has(n[1].p):
						seen[n[1].p] = true
						area.append(n)
				i += 1
			if area.size() * STEP * STEP < AREA:
				for n in area:
					nooks[n[1].p] = true


## Group narrow spots into passages and sort them into routes and mere gaps.
func _narrow() -> void:
	var limit := MIN_ROUTE - TOLERANCE
	var seen := {}
	for column: Vector2i in grid:
		for first: Dictionary in grid[column]:
			if first.width >= limit or seen.has(first.p):
				continue
			seen[first.p] = true
			var group := [[column, first]]
			var i := 0
			while i < group.size():
				for n in _neighbors(group[i][0], group[i][1].p.y):
					if n[1].width < limit and not seen.has(n[1].p):
						seen[n[1].p] = true
						group.append(n)
				i += 1
			if group.size() < 2:
				continue
			var tight: Dictionary = group[0][1]
			for g in group:
				if g[1].width < tight.width:
					tight = g[1]
			var along := _across(tight.axis)
			var lo := 0.0
			var hi := 0.0
			for g in group:
				var d: float = (g[1].p - tight.mid).dot(along)
				lo = minf(lo, d)
				hi = maxf(hi, d)
			var route := hi - lo > LONG or not _can_walk_around(group, tight)
			if tight.width >= (limit if route else MIN_GAP - TOLERANCE):
				continue
			_add("ROUTE" if route else "GAP", tight.mid, "%.1f m wide, %.1f m long, between %s and %s" % [
					tight.width, hi - lo + STEP, tight.a, tight.b], tight.width)


## Whether the two ends of a narrow passage are also joined by a wide way of at most DETOUR meters, or one end leads nowhere.
func _can_walk_around(group: Array, tight: Dictionary) -> bool:
	var along := _across(tight.axis)
	var ends := [{}, {}]
	for g in group:
		for n in _neighbors(g[0], g[1].p.y):
			if n[1].width >= MIN_ROUTE - TOLERANCE and not nooks.has(n[1].p):
				ends[0 if (n[1].p - tight.mid).dot(along) > 0.0 else 1][n[1].p] = n
	if ends[0].is_empty() or ends[1].is_empty():
		return true
	var seen := {}
	var front: Array = ends[0].values()
	for n in front:
		seen[n[1].p] = true
	for step in int(DETOUR / STEP):
		var next := []
		for n in front:
			if ends[1].has(n[1].p):
				return true
			for o in _neighbors(n[0], n[1].p.y):
				if o[1].width >= MIN_ROUTE - TOLERANCE and not seen.has(o[1].p):
					seen[o[1].p] = true
					next.append(o)
		front = next
	return false


func _low_ceilings() -> void:
	var seen := {}
	for column: Vector2i in grid:
		for first: Dictionary in grid[column]:
			if first.lid == INF or seen.has(first.p):
				continue
			seen[first.p] = true
			var area := [[column, first]]
			var low := first
			var i := 0
			while i < area.size():
				for n in _neighbors(area[i][0], area[i][1].p.y):
					if n[1].lid < INF and not seen.has(n[1].p):
						seen[n[1].p] = true
						area.append(n)
						if n[1].lid < low.lid:
							low = n[1]
				i += 1
			if area.size() * STEP * STEP >= LOW_AREA:
				_add("HEAD", low.p, "%d m2 of floor under a low ceiling, %.1f m at %s" % [area.size() * STEP * STEP, low.lid, low.lid_name], low.lid)


# ---------------------------------------------------------------- Clear zones

## A doorway is a short passage between two walls that opens up on both sides.
func _doorways() -> void:
	for column: Vector2i in grid:
		for s: Dictionary in grid[column]:
			if s.width > DOOR_MAX or not s.a.begins_with("Wall") or not s.b.begins_with("Wall"):
				continue
			if s.p.distance_to(s.mid) > STEP:
				continue
			var along := _across(s.axis)
			for dir: Vector3 in [along, -along]:
				var wider := func(d: Vector3) -> bool:
					var at: Vector3 = s.mid + d * 1.3
					return _side(at, s.axis, 3.0)[0] + _side(at, -s.axis, 3.0)[0] > s.width + 0.6
				if not wider.call(along) or not wider.call(-along):
					break
				var face := 0.0                    # Out to the face of the wall: some are 1 m thick.
				while face < 1.3:
					var one := _side(s.mid + dir * face, s.axis, 3.0)
					var two := _side(s.mid + dir * face, -s.axis, 3.0)
					if not one[1].begins_with("Wall") or not two[1].begins_with("Wall") or one[0] + two[0] > s.width + 0.3:
						break
					face += 0.05
				var free := _free_ahead(s.mid + dir * face, dir, s.width - 0.2, CLEAR)
				if free[0] < CLEAR - 2.0 * TOLERANCE and free[1].left(4) in ["Cove", "Pill", "Rail"]:
					_add("DOOR", s.mid, "%.1f m wide door, %s %.1f m from it" % [s.width, free[1], free[0]], free[0])


func _stair_ends(s: Dictionary) -> void:
	for i in 2:
		var at: Array = s[["foot", "head"][i]]
		var out: Array = s.out[i]
		var end := Vector3(at[0], at[1], at[2])
		var dir := Vector3(out[0], 0, out[1]).normalized()
		var free := _free_ahead(end, dir, s.width - 0.3, CLEAR)
		if free[0] < 1.5 or free[0] < CLEAR - TOLERANCE and free[2] > 0.25:     # Less is the bend of a round wall.
			_add("STAIR", end, "%s of %s (%.1f m wide): %s after %.1f m, over %d%% of the width" % [
					["foot", "head"][i], s.name, s.width, free[1], free[0], roundi(free[2] * 100)], free[0])


## Nearest solid within reach ahead of a line of this width across dir: [distance, collider, share of the width blocked].
## Another flight of stairs or a ramp is no obstacle.
func _free_ahead(at: Vector3, dir: Vector3, width: float, reach: float) -> Array:
	var side := _across(dir)
	var lanes := maxi(3, ceili(width / 0.4))
	var best := [reach, "", 0.0]
	for i in lanes:
		var hit := _side(at + side * width * (float(i) / (lanes - 1) - 0.5) + dir * 0.02, dir, reach)
		if hit[0] >= reach or hit[1].begins_with("Stair") or hit[1].begins_with("Ramp"):
			continue
		best[2] += 1.0 / lanes
		if hit[0] < best[0]:
			best[0] = hit[0]
			best[1] = hit[1]
	return best


# ---------------------------------------------------------------- Climbs and snags

func _climbs_and_snags() -> void:
	for column: Vector2i in grid:
		for s: Dictionary in grid[column]:
			for dir: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
				_climb(s.p, dir)
			for k in 16:
				_snag(s.p, Vector3(cos(k * PI / 8), 0, sin(k * PI / 8)))


## A box in front of p that takes a jump, with too little headroom before it.
func _climb(p: Vector3, dir: Vector3) -> void:
	var knee := p + Vector3.UP * 0.65
	var face := _ray(knee, knee + dir * 0.75)
	if face.is_empty() or face.normal.dot(dir) > -0.9:
		return
	var over: Vector3 = face.position + dir * 0.55
	var top := _ray(Vector3(over.x, p.y + 1.75, over.z), Vector3(over.x, p.y + 0.6, over.z))
	if top.is_empty() or top.normal.y < 0.9:
		return
	var height: float = top.position.y - p.y
	if height < 0.9 or height > 1.65 or not _fits(top.position + Vector3.UP * 0.05, 0.9):
		return
	var back := 0.5
	while back < CLEAR:
		var g: Vector3 = Vector3(face.position.x, p.y, face.position.z) - dir * back
		var ground := _ray(g + Vector3.UP * 0.5, g + Vector3.DOWN * 0.3)
		if ground.is_empty() or not _fits(g, 0.2):
			return                         # No run-up from this side.
		var lid := _ray(g + Vector3.UP * 0.6, g + Vector3.UP * HEADROOM)
		if not lid.is_empty():
			_add("LOW", p, "%s %.1f m high; %s %.1f m above the floor, %.1f m before it" % [
					_label(face.collider), height, _label(lid.collider), lid.position.y - p.y, back], back)
			return
		back += 0.25


## A flat step on the wall beside p, met by somebody running along it.
func _snag(p: Vector3, to_wall: Vector3) -> void:
	var from := p + Vector3.UP * 1.1
	var wall := _ray(from, from + to_wall * 0.9)
	if wall.is_empty() or wall.normal.dot(to_wall) > -0.98 or absf(wall.normal.y) > 0.1:
		return
	var n := Vector3(wall.normal.x, 0, wall.normal.z).normalized()
	var beside: Vector3 = Vector3(wall.position.x, p.y, wall.position.z) + n * (0.5 * (absf(n.x) + absf(n.z)) + 0.02)
	if not _fits(beside, 0.98):
		return
	for along: Vector3 in [_across(n), -_across(n)]:
		_fits(beside, 0.98)
		body.motion = along * 0.5
		var free := space.cast_motion(body)
		if free[0] > 0.99:
			continue
		body.transform.origin += along * 0.5 * free[1]
		body.motion = Vector3.ZERO
		var rest := space.get_rest_info(body)
		if rest.is_empty() or rest.normal.dot(along) > -0.9:
			continue                       # A slope or a corner to slide off.
		for depth: float in [0.1, 0.2, 0.3, 0.4, 0.5]:
			if _fits(beside + n * depth, 0.98):
				body.motion = along * 0.9
				if space.cast_motion(body)[0] > 0.99:
					_add("SNAG", beside + along * 0.5, "%s sticks out up to %.1f m from %s" % [
							_label(instance_from_id(rest.collider_id)), depth, _label(wall.collider)], depth)
					break


# ---------------------------------------------------------------- Report

func _add(kind: String, at: Vector3, text: String, size: float) -> void:
	found.append({"kind": kind, "at": at, "text": text, "size": size})


## One entry per place: the worst finding of its kind there. Ordered by kind, then by size.
func _merge() -> Array[Dictionary]:
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.size < b.size)
	var out: Array[Dictionary] = []
	for f in found:
		if not out.any(func(o: Dictionary) -> bool: return o.kind == f.kind and o.at.distance_to(f.at) < MERGE):
			out.append(f)
	var order := ["ROUTE", "DOOR", "STAIR", "HEAD", "LOW", "GAP", "SNAG"]
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return [order.find(a.kind), a.size] < [order.find(b.kind), b.size])
	return out
