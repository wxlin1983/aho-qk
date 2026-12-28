extends SceneTree
## Measure level dimensions using real player/player.tscn physics in an empty scene:
##   step/jump heights, gaps by speed, chained jumps, fall damage, rocket-jump heights, and what stops runners in passages.
## Rerun after changing player/player.gd movement and update docs/LEVEL_DESIGN.md.
##   godot --headless --fixed-fps 120 -s tools/level_metrics.gd
## --fixed-fps advances physics without wall-clock waiting, speeding up repeated jump trials.

const PLAYER := preload("res://player/player.tscn")
const U := 32.0

var world: Node3D
var p: CharacterBody3D
var _boxes: Array[Node] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	world = Node3D.new()
	root.add_child(world)
	p = PLAYER.instantiate()
	world.add_child(p)
	_hide_hud()
	await _frames(10)

	print("== Jump height")
	for cpm in [false, true]:
		p.cpm = cpm
		print("  %s standing jump apex (feet): %.2f m" % ["CPM" if cpm else "VQ3", await _standing_apex()])
	p.cpm = false
	print("  Maximum running-jump ledge: %.2f m (VQ3) " % await _max_ledge(false))
	print("  Maximum running-jump ledge: %.2f m (CPM)" % await _max_ledge(true))
	print("  Chained jumps (first ledge 1.0 m, next 1.5 m ahead): VQ3 %.2f m, CPM %.2f m" % [
			await _max_second_step(false), await _max_second_step(true)])

	print("== Gaps")
	var gap := await _search(2.0, 12.0, _gap_ok)
	var f320 := await _flight(320.0)
	print("  320 ups edge jump: gap %.2f m (flat flight %.2f m; 0.45 m takeoff inset and landing support yield %.2f m difference)" % [gap, f320, gap - f320])
	for v in [400.0, 500.0, 600.0, 800.0]:
		var f := await _flight(v)
		print("  %d ups takeoff: flight %.2f m -> approximate gap %.2f m" % [v, f, f + gap - f320])

	print("== Fall damage (free fall from rest)")
	for crouch in [false, true]:
		var m5 := await _search(2.0, 20.0, func(h: float) -> bool: return await _fall_damage(h, crouch) < 5.0)
		var m10 := await _search(2.0, 20.0, func(h: float) -> bool: return await _fall_damage(h, crouch) < 10.0)
		print("  %s: no damage below %.2f m, then 5 damage; above %.2f m takes 10 damage" % ["crouched" if crouch else "standing", m5, m10])

	print("== Rocket jumps (self-damage enabled, full health)")
	var rj := await _rocket_jump()
	print("  Standing shot at feet: apex %.2f m" % rj[0])
	print("  Jump then shoot (best delay %d frames): apex %.2f m" % [rj[2], rj[1]])

	print("== Passages")
	for width in [1.2, 1.5, 1.75, 2.0, 2.5, 3.0]:
		print("  %.2f m doorway: %.0f%% of runners get through without being stopped" % [width, await _doorway_share(width)])
	for d in [1.0, 1.5, 2.0, 2.5, INF]:
		print("  1.6 m box, %s: %.0f%% of running jumps reach the top" % ["nothing overhead" if d == INF
				else "bridge 2.65 m up ending %.1f m before it" % d, await _overhang_share(d)])
	for deg in [90.0, 60.0, 45.0]:
		print("  Running along a wall into something 0.1 m thick on it, face at %.0f degrees to the wall: slowest %.0f ups" % [
				deg, await _bump_speed(0.1, deg)])
	quit()


# ---------------------------------------------------------------- Test scene

func _hide_hud() -> void:
	for c in p.find_children("*", "CanvasLayer", true, false):
		c.visible = false


func _clear() -> void:
	for b in _boxes:
		b.free()
	_boxes.clear()


