extends SceneTree
## Headless movement tests: godot --headless -s tests/movement_test.gd.

var main: Node3D
var p: CharacterBody3D
var fails := 0

func _initialize() -> void:
	main = load("res://maps/arena.tscn").instantiate()
	root.add_child(main)
	p = main.get_node("Player")
	_run.call_deferred()

func frames(sec: float) -> void:
	for i in int(sec * Engine.physics_ticks_per_second):
		await physics_frame

func place(pos: Vector3, yaw_deg: float) -> void:
	for a in ["move_forward", "move_back", "move_left", "move_right", "jump", "crouch"]:
		Input.action_release(a)
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.head.rotation = Vector3(0, deg_to_rad(yaw_deg), 0)
	await frames(0.3)

func check(name: String, ok: bool, detail: String) -> void:
	print("%s  %s  (%s)" % ["PASS" if ok else "FAIL", name, detail])
	if not ok: fails += 1

func ups() -> float:
	return Vector2(p.velocity.x, p.velocity.z).length() * 32.0

func _run() -> void:
	await frames(0.2)

	_check_baseline()

	# 1. Walk +x up 0.4 m stairs.
	await place(Vector3(16, 0.05, 0), -90)
	Input.action_press("move_forward")
	var top_y := 0.0
	for i in 120 * 2:
		await physics_frame
		top_y = maxf(top_y, p.global_position.y)
	check("climb stairs", top_y > 2.3, "max y=%.2f" % top_y)

	# 2. Reject a 0.7 m step.
	await place(Vector3(20, 0.05, 3), 180)
	Input.action_press("move_forward")
	await frames(1.5)
	check("too-tall step blocks", p.global_position.y < 0.1 and p.global_position.z < 6.0,
		"y=%.2f z=%.2f" % [p.global_position.y, p.global_position.z])

	# 3. Standing players cannot enter the crouch tunnel.
	await place(Vector3(-30, 0.05, 0), 180)
	Input.action_press("move_forward")
	await frames(2.0)
	check("tunnel blocks standing", p.global_position.z < 5.0, "z=%.2f" % p.global_position.z)

	# 4. Crouching passes; releasing crouch under the ceiling must not stand up.
	Input.action_press("crouch")
	await frames(2.5)
	Input.action_release("crouch")
	await frames(0.1)
	check("can't stand under roof", p.crouching, "crouching=%s z=%.2f" % [p.crouching, p.global_position.z])
	await frames(5.0)
	check("crouch through tunnel", p.global_position.z > 15.0 and not p.crouching,
		"z=%.2f crouching=%s" % [p.global_position.z, p.crouching])

	# 5. Crouched speed is 320 * 0.25 ups.
	await place(Vector3(0, 0.05, 30), 0)
	Input.action_press("crouch"); Input.action_press("move_forward")
	await frames(1.0)
	check("crouch speed 80", absf(ups() - 80.0) < 2.0, "%d ups" % ups())

	# 6. Jump pad reaches the tower top at y=8.
	await place(Vector3(30, 0.05, -18), 0)
	Input.action_press("move_forward")
	await frames(0.3)
	Input.action_release("move_forward")
	await frames(2.5)
	check("jump pad -> tower", absf(p.global_position.y - 8.0) < 0.1 and p.is_on_floor(),
		"pos=%s" % str(p.global_position.snapped(Vector3.ONE * 0.01)))

	# 7. Axis-aligned box support prevents slipping off platform edges.
	await place(Vector3(-20, 4.6, -26.9), 0)  # Platform1 edge is z=-26.5; only 0.1 m of the body remains supported.
	await frames(1.0)
	check("stand on ledge edge", p.global_position.y > 4.4, "y=%.2f" % p.global_position.y)

	# 8. Both VQ3 and CPM strafe jumps exceed 320 ups.
	for mode in [false, true]:
		p.cpm = mode
		await place(Vector3(-60, 0.05, 60), 0)
		Input.action_press("move_forward"); Input.action_press("move_right"); Input.action_press("jump")
		var top := 0.0
		for i in 120 * 4:
			p.head.rotate_y(-deg_to_rad(60.0) / 120.0)
			await physics_frame
			top = maxf(top, ups())
		check("strafe jump gain (%s)" % ("CPM" if mode else "VQ3"), top > 360.0, "top %d ups" % top)
	p.cpm = false

	# 9. CPM double jump within 0.4 s adds 100 to the 270 ups jump speed.
	p.cpm = true
	p._jump_timer = 0.0
	var j1: float = p._jump(Vector3.ZERO).y
	p._jump_timer = 0.3
	var j2: float = p._jump(Vector3.ZERO).y
	p._jump_timer = 0.0
	var j3: float = p._jump(Vector3(0, 100, 0)).y   # Take off while running up a ramp.
	check("CPM double jump / ramp jump", j1 == 270.0 and j2 == 370.0 and j3 == 370.0,
		"%d / %d / %d" % [j1, j2, j3])
	p.cpm = false
	p._jump_timer = 0.0
	check("VQ3 jump fixed", p._jump(Vector3(0, 100, 0)).y == 270.0, "")

	# ---------------- Strafe trainer ----------------
	var hud = p.strafe_hud
	check("Trainer is hidden by default", hud.mode == hud.Mode.OFF and not hud.visible, "")

	# 10. Compare max_air_gain against a brute-force angle sweep.
	var worst := 0.0
	for v in [100.0, 316.0, 320.0, 400.0, 650.0, 1000.0]:
		var a := 320.0 / 120.0
		var best := -INF
		for i in 20000:
			var ang := PI * i / 20000.0
			var vel := Vector3(0, 0, -v)
			var wd := Vector3(-sin(ang), 0, -cos(ang))
			var out: Vector3 = p._accelerate(vel, wd, 320.0, 1.0, 1.0 / 120.0)
			best = maxf(best, Vector2(out.x, out.z).length() - v)
		worst = maxf(worst, absf(best - p.max_air_gain(v, 320.0, a)))
	check("max_air_gain formula", worst < 0.01, "max err %.5f ups" % worst)

	# 11. Optimal wishdir each step yields near-100% efficiency and continuous speed gain.
	var bot := func(turn_scale: float) -> Array:
		await place(Vector3(-60, 0.05, 60), 0)
		hud._log.clear(); hud._cur = {}
		Input.action_press("move_forward"); Input.action_press("move_right"); Input.action_press("jump")
		var v0 := 0.0
		for i in 120 * 5:
			var vel: Vector3 = p.velocity * 32.0
			var v := Vector2(vel.x, vel.z).length()
			if not p.is_on_floor() and v > 1.0:
				if v0 == 0.0: v0 = v
				var a := 320.0 / 120.0
				var opt := acos(clampf((320.0 - a) / v, -1.0, 1.0)) * turn_scale
				var vel_yaw := atan2(-vel.x, -vel.z)
				p.head.rotation.y = vel_yaw - opt + PI / 4.0   # W+D puts wishdir 45 degrees right of view.
			await physics_frame
		var effs := []
		for r in hud._log: effs.append(r.eff)
		var end_v := Vector2(p.velocity.x, p.velocity.z).length() * 32.0
		return [effs, end_v, hud._eff_smooth]
	var r1: Array = await bot.call(1.0)
	var avg1 := 0.0
	for e in r1[0]: avg1 += e
	avg1 /= maxf(r1[0].size(), 1)
	check("perfect bot efficiency", avg1 > 0.97 and r1[1] > 600.0,
		"jumps=%d avg eff=%.3f end %d ups" % [r1[0].size(), avg1, r1[1]])
	var r2: Array = await bot.call(0.4)   # Use only 40% of the optimal angle.
	var avg2 := 0.0
	for e in r2[0]: avg2 += e
	avg2 /= maxf(r2[0].size(), 1)
	check("under-turn bot lower efficiency", avg2 < 0.85 and r2[1] < r1[1],
		"avg eff=%.3f end %d ups" % [avg2, r2[1]])

	# 11b. Check cliff <= optimal <= 90% target <= 80% good-zone edge <= acceleration limit.
	var order_ok := true
	var detail := ""
	for v in [330.0, 400.0, 600.0, 1000.0, 1500.0]:
		var z: Dictionary = hud.zones(v, 320.0, 320.0 / 120.0)
		var ok: bool = z.min <= z.opt and z.opt <= z.target and z.target <= z.good and z.good <= z.max
		order_ok = order_ok and ok
		detail += "%d:+%.1f° " % [v, rad_to_deg(z.target - z.opt)]
	check("zone order", order_ok, "target exceeds phi_opt by " + detail)

	# 11c. Compare +/-1.5-degree jitter around the target versus the optimal angle.
	var jitter_bot := func(aim_target: bool) -> float:
		await place(Vector3(-60, 0.05, 60), 0)
		hud._log.clear(); hud._cur = {}
		seed(7)
		Input.action_press("move_forward"); Input.action_press("move_right"); Input.action_press("jump")
		for i in 120 * 6:
			var vel: Vector3 = p.velocity * 32.0
			var v := Vector2(vel.x, vel.z).length()
			if not p.is_on_floor() and v > 1.0:
				var z: Dictionary = hud.zones(v, 320.0, 320.0 / 120.0)
				var aim: float = z.target if aim_target else z.opt
				aim += deg_to_rad(randf_range(-1.5, 1.5))
				p.head.rotation.y = atan2(-vel.x, -vel.z) - aim + PI / 4.0
			await physics_frame
		var tot := 0.0
		var n := 0
		for r in hud._log:
			if r.v0 > 500.0:          # Only compare the high-speed section.
				tot += r.eff; n += 1
		return tot / maxf(n, 1)
	var e_tgt: float = await jitter_bot.call(true)
	var e_opt: float = await jitter_bot.call(false)
	check("aim target beats aim optimum (jitter)", e_tgt > 0.85 and e_tgt > e_opt + 0.2,
		"target aim %.0f%% optimal aim %.0f%%" % [e_tgt * 100.0, e_opt * 100.0])

	# 12. Hint for W-only airborne input.
	await place(Vector3(-60, 0.05, 60), 0)
	p.velocity = Vector3(0, 0, -15)   # 480 ups
	Input.action_press("move_forward"); Input.action_press("jump")
	await frames(0.1)
	Input.action_release("jump")
	await frames(0.2)
	check("hint: W only", hud._hint.contains("只按 W"), hud._hint)

	# 13. Hint for D input while turning left.
	await place(Vector3(-60, 0.05, 60), 0)
	p.velocity = Vector3(0, 0, -15)
	Input.action_press("move_forward"); Input.action_press("move_right"); Input.action_press("jump")
	hud._hint_timer = 0.0
	var saw_wrong := false
	for i in 60:
		p.head.rotate_y(deg_to_rad(1.5))   # Turn left at 180 degrees/s for 0.5 s.
		await physics_frame
		saw_wrong = saw_wrong or hud._hint.contains("轉反")
	check("hint: wrong turn direction", saw_wrong, hud._hint)

	# 13a. Repeat at simulated 60/90 fps, updating mouse view only on rendered physics steps.
	for fps in [60.0, 90.0]:
		await place(Vector3(-60, 0.05, 60), 0)
		p.velocity = Vector3(0, 0, -15)
		Input.action_press("move_forward"); Input.action_press("move_right"); Input.action_press("jump")
		hud._hint_timer = 0.0; hud._hint = ""
		var seen := false
		var yaw0: float = p.head.rotation.y
		var rate := deg_to_rad(180.0)
		for i in 60:
			var t := float(i) / 120.0
			var last_frame: float = floorf(t * fps) / fps       # Time of the last render before this physics step.
			p.head.rotation.y = yaw0 + rate * last_frame
			await physics_frame
			seen = seen or hud._hint.contains("轉反")
		check("hint: wrong turn at %d fps" % int(fps), seen, "turn rate %.0f°/s" % hud._actual_rate)

	# 13b. Alternating A/D each jump must not trigger a wrong-turn hint.
	await place(Vector3(-60, 0.05, 60), 0)
	hud._hint_timer = 0.0; hud._hint = ""
	seed(3)
	var right := true
	var was_floor := true
	var false_alarm := 0
	Input.action_press("move_forward"); Input.action_press("move_right"); Input.action_press("jump")
	for i in 120 * 6:
		var fl: bool = p.is_on_floor()
		if fl and not was_floor:
			right = not right
			Input.action_release("move_left" if right else "move_right")
			Input.action_press("move_right" if right else "move_left")
		was_floor = fl
		var vel: Vector3 = p.velocity * 32.0
		var v := Vector2(vel.x, vel.z).length()
		if not fl and v > 1.0:
			var z: Dictionary = hud.zones(v, 320.0, 320.0 / 120.0)
			var aim: float = z.target + deg_to_rad(randf_range(-1.5, 1.5))
			var vy := atan2(-vel.x, -vel.z)
			p.head.rotation.y = (vy - aim + PI / 4.0) if right else (vy + aim - PI / 4.0)
		await physics_frame
		if hud._hint.contains("轉反"):
			false_alarm += 1
			hud._hint = ""
	Input.action_release("move_left"); Input.action_release("move_right")
	check("zigzag: no false wrong-turn hint", false_alarm == 0, "false alarms=%d" % false_alarm)

	# 14. Hint for excessive grounded time.
	await place(Vector3(-60, 0.05, 60), 0)
	await frames(0.3)
	hud._hint_timer = 0.0
	Input.action_press("jump")
	await frames(0.05)
	check("hint: ground frames", hud._hint.contains("落地停了"), hud._hint)
	Input.action_release("jump")

	# Falls with self-damage: 7 m safe, 9 m costs 5, 14 m costs 10, crouched 5 m costs 5; bypass armor.
	p.self_damage = true
	for c in [[7.0, false, 0.0], [9.0, false, 5.0], [14.0, false, 10.0], [5.0, true, 5.0], [3.5, true, 0.0]]:
		await place(Vector3(-50, 0.05, 50), 0)
		p.health = 100.0
		p.armor = 50.0
		if c[1]:
			Input.action_press("crouch")
		p.global_position.y = c[0] + 0.05
		await frames(2.5)
		Input.action_release("crouch")
		check("fall %.1fm%s" % [c[0], " crouched" if c[1] else ""], p.health == 100.0 - c[2] and p.armor == 50.0,
				"hp=%.0f armor=%.0f (expected -%d)" % [p.health, p.armor, c[2]])
	p.self_damage = false

	# Standing on another player: whoever leaves by respawn, teleporter or running takes nobody along (Q3).
	var below: CharacterBody3D = load("res://player/player.tscn").instantiate()
	below.is_bot = true                    # No keyboard for this one.
	main.add_child(below)
	for away: Vector3 in [Vector3(-20, 0.05, 30), Vector3(-47, 0.05, 50)]:
		await place(Vector3(-50, 2.5, 50), 0)
		below.global_position = Vector3(-50, 0.05, 50)
		p.global_position = Vector3(-50, 2.0, 50)
		p.velocity = Vector3.ZERO
		await frames(0.5)
		var stood := p.global_position.y
		below.global_position = away
		var fastest := 0.0
		for i in 60:
			await physics_frame
			fastest = maxf(fastest, ups())
		var moved := Vector2(p.global_position.x + 50.0, p.global_position.z - 50.0).length()
		check("not carried off by the player below", stood > 1.5 and moved < 0.1 and fastest < 10.0,
				"stood at %.2f m, moved %.2f m, %.0f ups" % [stood, moved, fastest])
	below.free()

	print("\n%s (%d failed)" % ["ALL PASS" if fails == 0 else "FAILURES", fails])
	quit(1 if fails else 0)


