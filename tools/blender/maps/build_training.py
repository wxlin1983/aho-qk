"""Training level (docs/PRACTICE_LEVELS.md). Layout numbers: tools/layouts/training.py. Run headless:

    blender -b -P tools/blender/maps/build_training.py -- [--render <dir>] [--views hub,...|all]
        [--samples N] [--res WxH] [--glb <file.glb>] [--check-pipes]
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "blender"))
sys.path.insert(0, os.path.join(ROOT, "tools", "layouts"))

import mapscene  # noqa: E402
import practice as P  # noqa: E402
import training as L  # noqa: E402


def shell(k):
    """Walls and ceilings. The taller of two neighbors builds the shared wall."""
    def room(name, r, walls, doors):
        x0, x1, z0, z1, h = r
        mapscene.room(k, name, x0, x1, z0, z1, 0.0, h, doors=doors, walls=walls, light=1200.0, pilasters=5.0)
    room("Hub", L.HUB, "nw", {"n": [L.DOOR_N], "w": [L.DOOR_W]})
    room("Rocket", L.ROCKET, "nsew", {"w": [L.DOOR_E]})
    room("Pads", L.PADS_ROOM, "nsew", {"n": [L.DOOR_S]})
    room("Basic", L.BASIC, "nsw", {})
    x0, x1, z0, z1, h = L.STRAFE                       # Walls reach down to the pit floor.
    room("Strafe", L.STRAFE, "nwe", {})
    k.vbox("RoomWall", "room_wall", x1, x1 + L.T, L.PIT_Y - 0.6, 0.0, L.PIT_Z - 0.4, L.TAKEOFF_Z + 0.4, 0)
    k.col_box("WallPitEast", x1, x1 + L.T, L.PIT_Y - 0.6, 0.0, L.PIT_Z - 0.4, L.TAKEOFF_Z + 0.4)
    P.face_wall(k, "e", L.HUB[1], L.HUB[2], L.HUB[3], L.HUB[4], [(-3.3, 3.3)])
    P.face_wall(k, "s", L.HUB[3], L.HUB[0], L.HUB[1], L.HUB[4], [(-3.3, 3.3)])
    P.face_wall(k, "e", L.BASIC[1], L.BASIC[2], L.BASIC[3], L.BASIC[4], [(-3.3, 3.3)])
    P.face_wall(k, "s", L.STRAFE[3], L.STRAFE[0], L.STRAFE[1], L.STRAFE[4], [(-4.8, 4.8)])
    for r, along in ((L.HUB, "z"), (L.STRAFE, "z"), (L.ROCKET, "z"), (L.BASIC, "x"), (L.PADS_ROOM, "z")):
        P.trusses(k, *r[:4], r[4], along=along)
    P.wall_bands(k, *L.HUB[:4], 0.0, [("n", -4.8, 4.8), ("e", -3.3, 3.3), ("w", -3.3, 3.3), ("s", -3.3, 3.3)])
    P.wall_bands(k, *L.ROCKET[:4], 0.0, [("w", -3.3, 3.3)])
    P.wall_bands(k, *L.BASIC[:4], 0.0, [("e", -3.3, 3.3)])
    P.wall_bands(k, *L.PADS_ROOM[:4], 0.0, [("n", -3.3, 3.3), ("s", -2.4, 2.4)])


def hub(k):
    P.floor(k, "Hub", *L.HUB[:4])
    for x0, x1, z0, z1 in ((-4.5, 4.5, -12.4, -12), (12, 12.4, -3, 3), (-12.4, -12, -3, 3), (-3, 3, 12, 12.4)):
        k.block("FloorSill", "grate_frame", x0, x1, -0.6, 0.0, z0, z1, 0.0)
    # Painted lanes from the spawn to each door.
    for a, b, c, d in ((-0.08, 0.08, -11.6, 6.0), (-11.6, 11.6, -0.08, 0.08), (-0.08, 0.08, 6.0, 11.6)):
        k.vbox("Paint", "paint", a, b, 0.0, 0.006, c, d, 0)
    k.ring("Paint", "paint", 0, 0, 0.0, 0.007, 2.3, 2.5, sides=32, bevel=0)
    P.lockers(k, -11.4, 11.95, 8, -1)
    P.bench(k, -11.0, -7.4, 9.6, 10.1)
    P.lockers(k, 6.6, 11.95, 8, -1)
    P.bench(k, 7.4, 11.0, 9.6, 10.1)
    k.vbox("Board", "steel_dark", -6.2, 6.2, 5.65, 9.0, -12.0, -11.82, 0.04)         # Frame of the progress board.
    k.vbox("Board", "rubber", -6.0, 6.0, 5.8, 8.85, -11.83, -11.8, 0)
    for x in (-11.7, 11.7):
        P.wall_pipe(k, [(x, 0.0, -11.7), (x, 9.9, -11.7)])


def strafe(k):
    x0, x1, z0, z1, h = L.STRAFE
    P.floor(k, "Runway", x0, x1, L.TAKEOFF_Z, z1)
    P.floor(k, "Return", x0, -10, z0, L.TAKEOFF_Z)
    P.floor(k, "Pit", -10, x1, L.PIT_Z, L.TAKEOFF_Z, L.PIT_Y)
    P.floor(k, "North", 10, x1, z0, L.PIT_Z)
    k.vbox("PitWall", "plat_side", -10, x1, L.PIT_Y - 0.1, -0.03, L.TAKEOFF_Z, L.TAKEOFF_Z + 0.3, 0)
    k.col_box("WallPit", -10, x1, L.PIT_Y, -0.05, L.TAKEOFF_Z, L.TAKEOFF_Z + 0.3)
    k.vbox("PitWall", "plat_side", -10.3, -10, L.PIT_Y - 0.1, -0.03, L.PIT_Z, L.TAKEOFF_Z, 0)
    k.col_box("WallPit", -10.3, -10, L.PIT_Y, -0.05, L.PIT_Z, L.TAKEOFF_Z)
    k.vbox("PitWall", "plat_side", 10, x1, L.PIT_Y - 0.1, -0.03, L.PIT_Z - 0.3, L.PIT_Z, 0)
    k.col_box("WallPit", 10, x1, L.PIT_Y, -0.05, L.PIT_Z - 0.3, L.PIT_Z)
    for a, b, gap, _ in L.GAPS:
        P.platform(k, "Landing", a + 0.05, b - 0.05, z0, L.TAKEOFF_Z - gap, L.PIT_Y, 0.0)
    for x in (-10, -5, 0, 5, 10):                                          # Lane dashes on the run-up.
        for i in range(1, 6):
            z = L.TAKEOFF_Z + i * 5.0
            k.vbox("Paint", "paint", x - 0.05, x + 0.05, 0.0, 0.008, z - 1.2, z + 1.2, 0)
    mapscene.hazard_stripes(k, "PitEdge", -10, 10, L.TAKEOFF_Z, L.TAKEOFF_Z + 0.5, 0.001, along="x", width=0.5)
    k.vbox("PitEdge", "guide", -10, 10, -0.05, 0.012, L.TAKEOFF_Z - 0.02, L.TAKEOFF_Z + 0.06, 0)
    sx0, sx1, sz0, sz1 = L.PIT_STAIR
    k.stairs("Pit", "stair", sx0, sx1, sz0, sz1, L.PIT_Y, 0.0, "south", edge_mat="guide")
    P.floor(k, "StairHead", sx0, sx1, sz1, L.TAKEOFF_Z, 0.0, thick=0.4)
    k.rail("RailPit", "rail", [(10, L.TAKEOFF_Z + 0.1), (10, sz1, 0.0), (10, sz0 + 0.6, L.PIT_Y + 0.3)], 0.0, why="hole")
    k.rail("RailReturn", "rail", [(-10.1, L.TAKEOFF_Z), (-10.1, L.TAKEOFF_Z - 5.0)], 0.0, why="hole")
    # Gantry over the take-off line: carries the speed display of maps/training.gd.
    k.vbox("Gantry", "steel_dark", x0, x1, 5.2, 5.6, L.TAKEOFF_Z - 0.4, L.TAKEOFF_Z, 0.04)
    k.vbox("Gantry", "steel_dark", -3.4, 3.4, 5.5, 7.4, L.TAKEOFF_Z - 0.3, L.TAKEOFF_Z - 0.1, 0.04)
    k.vbox("Gantry", "rubber", -3.2, 3.2, 5.7, 7.2, L.TAKEOFF_Z - 0.1, L.TAKEOFF_Z - 0.07, 0)
    P.wall_pipe(k, [(-12.75, 5.6, z1), (-12.75, 5.6, z0)])
    P.wall_pipe(k, [(12.75, 6.0, z1), (12.75, 6.0, z0)], 0.18)


def rocket(k):
    P.floor(k, "Rocket", *L.ROCKET[:4])
    for i, t in enumerate(L.TOWERS):
        x0, x1, z0, z1, h = t
        P.platform(k, "Tower", x0, x1, z0, z1, 0.0, h)
        side = z1 if z1 < 0 else z0                                        # Scorched launch pad on the open side.
        a, b = sorted((side, side + (3.0 if z1 < 0 else -3.0)))
        k.vbox("Paint", "rubber", x0 + 0.8, x1 - 0.8, 0.0, 0.008, a, b, 0)
        f = z1 if z1 < 0 else z0
        for m in range(1, int(h)):                                         # Height scale on the corner post, one tick per meter.
            k.vbox("Paint", "paint", x0 + 0.02, x0 + (0.38 if m % 2 else 0.62), m - 0.03, m + 0.03, f - 0.02, f + 0.02, 0)
    x0, x1, z0, z1, h = L.ROCKET
    for x in (x1 - 0.3, x1 - 0.8):
        z = -0.8 if x > x1 - 0.5 else 0.2
        P.wall_pipe(k, [(x, 0.0, z), (x, h, z)], 0.18)
        # Include the flanges in the collision so standing and crouched views stay outside the pipe.
        k.col_prism("PillarRocketPipe", x, z, 0.0, h, 0.24, sides=8)
    for y in (8.0, 16.0):                                                  # Wall girders break up the tall walls.
        k.vbox("Girder", "steel_dark", x0, x1, y, y + 0.35, z0, z0 + 0.3, 0.04)
        k.vbox("Girder", "steel_dark", x0, x1, y, y + 0.35, z1 - 0.3, z1, 0.04)
        k.vbox("Girder", "steel_dark", x1 - 0.3, x1, y, y + 0.35, z0, z1, 0.04)
        k.vbox("Girder", "steel_dark", x0, x0 + 0.3, y, y + 0.35, z0, z1, 0.04)


def basics(k):
    P.floor(k, "Basic", *L.BASIC[:4])
    x0, x1, z0, z1 = L.STAIR
    k.stairs("Basic", "stair", x0, x1, z0, z1, 0.0, L.STAIR_H, "east", edge_mat="guide")
    a, b, c, d = L.STAIR_TOP
    P.platform(k, "StairTop", a, b, c, d, 0.0, L.STAIR_H)
    a, b, c, d = L.RAMP
    k.ramp("RampBasic", "plat", (a, L.STAIR_H, (c + d) / 2), (b, 0.0, (c + d) / 2), d - c)
    k.vbox("Plat", "plat_side", a, a + 3.0, 0.0, 1.6, c + 0.3, d - 0.3, 0.03)
    k.col_box("PlatRampBase", a, a + 3.0, 0.0, 1.6, c + 0.3, d - 0.3)
    k.rail("RailBasic", "rail", [(x0 + 0.4, z0 + 0.12, 0.2), (x1, z0 + 0.12, L.STAIR_H), (a, z0 + 0.12, L.STAIR_H), (b - 0.4, z0 + 0.12, 0.1)], 0.0,
           why="steer")
    for i, (a, b, c, d, h) in enumerate(L.LEDGES):
        P.platform(k, "Ledge", a, b, c, d, 0.0, h)
    a, b, c, d, h = L.TUNNEL                                               # Crouch duct with a visible low roof.
    k.block("WallTunnel", "steel", a, b, 0.0, h, c - 0.3, c, 0.03)
    k.block("WallTunnel", "steel", a, b, 0.0, h, d, d + 0.3, 0.03)
    k.block("PlatTunnelRoof", "steel", a, b, h, h + 0.9, c - 0.3, d + 0.3, 0.04)
    for x in (a, b):
        mapscene.hazard_stripes(k, "TunnelMark", x - 0.02, x + 0.02, c - 0.3, d + 0.3, h + 0.3, along="z", width=0.4)
        k.vbox("TunnelMark", "guide", x - 0.02, x + 0.02, h + 0.02, h + 0.08, c, d, 0)
    n = 3
    for i in range(n):
        x = a + (b - a) * (i + 0.5) / n
        k.vbox("TunnelMark", "lamp", x - 0.3, x + 0.3, h - 0.03, h, (c + d) / 2 - 0.08, (c + d) / 2 + 0.08, 0)
    for x, z in L.SLALOM:
        k.prism("Post", "plat", x, z, 0.0, 4.2, 0.32, sides=8, bevel=0.03)
        k.col_prism("PillarPost", x, z, 0.0, 4.2, 0.32)
        for y in (0.9, 1.9, 2.9):
            k.prism("Post", "hazard_dark", x, z, y, y + 0.35, 0.34, sides=8, bevel=0)
        k.prism("Post", "steel_dark", x, z, -0.02, 0.12, 0.55, sides=8, bevel=0.02)
    r = L.BASIC
    P.wall_pipe(k, [(r[0] + 0.3, 5.4, r[2]), (r[0] + 0.3, 5.4, r[3])])


def pads(k):
    P.floor(k, "Pads", *L.PADS_ROOM[:4])
    for x, z, s, h in L.PLATES:
        k.col_box("PlatPlate", x - s, x + s, h - 0.4, h, z - s, z + s)
        k.vbox("Plat", "plat", x - s, x + s, h - 0.14, h, z - s, z + s, 0.03)
        k.vbox("Plat", "plat_side", x - s + 0.1, x + s - 0.1, h - 0.4, h - 0.12, z - s + 0.1, z + s - 0.1, 0.03)
        for a, b, c, d in ((x - s, x + s, z - s - 0.01, z - s + 0.07), (x - s, x + s, z + s - 0.07, z + s + 0.01),
                           (x - s - 0.01, x - s + 0.07, z - s, z + s), (x + s - 0.07, x + s + 0.01, z - s, z + s)):
            k.vbox("Plat", "guide", a, b, h - 0.06, h + 0.006, c, d, 0)
        k.prism("Post", "steel_dark", x, z, 0.0, h - 0.35, 0.45, sides=8, bevel=0.04)
        k.col_prism("PillarPlate", x, z, 0.0, h - 0.4, 0.45)
        k.prism("Post", "steel_dark", x, z, -0.02, 0.2, 0.9, sides=8, bevel=0.03)
        for rr in (s * 0.45, s * 0.8):                                      # Landing rings.
            k.ring("Paint", "paint", x, z, h, h + 0.006, rr - 0.06, rr, sides=32, bevel=0)
    r = L.PADS_ROOM
    P.wall_pipe(k, [(r[0] + 0.3, 5.4, r[2]), (r[0] + 0.3, 5.4, r[3])], 0.18)
    P.wall_pipe(k, [(r[1] - 0.3, 5.4, r[2]), (r[1] - 0.3, 5.4, r[3])], 0.18)


def tube(k):
    """Ore launcher barrel: identical bays with a coil ring each, so wrapping by whole bays is invisible."""
    x, w, h = L.TUBE_X, L.TUBE_HALF, L.TUBE_H
    z1 = L.TUBE_START
    z0 = z1 - L.BAY * L.BAYS
    k.col_box("FloorTube", x - w, x + w, -0.6, 0.0, z0, z1)
    k.col_box("WallTubeW", x - w - 0.4, x - w, -0.2, h, z0, z1)
    k.col_box("WallTubeE", x + w, x + w + 0.4, -0.2, h, z0, z1)
    k.col_box("WallCeilTube", x - w - 0.4, x + w + 0.4, h, h + 0.4, z0, z1)
    for z in (z0, z1):
        k.block("WallTubeEnd", "room_wall", x - w - 0.4, x + w + 0.4, -0.2, h + 0.4, z - 0.2, z + 0.2, 0)
    for i in range(L.BAYS):
        b1 = z1 - i * L.BAY
        b0 = b1 - L.BAY
        k.vbox("Tube", "floor_seam", x - w, x + w, -0.3, -0.03, b0, b1, 0)
        k.tiles("Tube", "floor", x - w, x + w, b0, b1, 0.0, cell=5.0, thick=0.06, gap=0.02, bevel=0)
        k.vbox("Tube", "room_wall", x - w - 0.4, x - w, -0.2, h, b0, b1, 0)
        k.vbox("Tube", "room_wall", x + w, x + w + 0.4, -0.2, h, b0, b1, 0)
        k.vbox("Tube", "room_ceil", x - w - 0.4, x + w + 0.4, h, h + 0.4, b0, b1, 0)
        c = (b0 + b1) / 2
        for z, big in ((c, True), (c - 13.3, False), (c + 13.3, False)):     # Coil rings.
            d, t = (0.9, 1.6) if big else (0.45, 0.8)
            for a, b in ((x - w, x - w + d), (x + w - d, x + w)):
                k.vbox("Tube", "steel_dark", a, b, 0.0, h, z - t / 2, z + t / 2, 0.06 if big else 0)
                if big:
                    k.vbox("Tube", "copper", a - 0.02, b + 0.02, 2.6, h - 1.2, z - 0.35, z + 0.35, 0)
            k.vbox("Tube", "steel_dark", x - w, x + w, h - d, h, z - t / 2, z + t / 2, 0.06 if big else 0)
        for z in (c - 6.6, c + 6.6):                                          # Lamps across the roof.
            k.vbox("Tube", "lamp", x - 5.0, x + 5.0, h - 0.08, h, z - 0.15, z + 0.15, 0)
            for a in (x - w + 0.02, x + w - 0.05):
                k.vbox("Tube", "lamp", a, a + 0.03, 2.2, 2.34, z - 1.2, z + 1.2, 0)
        k.vbox("Tube", "paint", x - w, x + w, 0.0, 0.006, b0 + 0.0, b0 + 0.3, 0)   # One line every 40 m.
        for a in (x - 5.0, x + 5.0):
            for m in range(4):
                z = b0 + 5.0 + m * 10.0
                k.vbox("Tube", "paint", a - 0.06, a + 0.06, 0.0, 0.006, z - 1.5, z + 1.5, 0)


def build(k):
    P.materials(k, wall="#5C6468", trim="#3A4145", ceil="#3E4346")
    shell(k)
    hub(k)
    strafe(k)
    rocket(k)
    basics(k)
    pads(k)
    tube(k)


def scene(k):
    mapscene.space_world()
    for r in (L.HUB, L.STRAFE, L.ROCKET, L.BASIC, L.PADS_ROOM):
        n = max(1, round((r[3] - r[2]) / 14))
        for i in range(n):
            mapscene.light(k, "Bay", "AREA", ((r[0] + r[1]) / 2, r[4] - 1.4, r[2] + (r[3] - r[2]) * (i + 0.5) / n), 900.0, (1, 0.93, 0.82), 6.0)
    for i in range(4):
        mapscene.light(k, "TubeBay", "AREA", (L.TUBE_X, L.TUBE_H - 0.6, -20.0 * i), 700.0, (1, 0.93, 0.82), 8.0)


VIEWS = {
    "hub": ((0.0, 1.7, 10.5), (0.0, 4.2, -12.0), 15.0),
    "strafe": ((0.0, 1.7, -16.0), (0.0, 0.8, -46.0), 16.0),
    "gaps": ((-11.5, 2.6, -39.0), (4.0, -1.5, -50.0), 15.0),
    "rocket": ((14.0, 1.7, 0.0), (36.0, 6.0, 0.5), 13.0),
    "basic": ((-14.0, 1.7, 0.0), (-36.0, 1.0, -1.0), 14.0),
    "slalom": ((-15.0, 1.7, 6.0), (-38.0, 1.2, 6.0), 15.0),
    "pads": ((0.0, 1.7, 13.4), (0.0, 4.5, 40.0), 14.0),
    "tube": ((300.0, 1.7, 8.0), (300.0, 2.0, -60.0), 16.0),
}

mapscene.run("training", L, build, VIEWS, scene, cutaway=("Ceil", "CeilTruss", "Gantry", "Girder"), plan=(0.0, -12.0, 112.0))
