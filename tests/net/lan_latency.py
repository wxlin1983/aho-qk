"""Run the existing Godot combat fixture through per-client loopback UDP relays."""

import argparse
import asyncio
from contextlib import AsyncExitStack, contextmanager
import json
import os
from pathlib import Path
import random
import socket
import statistics
import shutil
import sys
import time

from combat_checks import combat_checks

HOST = "127.0.0.1"
SERVER_PORT = 28140
GODOT = os.environ.get("GODOT_BIN", "godot")
PROFILES = [(0, 0, 23), (10, 0, 1023), (30, 0, 3023), (30, 5, 3028),
            (30, 5, 71), (30, 5, 187), (50, 0, 5023)]


class Relay(asyncio.DatagramProtocol):
    def __init__(self, rtt_ms, jitter_ms, seed, server=None, loss=0, counts=None, burst_ms=0):
        self.server = server or (HOST, SERVER_PORT)
        self.delay = rtt_ms / 2000
        self.jitter = jitter_ms / 1000
        self.random = random.Random(seed)
        self.client = None
        self.pending = set()
        self.loss = loss
        self.loss_random = random.Random(seed ^ 19081)
        self.counts = counts
        self.burst = burst_ms / 1000
        self.started = None

    def connection_made(self, transport):
        self.transport = transport

    def datagram_received(self, data, source):
        if source == self.server:
            destination = self.client
        else:
            if self.client is None:
                self.client = source
            if self.client != source:
                return
            destination = self.server
        if destination is None:
            return
        if self.counts is not None:
            direction = "down" if source == self.server else "up"
            self.counts[direction + "_seen"] += 1
            now = asyncio.get_running_loop().time()
            if self.started is None:
                self.started = now
            age = now - self.started
            burst_drop = self.burst > 0 and direction == "up" and age >= 3 and (age - 3) % 2.5 < self.burst
            if burst_drop or self.loss_random.random() < self.loss:
                self.counts[direction + "_dropped"] += 1
                return
        delay = max(0, self.delay + self.random.uniform(-self.jitter, self.jitter))

        def forward():
            self.pending.discard(timer)
            self.transport.sendto(data, destination)

        timer = asyncio.get_running_loop().call_later(delay, forward)
        self.pending.add(timer)

    def connection_lost(self, error):
        for timer in self.pending:
            timer.cancel()


async def relay(stack, rtt, jitter, seed, **options):
    transport, _ = await asyncio.get_running_loop().create_datagram_endpoint(
        lambda: Relay(rtt, jitter, seed, **options), local_addr=(HOST, 0)
    )
    stack.callback(transport.close)
    return transport.get_extra_info("sockname")[1]


async def stop(process):
    if process.returncode is None:
        process.terminate()
        try:
            await asyncio.wait_for(process.wait(), 3)
        except asyncio.TimeoutError:
            process.kill()
            await process.wait()


async def godot(stack, log, *args):
    with log.open("wb") as output:
        process = await asyncio.create_subprocess_exec(
            GODOT, "--headless", *args, stdout=output, stderr=asyncio.subprocess.STDOUT
        )
    stack.push_async_callback(stop, process)
    return process


async def wait_for_server(log, process):
    for _ in range(100):
        if "Server started:" in log.read_text(encoding="utf-8", errors="replace"):
            return
        if process.returncode is not None:
            break
        await asyncio.sleep(0.1)
    raise RuntimeError("Server did not start")


async def run_case(logs, mode, rtt, jitter, seed, **relay_options):
    case = f"{mode}-{rtt}-{jitter}-{seed}"
    shooter_log = logs / f"{case}.A.log"
    victim_log = logs / f"{case}.B.log"
    server_log = logs / f"{case}.server.log" if mode == "dedicated" else victim_log
    fixture = ("-s", "tests/net/net_combat.gd", "--")
    async with AsyncExitStack() as stack:
        shooter_port = await relay(stack, rtt, jitter, seed, **relay_options)
        if mode == "dedicated":
            victim_port = await relay(stack, rtt, jitter, seed + 1, **relay_options)
            server = await godot(stack, server_log, "--", "--server", "--map", "arena",
                                 "--port", str(SERVER_PORT), "--fraglimit", "0", "--timelimit", "0",
                                 "--log-level", "debug")
            await wait_for_server(server_log, server)
            host_args = ("--port", str(victim_port))
        else:
            host_args = ("--host", "--port", str(SERVER_PORT), "--log-level", "debug")
        victim = await godot(stack, victim_log, *fixture, "--role", "target", "--name", "B", *host_args)
        if mode == "listen":
            await wait_for_server(server_log, victim)
        shooter = await godot(stack, shooter_log, *fixture, "--role", "shooter", "--name", "A",
                              "--port", str(shooter_port))
        statuses = await asyncio.wait_for(asyncio.gather(shooter.wait(), victim.wait()), 35)
        if any(statuses):
            return [f"shooter/target exit codes {statuses}"]
        logs = (log.read_text(encoding="utf-8", errors="replace")
                for log in (shooter_log, victim_log, server_log))
        checks = combat_checks(*logs, latency_profile=True)
        return [name for name, passed in checks.items() if not passed]


