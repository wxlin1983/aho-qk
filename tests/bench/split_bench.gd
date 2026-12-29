extends SceneTree
## Windowed match with bots, split-screen or single: how long a frame takes, and where the slowest 1% spend it.
##   godot -s tests/bench/split_bench.gd -- [map id] [secs=30] [bots=6] [skill=3] [seed=71] [single] [windowed] [stress] [pilot]
## pilot: the local players fight, steered by a bot's brain (bench_pilot.gd). Without it they turn on the spot.
## Plays one match and measures it under each frame cap of the settings page. "unlimited" shows the real work;
## the other two show the pacing a player sees, where most of the interval may be waiting for the display.
## Do not pass --disable-vsync: it overrides the caps being compared. Do not pipe the output: log lines then cost
## milliseconds on Windows. The report is also written to art/split_bench/<map>.txt.
##
## Columns, in ms:
##   interval  From this frame to the next, as the player sees it.
##   game      Scripts and physics: from the first physics step to the last _process.
##   phys      The physics steps within game, bots included. After a frame over 8.33 ms the next one may run two.
##   draw      From there until the frame is handed over. Includes waiting for the GPU or the display.
##   rcpu/gpu  Render times that the engine measured for every view. The GPU finishes later, so its number
##             belongs to a frame shortly before; compare averages, not single frames.
##   other     The rest: input, audio, and the sleep of the frame cap.

const BenchReport := preload("res://tests/bench/bench_report.gd")
const BenchPilot := preload("res://tests/bench/bench_pilot.gd")

const PadInput := preload("res://core/pad_input.gd")
const OUT := "res://art/split_bench/"
const PORT := 27978
const TARGET_MS := 1000.0 / 120.0
const WARMUP := 8.0             # Bots spread out and first-use shaders compile.
const SETTLE := 2.0             # After changing the cap.
const TURN_SPEED := 0.8         # rad/s: idle local players look around so that both views cover the map.
const COLUMNS: Array[String] = ["interval", "game", "phys", "draw", "rcpu", "gpu", "other"]


## Runs after every other _process to close the "game" part of the frame.
class LastNode extends Node:
	var done: Callable

	func _process(delta: float) -> void:
		done.call(delta)


var _game: Node
var _views: Array[RID] = []
var _pilots: Array[Node] = []
var _rows: Array[Dictionary] = []
var _recording := false
var _begin := 0                 # Ticks at the first callback of the current frame.
var _process_begin := 0         # Ticks when the physics steps of this frame are over.
var _game_end := 0
var _steps := 0
var _log_before := ""
var _scenarios: Array = []
var _report: PackedStringArray = []


func _initialize() -> void:
	physics_frame.connect(_on_physics_frame)
	process_frame.connect(_on_process_start)
	RenderingServer.frame_post_draw.connect(_on_drawn)
	_run.call_deferred()


func _on_process_start() -> void:
	_mark_begin()
	_process_begin = Time.get_ticks_usec()


func _on_physics_frame() -> void:
	_mark_begin()
	_steps += 1


## The first callback of a frame closes the previous one: its interval is known only now.
func _mark_begin() -> void:
	if _begin != 0:
		return
	_begin = Time.get_ticks_usec()
	if _recording and not _rows.is_empty() and not _rows[-1].has("interval"):
		var row := _rows[-1]
		row.interval = (_begin - int(row.begin)) / 1000.0
		row.other = maxf(row.interval - row.game - row.draw, 0.0)
	_log_before = Log.last_line


func _on_last_process(delta: float) -> void:
	_game_end = Time.get_ticks_usec()
	for p in [_game.get_local_player(), _game.player_node(_game.GUEST_ID)] if _pilots.is_empty() else []:
		if p:
			p.head.rotation.y += TURN_SPEED * delta


func _on_drawn() -> void:
	if _recording and _begin != 0 and _game_end >= _begin:
		var rcpu := RenderingServer.get_frame_setup_time_cpu()
		var gpu := 0.0
		for v in _views:
			rcpu += RenderingServer.viewport_get_measured_render_time_cpu(v)
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(v)
		_rows.append({
			"begin": _begin,
			"game": (_game_end - _begin) / 1000.0,
			"phys": (_process_begin - _begin) / 1000.0,
			"draw": (Time.get_ticks_usec() - _game_end) / 1000.0,
			"rcpu": rcpu,
			"gpu": gpu,
			"steps": _steps,
			"calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			"event": Log.last_line if Log.last_line != _log_before else "",
		})
	_begin = 0
	_steps = 0


func _say(line: String) -> void:
	print(line)
	_report.append(line)


## Use wall time so a slow machine still measures the same duration.
func _wait_seconds(seconds: float) -> void:
	var deadline := Time.get_ticks_usec() + int(seconds * 1e6)
	while Time.get_ticks_usec() < deadline:
		await process_frame


