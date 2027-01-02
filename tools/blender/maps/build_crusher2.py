"""Ore Crusher (crusher2). Look and routes: docs/MAP_PLAN.md.
Layout numbers: tools/layouts/crusher2.py. Run headless:

    blender -b -P tools/blender/maps/build_crusher2.py -- [--render <dir>] [--views concept,...|all]
        [--samples N] [--res WxH] [--glb <file.glb>] [--save <file.blend>]

Around the main space (docs/MAP_PLAN.md): base interiors, tunnel, cover,
crusher-throat hazard (open; maps/hazard.gd). The hall shell is mirrored on x = 0: most
builders take s = -1 (west) / +1 (east). The routes differ: roof stair only in the east base
(L.ROOF_STAIR_SIDES), the west roof is reached by PadRoofW, catwalk gaps per side (L.CATWALK_GAPS).
"""
import math
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "blender"))
sys.path.insert(0, os.path.join(ROOT, "tools", "layouts"))

import bmesh  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import mapscene  # noqa: E402
from mapkit import to_bl  # noqa: E402
import crusher2 as L  # noqa: E402

HX, HZ = L.HALF_X, L.HALF_Z
RND = random.Random(8)


def materials(k):
    """Concept 08: gray steel, olive-ochre caution paint, rust-red / steel-blue base markings (desaturated,
    MAP_PLAN rule 3), black angular ore, warm buried work light."""
    k.mat("floor", "#4C4A46", metallic=0.3, roughness=0.7)
    k.mat("deck", "#5C5A55", metallic=0.35, roughness=0.65)
    k.mat("steel", "#77736C", metallic=0.35, roughness=0.6)
    k.mat("steel_dark", "#4E4B47", metallic=0.4, roughness=0.6)
    k.mat("plat", "#8E8A82", metallic=0.2, roughness=0.7)
    k.mat("stair", "#B2AEA4", metallic=0.05, roughness=0.75)
    k.mat("olive", "#7A7A3E", metallic=0.15, roughness=0.75)        # Olive-ochre caution paint.
    k.mat("rust_red", "#8A4E42", metallic=0.1, roughness=0.8)
    k.mat("steel_blue", "#566E86", metallic=0.1, roughness=0.8)
    k.mat("ore", "#37332F", metallic=0.1, roughness=0.85)
    k.mat("roller", "#625E58", metallic=0.55, roughness=0.45)
    k.mat("recess", "#24221F", roughness=0.9)
    k.mat("work_lamp", "#FFC080", emission=2.0)                     # Buried trench light.
    mapscene.room_mats(k, wall="#6A665F", trim="#4A4742", ceil="#55524C")


def hull(k, group, mat, pts, collide_name=None):
    """Convex solid through Godot points; optional collision hull."""
    bl = [to_bl(*p) for p in pts]
    bm = bmesh.new()
    for p in bl:
        bm.verts.new(p)
    bmesh.ops.convex_hull(bm, input=bm.verts)
    k._append(group, mat, bm)
    if collide_name:
        k.hulls.append((k._unique(collide_name), bl))


