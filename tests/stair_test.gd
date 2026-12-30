extends SceneTree
## Walking up and down stairs with the real player (player.gd _try_step_up).
##   godot --headless --fixed-fps 120 -s tests/stair_test.gd [-- <map id> ...]
## Built stairs: slopes from 19 to 39 degrees, from a standstill at the first step and with a run-up, 0 to 10 degrees
## off. What must stay impossible: steep slopes, ledges over 18 units, ledges behind a gap or a thin wall, and steps
## under a low ceiling. Map stairs: every stair of tests/stair_ends.json (tools/blender/stair_ends.py), along the
## center and near both sides.

const PLAYER := preload("res://player/player.tscn")
const U := 32.0
const STEP := 18.0 / U                     # STEPSIZE.
const ANGLES := [0.0, 0.2, 1.0, 5.0, 10.0]
const SIDE_ROOM := 0.75                    # Distance of the side lines from the edge; the body is 0.5 m to each side...
const SIDE_ROOM_CURVED := 1.0              # ...and 0.71 m along the diagonal, as it does not turn.

## Lines blocked by something in plain sight, with the reason.
const KNOWN := {
	# The main deck is one 16 m wide ramp. Broken ribs across it are cover; the way around them is an S.
	"descent Deck1 up center": "rib used as cover",
	"descent Deck1 up side +7.3": "rib used as cover",
	"descent Deck1 down side -7.3": "rib used as cover",
	"descent Deck1 down center": "rib used as cover",
	"descent Deck3 up side -7.3": "rib used as cover",
	"descent Deck3 up center": "rib used as cover",
	"descent Deck3 down center": "rib used as cover",
	"descent Deck3 down side +7.3": "rib used as cover",
	"descent Deck3 up side +7.3": "landing of the port gantry",
	"descent Deck5 up center": "rib used as cover",
	"descent Deck5 up side +7.3": "rib used as cover",
	"descent Deck5 down side -7.3": "rib used as cover",
	"descent Deck5 down center": "rib used as cover",
}

var fails := 0
var world: Node3D
var p: CharacterBody3D


func _initialize() -> void:
	_run.call_deferred()


func check(name: String, ok: bool, detail := "") -> void:
	print("%s  %s  (%s)" % ["PASS" if ok else "FAIL", name, detail])
	if not ok:
		fails += 1


func _run() -> void:
	var ids := OS.get_cmdline_user_args()
	if ids.is_empty():
		await _built_stairs()
		await _impossible()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/stair_ends.json"))
	for info in MapList.LIST + MapList.PRACTICE:
		if ids.is_empty() or info.id in ids:
			if data.has(info.id):
				await _map_stairs(info, data[info.id])
			else:
				check("%s: listed in tests/stair_ends.json" % info.id, false, "run tools/blender/stair_ends.py")
	print("\n%s (%d failed)" % ["ALL PASS" if fails == 0 else "FAILURES", fails])
	quit(1 if fails else 0)


# ---------------------------------------------------------------- Built geometry

func _new_world() -> void:
	world = Node3D.new()
	root.add_child(world)
	_box(Vector3(60, 1, 60), Vector3(0, -0.5, 0))
	p = PLAYER.instantiate()
	world.add_child(p)


func _end_world() -> void:
	world.free()
	await process_frame


