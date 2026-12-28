extends SceneTree
## Weapon tests: godot --headless -s tests/weapons_test.gd.

const Dummy := preload("res://player/target_dummy.gd")

var main: Node3D
var p: CharacterBody3D
var w: Node3D
var fails := 0
var dummies: Array = []

func _initialize() -> void:
	main = load("res://maps/arena.tscn").instantiate()
	root.add_child(main)
	p = main.get_node("Player")
	w = p.get_node("Weapons")
	w.require_capture = false
	_run.call_deferred()

func frames(sec: float) -> void:
	for i in int(round(sec * Engine.physics_ticks_per_second)):
		await physics_frame

func check(name: String, ok: bool, detail: String) -> void:
	print("%s  %s  (%s)" % ["PASS" if ok else "FAIL", name, detail])
	if not ok: fails += 1

## Open space near (-50,0,50); yaw zero faces -Z.
func place(pos: Vector3, yaw_deg := 0.0, pitch_deg := 0.0) -> void:
	Input.action_release("fire"); Input.action_release("jump")
	for d in dummies: d.queue_free()
	dummies.clear()
	p.respawn()
	p.global_position = pos
	p.head.rotation = Vector3(0, deg_to_rad(yaw_deg), 0)
	p.camera.rotation = Vector3(deg_to_rad(pitch_deg), 0, 0)
	await frames(0.3)

func dummy(pos: Vector3) -> Node:
	var d := Dummy.new()
	d.max_health = 100000.0
	main.add_child(d)
	d.global_position = pos
	dummies.append(d)
	return d

func equip(id: String) -> void:
	w.current = WeaponDefs.index_of(id)
	w._select_model()
	w._cooldown = 0.0
	w._switching_to = -1

