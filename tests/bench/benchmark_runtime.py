"""Launch Godot with isolated state and own every benchmark subprocess."""

from contextlib import contextmanager
import os
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]


def isolated(directory):
    directory.mkdir(parents=True, exist_ok=True)
    key = "APPDATA" if os.name == "nt" else "XDG_DATA_HOME"
    return {**os.environ, key: str(directory), "AHOQK_LANG": "zh_TW", "AHOQK_SETUP": "skip"}   # The same text on every computer.


def stop(process):
    if process.poll() is not None:
        return
    try:
        process.terminate()
        process.wait(timeout=3)
    except subprocess.TimeoutExpired:
        process.kill()
        process.wait()
    except ProcessLookupError:
        process.wait()


def launch_godot(stack, godot, arguments, env, *, log=None):
    if log is None:
        # Keep windowed output on the terminal. Redirecting it skews Windows frame timings.
        process = subprocess.Popen([godot, *arguments], cwd=ROOT, env=env)
    else:
        with log.open("wb") as stream:
            process = subprocess.Popen([godot, *arguments], cwd=ROOT, env=env,
                                       stdout=stream, stderr=subprocess.STDOUT)
    stack.callback(stop, process)
    return process


@contextmanager
def benchmark_lock():
    uid = os.getuid() if hasattr(os, "getuid") else os.environ.get("USERNAME", "windows")
    lock = Path(tempfile.gettempdir()) / f"aho-qk-suite-{uid}.lock"
    with lock.open("a+b") as file:
        try:
            if sys.platform == "win32":
                import msvcrt
                file.seek(0)
                msvcrt.locking(file.fileno(), msvcrt.LK_NBLCK, 1)
            else:
                import fcntl
                fcntl.flock(file, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError as error:
            raise RuntimeError(f"Cannot acquire benchmark lock {lock}: {error}") from error
        yield
