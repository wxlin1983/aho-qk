extends SceneTree
## Combat effects (weapons/fx.gd): they clean up after themselves, marks stay on walls, and characters have a shadow.
##   godot --headless --fixed-fps 120 -s tests/fx_test.gd

const Marks := preload("res://weapons/fx_marks.gd")
const GroundShadow := preload("res://characters/ground_shadow.gd")
const TargetDummy := preload("res://player/target_dummy.gd")
const ORANGE := Color(1.0, 0.45, 0.2)
var fails := 0
var world: Node3D


func _initialize() -> void:
	_run.call_deferred()


func check(label: String, ok: bool, detail := "") -> void:
	print("%s  %s  (%s)" % ["PASS" if ok else "FAIL", label, detail])
	if not ok:
		fails += 1


func seconds(t: float) -> void:
	for i in int(t * 120.0):
		await physics_frame


func _marks() -> int:
	var node: Node = get_first_node_in_group(Marks.GROUP)
	return node.count() if node else 0


func _run() -> void:
	world = Node3D.new()
	root.add_child(world)
	current_scene = world
	var floor_box := StaticBody3D.new()                    # Top at y = 0, edges at 5 m.
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(10, 1, 10)
	floor_box.add_child(shape)
	floor_box.position.y = -0.5
	world.add_child(floor_box)
	var dummy: Node3D = TargetDummy.new()
	world.add_child(dummy)
	dummy.position = Vector3(3, 0, 0)
	await seconds(0.1)
	await _effects(dummy)
	_line()
	await _lifetime()
	_shadow(dummy)
	print("ALL PASS" if fails == 0 else "FAILURES (%d failed)" % fails)
	quit(1 if fails else 0)


func _effects(dummy: Node3D) -> void:
	var before := world.get_child_count()
	Fx.explosion(world, Vector3(0, 0.03, 0), 3.75, ORANGE)
	check("A rocket scorches the floor", _marks() == 1, "marks=%d" % _marks())
	Fx.explosion(world, Vector3(0, 3, 0), 3.75, ORANGE)
	check("An explosion in the air leaves no mark", _marks() == 1, "marks=%d" % _marks())
	Fx.explosion(world, Vector3(4.98, 0.03, 0), 3.75, ORANGE)
	check("No scorch mark hangs over an edge", _marks() == 1, "marks=%d" % _marks())
	Fx.impact(world, Vector3(1, 0, 1), ORANGE, 0.06, Vector3(1, 2, 2))
	check("A bullet leaves a hole in the floor", _marks() == 2, "marks=%d" % _marks())
	var eye := Vector3(0, 1, 0)
	var hit := Damage.trace(world.get_world_3d(), eye, eye + Vector3(9, 0, 0))
	Fx.impact(world, hit.position, ORANGE, 0.06, eye)
	check("A bullet leaves no hole in a target", hit.collider == dummy and _marks() == 2, "marks=%d" % _marks())
	Fx.trail(world, eye, Vector3(-4, 1, 3), ORANGE, 0.6)
	Fx.muzzle_flash(world, eye, ORANGE, 0.1)
	await seconds(0.75)
	# Only the node with the marks remains.
	check("Effects are gone within 0.75 s", world.get_child_count() == before + 1,
			"left=%d" % (world.get_child_count() - before - 1))


## A beam runs from the gun to its target, whatever its direction.
func _line() -> void:
	for to: Vector3 in [Vector3(4, 1, -3), Vector3(0, 6, 0), Vector3(0, -5, 0)]:
		var line := Fx.make_line(world, ORANGE)
		Fx.set_line(line, Vector3(0, 1, 0), to)
		var end: Vector3 = (line.get_node("Mesh") as Node3D).global_transform * Vector3(0, 0, -1)
		check("A beam ends at %s" % to, end.distance_to(to) < 0.01 and line.global_position.distance_to(Vector3(0, 1, 0)) < 0.01, "%s" % end)
		line.free()


func _lifetime() -> void:
	for i in Marks.COUNT + 20:
		Fx.impact(world, Vector3(randf_range(-4, 2), 0, randf_range(-4, 4)), ORANGE, 0.06, Vector3(0, 2, 0))
	check("The number of marks is limited", _marks() == Marks.COUNT, "marks=%d" % _marks())
	await seconds(Marks.HOLD + Marks.FADE + 0.2)
	check("Marks disappear", _marks() == 0, "marks=%d" % _marks())
	Fx.impact(world, Vector3(1, 0, 1), ORANGE, 0.06, Vector3(1, 2, 2))
	check("New marks appear after that", _marks() == 1, "marks=%d" % _marks())


func _shadow(dummy: Node3D) -> void:
	var shadow := GroundShadow.new()
	world.add_child(shadow)
	shadow.follow(Vector3(0, 2, 0), [])
	check("The shadow lies on the floor below", shadow.visible and absf(shadow.global_position.y) < 0.05,
			"at %s" % shadow.global_position)
	shadow.follow(dummy.global_position + Vector3.UP * 2.0, [])
	check("The shadow passes through other people", shadow.visible and absf(shadow.global_position.y) < 0.05,
			"at %s" % shadow.global_position)
	shadow.follow(Vector3(8, 1, 0), [])
	check("No shadow over a void", not shadow.visible)