func _run() -> void:
	await frames(0.2)
	var base := Vector3(-50, 0.05, 50)

	# 1. Enabled self-damage: fire at feet, rise, and lose about 50 health.
	await place(base, 0, -89)
	p.self_damage = true
	equip("rl")
	w.fire()
	var top := 0.0
	for i in 240:
		await physics_frame
		top = maxf(top, p.global_position.y)
	check("rocket jump height", top > 3.0, "max y=%.2f m" % top)
	check("self damage halved", p.health > 45.0 and p.health < 55.0, "hp=%.1f" % p.health)

	# 2. Disabled self-damage preserves knockback without health loss.
	await place(base, 0, -89)
	p.self_damage = false
	equip("rl")
	w.fire()
	top = 0.0
	for i in 240:
		await physics_frame
		top = maxf(top, p.global_position.y)
	check("self damage off keeps knockback", top > 3.0 and p.health == 100.0, "max y=%.2f hp=%.0f" % [top, p.health])

	# 3. Direct rockets deal 100 without applying splash again to the direct target.
	await place(base)
	var d1 := dummy(base + Vector3(0, 0, -10))
	equip("rl")
	w.fire()
	await frames(1.0)
	check("rocket direct hit 100", is_equal_approx(d1.total_damage, 100.0), "%.1f" % d1.total_damage)

	# 4. Splash damage falls off with distance; dummy stands 1.5 m from ground impact.
	await place(base, 0, -30)
	var d2 := dummy(base + Vector3(1.5 + 0.5, 0, -2.7))
	equip("rl")
	w.fire()
	await frames(1.0)
	check("rocket splash falls off", d2.total_damage > 10.0 and d2.total_damage < 90.0, "%.1f" % d2.total_damage)

	# 5. Rail penetrates two aligned dummies for 100 each.
	await place(base)
	var r1 := dummy(base + Vector3(0, 0, -6))
	var r2 := dummy(base + Vector3(0, 0, -12))
	equip("rg")
	await frames(0.02)
	w.fire()
	await frames(0.1)
	check("rail pierces", r1.total_damage == 100.0 and r2.total_damage == 100.0,
		"%.0f / %.0f" % [r1.total_damage, r2.total_damage])

	# 6. All eleven close-range shotgun pellets deal 110 total.
	await place(base)
	var s1 := dummy(base + Vector3(0, 0, -2.5))
	equip("sg")
	await frames(0.02)
	w.fire()
	await frames(0.1)
	check("shotgun point blank 110", s1.total_damage == 110.0, "%.0f" % s1.total_damage)

	# 7. Measure firing cadence over one second.
	for spec in [["mg", 7.0, 10], ["lg", 8.0, 20], ["pg", 20.0, 10]]:
		await place(base)
		var t := dummy(base + Vector3(0, 0, -6))
		equip(spec[0])
		await frames(0.02)
		var shots0: int = w.shots_fired
		Input.action_press("fire")
		await frames(1.0)
		Input.action_release("fire")
		var n: int = w.shots_fired - shots0
		check("%s fire rate" % spec[0], n == spec[2] and is_equal_approx(t.total_damage, n * spec[1]),
			"%d shots/s, %.0f dmg" % [n, t.total_damage])

	# 8. Lightning range is 768u = 24 m.
	await place(base)
	var far := dummy(base + Vector3(0, 0, -30))
	equip("lg")
	Input.action_press("fire")
	await frames(0.5)
	Input.action_release("fire")
	check("lightning range", far.total_damage == 0.0, "beyond 30 m: %.0f" % far.total_damage)

	# 9. Gauntlet registers only contact, dealing 50 every 0.4 s.
	await place(base)
	equip("gauntlet")
	var shots0: int = w.shots_fired
	Input.action_press("fire")
	await frames(0.5)
	check("gauntlet whiff doesn't fire", w.shots_fired == shots0, "%d" % (w.shots_fired - shots0))
	var g := dummy(base + Vector3(0, 0, -1.4))
	await frames(1.0)
	Input.action_release("fire")
	check("gauntlet hits", g.total_damage >= 100.0 and g.total_damage <= 150.0, "%.0f" % g.total_damage)

	# 10. Grenades bounce and detonate after a 2.5 s fuse.
	await place(base, 0, 10)
	equip("gl")
	var before := main.get_child_count()
	w.fire()
	await frames(2.3)
	var alive := main.get_child_count() > before
	await frames(0.5)
	var gone := main.get_child_count() <= before + 1   # Explosion visuals may still remain.
	var still_grenade := false
	for c in main.get_children():
		if c.get_script() == preload("res://weapons/projectile.gd"):
			still_grenade = true
	check("grenade fuse 2.5s", alive and not still_grenade, "alive_at_2.3s=%s alive_at_2.8s=%s" % [alive, still_grenade])

	# 11. Weapon switching takes 0.2 s lowering plus 0.25 s raising.
	await place(base)
	var sw := dummy(base + Vector3(0, 0, -6))
	equip("rl")
	w.select(WeaponDefs.index_of("rg"))
	Input.action_press("fire")
	var t_hit := -1.0
	for i in 120:
		await physics_frame
		if sw.total_damage > 0.0 and t_hit < 0.0:
			t_hit = (i + 1) / 120.0
	Input.action_release("fire")
	check("weapon switch 0.45s", t_hit > 0.43 and t_hit < 0.48, "first_shot_at=%.3f s" % t_hit)

	# 12. Ground knockback suppresses friction and preserves more horizontal velocity.
	await place(base)
	p.self_damage = false
	p.take_damage(100.0, p, Vector3(1, 0, 0))   # Self-explosion pushes at 500 ups without health loss when self-damage is disabled.
	await frames(0.1)
	var kept := Vector2(p.velocity.x, p.velocity.z).length() * 32.0
	check("knockback skips friction", kept > 450.0, "after_0.1s=%.0f ups" % kept)

	# 13. Every Blender weapon exists, has a forward muzzle, and uses reasonable dimensions.
	var bad := []
	for d in WeaponDefs.LIST:
		var path: String = preload("res://weapons/weapon_models.gd").MODEL_DIR % d.id
		if not ResourceLoader.exists(path):
			bad.append("%s missing .glb" % d.id)
			continue
		var m: Node3D = w.make_model(d)
		var box: AABB = w.bounds_of(m)
		var mz: Vector3 = w.muzzle_of(m)
		if m.find_child("Muzzle", true, false) == null:
			bad.append("%s missing Muzzle" % d.id)
		elif mz.z > -0.15 or absf(mz.x) > 0.02 or mz.z < box.position.z - 0.03:
			bad.append("%s muzzle=%s" % [d.id, mz])
		if box.size.z < 0.25 or box.size.z > 0.9 or box.size.x > 0.2:
			bad.append("%s size=%s" % [d.id, box.size])
		if d.id == "gauntlet" and m.find_child("Spin", true, false) == null:
			bad.append("gauntlet missing Spin")
		m.free()
	check("weapon models", bad.is_empty(), "eight .glb weapon models" if bad.is_empty() else str(bad))

	# 14. Holding gauntlet fire spins its rotor.
	equip("gauntlet")
	await frames(0.5)
	var spin: Node3D = w.view.models[w.current].find_child("Spin", true, false)
	var spin_before := spin.basis
	Input.action_press("fire")
	await frames(0.3)
	Input.action_release("fire")
	check("gauntlet spins", not spin.basis.is_equal_approx(spin_before), "")

	print("\n%s (%d failed)" % ["ALL PASS" if fails == 0 else "FAILURES", fails])
	quit(1 if fails else 0)
