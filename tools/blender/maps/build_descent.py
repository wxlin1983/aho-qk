"""Final Descent (descent), docs/MAP_R4_PLAN.md map 12: the last ore carrier, falling bow first into the storm.
The deck players walk on is plain convex collision; the ship around it is a picture without any. No lightmap yet.
Layout numbers: tools/layouts/descent.py. Run headless:

    blender -b -P tools/blender/maps/build_descent.py -- [--render <dir>] [--views concept,...|all]
        [--samples N] [--res WxH] [--glb <file.glb>] [--save <file.blend>]
"""
import math
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "blender"))
sys.path.insert(0, os.path.join(ROOT, "tools", "layouts"))

import mapscene  # noqa: E402
import descent as L  # noqa: E402

STRIPE = 0.5                                         # Width of the hazard paint on a deadly edge.
SLAB = 0.5


def materials(k):
    """Cold gray steel: the clouds are red, and a brown hull would melt into them."""
    k.mat("deck", "#3B3E43", metallic=0.25, roughness=0.75)
    k.mat("plat", "#6F767E", metallic=0.1, roughness=0.75)
    k.mat("wall_frame", "#535A63", metallic=0.25, roughness=0.7)     # Bulkheads and the hull below the deck.
    k.mat("stair", "#A2A7AC", metallic=0.05, roughness=0.8)
    k.mat("steel", "#5E666F", metallic=0.3, roughness=0.65)          # Plating of the ship.
    k.mat("steel_dark", "#30343A", metallic=0.4, roughness=0.6)      # Frames, coamings.
    k.mat("window", "#0F1216", metallic=0.5, roughness=0.18)
    k.mat("ember", "#7A1A0C", emission=0.5)                          # Fresh breaks, still hot. Out of reach.
    mapscene.room_mats(k, wall="#565C63", trim="#33373C", ceil="#40454B")


def deck_y(x):
    for (xa, ya), (xb, yb) in zip(L.PROFILE, L.PROFILE[1:]):
        if xa <= x <= xb:
            return ya + (yb - ya) * (x - xa) / (xb - xa)
    raise ValueError(x)


def paint(k, a, b, width_to):
    """Hazard stripes from a to b, both (x, y, z), on any slope; width_to: (dx, dz) toward the safe side."""
    n = max(2, round(math.dist(a, b) / 0.9))
    dx, dz = (c * STRIPE for c in width_to)
    at = lambda t: tuple(p + (q - p) * t for p, q in zip(a, b))
    for i in range(n):
        k.solid("Edge", "hazard" if i % 2 else "hazard_dark",
                [(x + sx, y + d, z + sz) for x, y, z in (at(i / n), at((i + 1) / n)) for sx, sz in ((0.0, 0.0), (dx, dz)) for d in (-0.03, 0.02)])


def paint_deck_side(k, xa, xb, z, inward):
    cuts = sorted({xa, xb} | {x for x, _ in L.PROFILE if xa < x < xb})
    for a, b in zip(cuts, cuts[1:]):
        paint(k, (a, deck_y(a), z), (b, deck_y(b), z), (0.0, inward))


def slope(k, name, mat, x0, x1, z0, z1, y0, y1, fill=True):
    """Ramp falling toward +x, on solid hull."""
    k.stairs(name, mat, x0, x1, z0, z1, y1, y0, "west", ramp=True)
    if fill:
        k.block("WallHull", "wall_frame", x0, x1, L.KEEL_Y, y1 - 0.2, z0, z1, bevel=0.0)