func _box(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	body.position = center                           # Before entering the tree: a body moved afterwards shoves the player once.
	world.add_child(body)
	_boxes.append(body)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _release() -> void:
	for a in ["move_forward", "move_back", "move_left", "move_right", "jump", "crouch", "fire"]:
		Input.action_release(a)


## Place the player facing +x.
func _place(pos: Vector3, vel := Vector3.ZERO) -> void:
	_release()
	p.global_position = pos
	p.velocity = vel
	p.head.rotation = Vector3(0, -PI / 2.0, 0)
	p.camera.rotation = Vector3.ZERO
	p.health = 100.0
	p.armor = 0.0
	await _frames(2)


# ---------------------------------------------------------------- Measurements

func _standing_apex() -> float:
	_clear()
	_box(Vector3(0, -0.5, 0), Vector3(40, 1, 40))
	await _place(Vector3(0, 0.05, 0))
	await _frames(20)
	var y0 := p.global_position.y
	Input.action_press("jump")
	await _frames(2)
	Input.action_release("jump")
	var top := y0
	for i in 150:
		await physics_frame
		top = maxf(top, p.global_position.y)
	return top - y0


## Platform begins at x=6 with height h; run from x=-8 and jump d meters before it; standing on top is success.
func _ledge_ok(h: float, cpm: bool) -> bool:
	p.cpm = cpm
	for d in [0.3, 0.6, 0.9, 1.2, 1.5, 1.8, 2.2]:
		_clear()
		_box(Vector3(0, -0.5, 0), Vector3(60, 1, 20))
		_box(Vector3(6 + 20, h / 2.0, 0), Vector3(40, h, 20))
		await _place(Vector3(-8, 0.05, 0))
		Input.action_press("move_forward")
		while p.global_position.x < 6 - d - 0.5:     # Player half-width is 0.5 m.
			await physics_frame
		Input.action_press("jump")
		await _frames(3)
		Input.action_release("jump")
		if await _lands_on(h, 6.0, 150):
			_release()
			return true
	_release()
	return false


func _max_ledge(cpm: bool) -> float:
	return await _search(0.5, 3.0, func(h: float) -> bool: return await _ledge_ok(h, cpm))


## First platform is 1 m high, starts at x=4, and is 3 m wide; second follows at height h; hold jump throughout.
func _second_ok(h: float, cpm: bool) -> bool:
	p.cpm = cpm
	for d in [0.6, 1.0, 1.4]:
		_clear()
		_box(Vector3(0, -0.5, 0), Vector3(60, 1, 20))
		_box(Vector3(4 + 1.5, 0.5, 0), Vector3(3, 1.0, 20))
		_box(Vector3(7 + 20, h / 2.0, 0), Vector3(40, h, 20))
		await _place(Vector3(-8, 0.05, 0))
		Input.action_press("move_forward")
		while p.global_position.x < 4 - d - 0.5:
			await physics_frame
		Input.action_press("jump")                   # Hold jump to hop immediately on landing.
		var ok := await _lands_on(h, 7.0, 240)
		_release()
		if ok:
			return true
	return false


## Whether the player reaches x>x0 on a height-h platform within n frames.
func _lands_on(h: float, x0: float, n: int) -> bool:
	for i in n:
		await physics_frame
		if p.is_on_floor() and p.global_position.x > x0 and absf(p.global_position.y - h) < 0.05:
			return true
	return false


func _max_second_step(cpm: bool) -> float:
	return await _search(1.0, 4.0, func(h: float) -> bool: return await _second_ok(h, cpm))


## Horizontal takeoff-to-landing distance from flat ground at v ups.
func _flight(v: float) -> float:
	_clear()
	_box(Vector3(0, -0.5, 0), Vector3(200, 1, 20))
	await _place(Vector3(-60, 0.05, 0))
	await _frames(10)                               # Settle onto the ground first.
	p.velocity = Vector3(v / U, 0, 0)
	Input.action_press("move_forward")
	Input.action_press("jump")
	await physics_frame
	var x0 := p.global_position.x
	Input.action_release("jump")
	var left := false
	for i in 240:
		await physics_frame
		if not p.is_on_floor():
			left = true
		elif left:
			break
	_release()
	return p.global_position.x - x0


## Actual gap: two 2 m platforms separated by g; jump at 320 ups when the center is 0.45 m from the edge.
func _gap_ok(g: float) -> bool:
	_clear()
	_box(Vector3(-20, 1.0, 0), Vector3(40, 2, 20))          # Takeoff platform ends at x=0.
	_box(Vector3(g + 20, 1.0, 0), Vector3(40, 2, 20))       # Landing platform starts at x=g.
	_box(Vector3(0, -20, 0), Vector3(200, 1, 200))          # Pit floor.
	await _place(Vector3(-15, 2.05, 0))
	Input.action_press("move_forward")
	while p.global_position.x < -0.45:
		await physics_frame
	Input.action_press("jump")
	var ok := await _lands_on(2.0, g, 150)
	_release()
	return ok


## Health lost after falling h meters.
func _fall_damage(h: float, crouch: bool) -> float:
	_clear()
	_box(Vector3(0, -0.5, 0), Vector3(40, 1, 40))
	await _place(Vector3(0, h + 0.02, 0))
	p.self_damage = true
	p.health = 100.0
	if crouch:
		Input.action_press("crouch")
	for i in 400:
		await physics_frame
		if p.is_on_floor():
			break
	await _frames(2)
	_release()
	p.self_damage = false
	return 100.0 - p.health


## [standing rocket-jump peak, jump-then-fire peak, best firing frame].
func _rocket_jump() -> Array:
	p.self_damage = true
	var w: Node = p.get_node("Weapons")
	var rl := WeaponDefs.index_of("rl")
	var best := [0.0, 0.0, 0]
	for delay in range(-1, 25, 2):                  # -1 means fire without jumping.
		_clear()
		_box(Vector3(0, -0.5, 0), Vector3(60, 1, 60))
		await _place(Vector3(0, 0.05, 0))
		w.owned[rl] = true
		w.ammo[rl] = 10
		w.select(rl)
		await _frames(int(0.6 * 120))               # Allow the weapon-switch animation to complete.
		p.camera.rotation.x = deg_to_rad(-89.0)
		var y0 := p.global_position.y
		if delay >= 0:
			Input.action_press("jump")
			await _frames(delay)
		w.fire()
		Input.action_release("jump")
		var top := y0
		for i in 240:
			await physics_frame
			top = maxf(top, p.global_position.y)
		if delay < 0:
			best[0] = top - y0
		elif top - y0 > best[1]:
			best[1] = top - y0
			best[2] = delay
	p.self_damage = false
	return best


## Percentage of 60 runners (320 ups) who pass a doorway without dropping below 200 ups. They aim within 0.75 m of its
## center from up to 35 degrees to either side; the same 60 for every width.
func _doorway_share(width: float) -> float:
	_clear()
	_box(Vector3(0, -0.5, 0), Vector3(60, 1, 60))
	for side in [-1.0, 1.0]:
		_box(Vector3(0.5, 2, side * (width / 2.0 + 10)), Vector3(1, 4, 20))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var passed := 0
	for i in 60:
		var a := deg_to_rad(rng.randf_range(-35, 35))
		var dir := Vector3(cos(a), 0, sin(a))
		var aim := Vector3(0, 0.02, rng.randf_range(-0.75, 0.75))
		await _place(aim - dir * 8.0)
		p.head.rotation.y = atan2(-dir.x, -dir.z)
		p.velocity = dir * 320.0 / U
		Input.action_press("move_forward")
		var slowest := INF
		for t in 160:
			await physics_frame
			slowest = minf(slowest, Vector2(p.velocity.x, p.velocity.z).length() * U)
			if p.global_position.x > 1.7:
				passed += 1 if slowest > 200.0 else 0
				break
	_release()
	return passed * 100.0 / 60.0


## Percentage of running jumps, taken off 0.1 to 2.5 m before a 1.6 m box, that land on it when a bridge 2.65 m above
## the floor ends d meters before the box.
func _overhang_share(d: float) -> float:
	_clear()
	_box(Vector3(0, -0.5, 0), Vector3(60, 1, 20))
	_box(Vector3(10, 0.8, 0), Vector3(20, 1.6, 20))
	if d != INF:
		_box(Vector3(-d - 6, 2.825, 0), Vector3(12, 0.35, 20))
	var landed := 0
	for i in 25:
		await _place(Vector3(-8, 0.05, 0))
		Input.action_press("move_forward")
		while p.global_position.x < -0.6 - i * 0.1:   # Center; the body starts touching the box at -0.5.
			await physics_frame
		Input.action_press("jump")
		await _frames(3)
		Input.action_release("jump")
		landed += 1 if await _lands_on(1.6, -0.5, 150) else 0
	_release()
	return landed * 100.0 / 25.0


## Lowest speed while running along a wall past something that sticks out by depth and meets the runner at deg to the wall.
func _bump_speed(depth: float, deg: float) -> float:
	_clear()
	_box(Vector3(0, -0.5, 0), Vector3(60, 1, 20))
	_box(Vector3(0, 2, 1.01), Vector3(60, 4, 1))             # Wall face 0.01 m beside the body.
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := ConvexPolygonShape3D.new()
	var points := PackedVector3Array()
	var lead := depth / tan(deg_to_rad(deg)) if deg < 89.0 else 0.0
	for y in [0.0, 4.0]:
		points.append_array([Vector3(-lead, y, 0.51), Vector3(0, y, 0.51 - depth), Vector3(1, y, 0.51 - depth), Vector3(1, y, 0.9),
				Vector3(-lead, y, 0.9)])
	shape.points = points
	cs.shape = shape
	body.add_child(cs)
	world.add_child(body)
	_boxes.append(body)
	await _place(Vector3(-8, 0.05, 0))
	Input.action_press("move_forward")
	await _frames(30)
	var slowest := INF
	for i in 200:
		await physics_frame
		slowest = minf(slowest, Vector2(p.velocity.x, p.velocity.z).length() * U)
		if p.global_position.x > 2.0:
			break
	_release()
	return slowest


## Binary search the largest passing value in [lo, hi] to 2 cm precision.
func _search(lo: float, hi: float, ok: Callable) -> float:
	if not await ok.call(lo):
		return 0.0
	while hi - lo > 0.02:
		var mid := (lo + hi) / 2.0
		if await ok.call(mid):
			lo = mid
		else:
			hi = mid
	return lo
