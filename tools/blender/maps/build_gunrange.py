"""Weapon range (docs/PRACTICE_LEVELS.md). Layout numbers: tools/layouts/gunrange.py. Run headless:

    blender -b -P tools/blender/maps/build_gunrange.py -- [--render <dir>] [--views hall,...|all]
        [--samples N] [--res WxH] [--glb <file.glb>] [--check-pipes]
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "blender"))
sys.path.insert(0, os.path.join(ROOT, "tools", "layouts"))

import gunrange as L  # noqa: E402
import mapscene  # noqa: E402
import practice as P  # noqa: E402


def shell(k):
    def room(name, r, walls, doors):
        x0, x1, z0, z1, h = r
        mapscene.room(k, name, x0, x1, z0, z1, 0.0, h, doors=doors, walls=walls, light=1200.0, pilasters=6.0)
    room("Hall", L.HALL, "nsew", {"e": [L.DOOR_E], "w": [L.DOOR_W]})
    room("Splash", L.SPLASH, "nse", {})
    room("Heights", L.HEIGHTS, "nsw", {})
    P.trusses(k, *L.HALL[:4], L.HALL[4], every=8.0)
    P.trusses(k, *L.SPLASH[:4], L.SPLASH[4])
    P.trusses(k, *L.HEIGHTS[:4], L.HEIGHTS[4])
    de, dw = L.DOOR_E, L.DOOR_W
    e, w = ("e", de[0] - de[1] / 2 - 0.3, de[0] + de[1] / 2 + 0.3), ("w", dw[0] - dw[1] / 2 - 0.3, dw[0] + dw[1] / 2 + 0.3)
    P.wall_bands(k, *L.HALL[:4], 0.0, [e, w])
    P.wall_bands(k, *L.SPLASH[:4], 0.0, [("w", e[1], e[2])])
    P.face_wall(k, "w", L.SPLASH[0], L.SPLASH[2], L.SPLASH[3], L.SPLASH[4], [(e[1], e[2])])
    P.face_wall(k, "e", L.HEIGHTS[1], L.HEIGHTS[2], L.BALCONY[2], L.HEIGHTS[4])
    for name, r in (("Hall", L.HALL), ("Splash", L.SPLASH), ("Heights", L.HEIGHTS)):
        P.floor(k, name, *r[:4])
    k.block("FloorSill", "grate_frame", 22, 22.4, -0.6, 0.0, de[0] - de[1] / 2, de[0] + de[1] / 2, 0)
    k.block("FloorSill", "grate_frame", -22.4, -22, -0.6, 0.0, dw[0] - dw[1] / 2, dw[0] + dw[1] / 2, 0)


def hall(k):
    x0, x1, z0, z1, h = L.HALL
    a, b, c, d, y = L.COUNTER
    k.col_box("CoverCounter", a, b, 0, y, c, d)
    k.vbox("Counter", "steel_dark", a, b, 0, y - 0.1, c + 0.1, d - 0.1, 0.03)
    k.vbox("Counter", "crate", a, b, y - 0.1, y, c, d, 0.03)
    n = 10
    for i in range(n + 1):                                                  # Booth ribs along the counter.
        x = a + (b - a) * i / n
        k.vbox("Counter", "steel", x - 0.08, x + 0.08, 0, y - 0.08, c + 0.02, d - 0.02, 0.02)
    mapscene.hazard_stripes(k, "CounterEdge", a, b, c - 0.45, c - 0.1, 0.001, along="x", width=0.5)
    for m in L.LINES:                                                       # Distance lines, brighter at the ends.
        k.vbox("Paint", "paint", x0 + 0.3, x1 - 0.3, 0.0, 0.006, -m - 0.06, -m + 0.06, 0)
        # Embed the marker backs in the wall; crouched eyes must stay clear of their front faces.
        for x in (x0 + 0.15, x1 - 0.15):
            k.vbox_c("Marker", "steel_dark", (x, 0.6, -m), (0.12, 1.2, 0.9), 0.02)
            k.vbox_c("Marker", "guide", (x, 1.22, -m), (0.14, 0.04, 0.9), 0)
    # Bullet trap: louvred rubber baffles on the end wall.
    for i in range(7):
        y = 0.7 + i * 1.5
        k.vbox_c("Trap", "rubber", (0, y, z0 + 0.45), (x1 - x0 - 1.0, 0.16, 1.1), 0.02, pitch_deg=-38.0)
    for x in range(-20, 21, 5):
        k.vbox("Trap", "steel_dark", x - 0.1, x + 0.1, 0, 11.0, z0, z0 + 0.8, 0.02)
    k.col_box("WallTrap", x0, x1, 0, 11.0, z0, z0 + 0.8)
    # Tracks of the moving targets.
    for t in L.TARGETS:
        if t[3] in ("move", "hop"):
            for dz in (-0.35, 0.35):
                k.vbox("Track", "steel_dark", t[4] - 0.7, t[5] + 0.7, 0.0, 0.03, t[2] + dz - 0.05, t[2] + dz + 0.05, 0)
            for x in (t[4] - 0.8, t[5] + 0.8):
                k.vbox_c("Track", "hazard", (x, 0.12, t[2]), (0.16, 0.24, 1.0), 0.02)
    # Weapon rack: back panel with a hook board and a strip lamp over each bay.
    k.vbox("Rack", "steel_dark", -14.4, 14.4, 0.2, 3.0, z1 - 0.16, z1, 0.03)
    for _, x in L.RACK:
        k.vbox("Rack", "rubber", x - 1.6, x + 1.6, 0.5, 2.5, z1 - 0.2, z1 - 0.15, 0)
        k.vbox("Rack", "steel", x - 1.8, x - 1.7, 0.2, 3.0, z1 - 0.4, z1 - 0.1, 0.02)
        k.vbox("Rack", "lamp", x - 1.0, x + 1.0, 2.7, 2.8, z1 - 0.34, z1 - 0.28, 0)
    # Statistics board hanging downrange, inside the shooter's view.
    bz, by0, by1 = L.BOARD_Z, *L.BOARD_Y
    k.vbox("Board", "steel_dark", -6.2, 6.2, by0 - 0.15, by1 + 0.15, bz - 0.2, bz, 0.04)
    k.vbox("Board", "rubber", -6.0, 6.0, by0, by1, bz - 0.01, bz + 0.02, 0)
    for x in (-5.4, 5.4):
        k.vbox("Board", "steel_dark", x - 0.06, x + 0.06, by1, h, bz - 0.16, bz - 0.04, 0.01)
    for x in (x0 + 0.3, x1 - 0.3):
        P.wall_pipe(k, [(x, 7.0, z0), (x, 7.0, z1)], 0.18)


def splash(k):
    a, b, c, d, y = L.LOW_WALL
    k.block("CoverLow", "steel", a, b, 0, y, c, d, 0.05)
    mapscene.hazard_stripes(k, "CoverMark", a, b, c - 0.01, d + 0.01, y, along="x", width=0.5)
    for cx, cz in L.CLUSTERS:                                               # Splash radius of the rocket: 3.75 m.
        k.ring("Paint", "paint", cx, cz, 0.0, 0.006, 1.95, 2.05, sides=32, bevel=0)
        if cz < -10:
            k.ring("Paint", "hazard", cx, cz, 0.0, 0.005, 3.65, 3.75, sides=40, bevel=0)
    for x, z, w, dd, hh in ((44.6, -24.4, 2.4, 2.4, 2.0), (44.8, -21.8, 2.0, 2.0, 1.2), (24.2, 3.9, 2.2, 2.4, 2.0)):
        mapscene.crate(k, x, z, w, dd, hh)
    r = L.SPLASH
    P.wall_pipe(k, [(r[1] - 0.3, 5.4, r[2]), (r[1] - 0.3, 5.4, r[3])])


def heights(k):
    a, b, c, d, y = L.BALCONY
    k.col_box("PlatBalcony", a, b, y - 0.4, y, c, d)
    k.vbox("Plat", "plat_side", a, b, y - 0.4, y - 0.05, c + 0.03, d, 0.03)
    k.tiles("Plat", "floor", a, b, c, d, y, cell=2.0, thick=0.06, gap=0.02, bevel=0.015)
    k.vbox("Plat", "guide", a, b, y - 0.12, y - 0.04, c - 0.01, c + 0.03, 0)
    sx0, sx1, sz0, sz1 = L.BALCONY_STAIR
    k.stairs("Balcony", "stair", sx0, sx1, sz0, sz1, 0.0, y, "south", edge_mat="guide")
    k.rail("RailBalcony", "rail", [(a, c + 0.1), (sx0, c + 0.1)], y, why="steer")
    k.rail("RailBalcony", "rail", [(sx1 + 0.05, c + 0.1), (b, c + 0.1)], y, why="steer")
    k.rail("RailStair", "rail", [(sx0 + 0.1, sz0 + 0.4, 0.3), (sx0 + 0.1, sz1, y)], 0.0, why="hole")
    for x in (-44.0, -35.0, -27.5):
        k.prism("Post", "steel_dark", x, c + 0.8, 0.0, y - 0.4, 0.28, sides=8, bevel=0.03)
        k.col_prism("PillarBalcony", x, c + 0.8, 0.0, y - 0.4, 0.28)
    for x, z, h in L.STANDS:
        P.platform(k, "Stand", x - 1.5, x + 1.5, z - 1.5, z + 1.5, 0.0, h)
    x, z, h = L.LIFT                                                        # Mast of the lift target.
    k.vbox("Post", "steel_dark", x - 0.15, x + 0.15, 0.0, h + 2.6, z - 1.1, z - 0.8, 0.03)
    k.vbox("Post", "steel_dark", x - 0.9, x + 0.9, 0.0, 0.12, z - 1.3, z + 0.9, 0.03)
    # Cover the bevelled mast and base, plus the 0.12 m eye sphere used by the clip scan.
    k.col_box("PillarLift", x - 0.35, x + 0.35, 0.0, h + 2.8, z - 1.4, z - 0.5)
    k.col_box("PillarLift", x - 1.1, x + 1.1, 0.0, 0.3, z - 1.5, z + 1.1)
    r = L.HEIGHTS
    P.wall_pipe(k, [(r[0] + 0.3, 8.6, r[2]), (r[0] + 0.3, 8.6, r[3])], 0.18)


def build(k):
    P.materials(k, wall="#66635A", trim="#403E38", ceil="#423F3A")
    shell(k)
    hall(k)
    splash(k)
    heights(k)


def scene(k):
    mapscene.space_world()
    for r in (L.HALL, L.SPLASH, L.HEIGHTS):
        n = max(1, round((r[3] - r[2]) / 14))
        for i in range(n):
            mapscene.light(k, "Bay", "AREA", ((r[0] + r[1]) / 2, r[4] - 1.4, r[2] + (r[3] - r[2]) * (i + 0.5) / n), 1300.0, (1, 0.95, 0.86), 8.0)


VIEWS = {
    "hall": ((0.0, 1.7, 5.5), (0.0, 1.8, -40.0), 15.0),
    "rack": ((-8.0, 1.7, -4.0), (3.0, 1.6, 12.0), 15.0),
    "splash": ((24.0, 1.7, -8.0), (42.0, 0.8, -12.0), 15.0),
    "heights": ((-34.0, 7.7, 3.0), (-35.0, 2.5, -34.0), 15.0),
    "below": ((-40.0, 1.7, -6.0), (-34.0, 5.5, -36.0), 15.0),
}

mapscene.run("gunrange", L, build, VIEWS, scene, cutaway=("Ceil", "CeilTruss", "Board"), plan=(0.0, -26.0, 98.0))