def hull(k):
    z0, z1 = L.DECK_Z
    for i, ((xa, ya), (xb, yb)) in enumerate(zip(L.PROFILE, L.PROFILE[1:])):
        if ya == yb:
            k.block("FloorDeck", "deck", xa, xb, L.KEEL_Y, ya, z0, z1, bevel=0.0)
        else:
            slope(k, f"Deck{i}", "deck", xa, xb, z0, z1, ya, yb)
    slope(k, "PortSlope", "deck", 26.0, 34.0, *L.PORT_SLOPE_Z, 3.0, 0.0)
    x0, x1, bz0, bz1, y = L.BOW
    k.block("FloorBow", "deck", x0, x1, L.KEEL_Y, y, bz0, bz1, bevel=0.0)
    k.solid("Keel", "wall_frame", [(x, yy, z) for yy, i in ((L.KEEL_Y, 0.0), (-9.0, 5.0)) for x in (-38.0 + i, 42.0 - i) for z in (z0 + i * 0.8, z1 - i * 0.8)])
    # Deadly edges: starboard side between the bridges, the bow, the port slope.
    ux0, ux1 = L.UPPER_RAMP[:2]
    for a, b in ((L.PROFILE[0][0], ux0), (ux1, L.UPPER_BRIDGE[0]), (L.UPPER_BRIDGE[1], L.LOWER_BRIDGE[0]), (L.LOWER_BRIDGE[1], 34.0)):
        paint_deck_side(k, a, b, z1, -1)
    paint(k, (26.0, 3.0, L.PORT_SLOPE_Z[0]), (34.0, 0.0, L.PORT_SLOPE_Z[0]), (0, 1))
    paint(k, (x0, y, bz0), (x1, y, bz0), (0, 1))
    paint(k, (x0, y, bz1), (x1, y, bz1), (0, -1))
    paint(k, (x1, y, bz0), (x1, y, bz1), (-1, 0))
    paint(k, (x0, y, z1), (x0, y, L.LOWER_RAMP[2]), (1, 0))


def ribs(k):
    for x, z0, z1 in L.RIBS:
        xa, xb = x - L.RIB_T / 2, x + L.RIB_T / 2
        k.solid("Rib", "wall_frame", [(xx, yy, z) for xx in (xa, xb) for z in (z0, z1) for yy in (deck_y(xb) - 0.3, deck_y(xx) + L.RIB_H)], "WallRib")
        for xx, s in ((xa, -1), (xb, 1)):            # Flanges of the broken frame.
            for zz in (z0 + 0.3, (z0 + z1) / 2, z1 - 0.3):
                k.vbox("Rib", "steel_dark", min(xx, xx + s * 0.07), max(xx, xx + s * 0.07), deck_y(xx) - 0.05, deck_y(xx) + L.RIB_H - 0.05, zz - 0.14, zz + 0.14, 0.02)
    for x, z, w, d, y, h in L.CRATES:
        mapscene.crate(k, x, z, w, d, h, y=y, collide_inset=0.1)