func _run() -> void:
	var map_id := "dock2"
	var opts := {"secs": 30.0, "bots": 6.0, "skill": 3.0, "seed": 71.0}
	var windowed := false
	var stress := false
	var split := true
	var pilot := false
	for a in OS.get_cmdline_user_args():
		if a == "windowed":
			windowed = true
		elif a == "single":
			split = false
		elif a == "stress":
			stress = true
		elif a == "pilot":
			pilot = true
		elif "=" in a and opts.has(a.get_slice("=", 0)):
			opts[a.get_slice("=", 0)] = float(a.get_slice("=", 1))
		elif "=" in a:
			printerr("Unknown option: ", a)
			quit(2)
			return
		else:
			map_id = a
	var bot_count := int(opts.bots)
	var humans := 2 if split else 1
	stress = stress and bot_count > 8 - humans
	if bot_count < 0 or (bot_count > 8 - humans and (not stress or bot_count not in [12, 16])):
		printerr("Use up to 8 players for a normal match, or stress with 12 or 16 bots.")
		quit(2)
		return
	if DisplayServer.get_name() == "headless":
		printerr("split_bench needs a window; headless frames draw nothing.")
		quit(2)
		return
	seed(int(opts.seed))
	_game = load("res://game.tscn").instantiate()
	root.add_child(_game)
	current_scene = _game
	if stress and not _prepare_stress(map_id, humans + bot_count):
		quit(1)
		return
	var err: Error = _game.host(PORT, true, "P1", {"map": map_id, "fraglimit": 0, "timelimit": 0,
			"bots": 0 if stress else bot_count, "botskill": int(opts.skill), "split": split, "guest_name": "P2",
			"pads": [PadInput.NONE, PadInput.NONE]})
	if err != OK:
		printerr("Host failed: map=%s error=%s" % [map_id, error_string(err)])
		quit(1)
		return
	if stress and not await _fill_stress(bot_count, int(opts.skill), humans):
		quit(1)
		return
	Settings.fullscreen = not windowed          # In memory only; nothing here saves the settings.
	Settings.apply_display()
	if pilot:
		for p: CharacterBody3D in ([_game.get_local_player(), _game.player_node(_game.GUEST_ID)] if split else [_game.get_local_player()]):
			_pilots.append(BenchPilot.new(p, int(opts.skill)))
			root.add_child(_pilots[-1])
	var last := LastNode.new()
	last.done = _on_last_process
	last.process_priority = 1000000
	root.add_child(last)
	await _wait_seconds(30.0 if stress else WARMUP)
	if split:
		for v in _game.find_children("View*", "SubViewport", true, false):
			_views.append(v.get_viewport_rid())
	else:
		_views.append(root.get_viewport_rid())
	for v in _views:
		RenderingServer.viewport_set_measure_render_time(v, true)
	if _views.size() != humans:
		printerr("Expected %d views, found %d" % [humans, _views.size()])
		quit(1)
		return
	_say("split_bench map=%s view=%s bots=%d skill=%d secs=%d window=%s screen=%.2f Hz gpu=%s" % [map_id, "split" if split else "single", opts.bots, opts.skill,
			opts.secs, root.size, DisplayServer.screen_get_refresh_rate(), RenderingServer.get_video_adapter_name()])
	if "--disable-vsync" in OS.get_cmdline_args():
		_say("WARNING: --disable-vsync is set; cap_120 and vsync were not tested as a player sees them.")
	for mode: Array in [["unlimited", Settings.FpsMode.UNLIMITED], ["cap_120", Settings.FpsMode.CAP_120],
			["vsync", Settings.FpsMode.VSYNC]]:
		Settings.fps_mode = mode[1]
		Settings.apply_display()
		await _wait_seconds(SETTLE)
		_rows.clear()
		var before := _combat()
		_recording = true
		await _wait_seconds(opts.secs)
		_recording = false
		var combat := _combat()
		for key: String in combat:
			combat[key] -= before[key]
		_summarize(mode[0])
		if not _scenarios.is_empty() and _scenarios[-1].name == mode[0]:
			_scenarios[-1].merge({"map": map_id, "bots": _game.bots.count(),
				"roster": _game.roster.size(), "bodies": _game.players.get_child_count(),
				"spawn_points": _game._spawn_points.size(), "spawn_limit": _game.spawner.spawn_limit,
				"view": "split" if split else "single", "stress": stress, "skill": int(opts.skill), "seed": int(opts.seed), "configured_seconds": opts.secs, "pilot": pilot, "combat": combat})
			if pilot:
				_say("local players: %d shots, %d frags, %d deaths" % [combat.shots, combat.frags, combat.deaths])
	var result_path := OS.get_environment("AHOQK_BENCH_RESULT")
	var path := OUT + map_id + ".txt" if result_path.is_empty() else result_path.get_basename() + ".txt"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		printerr("Cannot write %s: %s" % [path, error_string(FileAccess.get_open_error())])
		quit(1)
		return
	f.store_string("\n".join(_report) + "\n")
	f.close()
	print("Report: ", ProjectSettings.globalize_path(path))
	var exit_code := 0 if BenchReport.publish("split", _scenarios) else 1
	last.free()
	for p in _pilots:                         # Their brains go with the players.
		p.free()
	root.remove_child(_game)
	_game.free()
	for i in 5:
		await process_frame
	quit(exit_code)


