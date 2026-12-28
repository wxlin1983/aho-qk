extends RefCounted
## Shared timing statistics and metadata for benchmark reports.

static func times(values: Array) -> Dictionary:
	if values.is_empty():
		return {}
	var sorted := values.duplicate()
	sorted.sort()
	var n := sorted.size()
	var total := 0.0
	var over_budget := 0
	var over_budget_with_slack := 0
	var over_two_frames := 0
	for value: float in sorted:
		total += value
		over_budget += int(value > 1000.0 / 120.0)
		over_budget_with_slack += int(value > 1000.0 / 120.0 + 0.5)
		over_two_frames += int(value > 2000.0 / 120.0)
	var median := (float(sorted[(n - 1) / 2]) + float(sorted[n / 2])) / 2.0
	return {
		"samples": n, "mean_ms": total / n, "median_ms": median,
		"p95_ms": sorted[int(n * 0.95)], "p99_ms": sorted[int(n * 0.99)],
		"max_ms": sorted[-1], "over_8_33_ms_pct": 100.0 * over_budget / n,
		"over_8_83_ms_pct": 100.0 * over_budget_with_slack / n,
		"over_16_67_ms_pct": 100.0 * over_two_frames / n,
	}


static func settings() -> Dictionary:
	var refresh := DisplayServer.screen_get_refresh_rate()
	return {
		"width": DisplayServer.window_get_size().x, "height": DisplayServer.window_get_size().y,
		"refresh_hz": refresh if is_finite(refresh) and refresh > 0.0 else null,
		"max_fps": Engine.max_fps, "vsync_mode": DisplayServer.window_get_vsync_mode(),
	}


static func publish(suite: String, scenarios: Array) -> bool:
	var path := OS.get_environment("AHOQK_BENCH_RESULT")
	if path.is_empty():
		path = "user://benchmark-%s.json" % suite
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		printerr("Cannot write benchmark result: ", path)
		return false
	file.store_string(JSON.stringify({
		"schema": 1, "suite": suite, "engine": Engine.get_version_info().string,
		"cpu": OS.get_processor_name(), "gpu": RenderingServer.get_video_adapter_name(),
		"physics_hz": Engine.physics_ticks_per_second, "scenarios": scenarios,
	}, "\t") + "\n")
	file.close()
	print("Benchmark JSON: ", ProjectSettings.globalize_path(path))
	return true