def rooms(k):
    room = lambda name, b, **kw: mapscene.room(k, name, *b[:4], b[4], b[5], **kw)
    a, b, c = L.CABINS["A"], L.CABINS["B"], L.CABINS["C"]
    zc = sum(L.CORRIDOR_Z) / 2
    room("Bridge", L.BRIDGE, doors={"e": [(-5.0, 3.5), (5.0, 3.5), (0.0, 4.0, 3.4, 1.0)], "n": [(-33.0, 3.0)]})
    room("Vestibule", L.VESTIBULE, doors={"e": [(-12.2, 3.6)]}, walls="nwe", pilasters=99)
    room("CabinA", a, doors={"w": [(-12.2, 3.6)], "s": [(-23.5, 3.5)], "e": [(zc, 4.0)]})
    room("CabinB", b, doors={"w": [(zc, 4.0)], "s": [(-1.0, 4.0)], "e": [(zc, 4.0)]})
    room("CabinC", c, doors={"w": [(zc, 4.0)], "s": [(22.0, 3.5)], "e": [(-13.5, 3.5)]})
    k.block("FloorBridge", "deck", -38.0, -28.0, L.KEEL_Y, 9.0, -14.4, 10.4, bevel=0.0)
    for x0, x1, y in ((-28.0, -19.0, 9.0), (-9.0, 7.0, 6.0), (14.0, 26.0, 3.0)):
        k.block("FloorCabin", "deck", x0, x1, L.KEEL_Y, y, -20.4, -8.0, bevel=0.0)
    for i, (x0, x1, ya, yb, top) in enumerate(L.CORRIDORS):
        mapscene.room(k, f"Corridor{i}", x0, x1, *L.CORRIDOR_Z, yb, top - yb, walls="ns", pilasters=99)
        slope(k, f"Corridor{i}", "stair", x0, x1, *L.CORRIDOR_Z, ya, yb)
    k.vbox("RoomTrim", "room_trim", 6.5, 7.03, 9.6, 10.42, -8.5, -7.97, 0.0)      # Covers the bevelled corner seam.
    # Close the tall corridors above the lower cabins, and the recesses between the corridors and the deck.
    k.block("WallEnd", "room_wall", -9.0, -8.6, 10.0, 13.0, -16.9, -12.1, bevel=0.0)
    k.block("WallEnd", "room_wall", 14.0, 14.4, 6.5, 10.4, -20.4, -12.1, bevel=0.0)
    k.block("WallRecess", "wall_frame", -19.0, -9.0, L.KEEL_Y, 13.0, -12.1, -8.0, bevel=0.0)
    k.block("WallRecess", "wall_frame", 7.0, 14.0, L.KEEL_Y, 6.5, -12.1, -8.0, bevel=0.0)
    k.block("WallUpperworks", "wall_frame", 14.4, 26.0, 6.9, 10.4, -20.4, -12.1, bevel=0.0)


def gantry(k):
    x0, x1, z0, z1, y = L.GANTRY
    k.block("FloorGantry", "plat", x0, 14.0, y - SLAB, y, z0, z1, bevel=0.0)
    k.block("FloorGantry", "plat", 14.0, 26.0, y - 0.1, y, z0, z1, bevel=0.0)
    k.block("FloorGantry", "plat", 26.0, x1, y - SLAB, y, z0, z1, bevel=0.0)
    rx0, rx1, rz0, rz1 = L.GANTRY_RAMP
    k.stairs("GantryRamp", "stair", rx0, rx1, rz0, rz1, 6.0, y, "east", edge_mat="guide", ramp=True)
    lx0, lx1, lz0, lz1 = L.GANTRY_LANDING
    k.block("PlatLanding", "plat", lx0, lx1, 4.0, y, lz0, lz1, bevel=0.0)
    mapscene.edge_line(k, lx1 + 0.1, x1, z1 - 0.06, z1 - 0.06, y)
    mapscene.edge_line(k, x1 - 0.06, x1 - 0.06, z0, z1, y)
    mapscene.edge_line(k, 26.0, x1, z0 + 0.06, z0 + 0.06, y)
    mapscene.edge_line(k, lx0, lx1, lz1 - 0.06, lz1 - 0.06, y)


