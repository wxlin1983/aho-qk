#!/usr/bin/env python3
"""Print the LEVEL_DESIGN.md numbers of a deathmatch layout (item and spawn distances, area ratio, hazards, teleporters):

    python3 tools/layouts/layout_checks.py foundry2 [mooring ...]

Reads tools/layouts/<id>.py. Exits with 1 when a number is outside its limit. tools/make_maps.py --check runs the
generator's own checks; this tool adds the open / semi-open / closed ratio.
"""
import importlib
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))


def checks(L):
    """LEVEL_DESIGN.md numbers as (name, value, within the limit)."""
    items = {i[0]: i[1:] for i in L.ITEMS}
    d = lambda a, b: math.dist(a, b)
    out = []
    mega, ra = items["health_mega"], items["armor_body"]
    out.append(("Mega ↔ 紅甲", f"{d(mega, ra):.1f} m", d(mega, ra) >= 25))
    weapons = [i[1:] for i in L.ITEMS if i[0].startswith("weapon_")]
    sp = [s[0] for s in L.SPAWNS]
    out.append(("出生點數", f"{len(sp)}", len(sp) >= 10))
    m = min(min(d(s, mega), d(s, ra)) for s in sp)
    out.append(("出生點 ↔ Mega/紅甲 最近", f"{m:.1f} m", m >= 10))
    m = min(d(a, b) for i, a in enumerate(sp) for b in sp[i + 1:])
    out.append(("出生點彼此最近", f"{m:.1f} m", m >= 8))
    m = max(min(d(s, w) for w in weapons) for s in sp)
    out.append(("出生點 → 最近武器 (最遠的一個)", f"{m:.1f} m", m <= 15))
    if getattr(L, "AREAS", None):
        import areas as A
        o, se, c, tot = A.ratio(L.AREAS)
        t = getattr(L, "AREA_TARGET", None)
        ok = t is None or all(abs(v - g) <= 5.0 for v, g in zip((o, se, c), t))
        goal = f" (目標 {t[0]}/{t[1]}/{t[2]})" if t else ""
        out.append(("開放/半開放/封閉", f"{o:.0f}/{se:.0f}/{c:.0f} % of {tot:.0f} m²{goal}", ok))
    if getattr(L, "SIGHT", None):
        import areas as A
        m = A.longest_view(*L.SIGHT)
        out.append(("維修走道最長視線", f"{m:.0f} m (上限 {L.SIGHT_MAX:.0f})", m <= L.SIGHT_MAX))
    if getattr(L, "HAZARDS", None):
        import areas as A
        pts = [s for s in sp] + [i[1:] for i in L.ITEMS] + [p[1] for p in getattr(L, "PADS", [])] + \
              [p[2] for p in getattr(L, "PADS", [])] + [t[1] for t in getattr(L, "TELEPORTS", [])] + \
              [t[3] for t in getattr(L, "TELEPORTS", [])]
        m = min(A.box_dist(p, h[2]) for h in L.HAZARDS for p in pts)
        out.append(("出生點/物品/跳台/傳送門 ↔ 危險區 最近", f"{m:.1f} m", m >= 8))
    if getattr(L, "TELEPORTS", None):
        # Exits must not sit on a spawn or an item (telefrag / instant pickup), and a gate must not swallow
        # them either: >= 3 m from spawns and items, gates >= 4 m from any exit.
        tp = L.TELEPORTS
        others = sp + [i[1:] for i in L.ITEMS]
        m = min(d(t[3], o) for t in tp for o in others)
        out.append(("傳送門出口 ↔ 出生點/物品 最近", f"{m:.1f} m", m >= 3))
        m = min(d(t[1], o) for t in tp for o in others + [u[3] for u in tp])
        out.append(("傳送門 ↔ 出生點/物品/出口 最近", f"{m:.1f} m", m >= 4))
    return out


def main(ids):
    if not ids:
        sys.exit("Usage: python3 tools/layouts/layout_checks.py <map id> [...]")
    failed = False
    for map_id in ids:
        print(f"== {map_id}")
        for name, val, ok in checks(importlib.import_module(map_id)):
            print(("OK   " if ok else "WARN ") + f"{name}: {val}")
            failed |= not ok
    return int(failed)


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")     # Windows consoles default to a legacy code page.
    sys.exit(main(sys.argv[1:]))
