extends SceneTree
## Training level and weapon range: exercises, dimensions, endless tube, targets and statistics.
##   godot --headless -s tests/practice_test.gd

const U := 32.0
const BotNav := preload("res://bots/bot_nav.gd")
const MapList := preload("res://maps/map_list.gd")

var fails := 0
var m: Node3D
var p: CharacterBody3D


func _initialize() -> void:
	_run.call_deferred()


func check(name: String, ok: bool, detail := "") -> void:
	print("%s  %s  (%s)" % ["PASS" if ok else "FAIL", name, detail])
	if not ok: fails += 1


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func open_map(id: String) -> void:
	for entry in MapList.PRACTICE:
		if entry.id == id:
			m = load(entry.scene).instantiate()
	root.add_child(m)
	current_scene = m
	p = m.get_node("Player")
	p.auto_bhop = false
	await frames(20)


func place(pos: Vector3, yaw := 0.0) -> void:
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.head.rotation.y = yaw
	p.reset_physics_interpolation()
	await frames(3)


func done(text: String, station: int) -> bool:
	for g in m.goals:
		if g.text == text and g.station == station:
			return g.done
	return false


func _run() -> void:
	await open_map("training")
	await _training()
	m.free()
	await frames(3)
	await open_map("gunrange")
	await _gunrange()
	print("\n%s (%d failed)" % ["ALL PASS" if fails == 0 else "FAILURES", fails])
	quit(1 if fails else 0)


## Leave the take-off line at a given speed with a normal jump and wait for the landing.
func _leap(x: float, ups: float) -> void:
	await place(Vector3(x, 0.05, m.layout.TAKEOFF_Z + 3.0))
	Input.action_press("move_forward")
	for i in 200:
		p.velocity.z = -ups / U
		if p.global_position.z < m.layout.TAKEOFF_Z - 0.25:
			break
		await physics_frame
	p._jump_queued = true
	await frames(2)
	for i in 240:
		await physics_frame
		if p.is_on_floor():
			break
	await frames(2)
	Input.action_release("move_forward")
	await frames(20)


