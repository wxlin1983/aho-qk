"""Validate benchmark output and preserve completed runs when a later run fails."""

from datetime import datetime, timezone
import json
import math
import platform
import subprocess

from benchmark_runtime import ROOT

WINDOWED_SCENARIOS = {
    "render": ("training.tscn (full)", "gunrange.tscn (full)"),
    "arena": ("arena",),
    "split": ("unlimited", "cap_120", "vsync"),
}


def metadata():
    def git(*args):
        return subprocess.check_output(["git", *args], cwd=ROOT, text=True).strip()

    return {"commit": git("rev-parse", "HEAD"),
            "tracked_changes": bool(git("status", "--porcelain", "--untracked-files=no")),
            "platform": platform.platform(),
            "started_utc": datetime.now(timezone.utc).isoformat()}


def require_metrics(row, keys, path):
    if not isinstance(row, dict):
        raise RuntimeError(f"Invalid metric object in {path}")
    for key in keys:
        value = row.get(key)
        if type(value) not in (int, float) or not math.isfinite(value) or value < 0:
            raise RuntimeError(f"Missing or invalid {key} in {path}")


def windowed_result(path, args):
    result = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(result, dict) or result.get("schema") != 1 or result.get("suite") != args.suite:
        raise RuntimeError(f"Unexpected benchmark format: {path}")
    scenarios = result.get("scenarios")
    if not isinstance(scenarios, list) or any(not isinstance(row, dict) for row in scenarios):
        raise RuntimeError(f"Invalid windowed result: {path}")
    if tuple(row.get("name") for row in scenarios) != WINDOWED_SCENARIOS[args.suite]:
        raise RuntimeError(f"Incomplete or unexpected windowed scenarios: {path}")
    for row in scenarios:
        require_metrics(row, ("samples", "median_ms", "p95_ms", "p99_ms", "over_8_33_ms_pct"), path)
        if row["samples"] < 1:
            raise RuntimeError(f"Empty windowed sample: {path}")
        if args.suite == "split" and (
            row.get("bots"), row.get("bodies"), row.get("roster"), row.get("map"), row.get("seed"), row.get("view")
        ) != (args.bots, args.bots + args.humans, args.bots + args.humans, args.map, args.seed, args.view):
            raise RuntimeError(f"Workload does not match the requested view, bots, map or seed: {path}")
    return result


def write_report(output, report, *, status, error=None):
    # Write each checkpoint atomically. Only a complete benchmark is published as result.json.
    path = output / ("result.json" if status == "complete" else "progress.json")
    payload = {**report, "status": status}
    if error:
        payload["error"] = error
    pending = path.with_suffix(".tmp")
    pending.write_text(json.dumps(payload, indent=2, allow_nan=False) + "\n", encoding="utf-8")
    if status != "complete":
        pending.replace(path)
        return ""

    lines = []
    for run in report["runs"]:
        for row in run.get("scenarios", [run]):
            if report["suite"] == "server":
                summary = (f"CPU {row['server_cpu_pct_of_one_core']:.1f}%  "
                           f"ticks {row['ticks']}  interval p95/p99 {row['interval_p95_ms']:.2f}/{row['interval_p99_ms']:.2f} ms")
            else:
                summary = (f"median {row['median_ms']:.2f} ms  p95/p99 {row['p95_ms']:.2f}/{row['p99_ms']:.2f} ms  "
                           f"over 8.33 ms {row['over_8_33_ms_pct']:.1f}%")
            lines.append(f"Trial {run['trial']} {row['name']}: {summary}")
    text = "\n".join(lines) + "\n"
    (output / "summary.txt").write_text(text, encoding="utf-8")
    pending.replace(path)
    (output / "progress.json").unlink(missing_ok=True)
    return text
