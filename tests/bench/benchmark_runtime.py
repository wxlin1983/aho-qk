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
        # A log line written to a file or pipe can block a frame for 2-40 ms on Windows. When the caller redirects
        # this runner, give the game its own console. Engine errors are still in godot.log of the run's user data.
        own = sys.platform == "win32" and not sys.stdout.isatty()
        process = subprocess.Popen([godot, *arguments], cwd=ROOT, env=env,
                                   creationflags=subprocess.CREATE_NEW_CONSOLE if own else 0)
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
