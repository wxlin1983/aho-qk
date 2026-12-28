extends SceneTree
## Windowed performance measurement; not valid headlessly.
##   godot --disable-vsync -s tests/bench/perf_bench.gd                   Practice levels, from the player's spawn.
##   godot --disable-vsync -s tests/bench/perf_bench.gd -- <map id> ...   Empty deathmatch maps, from every view of
##       tools/map_tour.gd. Then the screen full of sky, and without it: the difference is the most the sky can cost.

const Tour := preload("res://tools/map_tour.gd")

const BenchReport := preload("res://tests/bench/bench_report.gd")

var scenarios: Array = []

func _initialize(): _run.call_deferred()

func measure(label: String, secs := 3.0) -> void:
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	for i in 30: await process_frame
	var frames := 0
	var t0 := Time.get_ticks_usec()
	var proc := 0.0; var phys := 0.0; var gpu := 0.0; var cpu_r := 0.0
	var worst := 0.0
	var intervals: Array = []
	var last := t0
	while Time.get_ticks_usec() - t0 < secs * 1e6:
		await process_frame
		var now := Time.get_ticks_usec()
		intervals.append((now - last) / 1000.0)
		worst = maxf(worst, intervals[-1])
		last = now
		frames += 1
		proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		cpu_r += RenderingServer.viewport_get_measured_render_time_cpu(vp)
	var el := (Time.get_ticks_usec() - t0) / 1e6
	print("%-28s fps %6.1f | frame %5.2f ms (worst %5.1f) | process %5.2f  physics %5.2f  render-cpu %5.2f  gpu %5.2f | draw calls %d" % [
		label, frames / el, el * 1000.0 / frames, worst, proc / frames, phys / frames, cpu_r / frames, gpu / frames,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])

	var result := BenchReport.times(intervals)
	result.merge({"name": label, "settings": BenchReport.settings(), "render_cpu_mean_ms": cpu_r / frames,
		"gpu_mean_ms": gpu / frames, "duration_s": el})
	scenarios.append(result)

func _run():
	if DisplayServer.get_name() == "headless":
		printerr("perf_bench requires a window.")
		quit(2)
		return
	var maps := OS.get_cmdline_user_args()
	for id in maps:
		await _deathmatch(id)
	for scene in ["res://maps/training.tscn", "res://maps/gunrange.tscn"] if maps.is_empty() else []:
		var m = load(scene).instantiate(); root.add_child(m)
		var p = m.get_node("Player")
		for i in 20: await physics_frame
		await measure(scene.get_file() + " (full)")
		root.remove_child(m); m.free()
		for i in 5: await process_frame
	quit(0 if BenchReport.publish("render", scenarios) else 1)

func _deathmatch(id: String) -> void:
	Engine.max_fps = 0
	var m: Node3D = load("res://maps/%s.tscn" % id).instantiate()
	root.add_child(m)
	var cam := Camera3D.new()
	cam.fov = 99.3                     # cg_fov 115 at 16:9, the player's camera.
	m.add_child(cam)
	cam.current = true
	for i in 20: await physics_frame
	for view in Tour.VIEWS[id]:
		cam.look_at_from_position(Tour.VIEWS[id][view][0], Tour.VIEWS[id][view][1])
		await measure("%s %s" % [id, view], 1.5)
	var env: Environment = (m.get_node("WorldEnvironment") as WorldEnvironment).environment
	for child in m.get_children():
		if child is Node3D and child != cam and child.name != "PlanetLightning":
			child.hide()
	cam.look_at_from_position(Vector3.ZERO, env.sky.sky_material.get_shader_parameter("planet_dir"))
	await measure(id + " (only sky)")
	env.background_mode = Environment.BG_COLOR
	await measure(id + " (no sky)")
	root.remove_child(m)
	m.free()
