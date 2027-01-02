"""Mooring Yard (mooring) after docs/MOORING_LOOK.md: five hulls in open space, joined by jump pads and gaps.
Gray box of round 1: final sizes and collision, simple hulls in the chosen colors, no lightmap yet.
Layout numbers: tools/layouts/mooring.py. Run headless:

    blender -b -P tools/blender/maps/build_mooring.py -- [--render <dir>] [--views concept,...|all]
        [--samples N] [--res WxH] [--glb <file.glb>] [--save <file.blend>]
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "blender"))
sys.path.insert(0, os.path.join(ROOT, "tools", "layouts"))

import mapscene  # noqa: E402
import mooring as L  # noqa: E402

STRIPE = 0.5                                         # Width of the hazard paint on a deadly edge.
SLAB = 0.5


def materials(k):
    """Art direction of the brief: olive-gray hulls, dark barge deck, sand decks, pale ramps; chalk white is for the
    long boom alone."""
    k.mat("deck", "#4B4D48", metallic=0.25, roughness=0.75)
    k.mat("plat", "#77705F", metallic=0.1, roughness=0.75)
    k.mat("wall_frame", "#5E6353", metallic=0.25, roughness=0.7)     # Hulls.
    k.mat("stair", "#8C8470", metallic=0.05, roughness=0.8)
    k.mat("boom", "#C8C5BA", metallic=0.1, roughness=0.7)
    k.mat("joint", "#33363A", metallic=0.4, roughness=0.6)
    k.mat("crate", "#6E6A57", metallic=0.2, roughness=0.75)
    k.mat("crate_frame", "#4E4C40", metallic=0.3, roughness=0.7)


def slab(k, name, mat, x0, x1, z0, z1, y, holes=()):
    """Deck of SLAB thickness with rectangular openings."""
    xs = sorted({x0, x1} | {v for h in holes for v in h[:2]})
    zs = sorted({z0, z1} | {v for h in holes for v in h[2:]})
    for xa, xb in zip(xs, xs[1:]):
        for za, zb in zip(zs, zs[1:]):
            xm, zm = (xa + xb) / 2, (za + zb) / 2
            if not any(h[0] < xm < h[1] and h[2] < zm < h[3] for h in holes):
                k.block(name, mat, xa, xb, y - SLAB, y, za, zb, bevel=0.0)


def striped(k, x0, x1, z0, z1, y, sides="nsew"):
    """Hazard paint along the deadly sides of a deck."""
    s = STRIPE
    for c, box, along in (("n", (x0, x1, z0, z0 + s), "x"), ("s", (x0, x1, z1 - s, z1), "x"),
                          ("w", (x0, x0 + s, z0, z1), "z"), ("e", (x1 - s, x1, z0, z1), "z")):
        if c in sides:
            mapscene.hazard_stripes(k, "Edge", *box, y, along=along, width=0.9)


def barge(k):
    x0, x1, z0, z1, y = L.BARGE
    h0, h1, hz0, hz1, hy = L.HOLD
    top = y - SLAB
    # Half a body wider than the ramps, or whoever hugs a ramp's side stops against the deck.
    holes = [(min(a, b), max(a, b), max(za - 0.5, hz0), min(zb + 0.5, hz1)) for a, b, za, zb in L.HOLD_RAMPS]
    slab(k, "FloorDeck", "deck", x0, x1, z0, z1, y, holes)
    # Hull around the hold. The door is a 4 m deep passage through the north side.
    dx, dw = L.HOLD_DOOR
    for name, xa, xb, za, zb in (("WallHullW", x0, h0, z0, z1), ("WallHullE", h1, x1, z0, z1), ("WallHullS", h0, h1, hz1, z1),
                                 ("WallHullN", h0, dx - dw / 2, z0, hz0), ("WallHullN", dx + dw / 2, h1, z0, hz0)):
        k.block(name, "wall_frame", xa, xb, -8.0, top, za, zb, bevel=0.0)
    k.block("FloorHold", "deck", h0, h1, -8.0, hy, hz0, hz1, bevel=0.0)
    k.block("FloorHold", "deck", dx - dw / 2, dx + dw / 2, -8.0, hy, z0, hz0, bevel=0.0)
    k.solid("Hull", "wall_frame", [(x, yy, z) for yy, i in ((-8.0, 0.0), (-10.5, 4.0)) for x in (x0 + i, x1 - i) for z in (z0 + i, z1 - i)])
    for i, (a, b, za, zb) in enumerate(L.HOLD_RAMPS):
        xa, xb = sorted((a, b))
        k.stairs(f"HoldRamp{i}", "stair", xa, xb, za, zb, hy, y, "west" if b < a else "east", edge_mat="guide", ramp=True)
        for z in holes[i][2:]:                       # Openings: drop in anywhere.
            if hz0 < z < hz1:
                mapscene.edge_line(k, xa, xb, z, z, y)
        mapscene.edge_line(k, a - 0.04, a + 0.04, *holes[i][2:], y)
    for x in (-9.0, 0.0, 9.0):                       # Lamps in the ceiling.
        for z in (9.4, 16.4):
            k.vbox_c("HoldLamp", "lamp", (x, top - 0.02, z), (2.4, 0.04, 0.3), 0.0)
    # Gallery along the north side, its ramp and the landing level with the deck.
    g0, g1, gz0, gz1, gy = L.GALLERY
    r0, r1 = L.GALLERY_RAMP
    k.block("FloorGallery", "deck", g0, r1, gy - 1.2, gy, gz0, gz1, bevel=0.0)
    k.block("FloorGallery", "deck", r1, g1, gy - 1.2, y, gz0, gz1, bevel=0.0)
    k.stairs("GalleryRamp", "stair", r0, r1, gz0, gz1, gy, y, "east", edge_mat="guide", ramp=True)
    striped(k, g0, r0, gz0, gz1, gy, "nw")
    striped(k, r1, g1, gz0, gz1, y, "ne")
    n = 12
    for i in range(n):                               # Paint up the ramp's outer edge.
        a, b = (r0 + (r1 - r0) * t / n for t in (i, i + 1))
        ya, yb = (gy + (y - gy) * t / n for t in (i, i + 1))
        k.solid("Edge", "hazard" if i % 2 else "hazard_dark",
                [(x, yy + d, z) for x, yy in ((a, ya), (b, yb)) for z in (gz0, gz0 + STRIPE) for d in (0.0, 0.02)])
    striped(k, x0, x1, z0, z1, y, "sew")
    mapscene.hazard_stripes(k, "Edge", x0, g0, z0, z0 + STRIPE, y, along="x", width=0.9)
    mapscene.edge_line(k, g0, r1, z0 + 0.06, z0 + 0.06, y)
    for x, z, w, d, h in L.CRATES:
        mapscene.crate(k, x, z, w, d, h, collide_inset=0.1)
    for x, z, w, d, h in L.HOLD_CRATES:
        mapscene.crate(k, x, z, w, d, h, y=hy, collide_inset=0.1)
    x, z, s, h = L.DERRICK                           # Stowed deck crane.
    k.vbox_c("Derrick", "wall_frame", (x, h / 2, z), (s, h, s), 0.08)
    k.vbox_c("Derrick", "wall_frame", (x + 0.4, h - 0.5, z), (s + 1.2, 1.4, s - 0.2), 0.08)
    k.col_box_c("PillarDerrick", (x, h / 2, z), (s, h, s - 0.2))   # Flush with the inset crates beside it.


def hull_armor(k):
    """Layered sacrificial plates on the barge's exterior (R5 mooring A).
    Leave the north gallery and hold door clear. Everything stays below deck and projects at most
    0.18 m beyond existing collision; no new footholds, lamps or collision shapes are added."""
    x0, x1, z0, z1, deck_y = L.BARGE
    # Stagger the seams of three horizontal strakes; the visible hull ends at -8 m.
    for row in range(3):
        ya = deck_y - 2.6 - row * 2.2
        yb = ya + 2.0
        for side, start, end in (("s", x0, x1), ("w", z0, z1), ("e", z0, z1)):
            cuts = [start] + [start + 3.0 * j + (1.5 if row % 2 else 0.0)
                              for j in range(1, math.ceil((end - start) / 3.0))
                              if start + 3.0 * j + (1.5 if row % 2 else 0.0) < end] + [end]
            for a, b in zip(cuts, cuts[1:]):
                if side == "s":
                    k.vbox("Hull", "wall_frame", a + 0.05, b - 0.05, ya, yb, z1 - 0.02, z1 + 0.12, 0.035)
                else:
                    face = x0 if side == "w" else x1
                    lo, hi = (face - 0.12, face + 0.02) if side == "w" else (face - 0.02, face + 0.12)
                    k.vbox("Hull", "wall_frame", lo, hi, ya, yb, a + 0.05, b - 0.05, 0.035)
    # Two dark retaining belts sit against the plates, never across the playable deck.
    for y in (deck_y - 2.7, deck_y - 4.9):
        k.vbox("Hull", "joint", x0 - 0.18, x1 + 0.18, y, y + 0.18, z1 - 0.02, z1 + 0.18, 0.025)
        for xa, xb in ((x0 - 0.18, x0 + 0.02), (x1 - 0.02, x1 + 0.18)):
            k.vbox("Hull", "joint", xa, xb, y, y + 0.18, z0 + 0.05, z1 + 0.18, 0.025)


def crane_platform(k):
    x0, x1, z0, z1, y = L.CRANE
    slab(k, "FloorCrane", "plat", x0, x1, z0, z1, y)
    k.block("WallCrane", "wall_frame", x0 + 0.3, x1 - 0.3, y - 1.8, y - SLAB, z0 + 0.3, z1 - 0.3, bevel=0.0)
    striped(k, x0, x1, z0, z1, y)
    for z in (z0 + 2.2, z1 - 2.2):                   # Legs on two pontoons.
        for x in (x0 + 2.0, x1 - 2.0):
            k.block("PillarLeg", "wall_frame", x - 0.9, x + 0.9, -7.0, y - 1.8, z - 0.9, z + 0.9, bevel=0.1)
        k.block("WallPontoon", "wall_frame", x0 - 0.5, x1 + 0.5, -9.5, -7.0, z - 1.6, z + 1.6, bevel=0.3)
    mx, mz, s = L.MAST
    k.vbox_c("Boom", "boom", (mx, y + 1.2, mz), (s, 2.4, s), 0.15)
    k.vbox_c("Boom", "boom", (mx, (y + L.BOOM_Y + 6.0) / 2, mz), (1.7, L.BOOM_Y + 6.0 - y, 1.7), 0.15)
    k.col_box_c("PillarMast", (mx, (y + L.LID_Y) / 2, mz), (s, L.LID_Y - y, s))
    # Boom over the buoy: the empty hook hangs above the Mega.
    ex, ez = (L.BUOY[0] + L.BUOY[1]) / 2, (L.BUOY[2] + L.BUOY[3]) / 2
    ln, yaw = math.hypot(ex - mx, ez - mz), math.degrees(math.atan2(ez - mz, ex - mx))
    at = lambda d: (mx + (ex - mx) * d / ln, mz + (ez - mz) * d / ln)
    for dy in (0.0, 1.8):
        c = at((ln - 5.0) / 2)
        k.vbox_c("Boom", "boom", (c[0], L.BOOM_Y + dy, c[1]), (ln + 5.0, 0.35, 0.9), 0.05, yaw_deg=yaw)
    n = 14
    for i in range(n):
        a, b = at(ln * i / n), at(ln * (i + 1) / n)
        ya, yb = (0.0, 1.8) if i % 2 else (1.8, 0.0)
        k.cyl("Boom", "boom", (a[0], L.BOOM_Y + ya, a[1]), (b[0], L.BOOM_Y + yb, b[1]), 0.14, sides=6)
    c = at(-6.0)
    k.vbox_c("Boom", "boom", (c[0], L.BOOM_Y + 0.6, c[1]), (3.2, 3.6, 3.0), 0.2, yaw_deg=yaw)
    k.vbox_c("Boom", "joint", (mx, L.BOOM_Y + 0.6, mz), (2.3, 2.9, 2.3), 0.1)
    for d in (ln * 0.75, -5.0):
        p = at(d)
        k.cyl("Boom", "joint", (mx, L.BOOM_Y + 6.0, mz), (p[0], L.BOOM_Y + 1.8, p[1]), 0.1, sides=6)
    k.vbox_c("Boom", "boom", (ex, L.BOOM_Y + 0.6, ez), (1.8, 2.4, 1.6), 0.1, yaw_deg=yaw)
    for dz in (-0.3, 0.3):
        k.cyl("Boom", "joint", (ex, L.BOOM_Y - 0.4, ez + dz), (ex, 12.6, ez + dz), 0.05, sides=6)
    k.vbox_c("Edge", "hazard", (ex, 12.1, ez), (0.7, 1.1, 0.9), 0.1)
    k.vbox_c("Boom", "joint", (ex, 11.3, ez), (0.25, 0.7, 0.25), 0.05)


def tower(k):
    x0, x1, z0, z1, y = L.TOWER
    slab(k, "FloorTower", "plat", x0, x1, z0, z1, y)
    k.block("WallTower", "wall_frame", x0 + 0.2, x1 - 0.2, y - 1.4, y - SLAB, z0 + 0.2, z1 - 0.2, bevel=0.0)
    striped(k, x0, x1, z0, z1, y)
    for x in (x0 + 3.0, x1 - 3.0):                   # Ballast cylinders in steel hoops.
        for z in (z0 + 3.0, z1 - 3.0):
            k.cyl("Tower", "wall_frame", (x, y - 1.4, z), (x, -18.0, z), 2.9, sides=16)
            # Apothem, 16 sides: vertices stay inside the 2.9 m cylinder (an octagon's corners do not).
            k.col_prism("PillarTower", x, z, -18.0, y - 1.4, 2.7, sides=16)
    for yy in (-3.0, -10.0):
        k.vbox("Tower", "joint", x0 - 0.1, x1 + 0.1, yy - 0.3, yy + 0.3, z0 - 0.1, z1 + 0.1, 0.05)
    for z, h in ((z0 + 3.2, 8.5), (z1 - 3.2, 6.0)):  # Two tall ones close the east side.
        k.cyl("Tower", "wall_frame", (x1 + 3.0, -18.0, z), (x1 + 3.0, y + h, z), 2.9, sides=16)
        k.col_prism("PillarTower", x1 + 3.0, z, -18.0, y + h, 2.7, sides=16)
        k.cyl("Tower", "joint", (x1 + 3.0, y + h - 1.0, z), (x1 + 3.0, y + h - 0.6, z), 3.0, sides=16)


def buoy(k):
    x0, x1, z0, z1, y = L.BUOY
    slab(k, "FloorBuoy", "plat", x0, x1, z0, z1, y)
    striped(k, x0, x1, z0, z1, y)
    xm, zm = (x0 + x1) / 2, (z0 + z1) / 2
    ring = lambda sx, sz, yy: [(xm + sx * a, yy, zm + sz * b) for a, b in ((1, .5), (1, -.5), (-1, .5), (-1, -.5), (.6, 1), (-.6, 1), (.6, -1), (-.6, -1))]
    k.solid("Buoy", "wall_frame", ring(5.9, 3.9, y - SLAB) + ring(5.9, 3.9, y - 3.0), "WallBuoy")
    k.solid("Buoy", "wall_frame", ring(5.9, 3.9, y - 3.0) + ring(1.4, 1.2, y - 7.0), "WallBuoy")
    k.cyl("Buoy", "joint", (xm, y - 6.8, zm), (xm, -45.0, zm), 0.35, sides=8)


def tender(k):
    x0, x1, z0, z1, y = L.TENDER
    slab(k, "FloorTender", "plat", x0, x1, z0, z1, y)
    striped(k, x0, x1, z0, z1, y, "nse")
    k.solid("Tender", "wall_frame", [(x, yy, z) for yy, i in ((y - SLAB, 0.0), (y - 3.5, 1.6)) for x in (x0 - 4.0 + i, x1 - i) for z in (z0 + i, z1 - i)]
            + [((x0 + x1) / 2 - 2.0, y - SLAB, z0 - 4.0)])
    k.col_box("WallTender", x0 - 4.0, x1 - 0.8, y - 3.5, y - SLAB, z0, z1 - 0.8)      # The bow is out of reach.
    # Collision sits inside the bevel, or the roof edge is a seam you can see space through.
    k.vbox("WallCabin", "wall_frame", x0 - 4.0, x0, y - SLAB, y + 3.6, z0 + 0.4, z1 - 0.4, 0.1)
    b = 0.12
    k.col_box("WallCabin", x0 - 4.0 + b, x0 - b, y - SLAB + b, y + 3.6 - b, z0 + 0.4 + b, z1 - 0.4 - b)
    k.vbox("Tender", "joint", x0 - 3.0, x0 + 0.02, y + 1.6, y + 2.6, z0 + 1.2, z0 + 5.0, 0.0)
    k.cyl("Tender", "wall_frame", (x0 - 2.0, y + 3.6, z1 - 3.0), (x0 - 2.0, y + 5.4, z1 - 3.0), 0.2, sides=8)
    k.cyl("Tender", "wall_frame", (x0 - 2.0, y + 5.4, z1 - 3.0), (x0 - 2.5, y + 6.0, z1 - 3.4), 1.9, sides=16)


def pads(k):
    """Catapult rails behind every pad and a painted frame where it lands."""
    for _, (x, y, z), (lx, ly, lz) in L.PADS:
        yaw = math.degrees(math.atan2(lz - z, lx - x))
        ca, sa = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
        for s in (-0.35, 0.35):
            k.vbox_c("Marks", "crate_frame", (x - ca * 2.2 - sa * s, y + 0.01, z - sa * 2.2 + ca * s), (2.2, 0.03, 0.12), 0.0, yaw_deg=yaw)
        for dx, dz, w, d in ((0, -1.3, 2.7, 0.1), (0, 1.3, 2.7, 0.1), (-1.3, 0, 0.1, 2.7), (1.3, 0, 0.1, 2.7)):
            k.vbox_c("Marks", "boom", (lx + dx, ly + 0.01, lz + dz), (w, 0.03, d), 0.0)


def surroundings(k):
    """Mooring cables below deck level, the asteroid with the yard gate in the south, and the invisible box."""
    for a, b in (((-20, -1, 24), (-34, 1, 18)), ((-20, -1, 6), (-26, 4, -12)), ((-12, 4, -20), (-6, 2, -21)), ((6, 2, -20), (12, 1, -16)),
                 ((20, -1, 5), (22, 1, -8)), ((-18, -2, 26), (-24, 8, 46)), ((18, -2, 26), (26, 10, 46)), ((-42, 1, 16), (-46, 10, 46))):
        k.cyl("Cable", "joint", a, b, 0.09, sides=6)
    for i, (x, y, z, s) in enumerate(((-52, 4, 62, 24), (-26, 26, 66, 22), (24, 28, 66, 22), (50, 6, 62, 24), (0, -26, 62, 24), (-34, -22, 66, 24),
                                      (34, -24, 66, 24), (0, 44, 72, 24))):
        k.rock("Asteroid", "rock_lit" if i % 2 else "rock", (x, y, z), s, seed=i + 3, collide=False, squash=(1.2, 1.0, 0.7), subdiv=3)
    k.vbox("Gate", "wall_frame", -17.0, 17.0, -6.0, 17.0, 46.0, 52.0, 0.3)
    k.vbox("Gate", "joint", -14.0, 14.0, -4.0, 14.5, 45.6, 46.0, 0.0)
    for x in (-15.5, 15.5):
        k.vbox_c("Gate", "lamp", (x, 5.0, 45.9), (0.5, 12.0, 0.2), 0.0)
    x0, x1, z0, z1 = L.BOUNDS
    k.col_box("Clip", x0, x1, L.LID_Y, L.LID_Y + 1.0, z0, z1)
    for a, b, c, d in ((x0 - 1, x0, z0, z1), (x1, x1 + 1, z0, z1), (x0, x1, z0 - 1, z0), (x0, x1, z1, z1 + 1)):
        k.col_box("Clip", a, b, -40.0, L.LID_Y + 1.0, c, d)


def build(k):
    materials(k)
    barge(k)
    hull_armor(k)
    crane_platform(k)
    tower(k)
    buoy(k)
    tender(k)
    pads(k)
    surroundings(k)


def scene(k):
    mapscene.sun(k, (0.447, -0.799, -0.403), energy=5.0)
    mapscene.light(k, "Hold", "AREA", (0.0, -0.7, 15.0), 500.0, (0.9, 0.95, 1.0), 8.0)
    mapscene.planet(k, (-300, 180, -1400), 620.0)
    mapscene.space_world()


VIEWS = {   # The six shots of the brief.
    "concept": ((9.0, 11.0, 43.0), (0.0, 9.6, -8.0), 23.0),
    "reverse": ((10.0, 16.0, -45.0), (-2.4, 3.0, 0.0), 30.0),
    "hold": ((0.6, -2.0, 21.6), (0.6, -2.6, 9.0), 16.0),
    "gallery": ((-3.0, -2.2, 3.8), (-4.0, 1.0, -20.0), 14.0),
    "tender": ((-37.8, 5.6, 20.8), (-10.0, 1.8, 6.0), 21.0),
    "aerial": ((41.0, 50.0, -57.0), (-6.0, 0.0, 4.0), 34.0),
}

if __name__ == "__main__":
    mapscene.run("mooring", L, build, VIEWS, scene, cutaway=("FloorDeck", "Boom", "Asteroid"), plan=(-6.0, 0.0, 78.0))