def starboard(k):
    for name, (x0, x1, z0, z1, y) in (("Upper", L.UPPER), ("Lower", L.LOWER)):
        k.block(f"Floor{name}", "plat", x0, x1, y - SLAB, y, z0, z1, bevel=0.0)
        k.solid("Pod", "wall_frame", [(x, yy, z) for yy, i in ((y - SLAB, 0.2), (y - 5.0, 3.0)) for x in (x0 + i, x1 - i) for z in (z0 + i, z1 - i)], f"Wall{name}")
        paint(k, (x0, y, z1), (x1, y, z1), (0, -1))
    ux0, ux1, uz0, uz1, uy = L.UPPER
    lx0, lx1, lz0, lz1, ly = L.LOWER
    a, b, za, zb = L.UPPER_RAMP
    k.stairs("UpperRamp", "stair", a, b, za, zb, uy, 9.0, "north", edge_mat=None, ramp=True)
    paint(k, (ux0, uy, zb), (ux0, uy, uz1), (1, 0))
    for x, s in ((a, 1), (b, -1)):                   # Side edges of the ramp over the gap.
        paint(k, (x, 9.0, za), (x, uy + (9.0 - uy) * (zb - uz0) / (zb - za), uz0), (s, 0))
    paint(k, (a, 9.0 - 3.0 * 4 / 6, uz0), (a, uy, zb), (1, 0))
    paint(k, (ux1, uy, uz0), (ux1, uy, uz1), (-1, 0))
    paint(k, (b, uy, uz0), (L.UPPER_BRIDGE[0], uy, uz0), (0, 1))
    paint(k, (lx0, ly, lz0), (lx0, ly, lz1), (1, 0))
    paint(k, (lx1, ly, L.LOWER_RAMP[3]), (lx1, ly, lz1), (-1, 0))
    paint(k, (lx0, ly, lz0), (L.LOWER_BRIDGE[0], ly, lz0), (0, 1))
    paint(k, (L.LOWER_BRIDGE[1], ly, lz0), (lx1, ly, lz0), (0, 1))
    for (x0, x1), y in ((L.UPPER_BRIDGE, uy), (L.LOWER_BRIDGE, ly)):
        k.block("FloorBridgeway", "stair", x0, x1, y - SLAB, y, 8.0, 12.0, bevel=0.0)
        for x, s in ((x0, 1), (x1, -1)):
            paint(k, (x, y, 8.0), (x, y, 12.0), (s, 0))
    x0, x1, z0, z1 = L.LOWER_RAMP
    k.stairs("LowerRamp", "stair", x0, x1, z0, z1, 0.0, ly, "west", ramp=True)
    for z, s in ((z0, 1), (z1, -1)):
        paint(k, (x0, ly, z), (x1, 0.0, z), (0, s))


# ---------------------------------------------------------------- The ship around the playable deck. No collision: the
# outer walls (L.BOUNDS) end inside the hull, and everything down there lies below the kill height.

STERN, STEM = -54.0, 70.0
BEAM = [(-54.0, 16.0), (-42.0, 22.5), (-28.0, 26.0), (26.0, 26.0), (34.0, 25.6), (44.0, 24.6), (53.0, 18.0), (62.0, 9.5), (70.0, 0.5)]
FRAME = 4.0                                          # Distance between the ship's frames.
ROWS = 8                                             # Hull plates from the gunwale down to the keel.


def lerp_table(table, x):
    for (xa, ya), (xb, yb) in zip(table, table[1:]):
        if x <= xb:
            return ya + (yb - ya) * max(0.0, x - xa) / (xb - xa)
    return table[-1][1]


def smooth(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def hull_point(x, side, row, out=0.0):
    """Point on the hull: row 0 is the gunwale, ROWS the keel; side -1 port, 1 starboard; out: meters outward."""
    a = row / ROWS * math.pi / 2
    deck = lerp_table([(-20.0, 9.0), (34.0, 0.0)], x)
    top = deck - 1.6 + 8.5 * smooth(46.0, STEM, x)   # The bow rises to a point under the eye of the storm.
    keel = deck * 0.5 - 21.0 + 10.0 * smooth(44.0, STEM, x)
    y = keel + (top - keel) * (1.0 - math.sin(a)) ** 0.8
    z = (lerp_table(BEAM, x) + out) * max(0.0, math.cos(a)) ** 0.4
    return x + row / ROWS * -5.0 * smooth(50.0, STEM, x), y, side * z


def beam(k, group, mat, a, b, w, h=None):
    """Straight bar from a to b, w wide and h deep."""
    h = h or w
    d = [q - p for p, q in zip(a, b)]
    n = math.sqrt(sum(c * c for c in d))
    d = [c / n for c in d]
    ref = (0.0, 1.0, 0.0) if abs(d[1]) < 0.9 else (1.0, 0.0, 0.0)
    cross = lambda u, v: (u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0])
    s = cross(d, ref)
    m = math.sqrt(sum(c * c for c in s))
    s = [c / m for c in s]
    u = cross(s, d)
    k.solid(group, mat, [tuple(p[i] + s[i] * i1 * w / 2 + u[i] * i2 * h / 2 for i in range(3)) for p in (a, b) for i1 in (-1, 1) for i2 in (-1, 1)])


