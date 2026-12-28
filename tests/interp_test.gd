extends SceneTree
## Interpolation tests: smooth non-divisor frame rates, immediate look, and teleport resets.
## Stairs must not shake the view: the drawn eye never moves against the climb and each stair is spread out.
##   godot --headless -s tests/interp_test.gd

var main: Node3D
var p: CharacterBody3D
var fails := 0

func _initialize() -> void:
	main = load("res://maps/arena.tscn").instantiate()
	root.add_child(main)
	p = main.get_node("Player")
	_run.call_deferred()

func check(name: String, ok: bool, detail: String) -> void:
	print("%s  %s  (%s)" % ["PASS" if ok else "FAIL", name, detail])
	if not ok: fails += 1

func cam_pos() -> Vector3:
	return p.camera.get_global_transform_interpolated().origin

## Run straight at a given render rate and return visual-speed coefficient of variation.
func run_at(fps: int) -> float:
	Engine.max_fps = fps
	p.global_position = Vector3(-60, 0.1, 60)
	p.velocity = Vector3.ZERO
	p.head.rotation.y = 0.0
	p.reset_physics_interpolation()
	Input.action_press("move_forward")
	for i in 60:
		await process_frame
	var speeds := []
	var last := cam_pos()
	var t0 := Time.get_ticks_usec()
	for i in 90:
		await process_frame
		var now := Time.get_ticks_usec()
		var c := cam_pos()
		speeds.append(c.distance_to(last) / ((now - t0) / 1e6))
		last = c
		t0 = now
	Input.action_release("move_forward")
	var mean := 0.0
	for s in speeds: mean += s
	mean /= speeds.size()
	var v := 0.0
	for s in speeds: v += (s - mean) * (s - mean)
	return sqrt(v / speeds.size()) / maxf(mean, 1e-6)

func _run() -> void:
	for i in 30:
		await process_frame
	print("physics_interpolation=", ProjectSettings.get_setting("physics/common/physics_interpolation"))
	var cv90: float = await run_at(90)
	var cv60: float = await run_at(60)
	check("Smooth visible movement at 90 fps", cv90 < 0.12, "speed variation %.0f%%" % (cv90 * 100.0))
	check("Smooth visible movement at 60 fps", cv60 < 0.12, "speed variation %.0f%%" % (cv60 * 100.0))

	# Head is immediate, body interpolated, remote players/map objects not interpolated.
	# Headless mode cannot inspect rendered interpolation, so check configuration here.
	var ON := Node.PHYSICS_INTERPOLATION_MODE_ON
	var OFF := Node.PHYSICS_INTERPOLATION_MODE_OFF
	var item: Node = main.get_node("Items").get_child(0)
	check("Interpolation: body on, Head/items/map off",
			p.is_physics_interpolated() and not p.head.is_physics_interpolated()
			and not p.camera.is_physics_interpolated() and not item.is_physics_interpolated()
			and not main.is_physics_interpolated(),
			"body %s head %s camera %s item %s" % [p.is_physics_interpolated(), p.head.is_physics_interpolated(),
			p.camera.is_physics_interpolated(), item.is_physics_interpolated()])

	# Respawns must appear at the new position immediately without sliding.
	Input.action_press("move_forward")
	for i in 20:
		await process_frame
	Input.action_release("move_forward")
	var before := p.global_position
	p.respawn()
	await process_frame
	var d := cam_pos().distance_to(p.camera.global_position)
	check("Respawn resets interpolation", d < 0.2 and before.distance_to(p.global_position) > 3.0,
			"visual position error %.2f m (teleport %.0f m)" % [d, before.distance_to(p.global_position)])

	await _stairs()

	Engine.max_fps = 0
	print("ALL PASS (0 failed)" if fails == 0 else "FAILURES (%d failed)" % fails)
	quit(1 if fails else 0)


## Reads the eye after every script has run for the frame, just before drawing.
class EyeRecorder extends Node:
	var player: CharacterBody3D
	var heights: Array[float] = []

	func _process(_delta: float) -> void:
		var body: Transform3D = player.get_global_transform_interpolated()
		heights.append((body * player.head.transform * player.camera.transform).origin.y)


## Run up and down a built staircase (8 stairs of 37.5 cm, as on the maps) at several frame rates.
func _stairs() -> void:
	var at := Vector3(-60, 0, 20)
	for i in 8:
		var stair := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(4, 0.375 * (i + 1), 1.0 if i < 7 else 12.0)
		shape.shape = box
		stair.add_child(shape)
		main.add_child(stair)
		stair.global_position = at + Vector3(0, box.size.y * 0.5, -i if i < 7 else -12.5)
	for fps in [60, 90, 144]:
		Engine.max_fps = fps
		for up in [true, false]:
			p.global_position = at + (Vector3(0, 0.05, 5) if up else Vector3(0, 3.05, -11))
			p.velocity = Vector3.ZERO
			p.head.rotation.y = 0.0 if up else PI
			p.reset_physics_interpolation()
			for i in 10:
				await physics_frame
			var start: float = p.global_position.y
			var rec := EyeRecorder.new()
			rec.player = p
			rec.process_priority = 1000
			root.add_child(rec)
			Input.action_press("move_forward")
			await create_timer(1.5).timeout
			Input.action_release("move_forward")
			rec.queue_free()
			var back := 0.0
			var step := 0.0
			for i in range(1, rec.heights.size()):
				var d: float = (rec.heights[i] - rec.heights[i - 1]) * (1.0 if up else -1.0)
				back = maxf(back, -d)
				step = maxf(step, d)
			var climbed := absf(p.global_position.y - start)
			check("Smooth view %s stairs at %d fps" % ["up" if up else "down", fps], climbed > 2.5 and back < 0.06 and step < 0.16,
					"height=%.1f m against=%.1f cm largest=%.1f cm" % [climbed, back * 100.0, step * 100.0])