## 0. Lock every movement value to the baseline table in docs/MOVEMENT.md.
## Changing a value requires the owner's approval and updating that table in the same change.
func _check_baseline() -> void:
	const WeaponDefs := preload("res://weapons/weapon_defs.gd")
	var U := 32.0
	var want := {
		# Physics (project.godot).
		"physics ticks": [Engine.physics_ticks_per_second, 120],
		"max physics steps": [Engine.max_physics_steps_per_frame, 16],
		"physics interpolation": [ProjectSettings.get_setting("physics/common/physics_interpolation"), true],
		# Player size (bg_public.h).
		"PLAYER_WIDTH": [p.PLAYER_WIDTH * U, 32.0],
		"STAND_HEIGHT": [p.STAND_HEIGHT * U, 56.0],
		"CROUCH_HEIGHT": [p.CROUCH_HEIGHT * U, 40.0],
		"STAND_EYE": [p.STAND_EYE * U, 50.0],
		"CROUCH_EYE": [p.CROUCH_EYE * U, 36.0],
		"MASS": [p.MASS, 200.0],
		"MIN_WALK_NORMAL": [p.MIN_WALK_NORMAL, 0.7],
		"STEP_TIME": [p.STEP_TIME, 0.2],
		"m_yaw": [p.m_yaw, 0.022],
		# Ground and jump (bg_pmove.c).
		"max_speed": [p.max_speed, 320.0],
		"gravity": [p.gravity, 800.0],
		"jump_speed": [p.jump_speed, 270.0],
		"ground_accel": [p.ground_accel, 10.0],
		"air_accel": [p.air_accel, 1.0],
		"friction": [p.friction, 6.0],
		"stop_speed": [p.stop_speed, 100.0],
		"step_size": [p.step_size, 18.0],
		"duck_scale": [p.duck_scale, 0.25],
		# CPM.
		"cpm default": [p.cpm, false],
		"cpm_air_stop_accel": [p.cpm_air_stop_accel, 2.5],
		"cpm_strafe_accel": [p.cpm_strafe_accel, 70.0],
		"cpm_strafe_speed": [p.cpm_strafe_speed, 30.0],
		"cpm_air_control": [p.cpm_air_control, 150.0],
		"cpm_double_jump": [p.cpm_double_jump, 100.0],
		"cpm_double_jump_window": [p.cpm_double_jump_window, 0.4],
		# Knockback, falling, teleport (g_combat.c, PM_CrashLand, g_misc.c).
		"knockback_scale": [p.knockback_scale, 1000.0],
		"self_damage default": [p.self_damage, false],
		"auto_bhop default": [p.auto_bhop, true],
		"FALL_MEDIUM_DELTA": [p.FALL_MEDIUM_DELTA, 40.0],
		"FALL_FAR_DELTA": [p.FALL_FAR_DELTA, 60.0],
		"FALL_MEDIUM_DAMAGE": [p.FALL_MEDIUM_DAMAGE, 5.0],
		"FALL_FAR_DAMAGE": [p.FALL_FAR_DAMAGE, 10.0],
		"TELEPORT_SPEED": [p.TELEPORT_SPEED, 400.0],
		"TELEPORT_HOLD": [p.TELEPORT_HOLD, 0.16],
	}
	for id in ["rl", "gl"]:
		var d: Dictionary = WeaponDefs.LIST[WeaponDefs.index_of(id)]
		want[id + " damage/splash/radius/speed"] = [[d.damage, d.splash, d.radius, d.speed],
			[100.0, 100.0, 120.0, 900.0] if id == "rl" else [100.0, 100.0, 150.0, 700.0]]
	var bad: Array[String] = []
	for k in want:
		var got: Variant = want[k][0]
		var exp: Variant = want[k][1]
		var same: bool
		if got is float or exp is float:
			same = is_equal_approx(float(got), float(exp))
		else:
			same = got == exp
		if not same:
			bad.append("%s=%s (baseline %s)" % [k, got, exp])
	check("movement baseline matches docs/MOVEMENT.md (%d values)" % want.size(), bad.is_empty(),
		", ".join(bad) if bad else "ok")