def drum(k, group, mat, a, b, ra, rb, sides=16):
    """Round bar or cone between two points; the axis must not be vertical unless it is exactly so."""
    d = [q - p for p, q in zip(a, b)]
    n = math.sqrt(sum(c * c for c in d))
    d = [c / n for c in d]
    s = (1.0, 0.0, 0.0) if abs(d[1]) > 0.99 else (d[2], 0.0, -d[0])
    m = math.sqrt(sum(c * c for c in s))
    s = [c / m for c in s]
    u = (s[1] * d[2] - s[2] * d[1], s[2] * d[0] - s[0] * d[2], s[0] * d[1] - s[1] * d[0])
    k.solid(group, mat, [tuple(p[i] + r * (s[i] * math.cos(t) + u[i] * math.sin(t)) for i in range(3))
                         for p, r in ((a, ra), (b, rb)) for t in (math.tau * j / sides for j in range(sides))])


def shell(k):
    """Outer plating. To starboard the upper rows are gone along the platforms; everywhere a few plates are missing."""
    rng = random.Random(5)
    n = round((STEM - STERN) / FRAME)
    xs = [STERN + FRAME * i for i in range(n + 1)]
    for side in (-1, 1):
        for i, (xa, xb) in enumerate(zip(xs, xs[1:])):
            for r in range(ROWS):
                lost = rng.random()
                if side > 0 and -26.0 < xa < 34.0 and (r < 2 or lost < 0.75 - 0.1 * r):
                    continue
                if lost < (0.30 if r > 4 else 0.05):
                    continue
                lap = 0.1 * ((i + r) % 2)            # Neighbours overlap, so the seams show from far away.
                k.solid("Shell", "steel" if r < 5 else "steel_dark", [hull_point(x, side, row, o + lap) for x, row in ((xa, r), (xb, r), (xb, r + 1), (xa, r + 1)) for o in (0.0, -0.22)])
        for x in xs[:-1]:
            for r in range(0 if side < 0 or not -26.0 < x < 38.0 else 2, ROWS):
                beam(k, "Rib", "steel_dark", hull_point(x, side, r, -0.5), hull_point(x, side, r + 1, -0.5), 0.45, 0.8)
        for xa, xb in zip(xs, xs[1:]):
            if side < 0 or not -26.0 <= xa < 34.0:
                beam(k, "Rib", "steel_dark", hull_point(xa, side, 0), hull_point(xb, side, 0), 0.7, 0.9)
            beam(k, "Rib", "steel_dark", hull_point(xa, side, 3, 0.15), hull_point(xb, side, 3, 0.15), 0.3, 0.5)
    for x in xs[1:-1:2]:                             # Floor frames, seen through the gaps in the deck.
        a, b = hull_point(x, -1, 5, -0.6), hull_point(x, 1, 5, -0.6)
        beam(k, "Rib", "steel_dark", a, b, 0.4, 0.9)
    beam(k, "Rib", "steel_dark", (STEM - 3.0, 7.0, 0.0), (STEM - 10.0, -11.0, 0.0), 1.2, 1.6)
    for side in (-1, 1):
        beam(k, "Rib", "steel_dark", (-50.0, -12.8, side * 5.0), (48.0, -16.0, side * 5.0), 0.7, 1.2)


def torn_ribs(k):
    """Frames that outlived the starboard plating: they stand beside the platforms like the bones of a whale."""
    steps = (9, 6, 8, 3, 7, 9, 5, 8, 2, 6, 9, 4, 7, 3)
    for i, n in enumerate(steps):
        x = -25.5 + 4.4 * i
        foot = hull_point(x, 1, 3)
        arch = lambda j: (x + 0.03 * j * j, foot[1] + 2.0 * j, 23.0 + 3.2 * math.cos(j * 0.095))      # Never inside L.BOUNDS.
        at = arch(0)
        for j in range(n + 3):
            to = arch(j + 1)
            w = 0.75 - 0.035 * j
            beam(k, "Rib", "steel_dark", at, to, w, w * 1.35)
            at = to
        k.solid("Rib", "ember", [(at[0] + a * 0.2, at[1] - 0.05 + 0.35 * t, at[2] + b * 0.26 * (1 - t)) for a in (-1, 1) for b in (-1, 1) for t in (0, 1)])


