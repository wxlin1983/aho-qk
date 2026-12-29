"""Run repeatable Godot benchmarks with isolated settings and JSON results."""

import argparse
from contextlib import ExitStack
import os
from pathlib import Path
import shutil
import signal
import subprocess
import sys
import tempfile

from benchmark_runtime import benchmark_lock, isolated, launch_godot
from benchmark_results import metadata, write_report, windowed_result
from server_runner import server_runs

GODOT = os.environ.get("GODOT_BIN", "godot")
GRAPHICS = {"render": "perf_bench", "arena": "play_bench", "split": "split_bench"}


def split_parameters(args):
    parameters = [args.map, "windowed", f"secs={args.seconds or 30}", f"bots={args.bots}",
                  "skill=3", f"seed={args.seed}"]
    if args.view == "single":
        parameters.append("single")
    if args.bots > 7:
        parameters.append("stress")
    if args.pilot:
        parameters.append("pilot")
    return parameters


def graphics(args, output, godot):
    for trial in range(1, args.trials + 1):
        directory = output / f"trial-{trial}"
        env = isolated(directory / "user-data")
        path = directory / "engine-result.json"
        env["AHOQK_BENCH_RESULT"] = str(path)
        flags = ["--resolution", "1920x1080"]
        if args.suite != "split":
            flags.append("--disable-vsync")
        script = GRAPHICS[args.suite]
        parameters = split_parameters(args) if args.suite == "split" else []
        command = [*flags, "-s", f"tests/bench/{script}.gd", "--", *parameters]
        timeout = 60 + (args.seconds or 30) * 3 + (100 if args.bots > 7 else 0)
        with ExitStack() as stack:
            process = launch_godot(stack, godot, command, env)
            if process.wait(timeout=timeout) != 0:
                raise RuntimeError(f"Godot windowed benchmark exited {process.returncode}. See {directory}")
        result = windowed_result(path, args)
        yield {"trial": trial, **result, "session_args": parameters}


def execute(args, output, godot):
    report = {"schema": 1, "suite": args.suite, **metadata(), "runs": []}
    runs = server_runs(args, output, godot) if args.suite == "server" else graphics(args, output, godot)
    try:
        for run in runs:
            report["runs"].append(run)
            write_report(output, report, status="running")
    except (OSError, RuntimeError, subprocess.SubprocessError, ValueError, KeyboardInterrupt) as error:
        message = "Benchmark interrupted." if isinstance(error, KeyboardInterrupt) else str(error)
        write_report(output, report, status="failed", error=message)
        raise
    finally:
        runs.close()
    print(write_report(output, report, status="complete"), end="")
    print(f"JSON: {output / 'result.json'}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("suite", choices=[*GRAPHICS, "server"])
    parser.add_argument("--trials", default=3, type=int)
    parser.add_argument("--seconds", type=int, help="sample seconds for split (30) or server (12)")
    parser.add_argument("--view", default="split", choices=["split", "single"], help="views drawn by the split suite")
    parser.add_argument("--bots", type=int, choices=[6, 7, 12, 16], help="bots in the split suite; default fills 8 players")
    parser.add_argument("--pilot", action="store_true",
                        help="let bot brains play the local players of the split suite, to measure real fights")
    parser.add_argument("--seed", default=71, type=int, help="random seed of the split suite")
    parser.add_argument("--map", default="dock2", help="map of the split suite")
    parser.add_argument("--port", default=28145, type=int, help="dedicated benchmark server port")
    parser.add_argument("--out", type=Path, help="new output directory")
    args = parser.parse_args()
    if (args.bots is not None or args.seed != 71 or args.view != "split" or args.pilot) and args.suite != "split":
        parser.error("view, bots, pilot and seed are only available for split")
    args.humans = 2 if args.view == "split" else 1
    if args.bots is None:
        args.bots = 8 - args.humans
    if args.bots == 7 and args.humans == 2:
        parser.error("7 bots need --view single")
    if args.trials < 1 or not 1024 <= args.port <= 65535:
        parser.error("trials must be positive and port must be between 1024 and 65535")
    if args.seconds is not None and (
        args.suite not in ("server", "split") or not 8 <= args.seconds <= (12 if args.suite == "server" else 90)
    ):
        parser.error("seconds must be 8–12 for server or 8–90 for split")
    executable = shutil.which(GODOT)
    if executable is None:
        parser.error(f"Godot executable not found: {GODOT}. Set GODOT_BIN to the executable.")
    godot = str(Path(executable).resolve())
    if args.out:
        output = args.out.resolve()
        output.mkdir(parents=True)
    else:
        output = Path(tempfile.mkdtemp(prefix=f"aho-bench-{args.suite}-")).resolve()
    print(f"Benchmark output: {output}", flush=True)
    with benchmark_lock():
        execute(args, output, godot)


def terminate(signum, _frame):
    raise KeyboardInterrupt(signum)


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, terminate)
    try:
        main()
    except KeyboardInterrupt as error:
        signum = error.args[0] if error.args else signal.SIGINT
        print("Benchmark interrupted.", file=sys.stderr)
        sys.exit(128 + signum)
    except (OSError, RuntimeError, subprocess.SubprocessError, ValueError) as error:
        sys.exit(str(error))
