"""Command Tower (tower2). Look and routes: docs/MAP_PLAN.md.
Layout numbers: tools/layouts/tower2.py. Run headless:

    blender -b -P tools/blender/maps/build_tower2.py -- [--render <dir>] [--views concept,...|all]
        [--samples N] [--res WxH] [--glb <file.glb>] [--save <file.blend>]

Around the main space (docs/MAP_PLAN.md): ring corridor, rooms, cover.
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "blender"))
sys.path.insert(0, os.path.join(ROOT, "tools", "layouts"))

import bmesh  # noqa: E402

import mapscene  # noqa: E402
from mapkit import to_bl  # noqa: E402
import tower2 as L  # noqa: E402

N = L.SIDES
R = L.R_WALL
WELL_CUTS = L.WELL_CUTS                      # Light well: {floor y: (a0, a1)} cut for r > SHAFT_X.


def materials(k):
    """Concept 07: quiet purple-gray enamel (MAP_PLAN rule 3: #7A6A9A family, desaturated), steel, ivory light."""
    k.mat("floor", "#4E4A52", metallic=0.25, roughness=0.7)
    k.mat("plat", "#8A8490", metallic=0.15, roughness=0.7)
    k.mat("plat_side", "#66606C", metallic=0.25, roughness=0.65)
    k.mat("enamel", "#7A7282", metallic=0.25, roughness=0.6)        # Purple-gray structure.
    k.mat("enamel_dark", "#55505C", metallic=0.3, roughness=0.6)
    k.mat("wall_panel", "#6A6472", metallic=0.2, roughness=0.65)
    k.mat("stair", "#B4AEB4", metallic=0.05, roughness=0.75)
    k.mat("screen", "#E8DCB8", emission=1.0)                        # Console displays (ivory, faint tier).
    k.mat("recess", "#2E2B32", roughness=0.8)
    k.mat("roof", "#3A3640", metallic=0.3, roughness=0.7)
    k.mat("paint_num", "#C8C0B0", roughness=0.85)
    mapscene.room_mats(k, wall="#6E6876", trim="#55505C", ceil="#4A4650")


def arcs_minus(lo, hi, cuts):
    """[lo, hi] minus angle intervals (cuts may wrap); returns arcs."""
    norm = []
    for a, b in cuts:
        a, b = a % 360, b % 360
        if a <= b:
            norm.append((a, b))
        else:
            norm += [(a, 360.0), (0.0, b)]
    out, cur = [], lo
    for a, b in sorted(norm):
        if b <= cur or a >= hi:
            continue
        if a > cur:
            out.append((cur, a))
        cur = max(cur, b)
    if cur < hi:
        out.append((cur, hi))
    return out


def shaft_half(r):
    return math.degrees(math.asin(min(1.0, L.SHAFT_Z / r)))


# ---------------------------------------------------------------- Floors

def floors(k):
    # 1F: full disc with painted arcs (concept: yellow arc markings on the ground floor).
    k.prism("Floor1", "floor", 0, 0, -1.0, L.F1, R + 0.5, sides=N, bevel=0)
    k.col_prism("FloorF1", 0, 0, -1.0, L.F1, R + 0.5, sides=N)
    for r in (8.0, 14.0, 18.5):
        k.ring("FloorPaint", "plat_side", 0, 0, L.F1, L.F1 + 0.01, r - 0.06, r + 0.06, sides=N, bevel=0)
    for a0 in (100.0, 210.0, 320.0):
        k.ring("FloorPaint", "hazard", 0, 0, L.F1, L.F1 + 0.012, 15.0, 15.5, sides=N * 2, a0=a0, a1=a0 + 40, bevel=0)
    for i in range(24):
        a = i * 15.0
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        k.vbox_c("FloorPaint", "plat_side", (ca * 13.0, L.F1 + 0.006, sa * 13.0), (18.0, 0.012, 0.07), 0.0, yaw_deg=a)
    for f in (L.F2, L.F3, L.F4):
        r_in = L.ATRIUM_R[f]
        notch = [(a0, a1) for a0, a1, _, top in L.SPIRAL if top == f]
        well = [WELL_CUTS[f]] if f in WELL_CUTS else []         # Light well.
        bands = [(r_in, L.SHAFT_X, []), (L.SHAFT_X, 21.0, [(-shaft_half(19.25), shaft_half(19.25))] + well),
                 (21.0, R + 0.5, [(-shaft_half(23.0), shaft_half(23.0))] + notch + well)]
        for r0, r1, cuts in bands:
            for lo, hi in arcs_minus(0.0, 360.0, cuts):
                k.ring(f"Floor{int(f)}", "plat_side", 0, 0, f - L.SLAB, f - 0.06, r0, r1, sides=N, a0=lo, a1=hi, bevel=0.03)
                k.ring(f"Deck{int(f)}", "plat", 0, 0, f - 0.06, f, r0 + (0.03 if r0 == r_in else 0), r1, sides=N, a0=lo,
                       a1=hi, bevel=0.0)
                k.ring_collision(f"Floor{int(f)}", 0, 0, f - L.SLAB, f, r0, r1, sides=N, a0=lo, a1=hi, exact_ends=True)
        # Balcony fascia with a light strip (concept), deck seams in the corridor.
        k.ring("Fascia", "enamel", 0, 0, f - 1.0, f - L.SLAB + 0.02, r_in, r_in + 0.4, sides=N)
        k.ring("FasciaLamp", "lamp", 0, 0, f - 0.85, f - 0.75, r_in - 0.01, r_in + 0.02, sides=N, bevel=0)
        r_out = R if f == L.F4 else L.ROOM_R - 0.4
        for i in range(24):
            a = i * 15.0
            ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
            k.vbox_c("DeckSeam", "plat_side", (ca * (r_in + r_out) / 2, f + 0.004, sa * (r_in + r_out) / 2),
                     (r_out - r_in, 0.01, 0.06), 0.0, yaw_deg=a)
        mapscene.edge_ring(k, r_in + 0.02, f, sides=N * 4)       # The atrium and shaft edges are open.
        s = 1 if f in (L.F2, L.F4) else -1
        mapscene.edge_line(k, L.SHAFT_X - 0.06, L.SHAFT_X - 0.06, *sorted((-s * 3.9, s * 7.6)), f)
        mapscene.edge_line(k, L.SHAFT_X, 24.6, s * 7.66, s * 7.66, f)


def stairs(k):
    for i, (x0, x1, zb, zt, y0, y1) in enumerate(L.FLIGHTS):
        pts = [to_bl(x, y, z) for x in (x0, x1) for z, y in ((zb, y0), (zb, y0 - 0.2), (zt, y1), (zt, y0 - 0.2))]
        hull(k, "WellRamp", "stair", pts)                    # Solid wedge, like the stairs it replaced.
        k.hulls.append((k._unique("RampFlight"), pts))
        for x in ((x0, x0 + 0.08), (x1 - 0.08, x1)):
            hull(k, "Guide", "guide", [to_bl(q, y + d, z) for q in x for z, y in ((zb, y0), (zt, y1)) for d in (0.012, -0.03)])
    for i, (x0, x1, z0, z1, y) in enumerate(L.LANDINGS):
        za, zb = (z0 - 1.4, z1) if z0 < 0 else (z0, z1 + 1.4)   # Overlap the floor edge (no gap).
        k.block(f"PlatLanding{i}", "plat", x0, x1, y - L.SLAB, y, za, zb, bevel=0.03)
        ze = z1 if z0 < 0 else z0                               # Edge toward the flights.
        mapscene.edge_line(k, x0, L.FLIGHTS[0][0] - 0.1, ze, ze, y)
    for i, (a0, a1, y0, y1) in enumerate(L.SPIRAL):
        r0, r1 = L.SPIRAL_R
        arc_ramp(k, r0, r1, a0, a1, y0, y1, solid=True)
        # The opening in the floor above: open, with a light strip on its two free edges.
        mapscene.edge_ring(k, 20.9, y1, min(a0, a1), max(a0, a1), sides=N * 4)
        ca, sa = math.cos(math.radians(a0)), math.sin(math.radians(a0))
        k.vbox_c("Guide", "guide", (ca * (21.0 + R) / 2, y1 - 0.02, sa * (21.0 + R) / 2), (R - 21.0, 0.06, 0.1), 0.0, yaw_deg=a0)


# ---------------------------------------------------------------- Rooms (round 2)

def rooms(k):
    """1F-3F: corridor wall at r 13.6..14 with doors, four rooms behind it and the shaft hall (open to the
    shaft). Ceilings are the slab of the floor above, so the rooms have no own ceiling."""
    for f in (L.F1, L.F2, L.F3):
        for rid, a0, a1 in L.ROOMS:
            d = L.ROOM_DOORS[rid]
            k_walls = ("in", "a0", "a1") if rid == "A" else ("in", "a1")     # Shared radial walls built once.
            mapscene.ring_room(k, f"{rid}{int(f)}", L.ROOM_R, R, a0, a1, f, L.ROOM_H, doors_in=d.get("in", ()),
                               doors_a0=d.get("a0", ()), doors_a1=d.get("a1", ()), walls=k_walls, ceil=False,
                               sides=192, light=500.0)
        h0, h1 = L.SHAFT_HALL
        mapscene.ring_room(k, f"E{int(f)}", L.ROOM_R, L.SHAFT_X, h0, h1, f, L.ROOM_H, doors_in=[(0.0, 4.0)],
                           walls=("in",), ceil=False, sides=192, light=0)
        # Room furniture: consoles and lockers as cover (>= 2.3 m blocks, <= 1.6 m jumpable).
        for ang, r, w, hh in ((48.0, 20.5, 2.4, 1.2), (85.0, 18.0, 1.6, 2.4), (118.0, 21.0, 2.4, 1.2), (148.0, 18.0, 1.6, 2.4),
                              (268.0, 19.5, 2.4, 1.2), (318.0, 21.0, 1.6, 2.4)):
            ca, sa = math.cos(math.radians(ang)), math.sin(math.radians(ang))
            if L.in_well(ca * r, sa * r, f) or (ang == 268.0 and f == L.F2):       # Kept clear: PadWell lands there.
                continue                                     # No floor under it.
            c = (ca * r, f + hh / 2, sa * r)
            k.col_box_c("CoverFurniture", c, (1.2, hh, w), yaw_deg=ang)
            tall, room_a = hh > 2.0, ang < 100.0
            kind = {L.F1: (wire_frame if room_a else parts_shelf) if tall else (cable_reels if room_a else workbench),
                    L.F2: comm_rack if tall else watch_desk, L.F3: switchgear if tall else transformer}[f]
            kind(k, f, ang, r, w, hh)
    wiring_walls(k, L.F1)
    comm_walls(k, L.F2)
    power_walls(k, L.F3)
    # 4F cover cabinets on the observation deck.
    for ang, r in L.CABINETS:
        ca, sa = math.cos(math.radians(ang)), math.sin(math.radians(ang))
        c = (ca * r, L.F4 + 1.25, sa * r)
        k.vbox_c("Cabinet", "enamel", c, (1.4, 2.5, 2.4), 0.1, yaw_deg=ang)
        k.col_box_c("CoverCabinet", c, (1.4, 2.5, 2.4), yaw_deg=ang)
        k.vbox_c("Cabinet", "lamp", (ca * (r - 0.72), L.F4 + 2.1, sa * (r - 0.72)), (0.04, 0.12, 1.8), 0.0, yaw_deg=ang)
        part(k, "recess", L.F4, ang, r, 0.0, 0.95, 1.95, -0.74, -0.68, 1.9, 0.01)          # Status board under the lamp.
        trace(k, L.F4, ang, r, -0.47, 0.8, 1.05, 0.8, -0.75, 0)
        trace(k, L.F4, ang, r, 0.47, 0.8, 1.05, 0.8, -0.75, 1 + int(ang) % 2)


def part(k, mat, f, ang, r, off, y0, y1, d0, d1, w, bevel=0.0):
    """Piece of room equipment that stands at (ang, r) on floor f: off along the arc, d0..d1 outward, w wide."""
    ca, sa = math.cos(math.radians(ang)), math.sin(math.radians(ang))
    q = r + (d0 + d1) / 2
    k.vbox_c("Furniture", mat, (ca * q - sa * off, f + (y0 + y1) / 2, sa * q + ca * off), (d1 - d0, y1 - y0, w), bevel, yaw_deg=ang)


def rack_front(k, f, ang, r, off, w, face, out, seed):
    """Front of a 2.2 m communication rack: dark bay, modules of mixed height, rows of small status lights.
    face: distance from r; out: +1 faces outward, -1 toward the tower's center."""
    lay = lambda a, b: tuple(sorted((face + out * a, face + out * b)))
    part(k, "recess", f, ang, r, off, 0.15, 2.3, *lay(-0.02, 0.01), w)
    y, i = 0.22, seed
    while y < 2.1:
        h = (0.34, 0.2, 0.26, 0.2, 0.42)[i % 5]
        h = min(h, 2.26 - y)
        part(k, "plat" if i % 3 else "plat_side", f, ang, r, off, y, y + h - 0.04, *lay(0.0, 0.04), w - 0.12, 0.008)
        if i % 5 in (1, 3):
            for j in range(5):                       # Status lights; some are out.
                if (i * 7 + j * 3 + seed) % 4:
                    part(k, "screen", f, ang, r, off - w * 0.32 + j * w * 0.11, y + 0.06, y + 0.1, *lay(0.04, 0.048), 0.045)
        elif i % 5 == 4:
            for j in range(4):                       # Ventilation slots.
                part(k, "recess", f, ang, r, off, y + 0.07 + j * 0.07, y + 0.1 + j * 0.07, *lay(0.04, 0.046), w * 0.62)
        y, i = y + h, i + 1


def comm_rack(k, f, ang, r, w, hh):
    """2F tall cover: two racks side by side, fronts on both sides."""
    part(k, "enamel_dark", f, ang, r, 0.0, 0.0, hh, -0.54, 0.54, w, 0.05)
    for s in (-1, 1):
        for i in (-1, 1):
            rack_front(k, f, ang, r, i * w / 4, w / 2 - 0.08, s * 0.54, s, int(ang) + i + 3 * s)
    for i in (-1, 0, 1):                             # Cable loops on top, inside the collision's height.
        part(k, "hazard_dark", f, ang, r, i * 0.4, hh - 0.02, hh + 0.05, -0.5, 0.5, 0.1, 0.03)


def watch_desk(k, f, ang, r, w, hh):
    """2F low cover: watch desk with three upright displays; the operator sits on the side of the tower's center."""
    part(k, "enamel_dark", f, ang, r, 0.0, 0.0, hh, 0.12, 0.6, w, 0.04)
    for s in (-1, 1):
        part(k, "enamel_dark", f, ang, r, s * (w / 2 - 0.06), 0.0, 0.76, -0.55, 0.14, 0.12, 0.02)
    part(k, "plat", f, ang, r, 0.0, 0.76, 0.84, -0.6, 0.14, w, 0.02)
    part(k, "recess", f, ang, r, 0.0, 0.0, 0.76, 0.02, 0.13, w - 0.2)
    for i in (-1, 0, 1):
        part(k, "recess", f, ang, r, i * 0.76, 0.92, 1.42, 0.02, 0.1, 0.7, 0.02)
        part(k, "plat_side", f, ang, r, i * 0.76, 0.8, 1.38, 0.09, 0.2, 0.3)
        trace(k, f, ang, r, i * 0.76, 0.58, 0.98, 0.36, 0.012, i + 1)
        part(k, "plat_side", f, ang, r, i * 0.76, 0.84, 0.865, -0.44, -0.22, 0.5, 0.005)       # Keys.


def trace(k, f, ang, r, off, w, y, h, d, kind):
    """Signal on a display whose face lies d outward from r: a spectrum, a wave or a message list."""
    n = 12 if kind == 0 else 28
    level = lambda i: 0.5 + 0.42 * math.sin(i * 0.62) * math.cos(i * 0.13)
    for i in range(n if kind != 2 else 5):
        t = (i + 0.5) / n - 0.5
        if kind == 0:
            v = 0.15 + 0.85 * abs(math.sin(i * 1.9) * math.cos(i * 0.6))
            part(k, "screen", f, ang, r, off + t * w, y, y + h * v, d - 0.002, d + 0.02, w / n * 0.55)
        elif kind == 1:
            lo, hi = sorted((level(i), level(i + 1)))           # Steps that touch, so the line has no gaps.
            part(k, "screen", f, ang, r, off + t * w, y + h * lo - 0.02 * h, y + h * hi + 0.02 * h, d - 0.002, d + 0.02, w / n)
        else:
            lw = w * (0.95, 0.6, 0.8, 0.45, 0.7)[i]
            part(k, "screen", f, ang, r, off - (w - lw) / 2, y + h * (0.86 - i * 0.2), y + h * (0.94 - i * 0.2), d - 0.002, d + 0.02, lw)


def tube(k, mat, f, ang, a, b, rad, sides=10):
    """Cylinder between two (r, off, y) points of the frame used by part()."""
    ca, sa = math.cos(math.radians(ang)), math.sin(math.radians(ang))
    k.cyl("Furniture", mat, *((ca * q - sa * o, f + y, sa * q + ca * o) for q, o, y in (a, b)), rad, sides=sides)


def lamp_strip(k, f, ang):
    """Hooded lamp on the outer wall above a bank; tools/bake places a light at every strip."""
    part(k, "lamp", f, ang, R, 0.0, 2.62, 2.7, -0.42, -0.3, 2.4)
    part(k, "enamel_dark", f, ang, R, 0.0, 2.7, 2.78, -0.46, 0.0, 2.6, 0.02)


def bank(k, f, a0, a1, unit, skip=()):
    """Row of units along the outer wall between two angles, except where one of the skip ranges is."""
    n = round((a1 - a0) / 2.15)
    for i in range(n):
        a = a0 + (a1 - a0) * (i + 0.5) / n
        if not any(lo < a < hi for lo, hi in skip):
            unit(a, i)
    lamp_strip(k, f, (a0 + a1) / 2)


# 1F: wiring and maintenance.

def wires(k, f, ang, r, off, w, face, out, seed):
    """Front of a distribution frame: terminal blocks with cable bundles running down between them."""
    lay = lambda a, b: tuple(sorted((face + out * a, face + out * b)))
    part(k, "recess", f, ang, r, off, 0.1, 2.32, *lay(-0.02, 0.01), w)
    for i in range(4):
        o = off + w * (i / 3.0 - 0.5) * 0.76
        part(k, ("copper", "hazard_dark", "plat")[(i + seed) % 3], f, ang, r, o, 0.1, 2.3, *lay(0.01, 0.05), 0.075, 0.015)
    for j in range(6):
        part(k, "plat" if (j + seed) % 3 else "plat_side", f, ang, r, off, 0.32 + j * 0.34, 0.46 + j * 0.34, *lay(0.01, 0.07), w - 0.06, 0.01)


def wire_frame(k, f, ang, r, w, hh):
    """1F tall cover: a double-sided distribution frame."""
    part(k, "enamel_dark", f, ang, r, 0.0, 0.0, hh, -0.5, 0.5, w, 0.03)
    for s in (-1, 1):
        for i in (-1, 1):
            wires(k, f, ang, r, i * w / 4, w / 2 - 0.1, s * 0.52, s, i + s + 2)


def cable_reels(k, f, ang, r, w, hh):
    """1F low cover: two cable reels side by side."""
    for i, m in ((-1, "copper"), (1, "hazard_dark")):
        o, y = i * w / 4, hh / 2
        for e in (-1, 1):
            tube(k, "enamel", f, ang, (r, o + e * 0.5, y), (r, o + e * 0.57, y), 0.6, 20)
        tube(k, m, f, ang, (r, o - 0.5, y), (r, o + 0.5, y), 0.46, 18)
        tube(k, "recess", f, ang, (r, o - 0.59, y), (r, o + 0.59, y), 0.1)
    for s in (-1, 1):                                # Chocks.
        part(k, "hazard", f, ang, r, 0.0, 0.0, 0.14, min(s * 0.36, s * 0.58), max(s * 0.36, s * 0.58), w - 0.1, 0.02)


def workbench(k, f, ang, r, w, hh):
    """1F low cover: workbench with drawers, a vise and a tool chest."""
    part(k, "enamel_dark", f, ang, r, 0.0, 0.0, 0.84, -0.5, 0.58, w - 0.1, 0.03)
    part(k, "plat", f, ang, r, 0.0, 0.84, 0.92, -0.6, 0.6, w, 0.02)
    for s in (-1, 1):
        for i in range(4):
            for j in range(3):
                d = sorted((s * (0.58 if s > 0 else 0.5), s * (0.61 if s > 0 else 0.53)))
                part(k, "plat_side", f, ang, r, (i - 1.5) * 0.55, 0.1 + j * 0.24, 0.3 + j * 0.24, *d, 0.5, 0.01)
    part(k, "enamel", f, ang, r, -0.65, 0.92, 1.2, -0.25, 0.4, 0.85, 0.03)
    part(k, "hazard", f, ang, r, -0.65, 1.0, 1.06, -0.265, -0.25, 0.6)
    part(k, "recess", f, ang, r, 0.75, 0.92, 1.1, -0.45, -0.1, 0.22, 0.03)
    part(k, "recess", f, ang, r, 0.15, 0.92, 0.96, -0.3, 0.2, 0.09, 0.01)


def shelf(k, f, ang, r, off, w, d0, d1, seed):
    """Shelves with bins and spare parts, filled to the front."""
    for j in range(5):
        y = 0.08 + j * 0.45
        part(k, "plat_side", f, ang, r, off, y, y + 0.05, d0, d1, w)
        if j == 4:
            break
        x, i = -w / 2 + 0.04, seed + j * 2
        while x < w / 2 - 0.12:
            bw = min((0.34, 0.22, 0.46, 0.28)[i % 4], w / 2 - 0.04 - x)
            part(k, ("plat", "enamel", "hazard_dark", "copper", "plat_side")[i % 5], f, ang, r, off + x + bw / 2, y + 0.05,
                 y + (0.36, 0.26, 0.31)[i % 3], d0 + 0.02, d1 - 0.02, bw - 0.03, 0.015)
            x, i = x + bw, i + 1


def parts_shelf(k, f, ang, r, w, hh):
    """1F tall cover: spare-part shelves, back to back."""
    part(k, "enamel_dark", f, ang, r, 0.0, 0.0, hh, -0.04, 0.04, w)
    part(k, "enamel_dark", f, ang, r, 0.0, hh - 0.1, hh, -0.6, 0.6, w, 0.02)
    for s in (-1, 1):
        part(k, "enamel_dark", f, ang, r, s * (w / 2 - 0.04), 0.0, hh, -0.6, 0.6, 0.08, 0.02)
        shelf(k, f, ang, r, 0.0, w - 0.16, *sorted((s * 0.04, s * 0.58)), 2 + s)


def wiring_walls(k, f):
    """1F: distribution frames in room A with a floor duct to the column's looms, shelves and a tool board in B, D."""
    def frame(a, i):
        part(k, "enamel_dark", f, a, R, 0.0, 0.0, 2.45, -0.18, 0.05, 0.94, 0.02)
        wires(k, f, a, R, 0.0, 0.82, -0.18, -1, i)

    def rack(a, i):
        part(k, "enamel_dark", f, a, R, 0.0, 0.0, 2.45, -0.06, 0.05, 0.94)
        shelf(k, f, a, R, 0.0, 0.88, -0.25, -0.04, i)
    bank(k, f, 81.5, 98.0, frame)
    bank(k, f, 58.5, 76.5, frame, ((66.4, 68.6),))
    bank(k, f, 104.5, 110.9, rack)
    bank(k, f, 318.8, 331.5, rack)
    part(k, "plat_side", f, 117.0, R, 0.0, 0.7, 2.3, -0.1, 0.05, 2.5, 0.02)              # Tool board.
    for i, (h, w) in enumerate(((0.9, 0.05), (0.6, 0.2), (1.1, 0.06), (0.5, 0.26), (0.8, 0.05), (0.7, 0.16), (1.0, 0.07))):
        o = -1.0 + i * 0.33
        part(k, "recess" if i % 2 else "plat", f, 117.0, R, o, 2.15 - h, 2.15, -0.14, -0.1, 0.05)
        part(k, "recess" if i % 2 else "plat", f, 117.0, R, o, 2.15 - h, 2.32 - h, -0.16, -0.1, w, 0.01)
    a = L.ROOM_DOORS["A"]["in"][0][0]                                                      # Cable duct in the floor.
    part(k, "enamel_dark", f, a, 0.0, 0.0, 0.0, 0.016, L.COLUMN_R + 0.1, R - 0.2, 0.8)
    q = L.COLUMN_R + 0.8
    while q < R - 1.5:
        part(k, "hazard_dark", f, a, q, 0.0, 0.0, 0.021, 0.0, 0.07, 0.8)
        q += 1.5


# 3F: power distribution.

def breaker_front(k, f, ang, r, off, w, face, out, seed):
    """Door of a switch cabinet: meters, breaker handles, vents."""
    lay = lambda a, b: tuple(sorted((face + out * a, face + out * b)))
    part(k, "enamel", f, ang, r, off, 0.12, 2.28, *lay(0.0, 0.035), w, 0.015)
    for i in (-1, 1):
        part(k, "recess", f, ang, r, off + i * w * 0.22, 1.82, 2.08, *lay(0.035, 0.045), w * 0.32)
        part(k, "screen", f, ang, r, off + i * w * 0.22 + 0.03 * (seed % 3 - 1), 1.86, 2.03, *lay(0.045, 0.052), 0.02)
    for j in range(3):
        for i in (-1, 1):
            part(k, "recess", f, ang, r, off + i * w * 0.22, 1.0 + j * 0.25, 1.17 + j * 0.25, *lay(0.035, 0.045), w * 0.3)
            up = 0.08 if (i + j * 2 + seed) % 4 else 0.0
            part(k, "copper", f, ang, r, off + i * w * 0.22, 1.02 + j * 0.25 + up, 1.07 + j * 0.25 + up, *lay(0.045, 0.1), 0.12, 0.01)
    part(k, "hazard", f, ang, r, off, 0.78, 0.86, *lay(0.035, 0.04), w * 0.8)
    for j in range(4):
        part(k, "recess", f, ang, r, off, 0.24 + j * 0.11, 0.29 + j * 0.11, *lay(0.035, 0.04), w * 0.7)


def switchgear(k, f, ang, r, w, hh):
    """3F tall cover: switch cabinets with copper busbars on top."""
    part(k, "enamel_dark", f, ang, r, 0.0, 0.0, hh, -0.54, 0.54, w, 0.04)
    for s in (-1, 1):
        for i in (-1, 1):
            breaker_front(k, f, ang, r, i * w / 4, w / 2 - 0.08, s * 0.54, s, i + s + 2)
    for d in (-0.3, 0.0, 0.3):
        part(k, "copper", f, ang, r, 0.0, hh + 0.06, hh + 0.14, d - 0.03, d + 0.03, w - 0.1)
        for i in (-1, 1):
            tube(k, "plat", f, ang, (r + d, i * 0.6, hh - 0.02), (r + d, i * 0.6, hh + 0.06), 0.06, 8)


def transformer(k, f, ang, r, w, hh):
    """3F low cover: transformer with cooling fins, three ribbed insulators and copper terminals."""
    part(k, "enamel", f, ang, r, 0.0, 0.08, 1.02, -0.42, 0.42, w - 0.36, 0.04)
    part(k, "enamel_dark", f, ang, r, 0.0, 0.0, 0.1, -0.6, 0.6, w, 0.02)
    part(k, "enamel_dark", f, ang, r, 0.0, 1.02, 1.1, -0.5, 0.5, w - 0.2, 0.02)
    for i in range(12):
        o = (i - 5.5) * (w - 0.5) / 11
        for s in (-1, 1):
            part(k, "plat_side", f, ang, r, o, 0.16, 0.94, *sorted((s * 0.42, s * 0.59)), 0.05)
    for s in (-1, 1):
        part(k, "hazard", f, ang, r, s * (w / 2 - 0.17), 0.45, 0.75, -0.25, 0.25, 0.03)
    for i in (-1, 0, 1):
        for j in range(3):
            tube(k, "plat", f, ang, (r, i * 0.7, 1.1 + j * 0.085), (r, i * 0.7, 1.15 + j * 0.085), 0.13 - j * 0.015, 12)
        tube(k, "copper", f, ang, (r, i * 0.7, 1.1), (r, i * 0.7, 1.42), 0.045, 8)


def power_walls(k, f):
    """3F: switch cabinets in rooms A and D, a one-line diagram in B; copper risers join them to the band on the wall."""
    def cabinet(a, i):
        part(k, "enamel_dark", f, a, R, 0.0, 0.0, 2.45, -0.14, 0.05, 0.94, 0.02)
        breaker_front(k, f, a, R, 0.0, 0.86, -0.14, -1, i)
        for o in (-0.2, 0.0, 0.2):
            part(k, "copper", f, a, R, o, 2.42, 3.42, -0.24, -0.18, 0.07)
    bank(k, f, 81.5, 98.0, cabinet)
    bank(k, f, 58.5, 76.5, cabinet, ((66.4, 68.6),))
    bank(k, f, 318.8, 331.5, cabinet)
    for a in (108.0, 117.0):                             # Diagram: a copper main, feeders, lit breakers.
        part(k, "recess", f, a, R, 0.0, 0.9, 2.5, -0.2, 0.05, 2.5, 0.03)
        part(k, "copper", f, a, R, 0.0, 2.2, 2.25, -0.215, -0.2, 2.2)
        for i in range(6):
            o, low = (i - 2.5) * 0.4, (1.15, 1.45, 1.3)[i % 3]
            part(k, "copper", f, a, R, o, low, 2.2, -0.215, -0.2, 0.03)
            part(k, "screen", f, a, R, o, 1.8, 1.92, -0.225, -0.2, 0.12)
            part(k, "plat", f, a, R, o, low - 0.12, low, -0.22, -0.2, 0.2)
    lamp_strip(k, f, 112.5)


# 2F: communication.

def comm_walls(k, f):
    """2F wall equipment, at most 0.25 m deep: a rack bank in room A, a signal wall in B, patch racks in D. Each has a
    lamp strip above it, which also lights the room (tools/bake places a light at every strip)."""
    def rack(a, i):
        part(k, "enamel_dark", f, a, R, 0.0, 0.0, 2.45, -0.2, 0.05, 0.94, 0.02)
        rack_front(k, f, a, R, 0.0, 0.84, -0.2, -1, i * 3 + int(a) // 20)
    bank(k, f, 81.5, 98.0, rack)
    bank(k, f, 58.5, 76.5, rack, ((66.4, 68.6),))
    bank(k, f, 318.8, 331.5, rack)
    for i, a in enumerate((106.6, 109.7, 115.3, 118.4)):  # Signal wall on both sides of the wall lamp.
        part(k, "recess", f, a, R, 0.0, 1.0, 2.5, -0.2, 0.05, 1.34, 0.03)
        trace(k, f, a, R, 0.0, 1.12, 1.15, 1.2, -0.21, (2, 1, 0, 1)[i])
    lamp_strip(k, f, 112.5)


# ---------------------------------------------------------------- Column and struts

def column(k):
    top = L.DOME_TOP + 1.0
    k.prism("Column", "enamel", 0, 0, L.F1, top, L.COLUMN_R, sides=8, bevel=0.15)
    k.col_prism("PillarColumn", 0, 0, L.F1, L.LID_Y, L.COLUMN_R, sides=8)
    for y in (2.0, 6.0, 10.0, 14.0, 18.0, 22.0, 26.0):
        k.prism("ColumnBand", "enamel_dark", 0, 0, y - 0.25, y + 0.25, L.COLUMN_R + 0.15, sides=8, bevel=0.05)
    for i in range(8):                               # Raised chamfered plates on every face.
        a = i * 45.0
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        for y0 in (0.5, 4.5, 8.5, 12.5, 16.5, 20.5, 24.5):
            k.vbox_c("ColumnPlate", "enamel", (ca * (L.COLUMN_R + 0.08), y0 + 1.5, sa * (L.COLUMN_R + 0.08)), (0.16, 2.6, 1.5),
                     0.06, yaw_deg=a)
    for a in (22.5, 112.5, 202.5, 292.5):            # Copper risers in the column's grooves.
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        rr = L.COLUMN_R / math.cos(math.pi / 8) + 0.05
        rc = L.COLUMN_R - 0.3                         # Top end bends back into the column.
        k.pipe("Riser", "copper", [(ca * rr, 0.0, sa * rr), (ca * rr, top, sa * rr), (ca * rc, top, sa * rc)], 0.28,
               flange_mat="flange",
               flange_every=4.0)
    # Branching struts under each upper floor (concept: Y-branches from the backbone to the balconies).
    for f in (L.F2, L.F3, L.F4):
        r_in = L.ATRIUM_R[f]
        for a in (30.0, 150.0, 270.0):
            ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
            foot = (ca * (L.COLUMN_R - 0.2), f - 3.2, sa * (L.COLUMN_R - 0.2))
            head = (ca * (r_in + 0.4), f - L.SLAB, sa * (r_in + 0.4))
            k.ramp("RampStrut", "enamel", foot, head, 0.9, thick=0.7, bevel=0.08)
            k.vbox_c("StrutKnee", "enamel_dark", (ca * (L.COLUMN_R + 0.3), f - 3.4, sa * (L.COLUMN_R + 0.3)), (1.0, 1.0, 1.4),
                     0.1, yaw_deg=a)


# ---------------------------------------------------------------- Wall, glazing, consoles, dome

def wall(k):
    k.ring_collision("WallShell", 0, 0, L.F1, L.LID_Y + 1, R, R + 1.0, sides=N)
    k.col_box("Clip", -R - 2, R + 2, L.LID_Y, L.LID_Y + 1, -R - 2, R + 2)
    k.ring("Wall", "wall_panel", 0, 0, L.F1, L.F4 + 0.9, R, R + 1.0, sides=N)
    for f in (L.F1, L.F2, L.F3):
        # Pilasters (purple-gray), doors and vertical lamp slots between them; floor numerals.
        for i in range(16):
            a = i * 22.5 + 11.25
            ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
            k.vbox_c("WallPilaster", "enamel", (ca * (R - 0.17), f + 2.0, sa * (R - 0.17)), (0.34, 4.0, 1.6), 0.1, yaw_deg=a)
            b = a + 11.25
            cb, sb = math.cos(math.radians(b)), math.sin(math.radians(b))
            if i % 4 == 1:
                k.vbox_c("WallDoor", "recess", (cb * (R - 0.03), f + 1.3, sb * (R - 0.03)), (0.06, 2.6, 1.8), 0.0, yaw_deg=b)
                k.vbox_c("WallDoor", "enamel_dark", (cb * (R - 0.12), f + 1.35, sb * (R - 0.12)), (0.22, 2.9, 2.4), 0.05,
                         yaw_deg=b)
            elif i % 2 == 0:
                k.vbox_c("WallLamp", "lamp", (cb * (R - 0.05), f + 2.0, sb * (R - 0.05)), (0.06, 1.2, 0.16), 0.0, yaw_deg=b)
        k.ring("WallBand", "enamel_dark", 0, 0, f + 3.3, f + 3.5, R - 0.2, R, sides=N)
    for f in (L.F1, L.F2, L.F3):                     # Big copper ducts on the wall (concept left).
        pts = k.arc(0, 0, R - 0.7, 120.0, 160.0, 5)
        k.pipe("WallDuct", "copper", wall_ends([(x, f + 2.9, z) for x, z in pts], R), 0.38, flange_mat="flange")
    # 4F: sill, bowed glazing with mullions, console bank.
    y0, y1 = L.GLAZING_Y
    k.ring("Sill", "enamel", 0, 0, L.F4, y0, R - 0.4, R + 0.5, sides=N)
    k.ring("Glazing", "glass", 0, 0, y0, y1, R + 0.1, R + 0.15, sides=N, bevel=0)
    for i in range(24):
        a = i * 15.0
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        k.vbox_c("Mullion", "enamel", (ca * (R + 0.1), (y0 + y1) / 2, sa * (R + 0.1)), (0.3, y1 - y0, 0.3), 0.04, yaw_deg=a)
    k.ring("Mullion", "enamel", 0, 0, 14.4, 14.6, R, R + 0.25, sides=N)
    k.ring("Mullion", "enamel", 0, 0, y1 - 0.2, y1 + 0.4, R - 0.3, R + 0.5, sides=N)
    for lo, hi in ((262.0, 338.0), (28.0, 70.0), (110.0, 205.0)):
        a = lo
        while a < hi - 4:
            b = min(hi, a + 10.0)
            # Up to the sill (they left a 1 m slot behind them). Low upright displays on the window side: the operators
            # look out over them, and they stay within 0.25 m above the collision.
            k.ring("Console", "enamel_dark", 0, 0, L.F4, L.F4 + 1.0, R - 1.5, R - 0.35, sides=N * 2, a0=a + 0.5, a1=b - 0.5)
            k.ring_collision("CoverConsole", 0, 0, L.F4, L.F4 + 1.0, R - 1.5, R, sides=N * 2, a0=a + 0.5, a1=b - 0.5)
            for i, da in enumerate((-0.28, 0.0, 0.28)):
                m = (a + b) / 2 + da * (b - a)
                part(k, "recess", L.F4, m, R, 0.0, 0.98, 1.25, -0.72, -0.64, 1.05, 0.02)
                trace(k, L.F4, m, R, 0.0, 0.9, 1.02, 0.2, -0.735, (i + int(a / 10)) % 3)
                part(k, "plat_side", L.F4, m, R, 0.0, 0.98, 1.025, -1.35, -0.95, 0.8, 0.01)
                part(k, "screen", L.F4, m, R, 0.3, 1.02, 1.03, -1.25, -1.05, 0.12)
            a = b
    k.pipe("WallDuct", "copper", wall_ends([(x, L.F4 + 3.6, z) for x, z in k.arc(0, 0, R - 0.5, 100.0, 150.0, 5)], R),
           0.3)


def wall_ends(pts, R):
    """Extend a wall-hugging run so both ends turn radially into the wall face at radius R."""
    out = []
    for (x, y, z) in (pts[0], pts[-1]):
        r = math.hypot(x, z)
        out.append((x * (R + 0.1) / r, y, z * (R + 0.1) / r))
    return [out[0]] + list(pts) + [out[1]]


def dome(k):
    r_in = L.COLUMN_R + 0.4
    y0, y1 = L.GLAZING_Y[1], L.DOME_TOP
    for i in range(16):
        a = i * 22.5
        k.radial_arch("DomeRib", "enamel", 0, 0, a, R + 0.4, r_in, y0, y1, 0.9, 0.7, segs=16)
    for i in range(16):
        a0, a1 = i * 22.5, (i + 1) * 22.5
        k.dome_panel("Roof", "roof", 0, 0, a0, a1, R + 0.4, r_in, y0, y1, 0.0, 0.12, segs=1, asegs=3)
        k.dome_panel("DomeGlass", "glass", 0, 0, a0, a1, R + 0.4, r_in, y0, y1, 0.12, 1.15, segs=6, asegs=3, thick=0.03)
        k.dome_panel("Roof", "roof", 0, 0, a0, a1, R + 0.4, r_in, y0, y1, 1.15, math.pi / 2, segs=3, asegs=3)
    # Collision: convex patches just outside the shell so rocket jumps from 4F stay under the glass.
    a, b = R + 0.4 - r_in, y1 - y0
    ts = [0.0, 0.35, 0.7, 1.05, math.pi / 2]
    for i in range(16):
        for j in range(4):
            pts = []
            for ang in (i * 22.5, (i + 1) * 22.5):
                ca, sa = math.cos(math.radians(ang)), math.sin(math.radians(ang))
                for t in (ts[j], ts[j + 1]):
                    for off in (0.05, 0.6):
                        r = (r_in + (a + off) * math.cos(t)) / math.cos(math.radians(11.25))
                        pts.append(to_bl(ca * r, y0 + (b + off) * math.sin(t), sa * r))
            k.hulls.append((k._unique("Glass" if j < 3 else "Clip"), pts))
    for t in (0.12, 0.6, 1.15):
        r = r_in + a * math.cos(t)
        y = y0 + b * math.sin(t)
        k.ring("DomeRing", "enamel", 0, 0, y - 0.2, y + 0.2, r - 0.5, r, sides=N)
    for i in range(24):                              # Lamp bars on the dome ring (concept: ivory lights).
        a = math.radians(i * 15.0 + 7.5)
        k.vbox_c("DomeLamp", "lamp", (math.cos(a) * (R - 0.3), y0 + 0.1, math.sin(a) * (R - 0.3)), (0.2, 0.06, 1.6), 0.0,
                 yaw_deg=i * 15.0 + 97.5)


# ---------------------------------------------------------------- Round 2c floor identity (Codex review)

def identity(k):
    """Tell the floors apart without reading numbers. The column
    changes equipment per floor (1F wiring, 2F comm modules, 3F distribution ring, a dish in the dome), the
    fake wall doors change frame per floor, the east shaft gets two full-height masts, and the west stairwell
    door is framed by one continuous portal through 1F-3F. Visual only; the column's collision prism stays,
    and nothing below 2.2 m sticks out more than 0.2 m from it."""
    cr = L.COLUMN_R / math.cos(math.pi / 8)          # Octagon corner radius.

    def on_face(a, d, y):                            # Point on column face a (deg), d m out, height y.
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        return (ca * (L.COLUMN_R + d), y, sa * (L.COLUMN_R + d))

    # 1F wiring: cable looms down two faces into floor ducts, junction boxes above head height.
    for a in (0.0, 180.0):
        for i, t in enumerate((-0.5, -0.25, 0.0, 0.25, 0.5)):
            ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
            tx, tz = -sa * t, ca * t
            top = 3.3 - 0.15 * abs(i - 2)                # Ends inside the wiring box (2.5-3.5 m).
            k.pipe("ColWiring", "hazard_dark", [(ca * (L.COLUMN_R + 0.12) + tx, 0.05, sa * (L.COLUMN_R + 0.12) + tz),
                                                (ca * (L.COLUMN_R + 0.12) + tx, top, sa * (L.COLUMN_R + 0.12) + tz)], 0.06)
        k.vbox_c("ColWiringBox", "enamel_dark", on_face(a, 0.3, 3.0), (0.6, 1.0, 1.6), 0.06, yaw_deg=a)
        k.vbox_c("ColWiringBox", "hazard", on_face(a, 0.61, 3.3), (0.02, 0.12, 1.2), 0.0, yaw_deg=a)
        k.vbox_c("ColWiringDuct", "grate_frame", on_face(a, 0.6, 0.03), (1.4, 0.06, 1.6), 0.02, yaw_deg=a)
    for a in (90.0, 270.0):
        k.vbox_c("ColWiringBox", "enamel_dark", on_face(a, 0.25, 2.8), (0.5, 1.4, 1.2), 0.05, yaw_deg=a)
    # 2F comm modules: ribbed boxes on four faces, short whip antennas on top.
    for a in (45.0, 135.0, 225.0, 315.0):
        k.vbox_c("ColComm", "plat", on_face(a, 0.45, 6.6), (0.9, 1.8, 1.3), 0.08, yaw_deg=a)
        for j in range(4):
            k.vbox_c("ColComm", "enamel_dark", on_face(a, 0.92, 6.0 + j * 0.4), (0.04, 0.12, 1.1), 0.0, yaw_deg=a)
        k.cyl("ColCommWhip", "flange", on_face(a, 0.45, 7.5), on_face(a, 0.45, 8.6), 0.03, sides=6)
    # 3F distribution ring: heavy collar with radial busbars dropping to the floor-band below.
    k.prism("ColRing", "enamel_dark", 0, 0, 10.2, 11.0, L.COLUMN_R + 1.3, sides=16, bevel=0.08)
    k.prism("ColRing", "plat_side", 0, 0, 10.0, 10.2, L.COLUMN_R + 1.1, sides=16, bevel=0.0)
    for i in range(8):
        a = i * 45.0 + 22.5
        p0 = on_face(a, 1.1, 10.1)
        p1 = on_face(a, -0.05, 8.7)                   # Lower end enters the column face.
        k.pipe("ColBusbar", "copper", [p0, p1], 0.09)
    # Dish above the clip (y >= LID_Y): seen up the atrium from every floor, unreachable.
    k.vbox_c("ColDishArm", "enamel_dark", on_face(300.0, 0.9, 25.2), (1.8, 0.35, 0.35), 0.03, yaw_deg=300.0)
    ca, sa = math.cos(math.radians(300.0)), math.sin(math.radians(300.0))
    c = (ca * (L.COLUMN_R + 2.0), 25.8, sa * (L.COLUMN_R + 2.0))
    k.cyl("ColDish", "plat", c, (c[0] + ca * 0.3, c[1] + 0.5, c[2] + sa * 0.3), 1.7, sides=24)
    k.cyl("ColDish", "flange", (c[0] + ca * 0.3, c[1] + 0.5, c[2] + sa * 0.3), (c[0] + ca * 0.9, c[1] + 1.5, c[2] + sa * 0.9),
          0.06, sides=8)
    # Light down the backbone from the bright top: two lamp strips in the column grooves, 4F down to 1F.
    for a in (112.5, 292.5):
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        k.vbox_c("ColLightStrip", "lamp", (ca * (cr - 0.05), 9.0, sa * (cr - 0.05)), (0.06, 14.0, 0.1), 0.0, yaw_deg=a)

    # Fake wall doors (outer wall), one frame language per floor: 1F square heavy, 2F chamfered, 3F lintel slots.
    for f in (L.F2, L.F3):
        for i in range(16):
            if i % 4 != 1:
                continue
            b = i * 22.5 + 22.5
            cb, sb = math.cos(math.radians(b)), math.sin(math.radians(b))
            tx, tz = -sb, cb
            if f == L.F2:
                for sgn in (-1, 1):
                    k.vbox_c("WallDoorF2", "enamel", (cb * (R - 0.2) + tx * sgn * 0.85, f + 2.55, sb * (R - 0.2) + tz * sgn * 0.85),
                             (0.24, 0.7, 0.7), 0.04, yaw_deg=b, pitch_deg=45.0)
            else:
                k.vbox_c("WallDoorF3", "enamel", (cb * (R - 0.2), f + 3.05, sb * (R - 0.2)), (0.26, 0.6, 3.0), 0.04, yaw_deg=b)
                for t in (-1.0, -0.5, 0.0, 0.5, 1.0):
                    k.vbox_c("WallDoorF3", "recess", (cb * (R - 0.34) + tx * t, f + 3.05, sb * (R - 0.34) + tz * t),
                             (0.02, 0.4, 0.12), 0.0, yaw_deg=b)
    # Per-floor wall band: plain (1F), double (2F), with a copper inlay (3F).
    k.ring("WallBandF2", "enamel_dark", 0, 0, L.F2 + 3.0, L.F2 + 3.1, R - 0.2, R, sides=N)
    k.ring("WallBandF3", "copper", 0, 0, L.F3 + 3.36, L.F3 + 3.44, R - 0.22, R - 0.18, sides=N, bevel=0)

    # East shaft: two masts from 1F to above 4F with a brace at every floor (orientation from anywhere).
    for z in (-SHZ, SHZ):                            # Stand 0.15 m out of the wall: too little for a collision that stops runners.
        k.vbox_c("ShaftMast", "enamel_dark", (24.6, 9.0, z), (0.5, 18.0, 0.5), 0.06)
        for f in (L.F2, L.F3, L.F4):
            k.vbox_c("ShaftMast", "enamel", (24.6, f + 2.6, z), (0.7, 0.4, 0.7), 0.05)
    for f in (L.F2, L.F3, L.F4):                     # Not at 1F: the teleporter gate stands there.
        k.vbox_c("ShaftMastBeam", "enamel_dark", (24.6, f + 3.4, 0.0), (0.3, 0.3, 2 * SHZ), 0.03)
    # West stairwell (room C inner door at 240 deg): one portal frame climbing 1F-3F through the slabs.
    door_a = L.ROOM_DOORS["C"]["in"][0][0]
    half = math.degrees(L.ROOM_DOORS["C"]["in"][0][1] / 2 / (L.ROOM_R - 0.4)) + 2.0
    rr = L.ROOM_R - 0.55
    for a in (door_a - half, door_a + half):
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        s = 1.0 if a > door_a else -1.0              # Sloped away from the door, so runners along the wall slide past.
        k.solid("StairPortal", "enamel", [(ca * q - sa * o, y, sa * q + ca * o) for y in (L.F1, L.F3 + 3.5)
                                          for q, o in ((rr - 0.15, -s * 0.3), (rr - 0.15, s * 0.3), (rr + 0.25, -s * 0.3), (rr + 0.25, s * 0.95))],
                "PillarStairPortal")
    for f in (L.F1, L.F2, L.F3):
        k.ring("StairPortal", "enamel", 0, 0, f + 3.0, f + 3.4, rr - 0.15, rr + 0.15, sides=N * 4, a0=door_a - half,
               a1=door_a + half)


SHZ = L.SHAFT_Z - 0.2


def light_well(k):
    """Light strips along the cut floor edges and the ramps that climb the well."""
    a_lo, a_hi = L.WELL_A
    for f, (c0, c1) in WELL_CUTS.items():
        k.ring("Guide", "guide", 0, 0, f - 0.05, f + 0.01, L.WELL_R0, L.WELL_R0 + 0.12, sides=N * 4, a0=c0, a1=c1,
               bevel=0)
        for a in (c0, c1):
            if a_lo < a < a_hi:                          # Edge of the offset platform inside the well.
                ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
                rm = (L.WELL_R0 + R) / 2
                k.vbox_c("Guide", "guide", (ca * rm, f - 0.02, sa * rm), (R - L.WELL_R0, 0.06, 0.12), 0.0, yaw_deg=a)
    for r0, r1, a0, a1, y0, y1 in L.WELL_RAMPS:
        arc_ramp(k, r0, r1, a0, a1, y0, y1)


def arc_ramp(k, r0, r1, a0, a1, y0, y1, thick=0.35, step=2.0, solid=False):
    """Curved ramp climbing from angle a0 to a1, one convex piece per step, with light strips along the open sides.
    It is solid down to the floor at y0 where a player could not stand under it, or everywhere (solid=True).
    Each collision piece starts below the previous one's surface: with flush ends the player's box caught on
    the seams and stopped (measured with the real player, walking); the same goes for the floor at the top."""
    n = max(1, math.ceil(abs(a1 - a0) / step))
    sign = 1.0 if a1 > a0 else -1.0
    xz = lambda a, r: (math.cos(math.radians(a)) * r, math.sin(math.radians(a)) * r)
    for i in range(n):
        ends = [(a0 + (a1 - a0) * t, y0 + (y1 - y0) * t) for t in (i / n, (i + 1) / n)]
        mx, mz = xz((ends[0][0] + ends[1][0]) / 2, (r0 + r1) / 2)
        low = solid or (ends[1][1] - y0 - thick < 1.9 and not L.in_well(mx, mz, y0))
        pts = []
        for a, y in ends:
            for r in (r0, r1):
                x, z = xz(a, r)
                pts += [to_bl(x, y, z), to_bl(x, y0 if low else y - thick, z)]
        hull(k, "WellRamp", "stair", pts)
        a, y = ends[0]
        buried = [to_bl(x, y - 0.33, z) for x, z in (xz(a - sign * 1.2, r) for r in (r0, r1))]
        if i == n - 1:                                            # Lip over the floor's edge, sinking into it.
            for da, dy in ((1.0, 0.01), (2.2, -0.05)):
                buried += [to_bl(x, y1 + dy, z) for x, z in (xz(a1 + sign * da, r) for r in (r0, r1))]
        k.hulls.append((k._unique("RampWell"), pts + buried))
        for r in (r0, r1):
            if r < R - 0.4:                                       # Not against the outer wall.
                rs = (r, r + 0.08) if r == r0 else (r - 0.08, r)
                hull(k, "Guide", "guide", [to_bl(x, y + d, z) for a, y in ends for x, z in (xz(a, q) for q in rs)
                                           for d in (0.012, -0.03)])


def hull(k, group, mat, pts):
    bm = bmesh.new()
    for p in pts:
        bm.verts.new(p)
    bmesh.ops.convex_hull(bm, input=bm.verts)
    k._append(group, mat, bm)


def build(k):
    materials(k)
    floors(k)
    stairs(k)
    rooms(k)
    column(k)
    wall(k)
    dome(k)
    identity(k)
    light_well(k)


def scene(k):
    r = L.ROOM_R - 0.46                                     # Atrium face of the corridor wall.
    a = math.radians(160.0)
    k.text("07 T1", (math.cos(a) * r, 6.9, math.sin(a) * r), 90.0 - 340.0, 1.4, "sign_paint")
    k.text("COMMAND TOWER", (math.cos(a) * r, 6.2, math.sin(a) * r), 90.0 - 340.0, 0.55, "sign_paint")
    for f, n in ((L.F1, "1"), (L.F2, "2"), (L.F3, "3")):
        for ang in (196.0, 275.0, 106.0):
            b = math.radians(ang)
            k.text(n, (math.cos(b) * r, f + 1.4, math.sin(b) * r), 90.0 - (ang + 180.0), 1.6, "paint_num")
    for ang in (196.0, 275.0):
        b = math.radians(ang)
        k.text("4", (math.cos(b) * (R - 0.45), L.F4 + 0.0 + 1.1, math.sin(b) * (R - 0.45)), 90.0 - (ang + 180.0), 1.2,
               "paint_num")
    mapscene.sun(k, (0.45, -0.55, 0.7), energy=4.5)
    ivory = (1.0, 0.94, 0.84)
    for f in (L.F1, L.F2, L.F3, L.F4):
        rr = 11.8 if f < L.F4 else 18.0
        for i in range(6):
            aa = math.radians(i * 60.0 + 30.0)
            mapscene.light(k, "Ring", "POINT", (math.cos(aa) * rr, f + 3.0, math.sin(aa) * rr), 260.0, ivory, 1.0)
    mapscene.light(k, "Atrium", "POINT", (0.0, 18.0, 6.0), 1500.0, ivory, 3.0)
    for f in (L.F1, L.F2, L.F3, L.F4):
        mapscene.light(k, "Shaft", "POINT", (21.0, f + 3.0, 0.0), 700.0, ivory, 1.0)
    mapscene.planet(k, (600, 1100, -900), 1000.0, tilt_deg=-20.0)
    mapscene.space_world()


VIEWS = {
    "tele": ((21.4, 1.7, -6.8), (24.6, 1.6, 0.0), 15.0),
    "teleexit": ((-19.0, 13.8, -15.0), (-6.0, 12.4, -6.0), 15.0),
    # Concept 07: upward wide view from the 2F corridor (west) toward the backbone and the east zigzag stairs.
    "concept": ((-10.5, 5.7, 7.5), (10.0, 12.0, -3.0), 12.0),
    "atrium": ((0.0, 1.7, 7.0), (0.0, 20.0, 0.0), 12.0),
    "obs": ((-12.0, 13.7, -14.0), (14.0, 14.5, 12.0), 14.0),
    "corridor": ((-2.0, 5.7, 11.8), (11.5, 5.2, -1.0), 14.0),
    # 2F rooms: rack bank (A), watch desk and signal wall (B).
    "wiring": ((8.0, 1.7, 15.5), (2.0, 1.2, 25.0), 13.0),
    "power": ((8.0, 9.7, 15.5), (2.0, 9.2, 25.0), 13.0),
    "comm": ((8.0, 5.7, 15.5), (2.0, 5.2, 25.0), 13.0),
    "watch": ((-4.0, 5.7, 14.5), (-10.0, 5.2, 23.0), 13.0),
    "room": ((-13.5, 5.7, 18.5), (-22.0, 4.5, -1.0), 13.0),
    "shaft": ((12.0, 5.7, 0.0), (22.0, 8.0, 0.0), 13.0),
    "cut2": ((0.0, 36.0, 0.0), (0.0, 0.0, 0.01), 18.0),
    "well": ((1.5, 1.7, -16.2), (5.0, 9.0, -23.0), 12.0),
    "wellTop": ((-1.0, 13.7, -16.2), (5.0, 2.0, -22.0), 12.0),
    # Round 2c floor identity: the column from the lobby, the east masts, the west stairwell portal.
    "column": ((-7.5, 1.7, 5.0), (0.0, 9.0, 0.0), 13.0),
    "masts": ((18.0, 1.7, 6.8), (24.0, 11.0, -3.0), 12.0),
    "portal": ((-2.5, 5.7, -11.2), (-7.5, 4.2, -11.2), 13.0),
}

def main():
    mapscene.run("tower2", L, build, VIEWS, scene, cutaway=("DomeRib", "Roof", "DomeGlass", "DomeRing", "DomeLamp", "Floor12",
                                                            "Deck12", "Floor8", "Deck8", "Fascia", "FasciaLamp", "Glazing",
                                                            "Mullion", "Sill", "Cabinet", "Console", "ConsoleScreen"),
                 plan=(0.0, 0.0, 56.0))


if __name__ == "__main__":
    main()