def foredeck(k):
    """The deck ahead of the bow platform is gone: bare beams run on to the stem."""
    for x in (46.0, 50.0, 54.0, 58.0, 62.0):
        a, b = hull_point(x, -1, 1), hull_point(x, 1, 1)
        beam(k, "Rib", "steel_dark", a, b, 0.5, 0.8)
    for z in (-0.55, 0.0, 0.55):
        beam(k, "Rib", "steel_dark", (41.5, -2.6, z * 24.0), (64.0, 0.6, z * 8.0), 0.5, 0.9)
    for x, z in ((56.0, -4.0), (56.0, 4.0)):         # Anchor winches, still bolted to the beams.
        drum(k, "Rib", "steel", (x, 1.4, z - 1.6), (x, 1.4, z + 1.6), 1.1, 1.1)
        for e in (-1.7, 1.7):
            drum(k, "Rib", "steel_dark", (x, 1.4, z + e - 0.1), (x, 1.4, z + e + 0.1), 1.5, 1.5)


def tower(k):
    """The bridge tower on the roof of the red armor room: what tells the ship's stern from anywhere on the deck."""
    def floor(x0, x1, z, y0, y1, rake=0.0, solid=True):
        k.solid("Tower", "steel", [(x + (rake if x == x1 and y == y0 else 0.0), y, s * (z - (0.6 if y == y1 else 0.0))) for x in (x0, x1) for y in (y0, y1) for s in (-1, 1)])
        if solid:                                    # A plain box: rockets hit it, and no slope can hold a player.
            k.col_box("WallTower", x0 + 0.05, x1 - 0.05, y0, y1, -z + 0.7, z - 0.7)
        k.vbox("Tower", "steel_dark", x0 - 0.25, x1 + 0.35 + max(0.0, rake), y1, y1 + 0.35, -z - 0.1, z + 0.1, 0.06)
    floor(-37.6, -29.4, 9.6, 14.4, 17.9, 0.9)
    floor(-37.4, -30.6, 7.4, 18.25, 21.6, 0.7)
    floor(-38.0, -30.4, 13.4, 21.95, 25.4, -0.9, solid=False)      # Bridge deck with its wings, over the outer lid.
    for z0, z1, x, y, n in ((-12.6, 12.6, -30.4, 24.0, 13), (-6.4, 6.4, -30.25, 20.2, 7)):
        w = (z1 - z0) / n
        for i in range(n):                           # Raked window bands.
            a = z0 + w * i
            k.solid("Tower", "window", [(x + dx + lean * dy, y + dy, z) for dx in (-0.3, 0.16) for dy in (-0.75, 0.75) for z in (a + 0.12, a + w - 0.12)
                                        for lean in ((0.12 if x < -30.3 else -0.2),)])
    for z in (-6.0, -2.0, 2.0, 6.0):
        k.solid("Tower", "steel_dark", [(x, y, z + o) for x, y in ((-28.9, 14.45), (-29.3, 17.9), (-29.6, 14.45), (-29.9, 17.9)) for o in (-0.25, 0.25)])
    beam(k, "Mast", "steel_dark", (-35.0, 25.4, 0.0), (-37.5, 41.0, 0.0), 0.9)
    for y, half in ((30.0, 5.0), (33.5, 3.4), (37.0, 1.8)):
        x = -35.0 - 2.5 * (y - 25.4) / 15.6
        beam(k, "Mast", "steel_dark", (x, y, -half), (x, y, half), 0.35)
    beam(k, "Mast", "steel_dark", (-36.0, 25.6, 9.0), (-36.4, 32.0, 9.0), 0.3)
    drum(k, "Mast", "steel", (-34.6, 28.0, -8.0), (-33.6, 28.4, -8.0), 0.5, 2.2)
    beam(k, "Mast", "steel_dark", (-34.8, 25.5, -8.0), (-34.8, 28.0, -8.0), 0.4)
    for z in (-8.5, 8.5):                            # Funnels behind the tower.
        k.solid("Tower", "steel", [(x - t * 2.0, 8.0 + 18.0 * t, z + s * (2.6 - 0.5 * t)) for x in (-49.5, -42.5) for t in (0, 1) for s in (-1, 1)])
        k.solid("Tower", "steel_dark", [(x - 2.2 - t * 0.1, 26.0 + 1.3 * t, z + s * 2.3) for x in (-49.9, -42.3) for t in (0, 1) for s in (-1, 1)])
    k.solid("Tower", "steel_dark", [(x, y, s * z) for x, z in ((-54.0, 14.5), (-38.6, 21.0)) for y in (5.0, 8.0) for s in (-1, 1)])        # Aft deck.
    for z in (-10.5, 0.0, 10.5):                     # Dead engines.
        drum(k, "Tower", "steel", (-50.0, -3.0, z), (-56.0, -3.0, z), 3.6, 3.9, 20)
        drum(k, "Tower", "steel_dark", (-56.0, -3.0, z), (-63.0, -3.0, z), 3.4, 5.2, 20)