func _training() -> void:
	check("Player starts on the hub floor", p.is_on_floor() and absf(p.global_position.y) < 0.1, "y=%.2f" % p.global_position.y)
	check("Strafe trainer is shown", p.strafe_hud.visible and p.strafe_hud.mode == p.strafe_hud.Mode.FULL, "")
	check("Nothing is completed at the start", m.goals.all(func(g: Dictionary) -> bool: return not g.done), "goals=%d" % m.goals.size())

	# Gaps: the stated speed clears each one; 80 ups less does not, even from the last centimeter.
	for g: Array in m.layout.GAPS:
		var x: float = (g[0] + g[1]) / 2.0
		var text: String = m._meters(g[2])
		if g[3] > 320.0:
			await _leap(x, g[3] - 80.0)
			check("%s gap: %d ups falls short" % [text, g[3] - 80.0], not done(text, 0), "landed=%s" % p.global_position)
		await _leap(x, g[3])
		check("%s gap: %d ups clears it" % [text, g[3]], done(text, 0), "landed=%s" % p.global_position)
	check("Speed display keeps the take-off speed", m._speed_label.text.begins_with("起跳"), m._speed_label.text)

	# Walking around to a landing must not count: only checked on a fresh goal list.
	for g in m.goals: g.done = false
	await place(Vector3(-11.5, 0.05, -60), -PI / 2.0)
	Input.action_press("move_forward")
	await frames(60)
	Input.action_release("move_forward")
	check("Walking onto a landing does not count", m.goals.all(func(g: Dictionary) -> bool: return not g.done), "at=%s" % p.global_position)

	# Platforms.
	for t: Array in m.layout.TOWERS:
		await place(Vector3((t[0] + t[1]) / 2.0, t[4] + 0.05, (t[2] + t[3]) / 2.0))
		await frames(5)
		check("Tower %s m" % String.num(t[4]), done(m._meters(t[4]), 1), "y=%.2f" % p.global_position.y)
	# A real rocket jump reaches the lowest tower from the scorched pad.
	var t0: Array = m.layout.TOWERS[0]
	for g in m.goals: g.done = false
	await place(Vector3((t0[0] + t0[1]) / 2.0, 0.05, t0[3] + 0.9))
	p.camera.rotation.x = deg_to_rad(-80.0)
	p.head.rotation.y = PI
	var w: Node = p.get_node("Weapons")
	w.require_capture = false
	w.current = WeaponDefs.index_of("rl")
	await frames(2)
	p._jump_queued = true
	await frames(8)
	w.fire()
	p.head.rotation.y = 0.0
	Input.action_press("move_forward")
	var top := 0.0
	for i in 300:
		await physics_frame
		top = maxf(top, p.global_position.y)
		if p.global_position.z < (t0[2] + t0[3]) / 2.0 + 1.0:      # Over the deck: stop steering and drop onto it.
			Input.action_release("move_forward")
			p.velocity.z = 0.0
		if done("4 m", 1):
			break
	Input.action_release("move_forward")
	check("Rocket jump onto the 4 m tower", done("4 m", 1), "apex=%.1f m at=%s" % [top, p.global_position])

	# Basics by real input: stairs, crouch duct, posts.
	var s: Array = m.layout.STAIR_TOP
	await place(Vector3(-39.2, 0.05, (s[2] + s[3]) / 2.0), -PI / 2.0)
	Input.action_press("move_forward")
	await frames(150)
	check("Stairs", done("樓梯", 2), "at=%s" % p.global_position)
	await frames(150)
	Input.action_release("move_forward")
	check("Ramp leads back down", p.global_position.x > -17.5 and absf(p.global_position.y) < 0.2, "at=%s" % p.global_position)
	var d: Array = m.layout.TUNNEL
	await place(Vector3(d[1] + 1.5, 0.05, (d[2] + d[3]) / 2.0), PI / 2.0)
	Input.action_press("move_forward")
	await frames(90)
	check("Duct stops a standing player", p.global_position.x > d[1] - 0.1, "x=%.2f" % p.global_position.x)
	Input.action_press("crouch")
	await frames(120 * 6)
	Input.action_release("crouch")
	Input.action_release("move_forward")
	await frames(10)
	check("Crouching passes the duct", done("蹲走", 2) and p.global_position.x < d[0], "x=%.2f" % p.global_position.x)
	var posts: Array = m.layout.SLALOM
	for i in range(posts.size() - 1, -1, -1):
		await place(Vector3(posts[i][0], 0.05, posts[i][1] + (1.2 if i % 2 == 0 else -1.2)))
	check("Weaving past the posts", done("繞柱", 2))
	await place(Vector3(-18, 2.75, -3.5))
	await frames(5)
	check("2.7 m ledge", done("2.7 m", 2))

	# Pads throw onto their plates.
	for i in 2:
		var pad: Node3D = m.get_node("JumpPads").get_child(i)
		await place(pad.global_position + Vector3(0, 0.05, 0), PI)
		for k in 360:
			await physics_frame
			if k > 30 and p.is_on_floor():
				break
		await frames(3)
		check("Pad %d lands on its plate" % (i + 1), done(["大平台", "小平台"][i], 3), "at=%s" % p.global_position)

	# Walkable return from everywhere, as bots see it (their mesh covers stairs, ramps and drops).
	var nav: Node = BotNav.new()
	root.add_child(nav)
	await nav.build(m)
	var home := Vector3(0, 0, 4)
	var stuck := []
	for q: Vector3 in [Vector3(-7.5, -3, -45), Vector3(7.5, -3, -50), Vector3(-7.5, 0, -60), Vector3(7.5, 0, -62), Vector3(26, 0, 0), Vector3(34, 8, 8), Vector3(-35, 3, -9.5), Vector3(-28, 0, 8), Vector3(6, 7, 28)]:
		if not nav.reachable(home, nav.closest(q)):
			stuck.append(q)
	check("Every wing leads back to the hub", stuck.is_empty(), str(stuck))
	nav.free()

	# Endless tube.
	await place(m.get_node("Teleporters/Tube").global_position + Vector3(0, 0.05, -1.2), PI)
	Input.action_press("move_forward")
	await frames(60)
	Input.action_release("move_forward")
	check("Gate leads to the tube", m.in_tube and p.global_position.x > 280.0, "at=%s" % p.global_position)
	var lap: float = m.layout.LAP
	var edge: float = m.layout.TUBE_START - m.layout.BAY - lap
	p.global_position = Vector3(m.layout.TUBE_X + 3.0, 1.5, edge + 1.5)
	p.velocity = Vector3(0, 0, -30)
	await physics_frame                # Skip the first stale is_on_floor() result after teleporting.
	var before: float = m.distance()
	var speed: float = p.velocity.z
	await frames(24)
	check("Tube wraps without losing speed or distance", m.laps == 1 and absf(p.velocity.z - speed) < 0.01 and m.distance() > before and m.distance() < before + 8.0,
			"laps=%d distance %.1f -> %.1f speed %.2f -> %.2f" % [m.laps, before, m.distance(), speed, p.velocity.z])
	check("Tube speed goals", done("500 ups", 4) and done("700 ups", 4))
	for i in 60:
		p.velocity = Vector3(30, 0, 0)
		await physics_frame
	check("Tube wall blocks", p.global_position.x < m.layout.TUBE_X + m.layout.TUBE_HALF, "x=%.1f" % p.global_position.x)
	p.respawn()
	await frames(5)
	check("Reset returns to the hub", not m.in_tube and p.global_position.x < 20.0 and is_equal_approx(m.get_node("WorldEnvironment").environment.fog_density, m._fog))