## What the piloted players have done so far.
func _combat() -> Dictionary:
	var sum := {"shots": 0, "frags": 0, "deaths": 0}
	for pilot in _pilots:
		var entry: Dictionary = _game.roster[_game.id_of(pilot.player)]
		sum.shots += pilot.shots
		sum.frags += entry.frags
		sum.deaths += entry.deaths
	return sum


## Load the verified markers into this benchmark instance before any player is created.
func _prepare_stress(map_id: String, bodies: int) -> bool:
	var data = JSON.parse_string(FileAccess.get_file_as_string(
		"res://docs/benchmarks/laptop-spawn-validation.json"))
	if not data is Dictionary or not data.spawn_points_world_m_yaw_rad.has(map_id):
		printerr("No verified stress spawn points for ", map_id)
		return false
	if not _game._load_map(map_id):
		return false
	var group: Node3D = _game.map.get_node("SpawnPoints")
	for entry in data.spawn_points_world_m_yaw_rad[map_id]:
		var mark := Marker3D.new()
		group.add_child(mark)
		mark.global_position = Vector3(entry.position[0], entry.position[1], entry.position[2])
		mark.global_rotation.y = entry.yaw
		_game._spawn_points.append(mark)
	if _game._spawn_points.size() < 20:
		printerr("Stress benchmark requires 20 spawn points.")
		return false
	_game.spawner.spawn_limit = bodies
	return true


## Join in cohorts and sample only after all bots have cleared their initial spawn.
func _fill_stress(count: int, skill: int, humans: int) -> bool:
	for start in range(0, count, 4):
		var pending := {}
		for i in mini(4, count - start):
			var id: int = _game.bots.add_bot(skill)
			var body: Node3D = _game.player_node(id)
			if body == null:
				printerr("Missing stress bot body: ", id)
				return false
			pending[id] = body.global_position
		var limit := Time.get_ticks_msec() + 15000
		while not pending.is_empty() and Time.get_ticks_msec() < limit:
			await physics_frame
			for id in pending.keys():
				var bot: Node3D = _game.player_node(id)
				if bot != null and not bot.dead and bot.global_position.distance_to(pending[id]) >= 2.0:
					pending.erase(id)
		if not pending.is_empty():
			printerr("Stress spawn congestion: ", pending.keys())
			return false
	return _game.bots.count() == count and _game.roster.size() == count + humans \
		and _game.players.get_child_count() == count + humans


func _summarize(label: String) -> void:
	var rows := _rows.filter(func(r: Dictionary) -> bool: return r.has("interval"))
	if rows.size() < 100:
		_say("\n[%s] only %d frames: too few for a slowest 1%%" % [label, rows.size()])
		if rows.is_empty():
			return
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.interval < b.interval)

	var result := BenchReport.times(rows.map(func(r: Dictionary) -> float: return r.interval))
	var averages := {}
	var breakdown := {}
	for key in COLUMNS:
		averages[key] = _mean(rows, key)
		breakdown[key] = BenchReport.times(rows.map(func(row: Dictionary) -> float: return row[key]))
	result.merge({"name": label, "settings": BenchReport.settings(),
		"mean_breakdown_ms": averages, "breakdown_ms": breakdown})
	_scenarios.append(result)
	var n := rows.size()
	var slow := rows.slice(mini(int(n * 0.99), n - 1))
	var over := rows.filter(func(r: Dictionary) -> bool: return r.interval > TARGET_MS + 0.1).size()
	_say("\n[%s] vsync_mode=%d max_fps=%d" % [label, DisplayServer.window_get_vsync_mode(), Engine.max_fps])
	_say("frames %d  fps %.1f  interval median %.2f  p99 %.2f  max %.2f ms  over 8.4 ms: %.1f%%" % [n,
			1000.0 / result.mean_ms, result.median_ms, result.p99_ms, result.max_ms, 100.0 * over / n])
	_say("%-14s%s  steps  draw calls" % ["mean ms", "".join(COLUMNS.map(func(c: String) -> String: return c.lpad(9)))])
	for part: Array in [["all", rows], ["slowest 1%", slow]]:
		_say("%-14s%s  %5.2f  %6.0f" % [part[0], "".join(COLUMNS.map(func(c: String) -> String:
				return "%9.2f" % _mean(part[1], c))), _mean(part[1], "steps"), _mean(part[1], "calls")])
	_say("slowest frames:")
	for i in mini(10, n):
		var r: Dictionary = rows[n - 1 - i]
		_say("  %s  steps %d  %s" % ["".join(COLUMNS.map(func(c: String) -> String: return "%s %.2f  " % [c, r[c]])),
				r.steps, r.event if r.event != "" else "-"])


func _mean(rows: Array, key: String) -> float:
	var sum := 0.0
	for r: Dictionary in rows:
		sum += r[key]
	return sum / maxi(rows.size(), 1)