def porthole(k, x, y, z, side):
    """Round window in a wall that faces +z (side 1) or -z (side -1)."""
    drum(k, "Port", "steel_dark", (x, y, z - 0.05 * side), (x, y, z + 0.09 * side), 0.52, 0.46, 14)
    drum(k, "Port", "window", (x, y, z), (x, y, z + 0.11 * side), 0.33, 0.33, 14)


def deckhouses(k):
    """Turns the cabins into deckhouses: coamings, portholes, pipes, and gear on the roofs that nobody can reach."""
    z = -8.0
    for x0, x1, top, y0 in ((-28.4, -9.0, 13.0, 9.0), (-9.0, 7.0, 10.4, 6.0)):
        k.solid("Coaming", "steel_dark", [(x, y, zz) for x in (x0, x1) for y, zz in ((top - 0.55, z), (top - 0.35, z + 0.24), (top + 0.12, z + 0.24), (top + 0.12, z - 0.5))])
        for x in (x0 + 0.3, x1 - 0.3):
            k.vbox("Coaming", "steel_dark", x - 0.25, x + 0.25, y0 - 0.1, top - 0.4, z - 0.05, z + 0.12, 0.04)
    for x in (-27.0, -20.4, -17.2, -14.0, -10.8):
        porthole(k, x, 11.4, z, 1)
    for x in (-7.2, -4.6, 2.4, 5.0):
        porthole(k, x, 8.5, z, 1)
    for x0, x1, y in ((-19.0, -9.2, 12.1), (-8.8, -3.6, 9.55), (1.4, 6.8, 9.55)):       # Pipes under the coaming.
        drum(k, "Pipe", "steel", (x0, y, z + 0.1), (x1, y, z + 0.1), 0.11, 0.11, 8)
        for e in (x0 + 0.05, (x0 + x1) / 2, x1 - 0.05):
            drum(k, "Pipe", "steel_dark", (e - 0.06, y, z + 0.1), (e + 0.06, y, z + 0.1), 0.16, 0.16, 8)
    k.solid("Coaming", "steel_dark", [(x, y, zz) for x in (14.4, 26.1) for y, zz in ((9.85, -12.1), (10.05, -11.86), (10.52, -11.86), (10.52, -12.6))])
    for x in (15.6, 18.4, 21.2, 24.0):
        porthole(k, x, 9.0, -12.1, 1)
    zc = -14.2
    for x, y, w, d, h in ((-24.0, 13.0, 3.4, 5.0, 1.3), (-13.5, 13.0, 4.4, 3.0, 1.0), (-2.5, 10.4, 5.0, 4.0, 1.4), (4.2, 10.4, 1.8, 6.5, 0.9), (18.5, 10.4, 4.4, 4.0, 1.3), (23.6, 10.4, 1.6, 5.0, 1.9)):
        k.solid("RoofGear", "steel", [(x + sx * (w / 2 - i), y + yy, zc + sz * (d / 2 - i)) for yy, i in ((-0.05, 0.0), (h - 0.3, 0.0), (h, 0.3)) for sx in (-1, 1) for sz in (-1, 1)])
        k.col_box("WallRoof", x - w / 2, x + w / 2, y, y + h, zc - d / 2, zc + d / 2)
        for t in (-0.3, 0.0, 0.3):
            k.vbox("RoofGear", "steel_dark", x + t * w - 0.12, x + t * w + 0.12, y, y + h - 0.35, zc - d / 2 - 0.06, zc + d / 2 + 0.06, 0.02)
    for x in (-18.5, 8.8, 13.0):                     # Cowl vents.
        y = 13.0 if x < 0 else 10.4
        k.prism("RoofGear", "steel", x, -13.0, y, y + 1.6, 0.4, sides=10, bevel=0.0)
        drum(k, "RoofGear", "steel", (x - 0.3, y + 1.7, -13.0), (x + 0.75, y + 1.85, -13.0), 0.45, 0.72, 12)