class Echo(asyncio.DatagramProtocol):
    def connection_made(self, transport):
        self.transport = transport

    def datagram_received(self, data, source):
        self.transport.sendto(data, source)


async def calibrate(rtt, jitter, seed):
    """Use the same relay and scheduling path before starting the workload."""
    async with AsyncExitStack() as stack:
        loop = asyncio.get_running_loop()
        echo, _ = await loop.create_datagram_endpoint(Echo, local_addr=(HOST, 0))
        stack.callback(echo.close)
        port = await relay(stack, rtt, jitter, seed, server=echo.get_extra_info("sockname"))
        client = stack.enter_context(socket.socket(socket.AF_INET, socket.SOCK_DGRAM))
        client.setblocking(False)
        client.connect((HOST, port))
        samples = []
        for index in range(96):
            payload = index.to_bytes(2, "big")
            start = time.perf_counter()
            await loop.sock_sendall(client, payload)
            received = await asyncio.wait_for(loop.sock_recv(client, 32), 1)
            if received != payload:
                raise RuntimeError("UDP calibration payload mismatch")
            samples.append((time.perf_counter() - start) * 1000)
    samples.sort()
    return {"samples": len(samples), "median_ms": statistics.median(samples),
            "p95_ms": samples[int(len(samples) * 0.95)]}


@contextmanager
def windows_timer_period():
    """Request a finer timer only for this test process and balance the request."""
    if sys.platform != "win32":
        yield False
        return
    import ctypes
    timer = ctypes.WinDLL("winmm")
    enabled = timer.timeBeginPeriod(1) == 0
    try:
        yield enabled
    finally:
        if enabled:
            timer.timeEndPeriod(1)


async def main(logs, laptop=False, calibrate_only=False, timer_requested=False):
    print(f"Full output: {logs}", flush=True)
    profiles = [(rtt, jitter, seed, 0.0, 0) for rtt, jitter, seed in PROFILES]
    if laptop:
        profiles += [(30, 5, 3028, 0.005, 0), (30, 5, 71, 0.01, 0), (30, 5, 187, 0.01, 0),
                     (30, 5, 71, 0.03, 0), (100, 0, 10023, 0.0, 0),
                     (30, 5, 71, 0.0, 120), (30, 5, 187, 0.0, 120)]
    passed = True
    with (logs / "matrix.jsonl").open("x", encoding="utf-8") as report:
        def record(row):
            report.write(json.dumps(row) + "\n")
            report.flush()

        for rtt, jitter, seed, loss, burst in profiles:
            label = f"RTT={rtt}ms jitter=±{jitter}ms loss={loss:.1%} upstream_burst={burst}ms seed={seed}"
            fields = {"target_rtt_ms": rtt, "jitter_ms": jitter, "seed": seed, "loss": loss, "upstream_burst_ms": burst}
            try:
                echo = await calibrate(rtt, jitter, seed)
                qualified = abs(echo["median_ms"] - rtt) <= 4 and echo["p95_ms"] <= rtt + 2 * jitter + 5
            except (OSError, RuntimeError, asyncio.TimeoutError) as error:
                echo = {"error": str(error) or type(error).__name__}
                qualified = False
            fields.update(echo=echo, calibrated=qualified, windows_timer_requested=timer_requested)
            record({"mode": "calibration", **fields})
            print(f"{label}: calibration {echo} qualified={qualified}", flush=True)
            passed &= qualified
            if calibrate_only:
                continue
            for mode in ("dedicated", "listen"):
                counts = dict.fromkeys(("up_seen", "down_seen", "up_dropped", "down_dropped"), 0)
                directory = logs / f"loss-{loss:.3f}-burst-{burst}"
                directory.mkdir(exist_ok=True)
                try:
                    failures = await run_case(directory, mode, rtt, jitter, seed, loss=loss, counts=counts, burst_ms=burst)
                except (OSError, RuntimeError, asyncio.TimeoutError) as error:
                    failures = [str(error) or type(error).__name__]
                record({"mode": mode, **fields, "packets": counts, "failures": failures})
                result = ", ".join(failures) if failures else ("PASS" if qualified else "RTT UNQUALIFIED (combat passed)")
                print(f"{mode} {label}: {result}", flush=True)
                passed &= not failures
    print("ALL PASS" if passed else "FAILURES")
    return 0 if passed else 1


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("logs", type=Path, help="empty or new result directory")
    parser.add_argument("--laptop", action="store_true", help="include 100 ms, random loss, and upstream bursts")
    parser.add_argument("--calibrate-only", action="store_true", help="check actual RTT without starting Godot")
    args = parser.parse_args()
    if not args.calibrate_only and shutil.which(GODOT) is None:
        parser.error(f"Godot executable not found: {GODOT}. Set GODOT_BIN to the executable.")
    args.logs.mkdir(parents=True, exist_ok=True)
    if any(args.logs.iterdir()):
        parser.error("use a new, empty result directory")
    data_key = "APPDATA" if os.name == "nt" else "XDG_DATA_HOME"
    data_dir = args.logs.resolve() / "user-data"
    data_dir.mkdir()
    os.environ[data_key] = str(data_dir)
    with windows_timer_period() as requested:
        sys.exit(asyncio.run(main(args.logs, args.laptop, args.calibrate_only, requested)))
