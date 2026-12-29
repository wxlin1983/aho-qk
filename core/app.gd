extends Node
## App autoload records startup and scene changes and monitors frame hitches.
##
## Log frames above HITCH_MS and HITCH_RATIO times the moving average, at most once per second.
##   Include the previous event to help correlate hitches with gameplay.
##   Summarize every minute; headless servers and tests do not monitor rendering.

signal interface_changed

const HITCH_MS := 25.0
const HITCH_RATIO := 2.5
const SETTLE_TIME := 3.0          # Allow scene loading to settle before measuring.
const SUMMARY_EVERY := 60.0

var _avg := 8.3                   # Moving average frame time in ms.
var _settle := SETTLE_TIME
var _last_hitch_log := -10.0
var _scene := ""
var _frames := 0
var _sum_ms := 0.0
var _hitches := 0
var _worst := 0.0
var _summary_timer := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000           # Measure after other nodes process.
	# Interface code translates explicitly with Lang; names and map signs must never be translated by accident.
	get_tree().root.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	Log.info("app", "Startup: godot=%s os=%s display=%s screen=%s args=%s" % [Engine.get_version_info().string,
			OS.get_name(), DisplayServer.get_name(), _screen_text(), " ".join(OS.get_cmdline_user_args())])
	if Log.file_path() != "":
		Log.info("app", "Log file: path=%s" % Log.file_path())
	Settings.load_all()
	Settings.apply_interface()
	Lang.apply(Settings.language)
	add_child(preload("res://ui/pad_nav.gd").new())
	if DisplayServer.get_name() == "headless":
		set_process(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		if _frames > 0:
			_write_summary()


func _screen_text() -> String:
	if DisplayServer.get_name() == "headless":
		return "none"
	var s := DisplayServer.screen_get_size()
	return "%dx%d @ %.2f Hz" % [s.x, s.y, DisplayServer.screen_get_refresh_rate()]


func _process(delta: float) -> void:
	var scene := get_tree().current_scene
	var scene_name := scene.scene_file_path.get_file() if scene and scene.scene_file_path != "" \
			else (str(scene.name) if scene else "")
	if scene_name != _scene:
		_scene = scene_name
		_settle = SETTLE_TIME
		Log.info("app", "Scene changed: scene=%s" % scene_name)
	var ms := delta * 1000.0
	if _settle > 0.0:
		_settle -= delta
		_avg = ms if _settle > SETTLE_TIME - 0.1 else lerpf(_avg, ms, 0.05)
		return
	_frames += 1
	_sum_ms += ms
	if ms > HITCH_MS and ms > _avg * HITCH_RATIO:
		_hitches += 1
		_worst = maxf(_worst, ms)
		var now := Time.get_ticks_msec() / 1000.0
		if now - _last_hitch_log >= 1.0:
			_last_hitch_log = now
			Log.info("perf", "Frame hitch: duration_ms=%.1f average_ms=%.1f previous_event=%s" % [ms, _avg, Log.last_line])
	else:
		_avg = lerpf(_avg, ms, 0.02)    # Exclude hitch frames from the moving average.
	_summary_timer += delta
	if _summary_timer >= SUMMARY_EVERY:
		_write_summary()


func _write_summary() -> void:
	Log.info("perf", "Frame summary: scene=%s frames=%d average_ms=%.2f hitches=%d%s" % [_scene, _frames, _sum_ms / maxf(_frames, 1),
			_hitches, " worst_hitch_ms=%.1f" % _worst if _hitches > 0 else ""])
	_summary_timer = 0.0
	_frames = 0
	_sum_ms = 0.0
	_hitches = 0
	_worst = 0.0
