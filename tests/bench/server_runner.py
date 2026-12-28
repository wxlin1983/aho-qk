"""Eight-peer benchmark and platform-specific server CPU sampling."""

from collections import Counter
from contextlib import ExitStack
import json
import os
from pathlib import Path
import re
import sys
import time

from benchmark_runtime import isolated, launch_godot
from benchmark_results import require_metrics


def cpu_seconds(pid):
    if sys.platform == "win32":
        import ctypes
        from ctypes import wintypes

        kernel = ctypes.WinDLL("kernel32", use_last_error=True)
        kernel.OpenProcess.argtypes = (wintypes.DWORD, wintypes.BOOL, wintypes.DWORD)
        kernel.OpenProcess.restype = wintypes.HANDLE
        kernel.CloseHandle.argtypes = (wintypes.HANDLE,)
        kernel.GetProcessTimes.argtypes = (wintypes.HANDLE,) + (ctypes.POINTER(wintypes.FILETIME),) * 4
        query_limited_information = 0x1000
        handle = kernel.OpenProcess(query_limited_information, False, pid)
        if not handle:
            raise ctypes.WinError(ctypes.get_last_error())
        try:
            times = [wintypes.FILETIME() for _ in range(4)]
            if not kernel.GetProcessTimes(handle, *(ctypes.byref(t) for t in times)):
                raise ctypes.WinError(ctypes.get_last_error())
            ticks = sum((t.dwHighDateTime << 32) | t.dwLowDateTime for t in times[2:])
            return ticks / 10_000_000
        finally:
            kernel.CloseHandle(handle)
    fields = Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()
    return (int(fields[11]) + int(fields[12])) / os.sysconf("SC_CLK_TCK")


def wait_ready(process, log):
    deadline = time.monotonic() + 20
    while time.monotonic() < deadline and process.poll() is None:
        if "BENCH_READY " in log.read_text(encoding="utf-8", errors="replace"):
            return
        time.sleep(0.04)
    raise RuntimeError(f"Benchmark participant failed to start. See {log}")


def server_trial(directory, mode, trial, seconds, port, godot):
    directory.mkdir(parents=True)
    marker = directory / "start"
    with ExitStack() as stack:
        def launch(role):
            log = directory / f"{role}.log"
            env = isolated(directory / role)
            env["AHOQK_LOG_LEVEL"] = "debug" if role == "server" else "info"
            process = launch_godot(
                stack, godot, ["--headless", "-s", "tests/bench/server_bench.gd",
                               "--", role, str(port), str(marker)], env, log=log,
            )
            return process, log

        server, server_log = launch("server")
        wait_ready(server, server_log)
        clients = [launch(f"peer{index}") for index in range(1, 9)]
        for client, log in clients:
            wait_ready(client, log)
        start = time.time() + 3
        pending = marker.with_suffix(".pending")
        pending.write_text(f"{start} {seconds} {mode}", encoding="ascii")
        pending.rename(marker)
        deadline = time.monotonic() + (start - time.time())
        time.sleep(max(0, deadline - time.monotonic()))
        clock, cpu = time.monotonic(), cpu_seconds(server.pid)
        time.sleep(max(0, deadline + seconds - time.monotonic()))
        cpu_pct = 100 * (cpu_seconds(server.pid) - cpu) / (time.monotonic() - clock)
        for process, log in [(server, server_log), *clients]:
            if process.wait(timeout=5) != 0 or re.search(
                r"^ERROR:|SCRIPT ERROR", log.read_text(encoding="utf-8", errors="replace"), re.M
            ):
                raise RuntimeError(f"Benchmark process failed. See {log}")

    content = server_log.read_text(encoding="utf-8")
    match = re.search(r"^BENCH_SERVER (.+)", content, re.M)
    if not match:
        raise RuntimeError(f"Missing server result. See {server_log}")
    result = json.loads(match[1])
    require_metrics(result, ("ticks", "peers", "interval_p95_ms", "interval_p99_ms", "interval_max_ms"),
                    server_log)
    if result["ticks"] < 1:
        raise RuntimeError(f"Empty server sample. See {server_log}")
    shots = re.findall(r"Shot accepted: shooter=(peer\d+) weapon=(\w+)", content)
    accepted = Counter(weapon for _, weapon in shots)
    machinegun_by_player = Counter(player for player, weapon in shots if weapon == "mg")
    if result["peers"] != 8 or (mode == "fire" and any(
        machinegun_by_player[f"peer{index}"] < seconds * 8 for index in range(1, 9)
    )) or (
        mode == "mixed" and min(accepted["rl"], accepted["sg"]) < 8
    ):
        raise RuntimeError(f"Incomplete server workload. See {server_log}")
    ends = sorted(int(t) for t in re.findall(r"BENCH_ROCKET_END (\d+)", content))
    cluster = max((sum(t - begin <= 15_000 for t in ends[index:])
                   for index, begin in enumerate(ends)), default=0)
    return {
        "trial": trial, "name": mode, "map": "arena", "seconds": seconds,
        "server_cpu_pct_of_one_core": cpu_pct, "accepted_shots": dict(accepted),
        "logged_shot_rejections": content.count("Shot rejected: shooter=peer"),
        "rocket_ends": len(ends), "max_rocket_ends_in_15_ms": cluster, **result,
    }


def server_runs(args, output, godot):
    if not (sys.platform.startswith("linux") or sys.platform == "win32"):
        raise RuntimeError("Server CPU measurement supports Linux and Windows.")
    for trial in range(1, args.trials + 1):
        for mode in ("idle", "fire", "mixed"):
            yield server_trial(output / f"{mode}-{trial}", mode, trial, args.seconds or 12, args.port, godot)