def deck_details(k):
    """Everything here is flush: no more than 2 cm over the deck."""
    def plate(mat, x0, x1, z0, z1, up):              # Follows the slope; x0..x1 must not cross a bend.
        k.solid("DeckPlate", mat, [(x, deck_y(x) + d, z) for x in (x0, x1) for z in (z0, z1) for d in (-0.02, up)])
    for x0, x1, z0, z1 in ((-19.4, -15.6, 2.0, 6.0), (-10.6, -6.8, -5.5, -1.5), (6.0, 10.0, 1.5, 5.5), (14.8, 18.6, -5.8, -1.8)):      # Cargo hatches.
        plate("steel_dark", x0, x1, z0, z1, 0.008)
        plate("steel", x0 + 0.25, x1 - 0.25, z0 + 0.25, (z0 + z1) / 2 - 0.04, 0.016)
        plate("steel", x0 + 0.25, x1 - 0.25, (z0 + z1) / 2 + 0.04, z1 - 0.25, 0.016)


def surroundings(k):
    x0, x1, z0, z1 = L.BOUNDS
    k.col_box("Clip", x0, x1, L.LID_Y, L.LID_Y + 1.0, z0, z1)
    for a, b, c, d in ((x0 - 1, x0, z0, z1), (x1, x1 + 1, z0, z1), (x0, x1, z0 - 1, z0), (x0, x1, z1, z1 + 1)):
        k.col_box("Clip", a, b, -40.0, L.LID_Y + 1.0, c, d)


def build(k):
    materials(k)
    hull(k)
    rooms(k)
    gantry(k)
    starboard(k)
    ribs(k)
    shell(k)
    torn_ribs(k)
    foredeck(k)
    tower(k)
    deckhouses(k)
    deck_details(k)
    surroundings(k)


def scene(k):
    mapscene.sun(k, (-0.35, -0.55, 0.75), energy=5.0)
    mapscene.space_world()


VIEWS = {
    "concept": ((-27.0, 10.6, 5.0), (20.0, 10.0, 1.0), 20.0),
    "reverse": ((41.0, 1.6, 4.0), (-20.0, 9.0, 0.0), 20.0),
    "aerial": ((46.0, 40.0, 52.0), (0.0, 3.0, 0.0), 34.0),
}

if __name__ == "__main__":
    mapscene.run("descent", L, build, VIEWS, scene, cutaway=("Tower", "Mast", "Coaming", "RoofGear"), plan=(2.0, 0.0, 88.0))
