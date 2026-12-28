extends SceneTree
## Walk real players from flat floor onto every slope: at a foot flush with the floor they stop dead until they jump.
##   godot --headless --fixed-fps 120 -s tools/map_toes.gd [-- <map id> ...]     (default: every map and practice level)
## TOE = a walker gained neither ground nor height there; exit code 1. Bots hide this, because a stuck bot jumps.
## Sink the foot of the collision shape below the floor, as mapkit.py stairs(ramp=True) does. Accepted ones:
## tools/map_exceptions.json.

const PLAYER := preload("res://player/player.tscn")
const Exceptions := preload("res://tools/map_exceptions.gd")
const STEP := 0.5
const BATCH := 150
const RUN_UPS := [1.3, 2.4, 3.4]            # Meters from the start to the slope: whether a flush foot catches depends on the speed.
const WALK := 110                          # Ticks; at 320 ups a free walker covers 8 m.
const PAST := 0.3                          # Walkers who get less far than this beyond the foot were stopped by it.
const CLUSTER := 2.0
const MIN_SPOTS := 2


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var ids := OS.get_cmdline_user_args()
	var found := 0
	for info in MapList.LIST + MapList.PRACTICE:
		if ids.is_empty() or info.id in ids:
			found += await _scan(info)
	print("%s (%d)" % ["CLEAN" if found == 0 else "STOPPED AT SLOPES", found])
	quit(1 if found else 0)


func _scan(info: Dictionary) -> int:
	var m: Node3D = load(info.scene).instantiate()
	root.add_child(m)
	for i in 4:
		await physics_frame
	for p in get_nodes_in_group("local_player"):      # Practice levels bring their own player, who would walk along.
		p.process_mode = Node.PROCESS_MODE_DISABLED
	var starts := _starts(m.get_world_3d().direct_space_state)     # [position, direction, slope, run-up]
	var players: Array[CharacterBody3D] = []
	for i in mini(BATCH, starts.size()):
		var p: CharacterBody3D = PLAYER.instantiate()
		m.add_child(p)
		p.collision_layer = 0
		p.set_process(false)
		for c in p.get_children():                    # Weapons, HUD and sounds only cost time here.
			if not c is CollisionShape3D and c.name != "Head":
				c.process_mode = Node.PROCESS_MODE_DISABLED
		players.append(p)
	var places: Array[Dictionary] = []                # {at, spots, who}
	for from in range(0, starts.size(), BATCH):
		var n := mini(BATCH, starts.size() - from)
		var best: Array[float] = []
		best.resize(n)
		best.fill(0.0)
		for i in n:
			var dir: Vector3 = starts[from + i][1]
			players[i].global_position = starts[from + i][0]
			players[i].velocity = Vector3.ZERO
			players[i].head.rotation.y = atan2(-dir.x, -dir.z)
		for t in 6:
			await physics_frame
		Input.action_press("move_forward")
		for t in WALK:
			await physics_frame
			for i in n:
				var moved: Vector3 = players[i].global_position - starts[from + i][0]
				best[i] = maxf(best[i], Vector2(moved.x, moved.z).length() + absf(moved.y))
		Input.action_release("move_forward")
		for i in n:
			var run_up: float = starts[from + i][3]
			if best[i] >= run_up + PAST:
				continue
			var at: Vector3 = starts[from + i][0] + starts[from + i][1] * run_up
			var known := places.filter(func(q: Dictionary) -> bool: return q.at.distance_to(at) < CLUSTER)
			if known.is_empty():
				places.append({"at": at, "spots": 1, "who": starts[from + i][2]})
			else:
				known[0].spots += 1
	places = places.filter(func(q: Dictionary) -> bool: return q.spots >= MIN_SPOTS)
	var known := Exceptions.new(info.id, "toes")
	var open := 0
	print("%s: %d walks onto slopes, %d places stop them" % [info.id, starts.size(), places.size()])
	for q in places:
		var why := known.accepted("TOE", q.at)
		open += 1 if why.is_empty() else 0
		print("  %s (%.1f, %.1f, %.1f) at %s, %d walks%s" % ["TOE" if why.is_empty() else "ok ", q.at.x, q.at.y, q.at.z, q.who, q.spots,
				"" if why.is_empty() else "  [%s]" % why])
	known.report_unused()
	m.free()
	await process_frame
	return open


## Flat spots with a walkable slope rising straight ahead and room for a body all the way.
func _starts(space: PhysicsDirectSpaceState3D) -> Array:
	var out := []
	var body := PhysicsShapeQueryParameters3D.new()
	body.shape = BoxShape3D.new()
	(body.shape as BoxShape3D).size = Vector3(0.98, 1.0, 0.98)
	body.collision_mask = 1
	for xi in range(-100, 101):
		for zi in range(-260, 121):                   # The training tube runs far north.
			var top := 16.0
			for layer in 6:
				var from := Vector3(xi * STEP + 0.11, top, zi * STEP + 0.11)
				var hit := _down(space, from, 26.0)
				if hit.is_empty():
					break
				var at: Vector3 = hit.position
				top = at.y - 0.5
				if hit.normal.y < 0.995:
					continue
				for d: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
					var near := _down(space, at + Vector3.UP * 0.5, 0.8)
					var far := _down(space, at + d * 0.5 + Vector3.UP * 0.9, 1.0)
					# The foot lies within the next half meter, and the slope faces the walker.
					if near.is_empty() or far.is_empty() or far.normal.y > 0.985 or far.normal.y < 0.72 \
							or far.position.y < at.y + 0.02 or far.normal.dot(-d) < 0.15:
						continue
					# A wall beside the slope that the body's edge would meet is not the foot's fault.
					var side := d.cross(Vector3.UP) * 0.5
					var walled := false
					for o: Vector3 in [side, -side]:
						var beside := _down(space, at + d * 0.5 + o + Vector3.UP * 1.6, 1.8)
						walled = walled or (not beside.is_empty() and beside.position.y > far.position.y + 0.15)
					if walled:
						continue
					for run_up: float in RUN_UPS:
						var start := at - d * run_up
						var under := _down(space, start + Vector3.UP * 0.5, 0.8)
						if under.is_empty() or absf(under.position.y - at.y) > 0.03:
							continue
						body.transform.origin = start + Vector3.UP * 1.2
						body.motion = d * (run_up - 0.5)
						if not space.intersect_shape(body, 1).is_empty() or space.cast_motion(body)[0] < 0.99:
							continue
						body.transform.origin = at + d * 0.9 + Vector3.UP * (far.position.y - at.y + 1.6)
						if space.intersect_shape(body, 1).is_empty():
							out.append([start + Vector3.UP * 0.02, d, String(far.collider.name), run_up])
	return out


func _down(space: PhysicsDirectSpaceState3D, from: Vector3, depth: float) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * depth, 1))