func _box(size: Vector3, at: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	_body(shape, at)


func _body(shape: Shape3D, at := Vector3.ZERO) -> void:
	var cs := CollisionShape3D.new()
	cs.shape = shape
	var body := StaticBody3D.new()
	body.add_child(cs)
	world.add_child(body)
	body.position = at


## Put the player down facing a heading (x, z) and let it settle.
func _place(at: Vector3, heading: Vector2, off_deg := 0.0) -> void:
	p.global_position = at + Vector3.UP * 0.05
	p.velocity = Vector3.ZERO
	p.head.rotation.y = atan2(-heading.x, -heading.y) + deg_to_rad(off_deg)
	for i in 12:
		await physics_frame


## Hold forward until done.call() or the time is up; return seconds, or -1.
func _walk(done: Callable, seconds := 3.0, steer := Callable()) -> float:
	Input.action_press("move_forward")
	var ticks := 0
	while ticks < seconds * 120.0 and not done.call():
		if steer.is_valid():
			steer.call()
		await physics_frame
		ticks += 1
	Input.action_release("move_forward")
	return ticks / 120.0 if done.call() else -1.0


func _built_stairs() -> void:
	var rise := 3.0
	var steps := 8
	for run: float in [8.7, 6.0, 5.0, 4.4, 3.7]:
		_new_world()
		_box(Vector3(60, rise, 20), Vector3(0, rise / 2, -run - 10.0))
		for i in steps:
			var h := rise / steps * (i + 1)
			_box(Vector3(60, h, run / steps), Vector3(0, h / 2, -run / steps * (i + 0.5)))
		var stuck := []
		for start: float in [0.55, 0.8, 4.0]:
			for off: float in ANGLES:
				await _place(Vector3(0, 0, start), Vector2(0, -1), off)
				if await _walk(func() -> bool: return p.global_position.z < -run - 0.6) < 0.0:
					stuck.append("up from %.2f m, %.1f deg" % [start, off])
				await _place(Vector3(0, rise, -run - start), Vector2(0, 1), off)
				if await _walk(func() -> bool: return p.global_position.z > 0.6) < 0.0:
					stuck.append("down from %.2f m, %.1f deg" % [start, off])
		# Walls on both sides, 4 m apart: brushing along one, pressed into it by 5 to 30 degrees.
		for x: float in [-2.5, 2.5]:
			_box(Vector3(1, 8, 40), Vector3(x, 4, 0))
		for side: float in [-1.0, 1.0]:
			for off: float in [5.0, 15.0, 30.0]:
				for start: float in [0.55, 4.0]:
					await _place(Vector3(side * 1.45, 0, start), Vector2(0, -1), -side * off)
					if await _walk(func() -> bool: return p.global_position.z < -run - 0.6) < 0.0:
						stuck.append("up along a wall from %.2f m, %.0f deg into it" % [start, off])
		check("%d degree stairs, both ways and along walls" % roundi(rad_to_deg(atan2(rise, run))), stuck.is_empty(), "stuck=%s" % [stuck])
		await _end_world()


## Largest height reached while pushing against something from a standstill, straight and at an angle.
func _push(start: Vector3, heading := Vector2(0, -1)) -> float:
	var top := -9.0
	for off: float in [0.0, 1.0, 10.0, 40.0]:
		await _place(start, heading, off)
		var ground := p.global_position.y
		Input.action_press("move_forward")
		for i in 90:
			await physics_frame
			top = maxf(top, p.global_position.y - ground)
		Input.action_release("move_forward")
	return top


func _impossible() -> void:
	# Ledges around STEPSIZE, 18 units = 0.5625 m.
	for case: Array in [[STEP - 0.02, true], [STEP + 0.02, false], [0.7, false]]:
		_new_world()
		_box(Vector3(60, case[0], 20), Vector3(0, case[0] / 2, -10.0))
		var top := await _push(Vector3(0, 0, 0.7))
		check("Ledge of %.1f units is %s" % [case[0] * U, "climbed" if case[1] else "not climbed"],
				(top > case[0] - 0.05) == case[1], "rose %.3f m" % top)
		await _end_world()
	# Slopes around the walkable limit (45.6 degrees).
	for case: Array in [[43.0, true], [50.0, false], [65.0, false]]:
		_new_world()
		var run := 2.0 / tan(deg_to_rad(case[0]))
		var wedge := ConvexPolygonShape3D.new()
		wedge.points = PackedVector3Array([Vector3(-30, 0, 0), Vector3(30, 0, 0), Vector3(-30, 2, -run), Vector3(30, 2, -run),
				Vector3(-30, 0, -run), Vector3(30, 0, -run)])
		_body(wedge)
		_box(Vector3(60, 2, 10), Vector3(0, 1, -run - 5.0))
		var top := await _push(Vector3(0, 0, 0.7))
		check("%d degree slope is %s" % [case[0], "climbed" if case[1] else "not climbed"], (top > 1.5) == case[1], "rose %.3f m" % top)
		await _end_world()
	# A low curb with a higher platform right behind it, across a gap narrower than the look-ahead: each contact may
	# only lift the player by its own height, and never onto the platform while the body is still in front of it.
	for gap: float in [0.03, 0.06, 0.09]:
		_new_world()
		_box(Vector3(60, 0.1, 0.02), Vector3(0, 0.05, -0.01))
		_box(Vector3(60, 0.5, 20), Vector3(0, 0.25, -0.02 - gap - 10.0))
		await _place(Vector3(0, 0, 0.7), Vector2(0, -1), 40.0)
		var early := 0.0
		Input.action_press("move_forward")
		for i in 90:
			await physics_frame
			if p.global_position.z > 0.5 - gap - 0.02 + 0.001:       # Front of the body has not reached the platform.
				early = maxf(early, p.global_position.y)
		Input.action_release("move_forward")
		check("Platform behind a %d cm gap lifts nobody early" % roundi(gap * 100), early < 0.16, "rose %.3f m" % early)
		await _end_world()
	# A thin wall with a step-high platform behind it.
	_new_world()
	_box(Vector3(60, 1.2, 0.04), Vector3(0, 0.6, -0.02))
	_box(Vector3(60, 0.4, 20), Vector3(0, 0.2, -10.04))
	var over := await _push(Vector3(0, 0, 0.7))
	check("Platform behind a thin wall is out of reach", over < 0.02, "rose %.3f m" % over)
	await _end_world()
	# Stairs that run under a ceiling: the player stops in front of it and is never pushed into it.
	_new_world()
	for i in 8:
		_box(Vector3(60, 0.375 * (i + 1), 0.75), Vector3(0, 0.375 * (i + 1) / 2, -0.75 * (i + 0.5)))
	_box(Vector3(60, 1.0, 20), Vector3(0, 2.6 + 0.5, -9.0))
	var inside := false
	for off: float in ANGLES:
		await _place(Vector3(0, 0, 0.8), Vector2(0, -1), off)
		Input.action_press("move_forward")
		for i in 120:
			await physics_frame
			inside = inside or p.global_position.y + 1.7 > 2.6 and p.global_position.z < 1.4
		Input.action_release("move_forward")
	check("Low ceiling over stairs stops the player", not inside, "y=%.2f" % p.global_position.y)
	await _end_world()


# ---------------------------------------------------------------- Stairs on the maps

func _map_stairs(info: Dictionary, stairs: Array) -> void:
	world = load(info.scene).instantiate()
	root.add_child(world)
	var own := world.get_node_or_null("Player") as Node3D
	if own:                                # Practice levels bring a player; keep it out of the way.
		own.set_physics_process(false)
		own.global_position = Vector3(0, 300, 0)
	p = PLAYER.instantiate()
	world.add_child(p)
	for i in 4:
		await physics_frame
	var stuck := []
	for s: Dictionary in stairs:
		var room: float = maxf(s.width / 2.0 - (SIDE_ROOM_CURVED if s.has("center") else SIDE_ROOM), 0.0)
		for up: bool in [true, false]:
			for side: float in ([-room, 0.0, room] if room > 0.05 else [0.0]):
				var line := "%s %s %s" % [s.name, "up" if up else "down", "center" if side == 0.0 else "side %+.1f" % side]
				var known: String = KNOWN.get("%s %s" % [info.id, line], "")
				if known:
					print("NOTE  %s %s skipped: %s" % [info.id, line, known])
				elif not await _climb(s, up, side):
					var against := []
					for i in p.get_slide_collision_count():
						var c := p.get_slide_collision(i)
						if c.get_normal().y < 0.7:
							against.append(c.get_collider().name)
					stuck.append("%s at %.1v against %s" % [line, p.global_position, against])
	check("%s: every stair can be walked from a standstill" % info.id, stuck.is_empty(),
			"stairs=%d stuck=%d%s" % [stairs.size(), stuck.size(), "" if stuck.is_empty() else "\n        " + "\n        ".join(stuck)])
	world.free()
	await process_frame


## Walk one stair from a standstill, offset sideways (outward from the center on curved ones). Up starts 0.8 m before
## the first step, or on it where a wall stands right in front (radiator2 lane B: entered from the side). Down starts on
## the top step, because some stairs turn at the top and have a drop straight ahead. Arriving means standing on the last
## step: door frames and walls may stand right behind it, and radiator2's ridge covers the foot of one stair.
func _climb(s: Dictionary, up: bool, side: float) -> bool:
	var from := _v3(s.foot if up else s.head)
	var to := _v3(s.head if up else s.foot)
	var out: Array = s.out[0 if up else 1]
	var heading := Vector2(-out[0], -out[1])
	var back := 0.8 if up and _fits(from - Vector3(heading.x, 0, heading.y) * 0.8, from) else (-0.55 if up else -0.3)
	var lift := Vector3.UP * (0.8 if up and back < 0.0 else 0.0)            # Onto the first steps, not into them.
	if not s.has("center"):
		var across := Vector3(-heading.y, 0, heading.x) * side
		var length := Vector2(to.x - from.x, to.z - from.z).length()
		var start := from + across - Vector3(heading.x, 0, heading.y) * back
		await _place(start + lift, heading)
		for i in 40:                       # Let a lifted player drop.
			if p.is_on_floor():
				break
			await physics_frame
		return await _walk(func() -> bool:
			var d := p.global_position - from
			return d.x * heading.x + d.z * heading.y > length - 0.6 and _arrived(to.y, up)) >= 0.0
	var center := Vector3(s.center[0], 0, s.center[1])
	var a := from - center
	var b := to - center
	var radius := Vector2(a.x, a.z).length() + side
	var a0 := atan2(a.z, a.x)
	var turn := signf(cos(a0) * heading.y - sin(a0) * heading.x)            # +1 = growing angle.
	var span := fposmod((atan2(b.z, b.x) - a0) * turn, TAU)
	var steer := func() -> void:                                            # Aim 6 degrees ahead on the circle.
		var q := p.global_position - center
		var goal := atan2(q.z, q.x) + turn * deg_to_rad(6.0)
		var d := Vector2(cos(goal), sin(goal)) * radius - Vector2(q.x, q.z)
		p.head.rotation.y = atan2(-d.x, -d.y)
	var b0 := a0 - turn * back / radius
	await _place(center + Vector3(cos(b0) * radius, from.y, sin(b0) * radius), heading)
	return await _walk(func() -> bool:
		var q := p.global_position - center
		var done := wrapf((atan2(q.z, q.x) - a0) * turn, -PI / 2, TAU - PI / 2)
		return done > span - 0.6 / radius and _arrived(to.y, up), 5.0, steer) >= 0.0


func _arrived(y: float, up: bool) -> bool:
	return absf(p.global_position.y - y) < 0.45 if up else p.global_position.y < y + 1.3


## Whether a standing player fits at a floor point, with a clear way to the first step.
func _fits(at: Vector3, foot: Vector3) -> bool:
	var space := world.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = BoxShape3D.new()
	(q.shape as BoxShape3D).size = Vector3(0.9, 1.5, 0.9)
	q.transform.origin = at + Vector3.UP * 0.95
	q.collision_mask = 1
	var way := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.2, foot + Vector3.UP * 1.2, 1)
	var ground := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * 0.5, 1)
	return space.intersect_shape(q, 1).is_empty() and space.intersect_ray(way).is_empty() and not space.intersect_ray(ground).is_empty()


static func _v3(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])
