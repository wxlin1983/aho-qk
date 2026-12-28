extends SceneTree
## Windowed per-frame benchmark simulating hopping, mouse turning, and firing every weapon.
##   godot -s tests/bench/play_bench.gd -- [verbose] [no_weapons] [trainer] [no_hud] [vsync|vsync_adaptive]
## A hitch exceeds 2.5 times the median frame duration.

const BenchReport := preload("res://tests/bench/bench_report.gd")

var log: Array = []      # [frame_ms, physics_steps, event]
var event := ""
var phys_count := 0

func _initialize():
	physics_frame.connect(func(): phys_count += 1)
	_run.call_deferred()

func frame() -> void:
	var t := Time.get_ticks_usec()
	phys_count = 0
	await process_frame
	log.append([(Time.get_ticks_usec() - t) / 1000.0, phys_count, event])
	event = ""

func mouse(dx: float) -> void:
	var ev := InputEventMouseMotion.new()
	ev.relative = Vector2(dx, 0)
	Input.parse_input_event(ev)

func _run():
	if DisplayServer.get_name() == "headless":
		printerr("play_bench requires a window.")
		quit(2)
		return
	var m = load("res://maps/arena.tscn").instantiate(); root.add_child(m)
	var p = m.get_node("Player"); var w = p.get_node("Weapons")
	w.require_capture = false
	var args := OS.get_cmdline_user_args()
	if "trainer" in args: p.strafe_hud.mode = p.strafe_hud.Mode.FULL
	if "no_hud" in args: p.get_node("HUD").visible = false
	print("args: ", args)
	if "vsync_adaptive" in args:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ADAPTIVE)
	if "vsync" in args:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	for i in 60: await frame()
	log.clear()
	# 1. Hop and turn right using simulated mouse events.
	event = "start strafe"
	Input.action_press("move_forward"); Input.action_press("move_right"); Input.action_press("jump")
	for i in 420:
		mouse(4.0)
		await frame()
	Input.action_release("move_right"); Input.action_release("jump")
	# 2. Fire each weapon in turn.
	for k in (0 if "no_weapons" in args else WeaponDefs.LIST.size()):
		event = "select %s" % WeaponDefs.LIST[k].id
		w.select(k)
		for i in 70: await frame()
		event = "fire %s" % WeaponDefs.LIST[k].id
		Input.action_press("fire")
		for i in 80:
			mouse(1.0)
			await frame()
		Input.action_release("fire")
	# Statistics.
	var times: Array = log.map(func(e): return e[0])
	var result := BenchReport.times(times)
	var med: float = result.median_ms
	var steps := {}
	for e in log: steps[e[1]] = steps.get(e[1], 0) + 1
	print("frames %d  median %.2f ms (%.0f fps)  p99 %.2f  max %.2f" % [log.size(), med, 1000.0 / med, result.p99_ms, result.max_ms])
	print("physics steps per frame: ", steps)
	var hitches := log.filter(func(e): return e[0] > med * 2.5).size()
	print("hitches: %d" % hitches)
	var last_ev := ""
	for i in log.size():
		if log[i][2] != "": last_ev = log[i][2]
		if log[i][0] > med * 2.5 and "verbose" in args:
			print("  HITCH %6.1f ms  frame %4d  after '%s'" % [log[i][0], i, last_ev])
	result.merge({"name": "arena", "settings": BenchReport.settings(), "physics_steps_per_frame": steps,
		"hitches": hitches, "options": Array(args)})
	var exit_code := 0 if BenchReport.publish("arena", [result]) else 1
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	root.remove_child(m)
	m.free()
	for i in 5:
		await process_frame
	quit(exit_code)
