class_name Log
## Shared console and file logger for diagnosing gameplay sessions.
##
## Usage:
##   Log.info("net", "Player joined: name=%s" % name)
##   Log.debug("bot", "Goal changed: goal=%s" % goal) # Enable with --log-level debug.
##   Log.warn("item", "Pickup rejected")
##   Log.error("net", "Server creation failed")
##
## Line format: 12:34:56.789 I net    Player joined: name=Alice
##   Put D/I/W/E after the timestamp so tests do not mistake logs for engine ERROR messages.
##
## Files: user://logs/aho-qk_<date>_<time>_<role>_<pid>.log,
##   retaining the newest KEEP_FILES entries.
##
## Command-line options after --:
##   --log-level debug|info|warn|error selects the minimum level (default info).
##   --no-log-file disables file output, useful for tests.
## AHOQK_LOG_LEVEL also selects the minimum level.

enum Level { DEBUG, INFO, WARN, ERROR }

const DIR := "user://logs"
const KEEP_FILES := 10
const _TAGS := ["D", "I", "W", "E"]

static var level := Level.INFO
static var _file: FileAccess
static var _inited := false
static var _write_file := true
## Test hook: retain records regardless of output level.
static var history: Array[String] = []
static var keep_history := false
## Previous non-performance event, included in hitch diagnostics.
static var last_line := ""


## Detailed diagnostics, hidden unless --log-level debug is selected.
static func debug(category: String, text: String) -> void:
	_write(Level.DEBUG, category, text)


## Lifecycle events such as joins, kills, and match transitions.
static func info(category: String, text: String) -> void:
	_write(Level.INFO, category, text)


## Recoverable failures such as connection or settings errors.
static func warn(category: String, text: String) -> void:
	_write(Level.WARN, category, text)


## Unrecoverable operation failures or invalid data.
static func error(category: String, text: String) -> void:
	_write(Level.ERROR, category, text)


## Check the threshold before constructing an expensive diagnostic message.
static func enabled(lv: Level) -> bool:
	_init_once()
	return lv >= level


## Absolute output path, or an empty string when file output is unavailable.
static func file_path() -> String:
	_init_once()
	return _file.get_path_absolute() if _file else ""


## Parse a level name or alias; return -1 for unrecognized values.
static func parse_level(s: String) -> int:
	match s.to_lower():
		"debug", "d":
			return Level.DEBUG
		"info", "i":
			return Level.INFO
		"warn", "warning", "w":
			return Level.WARN
		"error", "e":
			return Level.ERROR
	return -1


## Write a console/file record if it meets the threshold;
## always update test history and the previous-event context.
static func _write(lv: Level, category: String, text: String) -> void:
	_init_once()
	# Escape caller-controlled fields consistently in console, file, and diagnostic context.
	category = _single_line(category)
	text = _single_line(text)
	if keep_history:
		history.append("%s %s %s" % [_TAGS[lv], category, text])
	if category != "perf":
		last_line = "%s %s" % [category, text]
	if lv < level:
		return
	var timestamp := _format_timestamp(Time.get_unix_time_from_system(), int(Time.get_time_zone_from_system().bias))
	var line := "%s %s %-6s %s" % [timestamp, _TAGS[lv], category, text]
	print(line)
	if _file:
		_file.store_line(line)
		_file.flush()                  # Flush so crash reports include the latest event.
		var err := _file.get_error()
		if err != OK:
			var path := _file.get_path_absolute()
			_file.close()
			_file = null
			warn("log", "File output disabled after write failure: path=%s error=%s" % [path, error_string(err)])


## Preserve one physical line per record, including text supplied by remote peers.
static func _single_line(text: String) -> String:
	return text.replace("\\", "\\\\").replace("\r", "\\r").replace("\n", "\\n").replace("\t", "\\t").replace("\u001b", "\\e")


## Derive seconds and milliseconds from one wall-clock sample, avoiding mixed-clock rollovers.
static func _format_timestamp(unix_time: float, bias_minutes: int) -> String:
	var seconds := int(floor(unix_time))
	var t := Time.get_datetime_dict_from_unix_time(seconds + bias_minutes * 60)
	var milliseconds := int((unix_time - float(seconds)) * 1000.0)
	return "%02d:%02d:%02d.%03d" % [t.hour, t.minute, t.second, milliseconds]


## Initialize options, file output, and retention once.
static func _init_once() -> void:
	if _inited:
		return
	_inited = true
	var args := OS.get_cmdline_user_args()
	var want := OS.get_environment("AHOQK_LOG_LEVEL")
	var i := args.find("--log-level")
	if i >= 0 and i + 1 < args.size():
		want = args[i + 1]
	var requested_level := parse_level(want)
	if requested_level >= 0:
		level = requested_level as Level
	elif not want.is_empty():
		warn("log", "Unknown log level; using info: value=%s" % want)
	_write_file = not args.has("--no-log-file") and OS.get_environment("AHOQK_NO_LOG_FILE") != "1"
	if _write_file:
		_open_file(args)


## Include timestamp, role, and PID in filenames to distinguish concurrent processes.
static func _open_file(args: PackedStringArray, directory := DIR) -> void:
	if FileAccess.file_exists(directory):
		warn("log", "Cannot create log directory; using console only: path=%s error=Path is a file" % directory)
		return
	var err := DirAccess.make_dir_recursive_absolute(directory)
	if err != OK:
		warn("log", "Cannot create log directory; using console only: path=%s error=%s" % [directory, error_string(err)])
		return
	var role := "server" if args.has("--server") else ("headless" if DisplayServer.get_name() == "headless" else "game")
	var stamp := Time.get_datetime_string_from_system().replace(":", "").replace("-", "").replace("T", "_")
	var path := "%s/aho-qk_%s_%s_%d.log" % [directory, stamp, role, OS.get_process_id()]
	_file = FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		warn("log", "Cannot open log file; using console only: path=%s error=%s" % [path, error_string(FileAccess.get_open_error())])
		return
	_file.store_line("# aho qk godot=%s os=%s role=%s pid=%d args=%s" % [Engine.get_version_info().string,
			OS.get_name(), role, OS.get_process_id(), _single_line(" ".join(args))])
	_file.flush()
	_prune()


## Retain the newest KEEP_FILES logs using their sortable timestamp filenames.
static func _prune() -> void:
	var files := Array(DirAccess.get_files_at(DIR)).filter(func(f): return f.begins_with("aho-qk_") and f.ends_with(".log"))
	files.sort()
	var active := _file.get_path_absolute().get_file() if _file else ""
	while files.size() > KEEP_FILES:
		var oldest: String = files.pop_front()
		if oldest == active:
			files.append(oldest)
			continue
		var err := DirAccess.remove_absolute("%s/%s" % [DIR, oldest])
		if err != OK:
			warn("log", "Cannot remove old log: file=%s error=%s" % [oldest, error_string(err)])