def rolled_box(k, group, mat, center, size, roll_rad):
    """Box (Godot size x, y, z) rotated about the Godot z axis by roll_rad (from +x toward +y)."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector((size[0], size[2], size[1])), verts=bm.verts)
    k._bevel(bm, 0.08)
    # Godot +z is Blender -y; rotating +x toward +y (Godot) = +x toward +z (Blender) = about Blender -y.
    m = Matrix.Translation(to_bl(*center)) @ Matrix.Rotation(roll_rad, 4, Vector((0.0, -1.0, 0.0)))
    k._append(group, mat, bm, m)


def deck(k, name, mat, x0, x1, y0, y1, z0, z1):
    """Solid platform. Plates sit just above the walk surface so they do not share a face with the body."""
    k.block(name, mat, x0, x1, y0, y1, z0, z1, bevel=0.0)
    k.plates(name + "Deck", "plat", x0, x1, z0, z1, y1 + 0.02, thick=0.018, bevel=0.0)


# ---------------------------------------------------------------- Floor, courtyard, trenches

def ground(k):
    """0 m floor as a thin slab (-0.6..0) so the tunnel fits below; holes for the trenches, the crusher
    throats and the base stairwells."""
    t0, t1 = L.TRENCH_X
    z0, z1 = L.TRENCH_Z
    p0, p1 = L.PIT_X
    w0, w1, wz0, wz1 = L.STAIRWELL
    pieces = [(-p0, p0, -HZ, HZ, True)]
    for s in (-1, 1):
        sx = lambda a, b: tuple(sorted((s * a, s * b)))
        pieces += [sx(p0, t0) + (-HZ, L.PIT_Z[0], True), sx(p0, t0) + (L.PIT_Z[1], HZ, True),
                   sx(t0, t1) + (-HZ, z0, True), sx(t0, t1) + (z1, HZ, True), sx(t1, L.BASE_X[0]) + (-HZ, HZ, True),
                   sx(L.BASE_X[0], w0) + (-HZ, HZ, False), sx(w0, HX) + (-HZ, wz0, False), sx(w0, HX) + (wz1, HZ, False)]
    for x0, x1, za, zb, tiled in pieces:
        if tiled:
            k.block("Floor", "floor", x0, x1, -0.6, L.G, za, zb, bevel=0.0)
        else:
            k.block("FloorBase", "deck", x0, x1, -0.6, L.G, za, zb, bevel=0.0)
    k.plates("CourtDeck", "deck", -L.COURT_X, L.COURT_X, -6.0, L.BALCONY[2], L.G + 0.02, thick=0.018, bevel=0.0)
    for s in (-1, 1):
        x0, x1 = sorted((s * t1, s * L.BASE_X[0]))
        k.plates("SideDeck", "deck", x0, x1, -HZ, HZ, L.G + 0.02, thick=0.018, bevel=0.0)
        x0, x1 = sorted((s * t0, s * t1))
        k.plates("SideDeck", "deck", x0, x1, z1, HZ, L.G + 0.02, thick=0.018, bevel=0.0)
    # Painted olive lane lines, chevrons and drain grates (concept courtyard).
    for x in (-2.0, 2.0):                             # Between the cart tracks.
        for z in range(-4, 21, 4):
            k.vbox("CourtPaint", "olive", x - 0.09, x + 0.09, L.G, L.G + 0.012, z, z + 2.2, 0)
    for zc in (-4.0, 16.5):
        for s in (-1, 1):
            for i in range(2):
                x = s * (0.5 + i * 1.0)
                k.vbox_c("CourtPaint", "olive", (x, L.G + 0.006, zc), (0.35, 0.012, 2.0), 0.0, yaw_deg=s * 35.0)
    for s in (-1, 1):
        for zc in (-1.0, 9.0):
            mapscene.grate(k, "Drain", s * 6.8 - 0.7, s * 6.8 + 0.7, zc - 2.0, zc + 2.0, L.G + 0.01)


def trenches(k):
    t0, t1 = L.TRENCH_X
    z0, z1 = L.TRENCH_Z
    e0, e1 = L.TRENCH_STEP_Z
    v0, v1 = L.CONVEYOR_X
    for s in (-1, 1):
        xa, xb = sorted((s * t0, s * t1))
        xc = s * (v0 + v1) / 2
        k.block("FloorTrench", "steel_dark", xa, xb, -4.0, L.TRENCH_Y, z0, e0, bevel=0.0)
        k.stairs(f"TrenchDown{s}", "stair", xa, xb, e0, e1, L.TUNNEL_Y, L.TRENCH_Y, "north", edge_mat="guide", ramp=True)
        # Trench walls below the thin floor slab (the slab sits at -0.6..0).
        for x in (s * t0 - s * 0.2, s * t1 + s * 0.2):
            k.block("WallTrench", "steel_dark", x - 0.2, x + 0.2, L.TUNNEL_Y, -0.6, z0, z1, bevel=0.0)
        k.block("WallTrench", "steel_dark", xa - 0.4, xb + 0.4, -4.0, -0.6, z0 - 0.4, z0, bevel=0.0)
        # North end: a ramp out of the lane onto the floor before the crusher.
        rx0, rx1 = sorted((s * v1, s * t1))
        k.stairs(f"TrenchUp{s}", "stair", rx0, rx1, *L.TRENCH_RAMP_Z, L.TRENCH_Y, L.G, "north", edge_mat="guide", ramp=True)
        mapscene.edge_line(k, *sorted((s * v0, s * v1)), z0 - 0.06, z0 - 0.06, L.G)
        # Crate on the belt: 1.4 m from the lane, then 1.6 m up to the courtyard rim (both jumpable).
        b0, b1, bz0, bz1, btop = L.CLIMB_BOX
        x0, x1 = sorted((s * b0, s * b1))
        mapscene.crate(k, (x0 + x1) / 2, (bz0 + bz1) / 2, x1 - x0, bz1 - bz0, btop + 2.2, y=-2.2)
        # Conveyor bed with rollers on the lane side and a load of angular ore.
        cb = (v1 - v0) / 2
        ce = e0 - 2.7                                    # The transfer box ends 2.5 m before the slope to the tunnel.
        k.block("CoverConveyor", "steel", xc - cb, xc + cb, L.TRENCH_Y, -2.2, z0, ce, bevel=0.05)
        k.vbox("Conveyor", "recess", xc - cb + 0.2, xc + cb - 0.2, -2.2, -2.17, z0, ce, 0)
        z = z0 + 0.6
        while z < ce - 0.3:
            k.vbox_c("ConveyorWheel", "roller", (s * (v1 + 0.1), -2.55, z), (0.3, 0.5, 0.5), 0.1)
            z += 1.6
        z = z0 + 0.8
        while z < ce - 0.5:
            if not bz0 - 0.6 < z < bz1 + 0.6:
                k.rock("Ore", "ore", (xc + RND.uniform(-0.6, 0.6), -2.0, z), RND.uniform(0.35, 0.65),
                       seed=RND.randint(0, 99999), collide=False, subdiv=1, jag=0.35, squash=(1.0, 0.6, 1.0))
            z += RND.uniform(0.6, 1.1)
        # Plausibility review 2026-12-25: where the ore comes from and goes. North end: a chute mouth out of
        # the trench head wall drops the crushed ore (split inside the plinth) onto the belt. South end: an
        # enclosed transfer box over the belt end tips it down into a bunker under the trench floor, so the ore
        # does not run onto the tunnel stairs. 1.6 m above the trench floor (cover).
        # Parts join existing (group, material) batches: the model is at its 200-mesh budget.
        k.vbox("WallTrench", "steel_dark", xc - 0.9, xc + 0.9, -2.0, -0.7, z0, z0 + 0.7, 0.05)
        k.col_box("CoverChute", xc - 0.9, xc + 0.9, -2.0, -0.7, z0, z0 + 0.7)
        k.vbox("Conveyor", "recess", xc - 0.7, xc + 0.7, -2.02, -1.98, z0 + 0.05, z0 + 0.6, 0)
        k.vbox("HopperStripe", "olive", xc - 0.92, xc + 0.92, -0.95, -0.75, z0 + 0.7, z0 + 0.72, 0)
        for i in range(3):
            k.rock("Ore", "ore", (xc + (i - 1) * 0.5, -2.05, z0 + 0.4), 0.3, seed=RND.randint(0, 99999),
                   collide=False, subdiv=1, jag=0.35, squash=(1.0, 0.6, 1.0))
        tz0, tz1 = ce - 1.8, ce + 0.2
        tx0, tx1 = sorted((s * v0, s * (v1 + 0.2)))
        k.vbox("WallTrench", "steel_dark", tx0, tx1, L.TRENCH_Y, -1.4, tz0, tz1, 0.06)
        k.col_box("CoverTransfer", tx0, tx1, L.TRENCH_Y, -1.4, tz0, tz1)
        k.vbox("TrenchRib", "steel", tx0 - 0.05, tx1 + 0.05, -1.6, -1.45, tz0 - 0.05, tz1 + 0.05, 0.02)
        k.vbox("HopperStripe", "olive", tx0 - 0.02, tx1 + 0.02, -2.3, -2.1, tz0 - 0.02, tz0, 0)
        k.vbox("Conveyor", "recess", xc - cb + 0.1, xc + cb - 0.1, -2.15, -2.1, tz0 - 0.03, tz0 - 0.01, 0)  # Belt slot.
        k.vbox_c("TrenchLamp", "work_lamp", (xc, -1.8, tz1 + 0.02), (0.9, 0.12, 0.04), 0.0)
        # Work lamps along both trench walls (buried orange light), wall ribs.
        for x in (xa + 0.02, xb - 0.02):
            for z in range(int(z0) + 3, int(e0), 4):
                k.vbox_c("TrenchLamp", "work_lamp", (x, -1.6, z), (0.05, 0.18, 0.7), 0.0)
                k.vbox_c("TrenchRib", "steel", (x, -1.6, z + 2.0), (0.3, 2.8, 0.4), 0.05)
        # Both rims are open with a guide strip: dropping into the trench is a route.
        spans = [(z0, L.BRIDGES_Z[0][0]), (L.BRIDGES_Z[0][1], bz0 - 0.5), (bz1 + 0.5, L.BRIDGES_Z[1][0])]
        for za, zb in spans:
            mapscene.edge_line(k, s * t0, s * t0, za, zb, L.G)
        xg = s * t1
        k.vbox("Guide", "guide", min(xg, xg - s * 0.12), max(xg, xg - s * 0.12), L.G - 0.02, L.G + 0.01, z0, e0, 0)
        # Grate bridges at 0 m.
        for za, zb in L.BRIDGES_Z:
            k.block(f"PlatBridge{s}", "steel_dark", xa, xb, L.G - 0.35, L.G - 0.1, za, zb, bevel=0.03)
            mapscene.grate(k, "BridgeGrate", xa, xb, za, zb, L.G, along="x")
            k.col_box(f"PlatBridgeTop{s}", xa, xb, L.G - 0.1, L.G, za, zb)
            for z in (za + 0.1, zb - 0.1):
                mapscene.edge_line(k, xa, xb, z, z, L.G)


# ---------------------------------------------------------------- Bases (round 2: buildings with interiors)

def bases(k):
    """Each base: 1F stair hall / armory / locker, 2F control room / gallery, walkable roof at 8 m. Rooms use
    |x| ranges from the layout; the hall facade is at |x| = 20."""
    for s in (-1, 1):
        mark = "rust_red" if s < 0 else "steel_blue"
        sx = lambda a, b: tuple(sorted((s * a, s * b)))
        face, back = ("w", "e") if s > 0 else ("e", "w")
        R1, R2 = L.BASE_ROOMS_1F, L.BASE_ROOMS_2F
        y2, yr = L.BASE_2F, L.BASE_ROOF
        # 1F (ceilings are the 2F slab).
        a = R1["StairHall"]
        mapscene.room(k, f"StairHall{s}", *sx(a[0], a[1]), a[2], a[3], L.G, y2 - 0.5,
                      doors={face: [(-15.0, 3.0)], "s": [(s * 24.0, 2.6)]}, walls="nsew", ceil=False)
        a = R1["Armory"]
        mapscene.room(k, f"Armory{s}", *sx(a[0], a[1]), a[2], a[3], L.G, y2 - 0.5,
                      doors={face: [(1.0, 3.2)], "s": [(s * 24.0, 2.6)]}, walls=face + back + "s", ceil=False)
        a = R1["Locker"]
        mapscene.room(k, f"Locker{s}", *sx(a[0], a[1]), a[2], a[3], L.G, y2 - 0.5, doors={face: [(13.0, 3.0)]},
                      walls=face + back + "s", ceil=False)
        # 2F slab with the stair hole.
        h0, h1, hz0, hz1 = L.STAIR_1F_2F
        ho = h0 - L.STAIR_CLEAR
        for x0, x1, z0, z1 in (sx(20.0, ho) + (-HZ, 18.0), sx(ho, HX) + (-HZ, hz0), sx(ho, HX) + (hz1, 18.0)):
            k.block(f"Floor2F{s}", "steel_dark", x0, x1, y2 - 0.5, y2 - 0.06, z0, z1, bevel=0.0)
            k.block(f"Floor2FTop{s}", "plat", x0, x1, y2 - 0.06, y2, z0, z1, bevel=0.0)
        k.stairs(f"BaseStairA{s}", "stair", *sx(h0, h1), hz0, hz1, L.G, y2, "north", edge_mat="guide")
        # Holes in the floors have no rails (owner 2026-12-26: they narrow the way past and catch people): light strips.
        mapscene.edge_line(k, s * (ho - 0.06), s * (ho - 0.06), hz0, hz1, y2)
        mapscene.edge_line(k, *sx(ho, h1), hz1 + 0.06, hz1 + 0.06, y2)
        for z in (-22.5, -17.5, -12.5, -8.0, -3.5, 1.0, 5.5, 11.0, 15.5):      # 1F ceiling lamps, clear of the stairs.
            k.vbox_c("RoomLamp", "lamp", (s * 24.5, y2 - 0.525, z), (1.4, 0.05, 0.26), 0.0)
        # 2F rooms.
        a = R2["Control"]
        mapscene.room(k, f"Control{s}", *sx(a[0], a[1]), a[2], a[3], y2, yr - y2 - 0.4,
                      doors={face: [(sum(L.CATWALK_Z) / 2, 3.0)], "s": [(s * 24.0, 2.6)]}, walls="nsew")
        a = R2["Gallery"]
        # Round 2c wing identity: west (rough processing) keeps two wide viewing windows, east (sorting) a row
        # of narrow windows with an inspection lamp over each.
        windows = [(4.0, 6.0, 3.0, 1.1), (12.0, 6.0, 3.0, 1.1)] if s < 0 else \
                  [(z, 1.2, 2.4, 1.1) for z in L.EAST_SORT_WINDOWS_Z]
        mapscene.room(k, f"Gallery{s}", *sx(a[0], a[1]), a[2], a[3], y2, yr - y2 - 0.4,
                      doors={face: windows}, walls=face + back + "s", ceil=False)
        g0, g1, gz0, gz1 = L.STAIR_2F_ROOF
        go = g0 - L.STAIR_CLEAR
        deck = [sx(20.0, HX - 0.4) + (-HZ + 0.4, 18.0)]          # Roof plates; they leave the stair opening free.
        if s in L.ROOF_STAIR_SIDES:
            deck = [sx(20.0, go) + (-HZ + 0.4, 18.0), sx(go, HX - 0.4) + (-HZ + 0.4, gz0), sx(go, HX - 0.4) + (gz1, 18.0)]
            for x0, x1, z0, z1 in (sx(20.0, go) + (-2.0, 18.0), sx(go, HX) + (-2.0, gz0), sx(go, HX) + (gz1, 18.0)):
                k.block(f"PlatRoof{s}", "steel_dark", x0, x1, yr - 0.4, yr, z0, z1, bevel=0.0)
            k.stairs(f"BaseStairB{s}", "stair", *sx(g0, g1), gz0, gz1, y2, yr, "south", edge_mat="guide")
            k.block(f"WallStairBack{s}", "room_wall", *sx(g0, g1), y2, yr - 0.4, gz1, R2["Gallery"][3], bevel=0.0)  # 1.6 m.
            mapscene.edge_line(k, s * (go - 0.06), s * (go - 0.06), gz0, gz1, yr + 0.08)
            mapscene.edge_line(k, *sx(go, g1), gz0 - 0.06, gz0 - 0.06, yr + 0.08)
        else:
            # No inside stair: the roof is one slab, reached only by the jump pad on the side floor.
            k.block(f"PlatRoof{s}", "steel_dark", *sx(20.0, HX), yr - 0.4, yr, -2.0, 18.0, bevel=0.0)
        mapscene.light(k, f"Gallery{s}", "POINT", (s * 26.0, yr - 1.2, 8.0), 900.0, (1.0, 0.9, 0.78), 1.0)
        # Roof: tiles, open edges with a light strip, cornice, base markings, copper headers.
        for x0, x1, z0, z1 in deck:
            k.plates("RoofDeck", "plat", x0, x1, z0, z1, yr + 0.08)
        xf = s * 20.15
        mapscene.edge_line(k, xf, xf, -HZ + 0.6, 17.85, yr + 0.09)
        mapscene.edge_line(k, *sx(20.15, HX - 0.5), 17.85, 17.85, yr + 0.09)
        xm = s * 19.97
        k.vbox("BaseMark", mark, *sorted((xm, xm + s * 0.04)), 5.0, 6.2, -24.5, -15.0, 0)
        for i in range(4):
            k.vbox_c("BaseMark", mark, (xm + s * 0.02, 5.3, 16.6 - i * 1.4), (0.06, 2.2, 0.55), 0.0)
        k.vbox("BaseMark", mark, *sorted((xm, xm + s * 0.04)), 2.9, 3.3, -25.0, 17.0, 0)
        k.vbox("BaseCornice", "steel_dark", *sorted((s * 19.8, s * 20.4)), yr - 0.5, yr + 0.1, -HZ, 18.2, 0.06)
        xp = s * (HX - 0.6)                              # Against the wall: 1 m behind it was a gap.
        # High enough to jump under; the risers a player can reach collide.
        k.pipe("BasePipe", "copper", [(xp, yr + 0.6, 7.0), (xp, yr + 3.8, 7.0), (xp, yr + 3.8, -HZ + 1.0),
                                       (s * 21.5, yr + 3.8, -HZ + 1.0), (s * 21.5, L.WALL_H - 0.8, -HZ + 1.0),
                                       (s * (HX + 0.2), L.WALL_H - 0.8, -HZ + 1.0)], 0.6,     # Out through the wall.
               flange_mat="flange")
        k.pipe("BasePipe", "copper", [(s * (HX - 0.8), L.G, 19.5), (s * (HX - 0.8), yr + 4.6, 19.5),
                                       (s * 24.0, yr + 4.6, 19.5), (s * 24.0, L.WALL_H - 0.8, 19.5),
                                       (s * (HX + 0.2), L.WALL_H - 0.8, 19.5)], 0.45, flange_mat="flange")
        k.col_box_c("PillarBasePipe", (xp, yr + 2.2, 7.0), (1.2, 4.4, 1.2))
        k.col_box_c("PillarBasePipe", (s * (HX - 0.8), (yr + 4.6) / 2, 19.5), (0.9, yr + 4.6, 0.9))
        wing_facade(k, s)
        furniture(k, s)
        for z in (-2.0, 8.0):
            mapscene.crate(k, s * 26.0, z, 2.0, 2.0, 1.4, y=yr)
        # Stairwell from the locker down to the tunnel (enclosed below the floor).
        w0, w1, wz0, wz1 = L.STAIRWELL
        k.stairs(f"Stairwell{s}", "stair", *sx(w0, w1), wz0, wz1, L.TUNNEL_Y, L.G, "north", edge_mat="guide", ramp=True)
        k.col_box("FloorWellFoot", *sx(w0, w1), L.TUNNEL_Y - 0.4, L.TUNNEL_Y, wz1 - 0.1, wz1 + 0.5)
        # Back the 0.4 m gap with a square slab, 5 mm below adjacent tiles to avoid coplanar faces.
        k.vbox("WellFoot", "floor", *sx(w0, w1), L.TUNNEL_Y - 0.4, L.TUNNEL_Y - 0.005, wz1 - 0.1, wz1 + 0.5, bevel=0.0)
        mapscene.room(k, f"Well{s}", *sx(w0, w1), wz0, wz1, L.TUNNEL_Y, -L.TUNNEL_Y, walls=face + back + "n", ceil=False,
                      light=0)
        mapscene.edge_line(k, s * (w0 - 0.06), s * (w0 - 0.06), wz0, wz1, L.G)


def furniture(k, s):
    """Cover inside a base, the same boxes on both sides. West handles rough ore: sample bins, a tool cabinet, lockers, switch
    desks. East sorts and tests: sieve machines, a lit inspection cabinet, sample racks, light tables."""
    west = s < 0
    mark = "rust_red" if west else "steel_blue"

    def box(mat, x, y, z, size, bevel=0.02):
        k.vbox_c("Furniture", mat, (x, y, z), size, bevel)
    for z in (-5.0, 7.0):                                     # 2 x 2 m, 1.4 m high, in the corners of the armory.
        x = s * 30.6
        k.col_box_c("Cover", (x, 0.7, z), (2.0, 1.4, 2.0))
        if west:                                              # Sample bin: open top, ore inside.
            box("steel_dark", x, 0.5, z, (1.8, 1.0, 1.8))
            for d in (-0.94, 0.94):
                box(mark, x + d, 0.78, z, (0.12, 1.16, 1.9))
                box(mark, x, 0.78, z + d, (1.9, 1.16, 0.12))
                for e in (-0.94, 0.94):
                    box("steel_dark", x + d, 0.7, z + e, (0.18, 1.4, 0.18))
            for i in range(9):
                k.rock("CartOre", "ore", (x + (i % 3 - 1) * 0.55, 1.0, z + (i // 3 - 1) * 0.55), RND.uniform(0.34, 0.42),
                       seed=RND.randint(0, 99999), collide=False, subdiv=1, jag=0.3, squash=(1.0, 0.85, 1.0))
        else:                                                 # Sieve machine: two screens on springs over a motor bed.
            box(mark, x, 0.32, z, (2.0, 0.64, 2.0), 0.05)
            box("steel_dark", x, 0.9, z, (1.6, 0.8, 1.6))
            for y in (0.92, 1.28):
                for d in (-0.92, 0.92):
                    box(mark, x + d, y, z, (0.12, 0.2, 1.96))
                    box(mark, x, y, z + d, (1.96, 0.2, 0.12))
            for d in (-0.8, 0.8):
                for e in (-0.8, 0.8):
                    k.cyl("Furniture", "roller", (x + d, 0.6, z + e), (x + d, 1.34, z + e), 0.07, sides=10)
            for i in range(11):
                box("roller", x + (i - 5) * 0.16, 1.32, z, (0.05, 0.04, 1.76), 0.0)
            box("hazard", x - s * 1.005, 0.5, z, (0.01, 0.1, 1.8), 0.0)
    x, z = s * 24.5, -1.5                                     # 1.6 x 1.6 m, 2.4 m high, in the middle of the armory.
    k.col_box_c("Cover", (x, 1.2, z), (1.6, 2.4, 1.6))
    if west:                                                  # Tool cabinet with drawers on all sides.
        box("steel_dark", x, 1.2, z, (1.52, 2.4, 1.52), 0.04)
        for i, (y, h) in enumerate(((0.3, 0.4), (0.74, 0.4), (1.18, 0.4), (1.82, 0.8))):
            for d in (-0.77, 0.77):
                box(mark, x + d, y, z, (0.05, h, 1.38))
                box(mark, x, y, z + d, (1.38, h, 0.05))
                box("roller", x + math.copysign(0.8, d), y + h / 2 - 0.1, z, (0.03, 0.04, 0.7), 0.0)
                box("roller", x, y + h / 2 - 0.1, z + math.copysign(0.8, d), (0.7, 0.04, 0.03), 0.0)
    else:                                                     # Inspection cabinet: lit window on two sides.
        box(mark, x, 1.2, z, (1.54, 2.4, 1.54), 0.05)
        for d in (-1, 1):
            box("steel_dark", x, 1.6, z + d * 0.77, (1.24, 0.9, 0.05))
            box("lamp", x, 1.6, z + d * 0.797, (1.0, 0.66, 0.01), 0.0)
            box("steel_dark", x + d * 0.77, 1.2, z, (0.05, 2.0, 1.2))
            for i in range(4):
                box("roller", x + d * 0.8, 0.5 + i * 0.14, z, (0.02, 0.04, 0.9), 0.0)
    for xa in (23.0, 24.8):                                   # Along the south wall of the locker room.
        x, z = s * xa, 17.2
        k.col_box_c("CoverLocker", (x, 1.25, z), (1.8, 2.5, 0.8))
        if west:
            box("steel_dark", x, 1.25, z + 0.02, (1.8, 2.5, 0.72), 0.03)
            for i in (-1, 0, 1):
                box(mark, x + i * 0.58, 1.27, z - 0.36, (0.54, 2.3, 0.06))
                box("roller", x + i * 0.58 + 0.19, 1.2, z - 0.4, (0.04, 0.26, 0.03), 0.0)
                for y in (1.95, 2.05, 2.15):
                    box("steel_dark", x + i * 0.58, y, z - 0.395, (0.3, 0.03, 0.01), 0.0)
        else:                                                 # Sample rack: canisters on shelves in front of a solid back.
            box("steel_dark", x, 1.25, z + 0.16, (1.76, 2.46, 0.46))
            for d in (-0.87, 0.87):
                box(mark, x + d, 1.25, z, (0.06, 2.5, 0.8))
            for j in range(5):
                y = 0.06 + j * 0.6
                box(mark, x, y, z, (1.72, 0.08, 0.8))
                for i in range(5 if j < 4 else 0):
                    k.cyl("Furniture", "roller" if (i + j) % 3 else "olive", (x + (i - 2) * 0.32, y + 0.04, z - 0.22),
                          (x + (i - 2) * 0.32, y + 0.36, z - 0.22), 0.11, sides=12)
    for z in (-22.0, -8.0):                                   # Control room upstairs.
        x, y = s * 25.5, L.BASE_2F
        k.col_box_c("CoverConsole", (x, y + 0.55, z), (3.0, 1.1, 1.0))
        box("steel_dark", x, y + 0.55, z, (3.0, 1.1, 0.96), 0.05)
        for i in (-1, 0, 1):
            for d in (-0.49, 0.49):
                box(mark, x + i * 0.96, y + 0.5, z + d, (0.86, 0.7, 0.03))
        if west:                                              # Switch desk: one light strip, rows of large buttons.
            box("lamp", x, y + 1.115, z - 0.3, (2.6, 0.03, 0.14), 0.0)
            for i in range(8):
                for d in (0.0, 0.26):
                    box("olive" if (i + int(d * 10)) % 3 else mark, x + (i - 3.5) * 0.32, y + 1.11, z + d, (0.18, 0.06, 0.14), 0.01)
        else:                                                 # Light table with drill cores laid out on it.
            box("lamp", x, y + 1.115, z, (2.4, 0.03, 0.6), 0.0)
            for i in range(4):
                k.cyl("Furniture", "roller" if i % 2 else "olive", (x - 1.0 + 0.2 * (i % 2), y + 1.16, z - 0.21 + i * 0.14),
                      (x + 0.6 + 0.2 * (i % 3), y + 1.16, z - 0.21 + i * 0.14), 0.035, sides=8)


def wing_facade(k, s):
    """Round 2c (Codex review): the two wings must read differently from the hall, not only by paint.
    West = rough processing: a big loading shutter and an exposed hoist frame on the 1F facade.
    East = sorting: narrow 2F windows (see bases) with inspection lamps and slim vertical fins."""
    xf = s * 20.0                                     # Hall face of the base (walls stand at |x| 20.0..20.4).
    out = -s                                          # Toward the hall.
    if s < 0:
        z0, z1 = L.WEST_SHUTTER_Z
        k.vbox("Shutter", "steel_dark", *sorted((xf, xf + out * 0.12)), L.G, 3.8, z0, z1, 0.03)
        for i in range(12):                           # Roller-shutter slats.
            y = 0.25 + i * 0.3
            k.vbox("Shutter", "steel", *sorted((xf + out * 0.12, xf + out * 0.16)), y, y + 0.18, z0 + 0.15, z1 - 0.15, 0.0)
        for zz in (z0 - 0.25, z1):                     # Heavy frame.
            k.vbox("ShutterFrame", "rust_red", *sorted((xf, xf + out * 0.22)), L.G, 4.2, zz, zz + 0.25, 0.03)
        k.vbox("ShutterFrame", "rust_red", *sorted((xf, xf + out * 0.22)), 3.8, 4.2, z0 - 0.25, z1 + 0.25, 0.03)
        mapscene.hazard_stripes(k, "ShutterSill", *sorted((xf + out * 0.05, xf + out * 1.2)), z0, z1, L.G + 0.01,
                                along="z", width=0.5)
        z0, z1 = L.WEST_HOIST_Z
        xr = xf + out * 0.35
        for zz in (z0, z1):                            # Two hoist rails from above head height up to the roof cornice.
            k.vbox_c("Hoist", "steel_dark", (xr, 6.1, zz), (0.3, 5.4, 0.3), 0.04)
            k.vbox_c("Hoist", "rust_red", (xf + out * 0.2, 3.6, zz), (0.5, 0.35, 0.5), 0.04)               # Wall shoe.
        k.vbox_c("Hoist", "rust_red", (xr, 8.6, (z0 + z1) / 2), (0.5, 0.5, z1 - z0 + 0.6), 0.05)
        k.vbox_c("HoistCarriage", "olive", (xr, 6.2, (z0 + z1) / 2), (0.4, 0.9, z1 - z0 - 0.4), 0.05)
        k.vbox_c("HoistHook", "steel_dark", (xr, 5.3, (z0 + z1) / 2), (0.2, 0.9, 0.2), 0.02)
    else:
        for z in L.EAST_SORT_WINDOWS_Z:               # Inspection lamps over the narrow windows, slim fins between.
            k.vbox_c("InspectLamp", "lamp", (xf + out * 0.08, L.BASE_2F + 3.75, z), (0.06, 0.1, 0.8), 0.0)
            k.vbox_c("SortFin", "steel_blue", (xf + out * 0.12, L.BASE_2F + 2.0, z + 1.25), (0.24, 3.4, 0.16), 0.02)


def tunnel(k):
    """Conveyor tunnel under the south end: both trench ends, a junction under the courtyard and both base
    stairwells (floor -4.5, ceiling -1.0)."""
    y, h = L.TUNNEL_Y, L.TUNNEL_H
    x0, x1, z0, z1 = L.TUNNEL
    tc = sum(L.TRENCH_X) / 2
    tw = L.TRENCH_X[1] - L.TRENCH_X[0]                 # Flush with the trench walls.
    lc = sum(L.TUNNEL_LINKS[0][:2]) / 2
    lw = L.TUNNEL_LINKS[0][1] - L.TUNNEL_LINKS[0][0]
    jx0, jx1, jz0, jz1 = L.TUNNEL_JUNCTION
    k.block("FloorTunnel", "steel_dark", x0, x1, y - 0.5, y, jz0, z1, bevel=0.0)
    mapscene.room(k, "Tunnel", x0, x1, z0, z1, y, h, walls="nsew", light=1400.0, light_color=(1.0, 0.7, 0.42),
                  doors={"n": [(-tc, tw), (tc, tw), (0.0, jx1 - jx0), (-lc, lw), (lc, lw)]})
    mapscene.room(k, "Junction", jx0, jx1, jz0, jz1, y, h, walls="new", light=500.0, light_color=(1.0, 0.7, 0.42))
    for s in (-1, 1):
        a, b = sorted((s * L.TUNNEL_LINKS[0][0], s * L.TUNNEL_LINKS[0][1]))
        mapscene.room(k, f"Link{s}", a, b, L.TUNNEL_LINKS[0][2], L.TUNNEL_LINKS[0][3], y, h, walls="ew", light=0)
    k.pipe("TunnelPipe", "copper", [(x0 + 0.5, y + h - 0.45, z1 - 0.5), (x1 - 0.5, y + h - 0.45, z1 - 0.5)], 0.3,
           flange_mat="flange", flange_every=4.0)
    k.pipe("TunnelPipe", "copper", [(x0 + 0.5, y + 0.4, z1 - 0.4), (x1 - 0.5, y + 0.4, z1 - 0.4)], 0.25)
    mapscene.hazard_stripes(k, "TunnelPaint", -4.0, 4.0, z0 + 0.2, z0 + 0.8, y + 0.01, along="x")


def track_x(z):
    """Centre |x| of a cart track at z: out of the service door under the dais, through both carts of its side, into the door
    under the balcony."""
    def ease(a, b):
        t = min(1.0, max(0.0, (z - a) / (b - a)))
        return t * t * (3 - 2 * t)
    (north, _), (south, _) = L.CARTS[1], L.CARTS[3]
    return 6.0 + (north - 6.0) * ease(-9.5, -2.5) + (south - north) * ease(5.0, 13.0)


def carts(k):
    """Ore carts in the courtyard: cover (2.4 m), heaped with ore, on a track from door to door."""
    for i, (x, z) in enumerate(L.CARTS):
        mapscene.ore_cart(k, x, L.G, z, "olive", "steel_dark", "roller", "ore", seed=i + 1, rail=0.08)
    z0, z1 = L.DAIS[3], L.BALCONY[2]
    n = int((z1 - z0) / 0.5)
    for s in (-1, 1):
        for rail in (-0.6, 0.6):
            for i in range(n):
                pts = []
                for z in (z0 + (z1 - z0) * i / n, z0 + (z1 - z0) * (i + 1) / n):
                    slope = (track_x(z + 0.05) - track_x(z - 0.05)) / 0.1
                    x = track_x(z) + rail * math.hypot(1.0, slope)          # Constant gauge in the curves.
                    pts += [(s * (x + d), y, z) for d in (-0.04, 0.04) for y in (L.G, L.G + 0.08)]
                k.solid("Cart", "roller", pts)
        z = z0 + 0.4
        while z < z1 - 0.2:
            yaw = -s * math.degrees(math.atan((track_x(z + 0.05) - track_x(z - 0.05)) / 0.1))
            k.vbox_c("Cart", "steel_dark", (s * track_x(z), L.G + 0.02, z), (1.7, 0.04, 0.2), 0.0, yaw_deg=yaw)
            z += 0.8


# ---------------------------------------------------------------- Dais, catwalks, balcony

def dais(k):
    x0, x1, z0, z1 = L.DAIS
    deck(k, "PlatDais", "steel", x0, x1, L.G, L.M, z0, z1)
    sx0, sx1, sz0, sz1 = L.CENTER_STAIR
    k.stairs("CenterStair", "stair", sx0, sx1, sz1 - (sz1 - sz0), sz1, L.G, L.M, "north", edge_mat="guide", ramp=True)
    for s in (-1, 1):
        # Stair cheek walls with lamps (concept), front-face doors, light strip on the dais edge.
        xc = s * (sx1 + 0.5)
        k.block(f"CoverCheek{s}", "steel", min(xc - 0.5, xc + 0.5), max(xc - 0.5, xc + 0.5), L.G, L.M + 1.0, sz0, z1 + 0.6)
        k.vbox_c("CheekLamp", "lamp", (xc, L.M + 0.6, sz0 - 0.02), (0.6, 0.15, 0.04), 0.0)
        k.vbox_c("CheekLamp", "lamp", (xc, 1.2, sz0 - 0.02), (0.2, 0.6, 0.04), 0.0)
        xd = s * 6.0
        k.vbox_c("DaisDoor", "recess", (xd, 1.25, z1 + 0.02), (2.2, 2.5, 0.06), 0.0)
        k.vbox_c("DaisDoor", "lamp", (xd, 2.75, z1 + 0.04), (1.6, 0.12, 0.04), 0.0)
        mapscene.edge_line(k, *sorted((s * (sx1 + 1.1), s * x1)), z1 - 0.06, z1 - 0.06, L.M)
    # Back of the dais: a 2 m service wall up to the roller plinth, open at the two crusher throats.
    p0, p1 = L.PIT_X
    k.vbox("DaisBack", "steel_dark", -p0, p0, L.M, 5.0, z0 - 0.6, z0, 0.05)
    for s in (-1, 1):
        xa, xb = sorted((s * p0, s * p1))
        mapscene.hazard_stripes(k, "PitEdge", xa, xb, z0, z0 + 0.6, L.M, along="x", width=0.5)
        pz0, pz1 = L.PIT_Z
        k.block("PitFloor", "recess", xa, xb, -3.4, -3.0, pz0, pz1, bevel=0.0, collide=False)
        for x in (xa - 0.4, xb):
            k.vbox("PitWall", "steel_dark", x, x + 0.4, -3.0, 0.0, pz0, pz1, 0.0)
        k.vbox("PitWall", "steel_dark", xa, xb, -3.0, 0.0, pz1, pz1 + 0.4, 0.0)
        k.vbox_c("PitLamp", "work_lamp", ((xa + xb) / 2, -1.0, pz0 + 0.05), (1.4, 0.2, 0.05), 0.0)
        k.vbox_c("PitLamp", "work_lamp", ((xa + xb) / 2, 1.5, pz0 + 0.05), (1.4, 0.2, 0.05), 0.0)
        for x in (xa - 0.03, xb + 0.03):                        # Warning beacons on the throat cheeks.
            k.vbox_c("PitLamp", "work_lamp", (x, 4.2, (pz0 + pz1) / 2), (0.06, 0.25, 1.6), 0.0)
        k.vbox_c("PitTeeth", "roller", ((xa + xb) / 2, -2.6, pz0 + 0.6), (1.8, 0.8, 1.0), 0.1)
    for xd in (-4.0, 0.0, 4.0):
        k.vbox_c("DaisBackDoor", "recess", (xd, 4.0, z0 + 0.02), (1.8, 1.9, 0.06), 0.0)
        k.vbox_c("DaisBackDoor", "lamp", (xd, 5.05, z0 + 0.04), (1.4, 0.1, 0.04), 0.0)


def catwalks(k):
    za, zb = L.CATWALK_Z
    c0, c1 = L.CATWALK_X
    for s in (-1, 1):
        gap = L.CATWALK_GAPS[s]
        st0, st1 = L.CATWALK_STEP_X
        sa, sb = sorted((s * st0, s * st1))
        k.stairs(f"CatStep{s}", "stair", sa, sb, za, zb, L.M, L.BASE_2F, "east" if s > 0 else "west", edge_mat="guide")
        spans = ((c0, gap[0]), (gap[1], st0)) if gap else ((c0, st0),)
        for xa, xb in spans:
            x0, x1 = sorted((s * xa, s * xb))
            k.block(f"PlatCatwalk{s}", "steel", x0, x1, L.M - 0.35, L.M, za, zb, bevel=0.0)
            mapscene.grate(k, "CatGrate", x0 + 0.1, x1 - 0.1, za + 0.1, zb - 0.1, L.M + 0.02, along="x")
            for z in (za + 0.1, zb - 0.1):
                mapscene.edge_line(k, x0, x1, z, z, L.M)
            for z in (za + 0.12, zb - 0.12):
                k.vbox("CatTruss", "steel_dark", x0, x1, L.M - 0.9, L.M - 0.35, z - 0.1, z + 0.1, 0.02)
            for x in (x0 + 0.4, x1 - 0.4):
                k.vbox_c("CatLamp", "lamp", (x, L.M - 0.37, (za + zb) / 2), (0.5, 0.04, 1.2), 0.0)
        for x in (gap or ()):
            k.vbox("Guide", "guide", s * x - 0.06, s * x + 0.06, L.M - 0.04, L.M + 0.01, za, zb, 0)
        # Legs on the trench rim, away from the base door and the trench lane (none under the east gap); brackets above
        # head height carry the end at the base.
        for z in (za + 0.2, zb - 0.2):
            if not gap:
                h = L.M - 0.35
                k.vbox_c("CatLeg", "steel_dark", (s * 14.3, h / 2, z), (0.35, h, 0.35), 0.0)
                k.col_box_c("PillarCatLeg", (s * 14.3, h / 2, z), (0.35, h, 0.35))
            k.ramp("CatTruss", "steel_dark", (s * 19.95, 2.0, z), (s * 17.6, L.M - 0.4, z), 0.16, thick=0.16, collide=False)


def balcony(k):
    x0, x1, z0, z1 = L.BALCONY
    deck(k, "PlatBalcony", "steel", x0, x1, L.G, L.M, z0, z1)
    mapscene.edge_line(k, -4.8, 4.8, z0 + 0.06, z0 + 0.06, L.M)
    for sx0, sx1, sz0, sz1 in L.BALCONY_STAIRS:
        k.stairs(f"BalconyStair{int(sx0)}", "stair", sx0, sx1, sz0, sz1, L.G, L.M, "south", edge_mat="guide", ramp=True)
    k.vbox_c("BalconyFace", "olive", (0.0, 2.6, z0 - 0.02), (9.0, 0.3, 0.04), 0.0)
    for xd in (-3.5, 3.5):                            # The cart tracks end here.
        k.vbox_c("BalconyDoor", "recess", (xd, 1.25, z0 - 0.02), (2.0, 2.4, 0.06), 0.0)


# ---------------------------------------------------------------- Crusher

def crusher(k):
    z0, z1 = L.CRUSHER_Z            # -26 .. -18
    zf = z1 - 0.2
    p0, p1 = L.PIT_X
    pz0 = L.PIT_Z[0]
    # Keep the collider behind the bevelled plinth so the front face is not a see-through seam.
    inset = 0.08
    k.col_box("WallCrusher", -15.0, 15.0, L.G, 16.5, z0 + inset, pz0)
    k.block("CrusherPlinth", "steel_dark", -12.0, 12.0, L.G, 5.0, z0, pz0, collide=False)
    for xa, xb in ((-15.0, -p1), (-p0, p0), (p1, 15.0)):            # Front strip, open at the throats.
        k.col_box("WallCrusher", xa, xb, L.G, 16.5, pz0, zf - inset)
        k.block("CrusherPlinth", "steel_dark", max(xa, -12.0), min(xb, 12.0), L.G, 5.0, pz0, zf, collide=False)
    for s in (-1, 1):
        xa, xb = sorted((s * p0, s * p1))
        k.col_box("WallCrusher", xa, xb, 5.0, 16.5, pz0, zf - inset)
    # The housing collision is a full box; the hopper mesh does not cover its front, back or sides.
    k.vbox("CrusherPlinth", "steel_dark", -15.0, 15.0, 6.0, 16.5, zf - inset - 0.06, zf - inset, 0.0)
    k.vbox("CrusherPlinth", "steel_dark", -15.0, 15.0, 5.0, 16.5, z0 + inset, z0 + inset + 0.06, 0.0)
    k.vbox("CrusherPlinth", "steel_dark", -15.0, -14.94, 5.0, 16.5, z0 + inset, zf - inset, 0.0)
    k.vbox("CrusherPlinth", "steel_dark", 14.94, 15.0, 5.0, 16.5, z0 + inset, zf - inset, 0.0)
    k.vbox("CrusherRecess", "recess", -9.0, 9.0, 5.0, 14.0, z0, z0 + 2.0, 0)
    # Trapezoid hopper cheeks leaning outward (wider at the top), olive caution stripes on their faces.
    for s in (-1, 1):
        pts = []
        for z in (z0 + 1.0, zf):
            for x, y in ((8.6, 5.0), (12.6, 5.0), (15.0, 16.0), (11.2, 16.0)):
                pts.append((s * x, y, z))
        hull(k, "HopperCheek", "steel", pts)
        for i in range(4):
            t = 0.2 + i * 0.18
            x = s * (8.6 + (11.2 - 8.6) * t + 1.6)
            y = 5.0 + 11.0 * t
            k.vbox_c("HopperStripe", "olive", (x, y, zf + 0.02), (0.6, 1.2, 0.04), 0.0)
        hull(k, "HopperSide", "steel_dark", [(s * 12.6, 5.0, zf), (s * 15.0, 16.0, zf), (s * 15.0, 16.0, z0),
                                             (s * 14.0, 5.0, z0), (s * 14.0, 0.0, z0), (s * 12.6, 0.0, zf)])
        k.vbox_c("HopperPost", "steel_dark", (s * 12.8, 2.5, zf + 0.3), (1.0, 5.0, 0.8), 0.08)
        k.col_box_c("PillarHopperPost", (s * 12.8, 2.5, zf + 0.3), (1.0, 5.0, 0.8))
    # Lintel and the hopper lip; ore heaped above.
    hull(k, "HopperLip", "steel", [(-15.0, 16.0, zf), (15.0, 16.0, zf), (-11.2, 13.6, zf), (11.2, 13.6, zf),
                                   (-15.0, 16.6, z0), (15.0, 16.6, z0), (-15.0, 16.6, zf - 0.6), (15.0, 16.6, zf - 0.6),
                                   (-11.2, 13.6, z0 + 1.0), (11.2, 13.6, z0 + 1.0)])
    k.vbox_c("HopperLip", "lamp", (0.0, 13.75, zf + 0.04), (8.0, 0.12, 0.04), 0.0)
    for _ in range(26):
        x = RND.uniform(-11.0, 11.0)
        k.rock("OrePile", "ore", (x, 16.4 + (11.0 - abs(x)) * 0.12 + RND.uniform(0, 0.4), RND.uniform(z0 + 1.0, zf - 1.5)),
               RND.uniform(1.0, 1.5), seed=RND.randint(0, 99999), collide=False, subdiv=1, jag=0.35)
    # Twin toothed rollers (axes along z). Round 3: the tooth tips stop 0.3 m short of the centre line, so
    # there is a nip for the ore to be crushed in (they used to mesh like gears).
    for i, (rx, ry) in enumerate(L.ROLLERS):
        r = L.ROLLER_R
        k.cyl("Roller", "roller", (rx, ry, z0 + 1.5), (rx, ry, zf - 0.4), r - 0.6, sides=32)
        k.cyl("RollerHub", "steel_dark", (rx, ry, zf - 0.6), (rx, ry, zf - 0.2), 1.3, sides=16)
        n = 12
        for row, (za, zb) in enumerate(((z0 + 1.5, z0 + 4.0), (z0 + 4.3, zf - 0.4))):
            off = (0.5 if row else 0.0) + (0.5 if i else 0.0)
            for j in range(n):
                a = 2 * math.pi * (j + off) / n
                c = (rx + math.cos(a) * (r - 0.5), ry + math.sin(a) * (r - 0.5), (za + zb) / 2)   # Tips at r; 0.6 m nip.
                rolled_box(k, "RollerTooth", "roller", c, (1.3, 1.1, zb - za - 0.1), a)
    # Round 3: what turns the rollers. A motor on each hopper cheek drives its roller through a belt under a
    # guard (front face, sticking out 0.25 m at most, 6 m above the dais). A discharge chute under the nip
    # takes the crushed ore down into the plinth (to the trench conveyors).
    for s in (-1, 1):
        rx, ry = L.ROLLERS[0 if s < 0 else 1]
        mx = s * 11.2
        k.vbox_c("HopperStripe", "olive", ((rx + mx) / 2, ry, zf + 0.12), (abs(mx - rx), 1.8, 0.24), 0.04)
        k.cyl("HopperStripe", "olive", (rx, ry, zf), (rx, ry, zf + 0.24), 1.1, sides=20)
        k.cyl("HopperStripe", "olive", (mx, ry, zf), (mx, ry, zf + 0.24), 0.9, sides=20)
        k.vbox_c("RollerHub", "steel_dark", (mx, ry - 1.9, zf - 0.6), (2.2, 1.6, 1.6), 0.08)          # Motor.
        k.cyl("RollerHub", "steel_dark", (mx, ry - 1.9, zf - 2.4), (mx, ry - 1.9, zf + 0.2), 0.7, sides=16)
    hull(k, "HopperCheek", "steel", [(-1.6, 5.6, z0 + 1.5), (1.6, 5.6, z0 + 1.5), (-1.6, 5.6, zf), (1.6, 5.6, zf),
                                     (-0.8, 4.2, z0 + 1.5), (0.8, 4.2, z0 + 1.5), (-0.8, 4.2, zf), (0.8, 4.2, zf)])
    for i in range(7):
        k.rock("OrePile", "ore", (RND.uniform(-0.6, 0.6), 5.7, RND.uniform(zf - 2.5, zf - 0.6)), RND.uniform(0.25, 0.45),
               seed=RND.randint(0, 99999), collide=False, subdiv=1, jag=0.35)
    # Back window frame: big arch with branching struts (concept), space beyond.
    k.arch("WindowArch", "steel", "x", z0 + 0.4, 0.0, 48.0, 13.0, 13.0, 1.6, 1.4, segs=24)
    for s in (-1, 1):
        k.ramp("WindowStrut", "steel", (s * 3.0, 16.5, z0 + 0.4), (s * 14.0, 24.5, z0 + 0.4), 0.9, thick=0.9,
               collide=False)
        k.ramp("WindowStrut", "steel", (s * 3.0, 16.5, z0 + 0.4), (s * 4.0, 25.6, z0 + 0.4), 0.7, thick=0.7,
               collide=False)


# ---------------------------------------------------------------- Shell

def machine_silhouette(k):
    """Round 2c (Codex review): the back window shows a feed machine, not empty sky. An inclined feed
    conveyor gallery climbs from a head tower outside to the hopper lip, with a gantry girder across. All
    beyond the north wall (z < -27) and above the clip: visual only, seen through the window arch."""
    zw = -HZ - 1.0
    zt = zw - 11.0                                    # Head tower position (outside).
    # Head tower: four legs, cross bracing, a machine house and the head pulley.
    for x in (-4.0, 4.0):
        for z in (zt - 3.0, zt + 3.0):
            k.vbox_c("FeedTower", "steel_dark", (x, 12.5, z), (0.9, 25.0, 0.9), 0.05)
    for y in (8.0, 16.0):
        k.vbox_c("FeedTower", "steel", (0.0, y, zt + 3.0), (8.9, 0.6, 0.6), 0.04)
        k.ramp("FeedTowerBrace", "steel", (-4.0, y - 7.7, zt + 3.0), (4.0, y - 0.3, zt + 3.0), 0.35, thick=0.35,
               collide=False)
    k.vbox_c("FeedHouse", "rust_red", (0.0, 27.0, zt), (10.0, 4.0, 8.0), 0.15)
    k.vbox_c("FeedHouse", "steel_dark", (0.0, 29.4, zt), (10.6, 0.8, 8.6), 0.1)
    k.cyl("FeedPulley", "roller", (-3.0, 24.0, zt + 3.6), (3.0, 24.0, zt + 3.6), 2.0, sides=24)
    k.vbox_c("FeedLamp", "lamp", (0.0, 26.0, zt + 4.02), (6.0, 0.15, 0.04), 0.0)
    # Inclined gallery from the tower down to the hopper top (box section with a lattice side).
    a, b = (0.0, 23.0, zt + 4.0), (0.0, 22.3, zw - 0.5)
    k.ramp("FeedGallery", "steel_dark", a, b, 4.0, thick=0.6, collide=False)
    a2, b2 = (0.0, 26.0, zt + 4.0), (0.0, 25.3, zw - 0.5)
    k.ramp("FeedGallery", "steel", a2, b2, 4.4, thick=0.4, collide=False)
    n = 5
    for i in range(n + 1):
        t = i / n
        y = a[1] + (b[1] - a[1]) * t
        z = a[2] + (b[2] - a[2]) * t
        for x in (-2.0, 2.0):
            k.vbox_c("FeedGalleryPost", "steel", (x, y + 1.5, z), (0.25, 3.0, 0.25), 0.0)
    # Support bent under the gallery.
    zb = (zt + zw) / 2
    for x in (-3.0, 3.0):
        k.vbox_c("FeedBent", "steel_dark", (x, 10.9, zb), (0.7, 21.8, 0.7), 0.04)
    k.vbox_c("FeedBent", "olive", (0.0, 21.6, zb), (7.0, 0.8, 0.8), 0.05)
    # Inside the hall: the chute comes through the window under the end rib of the roof and ends on the ore in the hopper, so
    # the whole way of the ore is in view. Nobody gets up here (the Crusher player clip and the lid).
    (ya, za), (yb, zb) = (21.2, zw - 0.6), (19.0, -20.2)
    k.ramp("FeedChute", "steel_dark", (0.0, ya, za), (0.0, yb, zb), 4.8, thick=0.4, collide=False)
    for sx in (-1, 1):
        k.ramp("FeedChute", "olive", (sx * 2.5, ya + 0.9, za), (sx * 2.5, yb + 0.9, zb), 0.2, thick=1.3, collide=False)
    for sx in (-1, 1):                                # Mouth: a lit frame, so that it reads from the courtyard.
        k.vbox_c("FeedChute", "olive", (sx * 2.65, yb + 0.9, zb), (0.5, 3.4, 0.7), 0.04)
    k.vbox_c("FeedChute", "olive", (0.0, yb + 2.35, zb), (5.8, 0.6, 0.9), 0.04)
    k.vbox_c("FeedLamp", "lamp", (0.0, yb + 2.03, zb + 0.2), (4.4, 0.05, 0.3), 0.0)
    k.vbox_c("FeedLamp", "lamp", (0.0, yb + 2.35, zb + 0.46), (4.4, 0.14, 0.03), 0.0)
    for i in range(30):                               # Ore on the chute, then over its lip down the front of the heap.
        t = i / 21.0
        x = RND.uniform(-1.8, 1.8)
        y = ya + (yb - ya) * min(t, 1.0) + 0.25 - max(0.0, t - 1.0) * 4.0
        k.rock("OrePile", "ore", (x, y, za + (zb - za) * min(t, 1.0) + max(0.0, t - 1.0) * 2.2), RND.uniform(0.5, 0.8),
               seed=RND.randint(0, 99999), collide=False, subdiv=1, jag=0.35)
    # A gantry behind the heap carries the chute; its legs stand on the hopper lip and collide.
    zg = -25.0
    k.vbox_c("Gantry", "steel_dark", (0.0, 19.4, zg), (30.0, 1.0, 1.2), 0.08)
    k.vbox_c("Gantry", "olive", (0.0, 19.0, zg + 0.61), (28.0, 0.1, 0.02), 0.0)
    for x in (-14.4, 14.4):
        k.vbox_c("Gantry", "steel_dark", (x, 18.2, zg), (1.2, 3.4, 1.2), 0.06)
        k.col_box_c("PillarGantry", (x, 18.2, zg), (1.2, 3.4, 1.2))
        k.vbox_c("Gantry", "rust_red", (x, 19.4, zg), (1.5, 0.5, 1.5), 0.04)
    k.vbox_c("Gantry", "olive", (-9.0, 19.7, zg), (2.2, 1.4, 1.8), 0.08)
    k.vbox_c("GantryLamp", "lamp", (0.0, 19.4, zg + 0.62), (20.0, 0.12, 0.04), 0.0)


def exit_marks(k):
    """Round 2c: each wing's stairwell reads as that wing at both ends. West (processing) = rust-red frame
    with a hazard lintel; east (sorting) = steel-blue frame with fins and an inspection lamp. Top frames
    stand on the base floor at the stair head, bottom frames sit inside the tunnel links (flush, no
    intrusion into the tunnel). The posts keep the whole width of the stair free: one stands beside the hole, the others
    are plates on the walls."""
    w0, w1, wz0, wz1 = L.STAIRWELL
    for s in (-1, 1):
        mark = "rust_red" if s < 0 else "steel_blue"
        xa, xb = sorted((s * w0, s * w1))
        xc = (xa + xb) / 2
        l0, l1 = L.TUNNEL_LINKS[0][2], L.TUNNEL_LINKS[0][3]
        for (y, z, h, face) in ((L.G, wz0 - 0.2, 3.5, -1), (L.TUNNEL_Y, l1 - 0.2, 3.5, 1)):
            for x in (w0, w1):
                if y == L.G and x == w0:
                    k.vbox_c("ExitMark", mark, (s * (x - 0.2), y + h / 2, z), (0.4, h, 0.4), 0.04)
                    k.col_box_c("PillarExitMark", (s * (x - 0.2), y + h / 2, z), (0.4, h, 0.4))
                else:
                    k.vbox_c("ExitMark", mark, (s * x, y + h / 2, z), (0.4, h, 0.4), 0.04)
            k.vbox_c("ExitMark", mark, (xc, y + h - 0.25, z), (xb - xa, 0.5, 0.42), 0.04)
            zf = z + face * 0.22
            if s < 0:
                k.vbox_c("ExitMark", "olive", (xc, y + h - 0.25, zf), (xb - xa - 0.6, 0.3, 0.02), 0.0)
            else:
                for i in range(5):
                    k.vbox_c("ExitMark", "steel", (xa + 0.8 + i * 0.6, y + h - 0.25, zf), (0.08, 0.42, 0.04), 0.0)
                k.vbox_c("ExitMark", "lamp", (xc, y + h - 0.53, zf), (1.2, 0.05, 0.04), 0.0)
            if y < 0:                                 # Wing letter on the tunnel side.
                k.text("W" if s < 0 else "E", (xc - 0.3, y + h - 1.15, zf + 0.02), 0.0, 0.8, "sign_paint")


def shell(k):
    # Side walls with pilasters and lamps; south wall; north wall below the window.
    # Keep decorative ribs within 0.2 m of wall collision so eyes cannot enter them.
    for s in (-1, 1):
        xa, xb = sorted((s * HX, s * (HX + 1.0)))
        k.block(f"WallSide{s}", "steel_dark", xa, xb, L.G - 0.3, L.WALL_H, -HZ, HZ, bevel=0.0)
        for z in range(int(-HZ), int(HZ) + 1, 8):
            k.vbox_c("WallPilaster", "steel", (s * (HX + 0.2), L.WALL_H / 2, z), (0.8, L.WALL_H, 1.4), 0.1)
            k.vbox_c("WallLamp", "lamp", (s * (HX - 0.05), 9.5, z + 4.0), (0.06, 1.2, 0.18), 0.0)
        k.pipe("WallPipe", "copper", [(s * (HX - 1.2), 11.0, -HZ), (s * (HX - 1.2), 11.0, HZ)], 0.5, flange_mat="flange")
    k.block("WallSouth", "steel_dark", -HX - 1, HX + 1, L.G - 0.3, 24.0, HZ, HZ + 1.0, bevel=0.0)
    for x in range(-24, 25, 8):
        k.vbox_c("WallPilaster", "steel", (x, 8.0, HZ + 0.2), (1.4, 16.0, 0.8), 0.1)
    k.block("WallNorth", "steel_dark", -HX - 1, HX + 1, L.G - 0.3, 13.0, -HZ - 1.0, -HZ, bevel=0.0)
    for s in (-1, 1):       # North wall flanks beside the window arch.
        hull(k, "WallNorthFlank", "steel_dark", [(s * 24.0, 13.0, -HZ), (s * (HX + 1), 13.0, -HZ), (s * (HX + 1), 26.0, -HZ),
                                                 (s * 24.0, 13.0, -HZ - 1), (s * (HX + 1), 13.0, -HZ - 1),
                                                 (s * (HX + 1), 26.0, -HZ - 1), (s * 14.0, 25.5, -HZ), (s * 14.0, 25.5, -HZ - 1)])
    # Ribbed vault roof: opaque haunches, glass crown.
    span, rise, y0 = 2 * HX + 2.0, 9.0, L.WALL_H
    for z in range(int(-HZ), int(HZ) + 1, 8):
        k.arch("RoofRib", "steel", "x", float(z), 0.0, span, rise, y0, 1.2, 1.0, segs=24)
    for z in range(int(-HZ), int(HZ), 8):
        zc = z + 4.0
        for t0, t1, mat in ((0.0, 0.7, "steel_dark"), (0.7, math.pi - 0.7, "glass"), (math.pi - 0.7, math.pi, "steel_dark")):
            k.arch("Roof", mat, "x", zc, 0.0, span, rise, y0, 0.06, 7.0, segs=12, t0=t0, t1=t1)
    # Invisible enclosure.
    k.col_box("Clip", -HX, HX, L.LID_Y, L.LID_Y + 1, -HZ, HZ)
    k.col_box("Clip", -HX, HX, 13.0, L.LID_Y, -HZ - 1, -HZ)


def build(k):
    materials(k)
    ground(k)
    trenches(k)
    bases(k)
    dais(k)
    catwalks(k)
    balcony(k)
    crusher(k)
    tunnel(k)
    carts(k)
    shell(k)
    machine_silhouette(k)
    exit_marks(k)


def scene(k):
    k.text("08 Q2", (L.BASE_X[0] - 0.08, 6.4, -24.0), 270.0, 1.4, "sign_paint")
    k.text("ORE CRUSHER", (L.BASE_X[0] - 0.08, 4.4, -24.0), 270.0, 0.55, "sign_paint")
    mapscene.sun(k, (-0.15, -0.5, 0.85), energy=5.0)
    warm = (1.0, 0.62, 0.32)
    for s in (-1, 1):
        for z in (-10.0, 0.0, 10.0):
            mapscene.light(k, "TrenchGlow", "POINT", (s * 12.2, -1.4, z), 250.0, warm, 1.0)
        mapscene.light(k, "BaseFill", "POINT", (s * 17.0, 9.0, -4.0), 1200.0, (1.0, 0.9, 0.78), 3.0)
        mapscene.light(k, "PitGlow", "POINT", (s * 7.0, -1.5, -19.0), 1500.0, (1.0, 0.45, 0.2), 0.5)
    mapscene.light(k, "CrusherFill", "POINT", (0.0, 9.0, -14.0), 1500.0, (1.0, 0.86, 0.7), 3.0)
    mapscene.light(k, "CourtFill", "POINT", (0.0, 10.0, 10.0), 1200.0, (1.0, 0.92, 0.82), 4.0)
    # Round 2c: the planet is the main backdrop only in dock, radiator and the tower top; here a distant one.
    mapscene.planet(k, (180, 260, -800), 150.0, tilt_deg=-16.0)
    mapscene.asteroids(k, (-40, 40, -160), (90, 30, 40), n=14, size=(1.0, 4.0))
    mapscene.space_world()


VIEWS = {
    "tele": ((-23.5, -2.8, 22.0), (-31.2, -3.0, 22.5), 15.0),
    "teleexit": ((29.5, 5.8, 1.0), (22.0, 4.8, 5.0), 15.0),
    # Concept 08: centered, slightly raised frontal view from the south balcony toward the crusher.
    "concept": ((0.0, 6.2, 24.9), (0.0, 7.0, -20.0), 14.0),
    "dais": ((0.0, 4.7, -16.5), (0.0, 1.0, 20.0), 14.0),
    "base": ((-27.0, 9.7, 15.5), (10.0, 2.0, -10.0), 14.0),
    "trench": ((12.4, -1.3, 17.5), (11.0, -2.0, 0.0), 14.0),
    "belthead": ((12.4, -1.3, -4.0), (11.5, -1.2, -16.0), 14.0),
    "locker": ((-22.0, 1.7, 9.6), (-29.0, 0.8, 12.5), 14.0),
    "armory": ((-21.5, 1.7, 7.0), (-29.0, 1.2, -5.0), 13.0),
    "control": ((-21.5, 5.7, -3.5), (-30.0, 5.0, -20.0), 13.0),
    "tunnel": ((-20.0, -2.8, 22.5), (10.0, -3.5, 22.5), 14.0),
    "pit": ((3.0, 7.5, -12.0), (7.0, -2.0, -19.0), 14.0),
    # Round 2b asymmetry: the west roof pad (no inside stair) and the east catwalk strafe gap.
    "padroof": ((-12.5, 2.2, 14.0), (-22.0, 6.5, 3.0), 13.0),
    "catgap": ((-4.0, 4.7, -12.5), (20.0, 3.4, -12.5), 14.0),
    # Round 2c wing identity: each base facade seen across the hall.
    "wingW": ((8.0, 2.2, 14.0), (-20.0, 4.0, 2.0), 16.0),
    "wingE": ((-8.0, 2.2, 14.0), (20.0, 4.0, 2.0), 16.0),
    # Round 2c: feed machine behind the window, wing marks at the stairwells (top and tunnel side).
    "machine": ((0.0, 8.0, 10.0), (0.0, 20.0, -40.0), 14.0),
    "exitW": ((-29.6, -2.6, 17.2), (-29.6, 1.2, 9.0), 13.0),
    "exitTunnel": ((-18.0, -2.8, 23.5), (-29.6, -3.0, 19.0), 14.0),
}

mapscene.run("crusher2", L, build, VIEWS, scene, cutaway=("RoofRib", "Roof", "PlatRoof", "RoofDeck", "Floor2F",
                                                          "Floor2FTop", "BaseCornice", "BasePipe"),
             plan=(0.0, 0.0, 70.0))
