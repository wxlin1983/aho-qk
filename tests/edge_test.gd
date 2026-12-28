extends SceneTree
## Edge rules of the deathmatch maps (docs/MAP_PLAN.md, rails):
##   - rails close at most MAX_CLOSED of the drop edges players can reach,
##   - an edge whose drop ends in a hazard carries hazard stripes.
##   godot --headless -s tests/edge_test.gd [-- <map id> ...]
## Every 0.5 m, on every reachable floor, the four directions are probed for a drop of MIN_DROP or more.

const BotNav := preload("res://bots/bot_nav.gd")
const MAX_CLOSED := 0.15
const MIN_DROP := 1.2
const STRIPE_LAYER := 1 << 19
const STRIPE_REACH := 1.2                  # Stripes must lie this close to a deadly edge.
const BARE_SHARE := 0.1                    # Corners may fall just outside...
const BARE_MIN := 4                        # ...also where a deadly edge is only a few samples long.
const BOX_MARGIN := 1.0

var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func check(name: String, ok: bool, detail := "") -> void:
	print("%s  %s  (%s)" % ["PASS" if ok else "FAIL", name, detail])
	if not ok:
		fails += 1


func _run() -> void:
	var ids := OS.get_cmdline_user_args()
	for info in MapList.LIST:
		if ids.is_empty() or info.id in ids:
			await _check_map(info)
	print("\n%s (%d failed)" % ["ALL PASS" if fails == 0 else "FAILURES", fails])
	quit(1 if fails else 0)


func _check_map(info: Dictionary) -> void:
	var m: Node3D = load(info.scene).instantiate()
	root.add_child(m)
	var nav: Node = BotNav.new()
	m.add_child(nav)
	await nav.build(m)
	_add_stripe_bodies(m)
	for i in 4:
		await physics_frame
	var space := m.get_world_3d().direct_space_state
	var rails := {}                        # RID -> collider name
	for r in m.find_children("Rail*", "StaticBody3D", true, false):
		rails[r.get_rid()] = String(r.name).rstrip("0123456789-")
	var no_rails: Array[RID] = []
	no_rails.assign(rails.keys())
	var hazards := m.find_children("*", "Area3D", true, false).filter(func(n: Node) -> bool: return n.is_in_group("hazards"))
	var stripe := PhysicsShapeQueryParameters3D.new()
	stripe.shape = SphereShape3D.new()
	(stripe.shape as SphereShape3D).radius = STRIPE_REACH
	stripe.collision_mask = STRIPE_LAYER
	var inside := PhysicsPointQueryParameters3D.new()
	inside.collision_mask = 1
	var edges := 0
	var closed := {}                       # rail name -> samples
	var deadly := 0
	var bare: Array[Vector3] = []
	for xi in range(-96, 97):
		for zi in range(-96, 97):
			var top := 17.5
			for layer in 7:
				var from := Vector3(xi * 0.5 + 0.13, top, zi * 0.5 + 0.13)
				var hit := _ray(space, from, Vector3(from.x, -8.0, from.z), no_rails)
				if hit.is_empty():
					break
				var f: Vector3 = hit.position
				top = f.y - 0.6
				inside.position = f + Vector3.UP * 0.6     # The next ray down starts inside the solid just hit.
				if hit.normal.y < 0.7 or not _ray(space, f + Vector3.UP * 0.1, f + Vector3.UP * 1.7, no_rails).is_empty() \
						or not space.intersect_point(inside, 1).is_empty():
					continue
				var reachable := -1        # Looked up once, and only for floors with an edge.
				for d: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
					var o := f + Vector3.UP * 0.65
					var q := o + d * 0.55
					# A body must fit beyond the edge: 1.1 m free at knee height.
					if not _ray(space, o, q + d * 0.6, no_rails).is_empty():
						continue
					var ground := _ray(space, q, q + Vector3.DOWN * 60.0, no_rails)
					var land: float = q.y - 60.0 if ground.is_empty() else ground.position.y
					if f.y - land < MIN_DROP:
						continue
					var kills := hazards.any(func(h: Node) -> bool: return _falls_into(h.world_box(), q, land))
					if ground.is_empty() and not kills:
						continue           # Outside the shell.
					if reachable < 0:
						reachable = 1 if nav.reachable(f) else 0
					if reachable == 0:
						break
					if kills:
						deadly += 1
						stripe.transform.origin = f
						if space.intersect_shape(stripe, 1).is_empty():
							bare.append(f)
						continue
					edges += 1
					var rail := _ray(space, o - d * 0.15, o + d * 0.75, [])
					if not rail.is_empty() and rails.has(rail.rid):
						closed[rails[rail.rid]] = closed.get(rails[rail.rid], 0) + 1
	var sum := 0
	for n in closed.values():
		sum += n
	var share := float(sum) / maxf(edges, 1.0)
	check("%s: rails close at most %d%% of the edges" % [info.id, roundi(MAX_CLOSED * 100)], edges > 0 and share <= MAX_CLOSED,
			"%.0f%% of %d m, rails=%s" % [share * 100, edges / 2, closed])
	check("%s: deadly edges are striped" % info.id, bare.size() <= maxf(deadly * BARE_SHARE, BARE_MIN),
			"deadly=%d m, unmarked=%d m%s" % [deadly / 2, bare.size() / 2, "" if bare.is_empty() else " e.g. %v" % bare[bare.size() / 2]])
	m.queue_free()
	await process_frame


func _ray(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3, exclude: Array[RID]) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1, exclude))


static func _falls_into(world_box: AABB, q: Vector3, land: float) -> bool:
	var box := world_box.grow(BOX_MARGIN)  # A running jump carries on past the lip.
	return q.x > box.position.x and q.x < box.end.x and q.z > box.position.z and q.z < box.end.z \
			and land <= box.end.y and q.y > box.position.y


## Hazard-paint meshes as bodies on their own layer, for the stripe check.
func _add_stripe_bodies(m: Node3D) -> void:
	for mi: MeshInstance3D in m.get_node("Level").find_children("*hazard*", "MeshInstance3D", true, false):
		var cs := CollisionShape3D.new()
		cs.shape = mi.mesh.create_trimesh_shape()
		var body := StaticBody3D.new()
		body.collision_layer = STRIPE_LAYER
		body.collision_mask = 0
		body.add_child(cs)
		m.add_child(body)
		body.global_transform = mi.global_transform