func _gunrange() -> void:
	check("Strafe trainer is hidden on the range", not p.strafe_hud.visible, "")
	var w: Node = p.get_node("Weapons")
	w.require_capture = false
	check("All targets exist", m.targets.size() == m.layout.TARGETS.size(), "count=%d" % m.targets.size())
	var space := m.get_world_3d().direct_space_state
	var bad := []
	for t in m.targets:                # Standing on something, not buried.
		if t.kind == "lift":
			continue
		var at: Vector3 = t._home
		var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * 0.3)
		q.exclude = [t.get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty() or absf(hit.position.y - at.y) > 0.05:
			bad.append(at)
	check("Targets stand on the floor", bad.is_empty(), str(bad))
	for kind in ["move", "hop", "jump", "lift"]:
		var t: Node = m.targets.filter(func(n: Node) -> bool: return n.kind == kind)[0]
		var box := AABB(t.place_at(0.0), Vector3.ZERO)
		for i in 400:
			box = box.expand(t.place_at(i * 0.05))
		var ok: bool = box.size.x > 10.0 if kind in ["move", "hop"] else box.size.y > (1.0 if kind == "jump" else 6.0)
		check("Target path: %s" % kind, ok, "range=%s" % box.size)

	# Shoot the 20 m target from the counter with rail; statistics follow.
	await place(Vector3(-8, 0.05, 2))
	p.camera.rotation.x = -0.02
	p.head.rotation.y = 0.0
	w.current = WeaponDefs.index_of("rg")
	w.fire()
	await frames(3)
	await process_frame
	await process_frame
	check("Rail hit shows on the board", m.last_hit == 100.0 and m._values["這一擊"].text == "100" and m._values["命中率"].text.begins_with("100%"),
			"hit=%.0f board=%s accuracy=%s" % [m.last_hit, m._values["這一擊"].text, m._values["命中率"].text])
	check("Damage per second", m.dps() > 30.0 and m.dps() <= 100.0, "%.0f" % m.dps())
	var button: Node3D = m.get_children().filter(func(n: Node) -> bool: return n is StaticBody3D and n.has_method("take_damage") and not n in m.targets)[0]
	var dir: Vector3 = button.global_position + Vector3.UP * 0.2 - p.camera.global_position
	p.head.rotation.y = atan2(-dir.x, -dir.z)
	p.camera.rotation.x = atan2(dir.y, Vector2(dir.x, dir.z).length())
	w.fire()
	await frames(2)
	check("Button clears the statistics", m.last_hit == 0.0 and m.dps() == 0.0)

	# Powerups come back quickly.
	var quad: Node = m.get_node("Items").get_children().filter(func(n: Node) -> bool: return n.item_id == "quad")[0]
	await place(quad.global_position + Vector3(0, 0.05, 0))
	check("Powerup works in the range", p.has_powerup("quad") and not quad.available)
	await place(Vector3(0, 0.05, 3))
	await frames(120 * 3 + 30)
	check("Pickups return after three seconds", quad.available)
	# Wings are open.
	var nav: Node = BotNav.new()
	root.add_child(nav)
	await nav.build(m)
	var far := []
	for q: Vector3 in [Vector3(0, 0, -50), Vector3(34, 0, -18), Vector3(-34, 0, -25), Vector3(-36, 6, 2)]:
		if not nav.reachable(q, Vector3(0, 0, 4)) or not nav.reachable(Vector3(0, 0, 4), q):
			far.append(q)
	check("All areas of the range are connected", far.is_empty(), str(far))
	nav.free()
