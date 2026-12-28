"""Shared outcome checks for direct and delayed multiplayer combat fixtures."""

import argparse
from pathlib import Path
import re


def combat_checks(shooter, victim, server, *, latency_profile=False):
    rail = re.search(r"^B HIT ([\d.]+) -> ([\d.]+)", victim, re.M)
    rocket = re.search(r"^A ROCKETJUMP vy=([\d.]+)", shooter, re.M)
    rocket_loss = re.findall(r"Rocket self-hit: player=A health_loss=([\d.]+)", server)
    checks = {
        "rail hit feedback is server-confirmed": (
            "A RAIL1 immediate_hits=0" in shooter and "A RAIL_CONFIRMED shots=2 hits=2" in shooter
        ),
        "rail damage": bool(rail and float(rail[1]) - float(rail[2]) == 100),
        "kill attribution": "B DIED killer='被 A 的電軌槍擊殺'" in victim,
        "scores agree": all("SCORES A=1/0 B=0/1" in log for log in (shooter, victim)),
        "remote projectile appears and clears": "B SAW_PROJ true CLEARED true" in victim,
        "rocket jump and self-damage": bool(
            rocket and float(rocket[1]) > 300 and len(rocket_loss) == 1 and 30 < float(rocket_loss[0]) <= 50.5
        ),
        "shotgun damage and one confirmed hit": (
            "A SHOTGUN shots=1 hits=1" in shooter and "B SHOTGUN_DAMAGE true" in victim
        ),
        "no engine errors": not re.search(r"^ERROR:|SCRIPT ERROR", shooter + victim + server, re.M),
    }
    if latency_profile:
        accepted = re.findall(r"Shot accepted: shooter=A weapon=(\w+)", server)
        checks["five accepted shots in order"] = accepted == ["rl", "rg", "rg", "rl", "sg"]
        checks["no rejected shots"] = "Shot rejected: shooter=A" not in server
    return checks


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("label")
    parser.add_argument("logs", nargs=3, type=Path, metavar="LOG")
    args = parser.parse_args()
    try:
        logs = (log.read_text(encoding="utf-8", errors="replace") for log in args.logs)
        checks = combat_checks(*logs)
    except OSError as error:
        print(f"FAIL  {args.label}: {error}")
        return 1
    for name, passed in checks.items():
        result = "PASS " if passed else "FAIL "
        print(f"{result} {args.label}: {name}")
    return 0 if all(checks.values()) else 1


if __name__ == "__main__":
    raise SystemExit(main())
