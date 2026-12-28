extends SceneTree
## Logger tests: levels, file output, format, retention, and diagnostics.
##   bash tests/run_all.sh log

var fails := 0

func _initialize() -> void:
	if "--probe" in OS.get_cmdline_user_args():
		_probe.call_deferred()
	else:
		_run.call_deferred()


## Exercise initialization options in a fresh process, including App's first log call.
func _probe() -> void:
	Log.debug("probe", "Probe debug")
	Log.info("probe", "Probe info")
	Log.warn("probe", "Probe warning")
	Log.error("probe", "Probe error")
	print("PROBE_FILE_DISABLED %s" % Log.file_path().is_empty())
	quit()

func check(name: String, ok: bool, detail: String) -> void:
	print("%s  %s  (%s)" % ["PASS" if ok else "FAIL", name, detail])
	if not ok: fails += 1

func _run() -> void:
	var path := Log.file_path()
	check("Log file exists", path != "" and FileAccess.file_exists(path), path)

	Log.keep_history = true
	Log.level = Log.Level.INFO
	Log.debug("test", "Hidden debug message")
	Log.info("test", "Info message")
	Log.warn("test", "Warning message")
	Log.error("test", "Error message")
	var text := FileAccess.get_file_as_string(path)
	check("Info and higher levels reach file", text.contains("Info message") and text.contains("Warning message") and text.contains("Error message"), "")
	check("Debug output filtered by default", not text.contains("Hidden debug message"), "")
	check("History records every level", Log.history.size() == 4 and Log.history[0].begins_with("D test"), str(Log.history))

	# Timestamp precedes severity/category so engine-error scans do not mistake normal logs for ERROR lines.
	var lines := Array(text.split("\n")).filter(func(l): return l.contains("Error message"))
	var rx := RegEx.create_from_string("^\\d\\d:\\d\\d:\\d\\d\\.\\d{3} E test   Error message$")
	check("Single-line record format", lines.size() == 1 and rx.search(lines[0]) != null, lines[0] if lines.size() > 0 else "")

	Log.level = Log.Level.DEBUG
	Log.debug("test", "Visible debug message")
	check("Debug enabled after changing threshold", FileAccess.get_file_as_string(path).contains("Visible debug message"), "")
	Log.level = Log.Level.INFO
	check("parse_level", Log.parse_level("debug") == Log.Level.DEBUG and Log.parse_level("WARN") == Log.Level.WARN
			and Log.parse_level("xx") == -1, "")
	check("last_line remembers the latest event", Log.last_line == "test Visible debug message", Log.last_line)
	check("header records process context", text.contains("role=headless") and text.contains("pid=%d" % OS.get_process_id()), "")
	check("timestamp uses wall-clock fractions and local timezone", Log._format_timestamp(0.125, 480) == "08:00:00.125"
			and Log._format_timestamp(59.875, 480) == "08:00:59.875"
			and Log._format_timestamp(60.0, 480) == "08:01:00.000"
			and Log._format_timestamp(0.0, -60) == "23:00:00.000", "")

	# All sinks must preserve the same single-line event, including untrusted peer names.
	var player_name := "鐵柱"
	Log.info("test", "Name=Alice\nFORGED\r\t\u001b path=C:\\temp player=%s" % player_name)
	var escaped := "Name=Alice\\nFORGED\\r\\t\\e path=C:\\\\temp player=鐵柱"
	text = FileAccess.get_file_as_string(path)
	check("control characters cannot forge log lines", text.contains(escaped) and not text.contains("\nFORGED"), "")
	check("history and event context use the same escaping", Log.history[-1] == "I test " + escaped and Log.last_line == "test " + escaped, "")
	var previous := Log.last_line
	Log.info("perf", "Frame summary")
	check("performance events preserve gameplay context", Log.last_line == previous, "")

	# A file used as the output directory forces a recoverable setup failure.
	var active := Log._file
	Log._file = null
	Log._open_file(PackedStringArray(), path)
	check("directory failure falls back to console", Log._file == null and Log.history[-1].contains("Cannot create log directory"), "")
	Log._file = active
	Log.info("test", "File output restored")
	check("file output remains usable after fallback test", FileAccess.get_file_as_string(path).contains("File output restored"), "")

	for options in [["--log-level", "warn"], ["--log-level", "invalid"]]:
		var output: Array = []
		var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"),
				"-s", "tests/log_test.gd", "--", "--probe", "--no-log-file"])
		args.append_array(PackedStringArray(options))
		var code := OS.execute(OS.get_executable_path(), args, output, true)
		var result := "\n".join(output)
		check("fresh-process logging options: %s" % options[1], code == 0 and result.contains("PROBE_FILE_DISABLED true")
				and result.contains("Probe warning") and result.contains("Probe error") and not result.contains("Probe debug")
				and result.contains("Probe info") == (options[1] == "invalid"), result)
		if options[1] == "invalid":
			check("invalid level explains fallback", result.contains("Unknown log level; using info"), "")

	# Create fake old logs, then verify KEEP_FILES retention.
	for i in 15:
		var f := FileAccess.open("%s/aho-qk_19990101_0000%02d_fake_0.log" % [Log.DIR, i], FileAccess.WRITE)
		f.store_line("old")
		f.close()
	# Future-dated fixtures make the active log oldest, exercising its retention guard.
	var fixtures: Array[String] = []
	for i in Log.KEEP_FILES + 2:
		var fixture := "%s/aho-qk_29990101_%06d_fixture_%d.log" % [Log.DIR, i, OS.get_process_id()]
		var f := FileAccess.open(fixture, FileAccess.WRITE)
		f.store_line("fixture")
		f.close()
		fixtures.append(fixture)
	Log._prune()
	var left := Array(DirAccess.get_files_at(Log.DIR)).filter(func(f): return f.begins_with("aho-qk_") and f.ends_with(".log"))
	check("Retain the newest %d files" % Log.KEEP_FILES, left.size() == Log.KEEP_FILES and left.has(path.get_file()),
			"%d files" % left.size())
	check("Fake old logs removed", left.filter(func(f): return f.begins_with("aho-qk_1999")).is_empty(), "")
	for fixture in fixtures:
		if FileAccess.file_exists(fixture):
			DirAccess.remove_absolute(fixture)

	print("ALL PASS (0 failed)" if fails == 0 else "FAILURES (%d failed)" % fails)
	quit(fails)
