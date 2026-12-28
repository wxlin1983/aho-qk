"""Foundry (foundry2). Look and routes: docs/MAP_PLAN.md.
Run headless:

    blender -b -P tools/blender/maps/build_foundry2.py -- [--render <out_dir>] [--samples N]
        [--res WxH] [--views concept,overview,...] [--save <file.blend>] [--glb <file.glb>]

Builds bevelled visual meshes plus -colonly collision boxes from tools/layouts/foundry2.py.
--render draws Cycles CPU previews (render-only planet, sign text and lights included; --views all adds
the top-down plan); --glb exports visual + collision only. Around the hall (docs/MAP_PLAN.md):
maintenance corridor (cabinets, east rise with a 3 m door), casting room with the molten channel, south canopy. After
exporting models/maps/foundry2.glb, rerun tools/make_maps.py foundry2.
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "blender"))
sys.path.insert(0, os.path.join(ROOT, "tools", "layouts"))

import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402

import mapscene  # noqa: E402
from mapkit import to_bl  # noqa: E402
import foundry2 as L  # noqa: E402

H = L.HALF


def materials(k):
    """Scene palette: ART_STYLE.md layers (floor < wall < platform < stairs) in the concept's look."""
    k.mat("floor", "#45474C", metallic=0.35, roughness=0.65)
    k.mat("deck", "#55575C", metallic=0.4, roughness=0.6)          # Deck plates on floors.
    k.mat("grate", "#2E3034", metallic=0.6, roughness=0.5)
    k.mat("wall_frame", "#6E7076", metallic=0.3, roughness=0.65)
    k.mat("wall_panel", "#614036", metallic=0.2, roughness=0.75)    # Rust brown (ART_STYLE wall).
    k.mat("plat", "#9A9387", metallic=0.15, roughness=0.7)          # Concept's pale platform decks.
    k.mat("plat_side", "#6A6660", metallic=0.25, roughness=0.7)
    k.mat("stair", "#B8AE9C", metallic=0.05, roughness=0.75)        # Brightest: "go up here".
    k.mat("tower", "#4C4A48", metallic=0.4, roughness=0.6)          # Coal-gray shaft.
    k.mat("tower_base", "#6E4A3A", metallic=0.3, roughness=0.7)     # Rust plinth.
    k.mat("tower_band", "#7A3A2C", metallic=0.2, roughness=0.7)     # Concept's brick-red stripe.
    k.mat("rib", "#5C5A58", metallic=0.35, roughness=0.6)
    k.mat("roof", "#33302E", metallic=0.2, roughness=0.8)
    k.mat("copper", "#9A5A38", metallic=0.75, roughness=0.38)
    k.mat("flange", "#6E6A66", metallic=0.6, roughness=0.45)
    k.mat("rail", "#8C7A3A", metallic=0.4, roughness=0.5)           # Dark yellow (MAP_PLAN rule 1).
    # Emission uses in-game ART_STYLE.md tiers; render() boosts them for Cycles, which has no bloom.
    k.mat("guide", "#FFE3B8", emission=1.2)                         # Faint tier: guide strips.
    k.mat("molten", "#CC330D", emission=1.8)                        # ART_STYLE: lava and what holds it (windows, ladles).
    k.mat("ceramic", "#A49C90", metallic=0.05, roughness=0.85)      # Round 2c: refractory blocks on the vessel.
    k.mat("plat_face", "#9C9286", metallic=0.1, roughness=0.75)     # Round 2c: clean bright faces on platform lips.
    k.mat("lamp", "#FFE8C8", emission=1.5)                          # Concept's ivory light bars (faint tier).
    k.mat("glass", "#A8B8C8", metallic=0.0, roughness=0.05, alpha=0.12)
    k.mat("sign_paint", "#D8D6CC", roughness=0.8)
    mapscene.room_mats(k, wall="#5C4A42", trim="#3E3430", ceil="#48403C")


# ---------------------------------------------------------------- Floors, pit and walls

def floors(k):
    px0, px1, pz0, pz1 = L.PIT
    cx0, cx1, cz0, cz1 = L.CHANNEL
    # Pit floor (pit + channel) with deck plates.
    k.col_box("FloorPit", px0, cx1, L.PIT_Y - 1, L.PIT_Y, pz0, H)
    k.vbox("Pit", "floor", px0, px1, L.PIT_Y - 1, L.PIT_Y - 0.08, pz0, pz1, 0)
    k.vbox("Pit", "floor", cx0, cx1, L.PIT_Y - 1, L.PIT_Y - 0.08, cz0, cz1, 0)
    k.tiles("PitDeck", "deck", px0, px1, pz0, pz1, L.PIT_Y)
    k.tiles("PitDeck", "deck", cx0, cx1, cz0, cz1, L.PIT_Y)
    # Ground regions at 0 m: solid blocks whose sides are the pit walls.
    regions = [
        ("FloorN", -H, H, -H, pz0),
        ("FloorW", -H, px0, pz0, pz1),
        ("FloorS", -H, cx0, pz1, H),
        ("FloorE", cx1, H, cz0, H),
    ]
    for name, x0, x1, z0, z1 in regions:
        k.block(name, "wall_frame", x0, x1, L.PIT_Y - 0.3, L.G - 0.08, z0, z1, bevel=0.04)   # Foot hides the bevel gap.
        k.col_box(name + "Top", x0, x1, L.G - 0.08, L.G, z0, z1)
    k.tiles("Deck", "deck", -H, H, -H, pz0, L.G)
    k.tiles("Deck", "deck", -H, px0, pz0, pz1, L.G)
    # South floor: deck plates except a grating band along the pit edge (concept foreground).
    k.tiles("Deck", "deck", -H, cx0, pz1 + 6, H, L.G)
    k.tiles("Deck", "deck", -H, -8, pz1, pz1 + 6, L.G)
    grate(k, -8, cx0, pz1, pz1 + 6, L.G)
    k.tiles("Deck", "deck", cx1, H, cz0, H, L.G)
    # Pit wall detail: vertical ribs every 4 m, proud of the wall by 0.1 m (none behind the stair).
    for x in range(-10, 12, 4):
        k.vbox("PitRib", "rib", x - 0.4, x + 0.4, L.PIT_Y, L.G - 0.1, pz0 - 0.1, pz0 + 0.1, 0.04)
        k.vbox("PitRib", "rib", x - 0.4, x + 0.4, L.PIT_Y, L.G - 0.1, pz1 - 0.1, pz1 + 0.1, 0.04)
    for z in range(-10, 12, 4):
        if z > L.PIT_STAIR[3]:
            k.vbox("PitRib", "rib", px0 - 0.1, px0 + 0.1, L.PIT_Y, L.G - 0.1, z - 0.4, z + 0.4, 0.04)
    for z in range(14, 30, 4):
        k.vbox("PitRib", "rib", cx0, cx0 + 0.2, L.PIT_Y, L.G - 0.1, z - 0.4, z + 0.4, 0.04)
        k.vbox("PitRib", "rib", cx1 - 0.2, cx1, L.PIT_Y, L.G - 0.1, z - 0.4, z + 0.4, 0.04)
    # Pit stair (west, rising north) and its top landing onto the west floor.
    sx0, sx1, sz0, sz1 = L.PIT_STAIR
    k.stairs("PitStair", "stair", sx0, sx1, sz0, sz1, L.PIT_Y, L.G, "north", edge_mat="guide")
    k.block("PlatPitLanding", "plat", sx0, sx1, L.PIT_Y, L.G, pz0, sz0)
    # Strafe gap edges: no rails, guide strips on the lips (LEVEL_DESIGN: shortcut edges stay open).
    k.vbox("Guide", "guide", cx0 - 0.12, cx0, L.G - 0.1, L.G + 0.01, pz1, H, 0)
    k.vbox("Guide", "guide", cx1, cx1 + 0.12, L.G - 0.1, L.G + 0.01, L.EAST_STAIR[3], H, 0)
    mapscene.edge_line(k, px0 - 0.06, px0 - 0.06, sz0, pz1, L.G)
    mapscene.edge_line(k, px0, L.RUNNER[0] - 0.1, pz1 + 0.06, pz1 + 0.06, L.G)
    mapscene.edge_line(k, L.RUNNER[1] + 0.1, cx0, pz1 + 0.06, pz1 + 0.06, L.G)
    mapscene.edge_line(k, sx1, cx1, pz0 - 0.06, pz0 - 0.06, L.G)
    mapscene.edge_line(k, sx1 - 0.06, sx1 - 0.06, pz0, sz0, L.G)
    # The channel jump pad (L.PADS) is drawn by maps/jump_pad.gd in the game, not modeled here.


def grate(k, x0, x1, z0, z1, y):
    """Steel grating: dark pan, frame and bars every 12 cm (visual only; floor collision stays flat)."""
    k.vbox("Grate", "grate", x0, x1, y - 0.12, y - 0.1, z0, z1, 0)
    for x in [x0 + i * 2.0 for i in range(int((x1 - x0) / 2) + 1)]:
        k.vbox("Grate", "plat_side", x - 0.06, x + 0.06, y - 0.1, y, z0, z1, 0.01)
    z = z0
    while z < z1 - 0.06:
        k.vbox("Grate", "grate", x0, x1, y - 0.08, y - 0.01, z, z + 0.035, 0)
        z += 0.12
    k.vbox("Grate", "plat_side", x0, x1, y - 0.1, y, z0, z0 + 0.12, 0.01)
    k.vbox("Grate", "plat_side", x0, x1, y - 0.1, y, z1 - 0.12, z1, 0.01)


def walls(k):
    """Perimeter: steel frame grid with rust panels, pilasters every 6 m, north glazing, vault."""
    T = 1.0
    WH = L.WALL_H
    wall_doors(k, "WallS", "x", H, H + T, -H - T, H + T, WH, L.MAINT_DOORS["S"])
    # The east channel runs into the south wall 4 m below the floor, where the wall slab does not reach:
    # bots fell out of the map through the gap under it (round-3 map_stats).
    cx0, cx1 = L.CHANNEL[:2]
    # It reaches behind both banks: flush bevelled corners left a slit to the outside (tools/map_leaks.gd).
    k.block("WallS", "wall_frame", cx0 - 0.5, cx1 + 0.5, L.PIT_Y - 1, L.G - 0.2, H, H + T, bevel=0.0)
    k.vbox("WallS", "wall_frame", -H - T, H + T, WH, WH + L.VAULT_RISE + 1, H - 0.3, H + T, 0.04)   # Gable under the vault.
    wall_doors(k, "WallE", "z", H, H + T, -H, H, WH, L.MAINT_DOORS["E"], high=[(L.MAINT_RISE_DOOR_Z, L.M)])
    wall_doors(k, "WallW", "z", -H - T, -H, -H, H, WH, L.MAINT_DOORS["W"])
    k.block("WallN", "wall_frame", -H - T, H + T, L.G - 0.3, L.WINDOW_Y0, -H - T, -H)
    # North end beside/above the curved glazing. The blocks beside it start at CORNER_Y0; below that the wall follows
    # the curve of the glass (they used to hang 2 m over the balcony's corners, where the railgun is).
    wz = -H + L.WINDOW_R
    bend = math.asin((L.CORNER_Y0 - L.WINDOW_Y0) / L.WINDOW_R)
    curve = [(L.WINDOW_Y0 + L.WINDOW_R * math.sin(bend * i / 3), wz - L.WINDOW_R * math.cos(bend * i / 3)) for i in range(4)]
    for x0, x1 in ((-H - T, -L.WINDOW_X), (L.WINDOW_X, H + T)):
        k.block("WallN", "wall_frame", x0, x1, L.CORNER_Y0, WH + L.VAULT_RISE, -H - T, wz)
        for (ya, za), (yb, zb) in zip(curve, curve[1:]):
            k.solid("WallN", "wall_frame", [(x, y, z) for x in (x0, x1) for y, z in ((ya, za), (yb, zb), (ya, -H - T), (yb, -H - T))],
                    "WallN")
    k.block("WallN", "wall_frame", -L.WINDOW_X, L.WINDOW_X, L.WINDOW_Y0 + L.WINDOW_R, WH + L.VAULT_RISE + 1,
            wz - 0.6, wz)
    # Panels and pilasters on the long walls (protrude 0.1/0.25 m: ART_STYLE decor rule).
    for side, fixed, inward in (("E", H, -1), ("W", -H, 1)):
        for i, z in enumerate(range(-30, 30, 6)):
            za, zb = z + 0.6, z + 5.4
            for y0, y1 in ((0.6, 5.4), (6.6, 13.2)):
                cuts = L.MAINT_DOORS[side] + ([L.MAINT_RISE_DOOR_Z] if side == "E" else [])
                if y0 < 1 and any(z < d + 1.5 and d - 1.5 < z + 6 for d in cuts):
                    continue
                xa, xb = sorted((fixed, fixed + inward * 0.1))
                k.vbox("WallPanel", "wall_panel", xa, xb, y0, y1, za, zb, 0.03)
            xa, xb = sorted((fixed, fixed + inward * 0.25))
            k.vbox("Pilaster", "wall_frame", xa, xb, 0, WH, z - 0.6, z + 0.6, 0.06)
    for x in range(-30, 30, 6):
        for y0, y1 in ((0.6, 5.4), (6.6, 13.2)):
            if y0 < 1 and any(x < d + 1.5 and d - 1.5 < x + 6 for d in L.MAINT_DOORS["S"]):
                continue
            k.vbox("WallPanel", "wall_panel", x + 0.6, x + 5.4, y0, y1, H - 0.1, H, 0.03)
        k.vbox("Pilaster", "wall_frame", x - 0.6, x + 0.6, 0, WH, H - 0.25, H, 0.06)
    for x in range(-30, 31, 6):
        k.vbox("Pilaster", "wall_frame", x - 0.6, x + 0.6, 0, L.WINDOW_Y0, -H, -H + 0.25, 0.06)
    # Horizontal band at the 6 m line all around.
    k.vbox("Band", "rib", -H, H, 5.6, 6.4, H - 0.3, H, 0.05)
    for za, zb in ((-H, L.MAINT_RISE_DOOR_Z - 1.9), (L.MAINT_RISE_DOOR_Z + 1.9, H)):   # Broken by the 3 m door.
        k.vbox("Band", "rib", H - 0.3, H, 5.6, 6.4, za, zb, 0.05)
    k.vbox("Band", "rib", -H, -H + 0.3, 5.6, 6.4, -H, H, 0.05)

    # The glass stands on a sill that covers the bevel of the wall below it.
    k.vbox("Mullion", "rib", -L.WINDOW_X, L.WINDOW_X, L.WINDOW_Y0 - 0.1, L.WINDOW_Y0 + 0.08, -H - 0.3, -H + 0.08, 0.0)
    # Curved north glazing: quarter cylinder from the wall top into the roof, mullions every 4 m.
    k.arch("Glass", "glass", "z", 0.0, wz, 2 * L.WINDOW_R, L.WINDOW_R, L.WINDOW_Y0, 0.04, 2 * L.WINDOW_X,
           segs=12, t0=math.pi / 2, t1=math.pi)
    for x in range(-24, 25, 4):
        k.arch("Mullion", "rib", "z", float(x), wz, 2 * L.WINDOW_R + 0.2, L.WINDOW_R + 0.1, L.WINDOW_Y0, 0.5,
               0.35 if x % 12 else 0.9, segs=12, t0=math.pi / 2, t1=math.pi)
    for i in range(1, 4):                       # Horizontal transoms.
        t = math.pi / 2 + (math.pi / 2) * i / 4
        zz = wz + L.WINDOW_R * math.cos(t)
        yy = L.WINDOW_Y0 + L.WINDOW_R * math.sin(t)
        k.vbox_c("Mullion", "rib", (0, yy, zz), (2 * L.WINDOW_X, 0.25, 0.25), 0.03)
    for i in range(4):                          # Glass collision: four flat slabs along the curve.
        ta = math.pi / 2 + (math.pi / 2) * i / 4
        tb = math.pi / 2 + (math.pi / 2) * (i + 1) / 4
        za, ya = wz + L.WINDOW_R * math.cos(ta), L.WINDOW_Y0 + L.WINDOW_R * math.sin(ta)
        zb, yb = wz + L.WINDOW_R * math.cos(tb), L.WINDOW_Y0 + L.WINDOW_R * math.sin(tb)
        k.col_box("Glass", -L.WINDOW_X, L.WINDOW_X, min(ya, yb), max(ya, yb), min(za, zb) - 0.1, max(za, zb) + 0.1)

    # Barrel vault (shell + ribs) spanning east-west, from the glazing to the south wall.
    span = 2 * H
    z = wz
    while z < H:
        z1 = min(H, z + 12.0)
        k.arch("Roof", "roof", "x", (z + z1) / 2, 0.0, span + 0.6, L.VAULT_RISE + 0.3, WH, 0.3, z1 - z + 0.02, segs=24)
        z = z1
    for z in (wz + 0.6, -11.0, 1.0, 13.0, 25.0):
        k.arch("Rib", "rib", "x", z, 0.0, span, L.VAULT_RISE, WH, 1.1, 1.2, segs=24)
        for y_off in (0.0,):                    # Small lamps hanging under each rib's crown.
            k.vbox_c("Lamp", "lamp", (0, WH + L.VAULT_RISE - 1.3 + y_off, z), (2.4, 0.12, 0.3), 0.02)
    # Roof and wall-top collision keep rocket jumps inside (LEVEL_DESIGN: contain 11.2 m jumps); the
    # vault itself is visual only.
    top = WH + L.VAULT_RISE
    k.col_box("Clip", -H, H, top, top + 1, -H, H)
    k.col_box("Clip", -H - T, -H, WH, top + 1, -H, H)
    k.col_box("Clip", H, H + T, WH, top + 1, -H, H)
    k.col_box("Clip", -H - T, H + T, WH, top + 1, H, H + T)
    # Copper feed pipes from the west wall into the tower (concept: heavy pipes over the left).
    k.pipe("Pipe", "copper", [(-H + 0.3, 12.0, -3.0), (-4.9, 12.0, -3.0)], 0.9, flange_mat="flange")
    k.pipe("Pipe", "copper", [(-H + 0.3, 13.8, 0.2), (-4.9, 13.8, 0.2)], 0.7, flange_mat="flange")
    k.pipe("Pipe", "copper", [(-H + 0.3, 10.5, 4.0), (-15.0, 10.5, 4.0), (-15.0, 15.6, 4.0), (-4.9, 15.6, 4.0)],
           0.75, flange_mat="flange")
    for x in (-27.0, -21.0, -13.0):             # Clamp collars where pipes meet hangers.
        k.vbox("PipeHanger", "flange", x - 0.15, x + 0.15, 12.0, WH + 3.0, -3.25, -2.75, 0.02)


def wall_doors(k, name, along, a0, a1, b0, b1, top, doors, high=()):
    """Hall wall slab (a0..a1 across, b0..b1 along `along`) with 3 m x 3.6 m doors at ground level;
    high = [(center, sill height)] adds doors onto platforms. Walls reach below the floor: a bevelled edge at
    floor level leaves a crack that shows the sky and leaks light into the lightmap."""
    def box(c0, c1, y0, y1):
        if c1 - c0 > 0.01:
            if along == "x":
                k.block(name, "wall_frame", c0, c1, y0, y1, a0, a1, bevel=0.06)
            else:
                k.block(name, "wall_frame", a0, a1, y0, y1, c0, c1, bevel=0.06)
    cur = b0
    for c, y in sorted([(d, L.G) for d in doors] + list(high)):
        box(cur, c - 1.5, L.G - 0.3, top)
        if y > L.G:
            box(c - 1.5, c + 1.5, L.G - 0.3, y)
        box(c - 1.5, c + 1.5, y + 3.6, top)
        cur = c + 1.5
        face = a0 if (a0 + a1) / 2 > 0 else a1                  # Hall side of the wall.
        off = -0.08 if face == a0 else 0.08
        for e in (c - 1.7, c + 1.7):
            pos = (e, y + 1.9, face + off) if along == "x" else (face + off, y + 1.9, e)
            size = (0.4, 3.8, 0.3) if along == "x" else (0.3, 3.8, 0.4)
            k.vbox_c("DoorFrame", "rib", pos, size, 0.04)
        pos = (c, y + 3.75, face + off) if along == "x" else (face + off, y + 3.75, c)
        size = (3.8, 0.3, 0.3) if along == "x" else (0.3, 0.3, 3.8)
        k.vbox_c("DoorFrame", "rib", pos, size, 0.04)
        pos = (c, y + 4.05, face + off) if along == "x" else (face + off, y + 4.05, c)
        size = (2.2, 0.1, 0.12) if along == "x" else (0.12, 0.1, 2.2)
        k.vbox_c("DoorFrame", "lamp", pos, size, 0.0)       # Round 2c: molten glow is for lava only (ART_STYLE).
    box(cur, b1, L.G - 0.3, top)


# ---------------------------------------------------------------- Round 2: corridor, casting room, canopy

def corridor_floor(k, x0, x1, z0, z1):
    k.block("FloorMaint", "floor", x0, x1, -0.5, L.G - 0.06, z0, z1, bevel=0.0)
    k.col_box("FloorMaintTop", x0, x1, L.G - 0.06, L.G, z0, z1)
    k.tiles("MaintDeck", "deck", x0, x1, z0, z1, L.G, cell=2.0)


def interiors(k):
    warm = (1.0, 0.8, 0.6)
    zn, tn, ts, zs = L.MAINT_RISE
    e0, e1, ez0, ez1 = L.MAINT_E
    alc = {side: [((c + d) / 2, d - c, L.MAINT_H) if side == "W" else ((a + b) / 2, b - a, L.MAINT_H)
                  for s2, (a, b, c, d) in L.ALCOVES if s2 == side] for side in "WS"}
    runs = (("MaintW", L.MAINT_W, "nw", {"w": alc["W"]}),
            ("MaintS", L.MAINT_S, "swe", {"s": [(x, 3.0) for x in L.CASTING_DOORS_X] + alc["S"]}),
            ("MaintEN", (e0, e1, ez0, zn), "ne", {}), ("MaintES", (e0, e1, zs, ez1), "e", {}))
    for name, (x0, x1, z0, z1), walls, doors in runs:
        corridor_floor(k, x0, x1, z0, z1)
        mapscene.room(k, name, x0, x1, z0, z1, L.G, L.MAINT_H, walls=walls, doors=doors, light=None)
        long_x = (x1 - x0) > (z1 - z0)
        lo, hi = (x0, x1) if long_x else (z0, z1)
        for i in range(int((hi - lo) // 8)):     # Render-only fill every 8 m (one room light can't cover 60 m).
            c = lo + (hi - lo) * (i + 0.5) / int((hi - lo) // 8)
            pos = (c, 3.2, (z0 + z1) / 2) if long_x else ((x0 + x1) / 2, 3.2, c)
            mapscene.light(k, "MaintLight", "POINT", pos, 160.0, warm, 0.6)
        # Copper main along the outer wall. It runs into walls and into the main of the next corridor; at an alcove or
        # at the stairs it turns up into the ceiling.
        openings = [(c, w) for side in doors for c, w, *h in doors[side] if h]
        for a, b in mapscene._spans(lo, hi, openings)[0]:
            up = [e for e in (a, b) if e not in (lo, hi) or (name, e) in (("MaintEN", zn), ("MaintES", zs))]
            ends = [e if e in up else e + (0.05 if e > 0 else -0.05) if long_x or name == "MaintW" and e < 0 or name == "MaintEN"
                    else L.MAINT_S[3] - 0.25 for e in (a, b)]
            if long_x:
                bar = lambda p, q, y0, y1, d: k.vbox("MaintPipe", "copper", p, q, y0, y1, z1 - 0.45 - d, z1 - 0.45 + d, 0.08)
            else:
                xo = x0 + 0.45 if x0 < 0 else x1 - 0.45
                bar = lambda p, q, y0, y1, d: k.vbox("MaintPipe", "copper", xo - d, xo + d, y0, y1, p, q, 0.08)
            bar(*ends, 3.0, 3.4, 0.2)
            for e in up:
                bar(*((e, e + 0.4) if e == a else (e - 0.4, e)), 3.0, L.MAINT_H + 0.05, 0.2)
            n = int((ends[1] - ends[0]) // 5)
            for i in range(1, n + 1):                                    # Collars.
                c = ends[0] + (ends[1] - ends[0]) * i / (n + 1)
                bar(c - 0.08, c + 0.08, 2.95, 3.45, 0.25)
    # Door sills: floor through the 1 m hall wall and the casting room wall (nothing else covers those strips).
    for side, ds in L.MAINT_DOORS.items():
        for d in ds:
            if side == "S":
                corridor_floor(k, d - 1.5, d + 1.5, H, L.MAINT_S[2])
            else:
                a, b = (L.MAINT_W[1], -H) if side == "W" else (H, L.MAINT_E[0])
                corridor_floor(k, a, b, d - 1.5, d + 1.5)
    for d in L.CASTING_DOORS_X:
        corridor_floor(k, d - 1.5, d + 1.5, L.MAINT_S[3], L.CASTING[2])
    # East rise: stairs up to a landing level with the east mid platform, door into the hall (wall_doors high).
    k.block("FloorMaint", "floor", e0, e1, -0.5, L.G, zn, zs, bevel=0.0)
    k.stairs("MaintStairN", "stair", e0, e1, zn, tn, L.G, L.M, "south", edge_mat="guide")
    k.stairs("MaintStairS", "stair", e0, e1, ts, zs, L.G, L.M, "north", edge_mat="guide")
    k.block("PlatMaintLanding", "plat_side", e0, e1, L.G, L.M - 0.08, tn, ts, bevel=0.0)
    k.col_box("PlatMaintLandingTop", e0, e1, L.M - 0.08, L.M, tn, ts)
    k.tiles("MaintDeck", "deck", e0, e1, tn, ts, L.M)
    mapscene.room(k, "MaintRise", e0, e1, zn, zs, L.G, L.MAINT_RISE_H, walls="e", light=None)
    for za, zb in ((zn - 0.4, zn), (zs, zs + 0.4)):   # Headers where the ceiling steps up.
        k.block("WallMaintRise", "room_wall", e0, e1 + 0.2, L.MAINT_H + 0.2, L.MAINT_RISE_H + 0.1, za, zb, bevel=0.0)
    for z in (zn + 3.0, (tn + ts) / 2, zs - 3.0):
        mapscene.light(k, "MaintLight", "POINT", ((e0 + e1) / 2, 5.8, z), 220.0, warm, 0.6)
    # Alcoves beside the inner cabinets keep the passage 2.5 m wide.
    for i, (side, (a, b, c, d)) in enumerate(L.ALCOVES):
        corridor_floor(k, a, b, c, d)
        if side == "W":
            mapscene.room(k, f"Alcove{i}", a, b - 0.4, c, d, L.G, L.MAINT_H, walls="nsw", light=None)
        else:
            doors = {"s": [(-19.5, 3.0)]} if a < -19.5 < b else {}
            mapscene.room(k, f"Alcove{i}", a, b, c + 0.4, d, L.G, L.MAINT_H, walls="s", doors=doors, light=None)
            for xa, xb in ((a - 0.4, a), (b, b + 0.4)):
                k.block(f"WallAlcove{i}", "room_wall", xa, xb, L.G - 0.3, L.MAINT_H + 0.1, c + 0.3, d + 0.1, bevel=0.0)
    for x0, x1, z0, z1 in L.CABINETS:            # Electrical cabinets: plinth, body, door seams, status strip.
        k.col_box("CoverCabinet", x0, x1, L.G, L.CABINET_H, z0, z1)
        k.vbox("Cabinet", "rib", x0, x1, L.G, 0.2, z0, z1, 0.02)
        k.vbox("Cabinet", "plat_side", x0 + 0.05, x1 - 0.05, 0.2, L.CABINET_H, z0 + 0.05, z1 - 0.05, 0.06)
        if x1 - x0 > z1 - z0:                    # Doors face along the corridor.
            for zf in (z0, z1):
                for t in (0.27, 0.73):
                    xc = x0 + (x1 - x0) * t
                    k.vbox("Cabinet", "plat_face", xc - 0.5, xc + 0.5, 0.4, 2.3, zf - 0.03 if zf == z1 else zf + 0.02,
                           zf - 0.02 if zf == z1 else zf + 0.03, 0.0)
        elif z1 - z0 > x1 - x0:
            for xf in (x0, x1):
                for t in (0.27, 0.73):
                    zc = z0 + (z1 - z0) * t
                    k.vbox("Cabinet", "plat_face", xf - 0.03 if xf == x1 else xf + 0.02, xf - 0.02 if xf == x1 else xf + 0.03,
                           0.4, 2.3, zc - 0.5, zc + 0.5, 0.0)
    # Casting room: shotgun by the doors, molten channel along the back wall, ladle on a gantry above it.
    x0, x1, z0, z1 = L.CASTING
    m0, m1 = L.MOLTEN[2], L.MOLTEN[3]
    k.block("FloorCasting", "floor", x0, x1, -1.6, L.G - 0.06, z0, m0, bevel=0.0)
    k.col_box("FloorCastingTop", x0, x1, L.G - 0.06, L.G, z0, m0)
    k.tiles("CastingDeck", "deck", x0, x1, z0, m0, L.G, cell=2.0)
    hx0, hx1 = L.MOLTEN[:2]
    k.block("FloorCasting", "floor", x0, hx0, -1.6, L.G - 0.06, m0, m1, bevel=0.0)
    k.col_box("FloorCastingTop", x0, hx0, L.G - 0.06, L.G, m0, m1)
    k.tiles("CastingDeck", "deck", x0, hx0, m0, m1, L.G, cell=2.0)
    k.block("FloorMolten", "tower", hx0, hx1, -1.7, -1.5, m0, m1, bevel=0.0)
    k.vbox("Molten", "molten", hx0, hx1, -1.5, -0.8, m0, m1, 0.0)
    for xa, xb, za, zb in ((hx0 - 0.4, hx0, m0, m1), (hx1, hx1 + 0.4, m0, m1), (hx0 - 0.4, hx1 + 0.4, m1, m1 + 0.4)):
        k.block("WallMolten", "tower", xa, xb, -1.7, L.G, za, zb, bevel=0.0)     # Trench sides below the room walls.
    mapscene.hazard_stripes(k, "MoltenEdge", hx0, hx1, m0 - 0.4, m0, L.G + 0.01, along="x", width=0.6)
    mapscene.hazard_stripes(k, "MoltenSideEdge", hx0 - 0.4, hx0, m0, m1, L.G + 0.01, along="z", width=0.6)
    mapscene.room(k, "Casting", x0, x1, z0, z1, L.G, 6.0, walls="swe",
                  doors={"w": [L.CASTING_SIDE_DOOR]}, light=900.0, light_color=warm)
    # The casting room's own west wall and doorway close the south leg. Its shell ends inside that wall (room() adds
    # 0.4 m), so no second wall, floating door frame or ceiling edge shows in the casting room.
    for name, box, walls, trim in (("CastingBypassN", L.CASTING_BYPASS_N, "we", 0.0),
                                   ("CastingBypassS", L.CASTING_BYPASS_S, "sw", 0.6)):
        a, b, c, d = box
        corridor_floor(k, a, b, c, d)
        mapscene.room(k, name, a, b - trim, c, d, L.G, L.MAINT_H, walls=walls, light=None)
    # Close the north edge outside the elbow; the remaining 3 m opening joins the two legs. Sunk into the floor and
    # ceiling: a wall that ends at floor level shows the sky below it.
    a, b, c, _ = L.CASTING_BYPASS_S
    k.block("WallCastingBypassElbow", "room_wall", L.CASTING_BYPASS_N[1], b - 0.2, L.G - 0.3, L.MAINT_H + 0.1,
            c - 0.4, c, bevel=0.0)
    # The corridor wall is 4 m high, the casting room 6 m: close the strip above it.
    k.block("WallCasting", "room_wall", x0 - 0.4, x1 + 0.4, L.MAINT_H, 6.0, L.MAINT_S[3], z0 + 0.03, bevel=0.0)
    gx = L.GANTRY_X
    for sx in (-1, 1):                          # Gantry: legs against the side walls (sloped sides), beams into the back wall.
        x = sx * gx
        k.solid("Gantry", "rib", [(sx * xx, y, m0 - 1.2 + dz) for y in (L.G, 5.5)
                                  for xx, dz in ((x1, -0.65), (x1, 0.65), (gx - 0.25, -0.3), (gx - 0.25, 0.3))], "PillarGantry")
        k.vbox("Gantry", "rib", x - 0.25, x + 0.25, 5.05, 5.55, m0 - 1.5, m1, 0.05)
    # Plausibility review 2026-12-25: the ladle hung over the channel with no way to reach the moulds. Now the
    # gantry is a bridge crane: its runway beams run on from the channel to the moulds (on wall corbels),
    # and the bridge with its trolley has carried the ladle from the channel to the east mould,
    # tilted after pouring. The ladle hangs 2.9 m up beside (not over) the mould, so jumps from it stay clear.
    # New parts reuse the Ladle / Molten batches (the model is at its mesh budget).
    mz = L.MOULDS[0][1]
    zb = mz + L.MOULDS[0][3] / 2 + 1.3                # Bridge line, just north of the moulds.
    for x in (-gx, gx):
        k.vbox("Gantry", "rib", x - 0.25, x + 0.25, 5.05, 5.55, mz - 1.4, m0 - 1.5, 0.05)
        k.vbox_c("Gantry", "rib", (x, 4.8, mz - 0.6), (0.6, 0.5, 0.5), 0.05)
        k.vbox_c("Ladle", "flange", (x, 5.62, zb), (0.6, 0.14, 1.4), 0.02)           # Bridge end carriage.
    k.vbox_c("Gantry", "rib", (0.0, 5.3, zb), (2 * gx, 0.6, 0.6), 0.05)
    lx = L.MOULDS[1][0]
    k.vbox_c("Gantry", "rib", (lx, 4.9, zb), (1.8, 0.5, 1.4), 0.05)                    # Trolley and hoist.
    for dx in (-0.6, 0.6):
        k.vbox_c("Ladle", "flange", (lx + dx, 4.4, zb), (0.06, 0.9, 0.06), 0.0)        # Hoist ropes.
    k.vbox_c("Ladle", "flange", (lx, 3.95, zb), (2.3, 0.14, 0.14), 0.0)                  # Yoke bar.
    for dx in (-1.1, 1.1):
        k.vbox_c("Ladle", "flange", (lx + dx, 3.6, zb), (0.14, 0.75, 0.14), 0.0)
    k.cyl("Ladle", "tower_base", (lx, 2.9, zb + 0.25), (lx, 3.9, zb - 0.25), 0.95, sides=16)   # Tilted toward the mould.
    k.cyl("Ladle", "molten", (lx, 3.9, zb - 0.25), (lx, 3.95, zb - 0.27), 0.8, sides=16)
    for i, (x, z, w, d) in enumerate(L.MOULDS):  # Ingot moulds as cover, with a cavity in the top.
        k.vbox_c("Mould", "tower", (x, 0.6, z), (w, 1.2, d), 0.08)
        k.col_box_c("CoverMould", (x, 0.6, z), (w, 1.2, d))
        # Cavity: a dark sunken floor inside a 0.25 m rim (visual; the collision top stays at 1.2 m). The east
        # mould was just poured and glows; the west one has cooled.
        k.vbox_c("Molten" if i == 1 else "Ladle", "molten" if i == 1 else "flange", (x, 1.21, z), (w - 0.5, 0.02, d - 0.5), 0.0)
        for a, b2 in (((0, z - d / 2 + 0.125), (w, 0.25)), ((0, z + d / 2 - 0.125), (w, 0.25))):
            k.vbox_c("Ladle", "tower_base", (x, 1.25, a[1]), (b2[0], 0.1, b2[1]), 0.02)
        for sx in (-1, 1):
            k.vbox_c("Ladle", "tower_base", (x + sx * (w / 2 - 0.125), 1.25, z), (0.25, 0.1, d - 0.5), 0.02)
    # Canopy over the back of the south floor (half-covered strip), brackets from the wall.
    cx0, cx1, cz0, cz1, cy = L.CANOPY
    k.block("WallCanopy", "rib", cx0, cx1, cy, cy + 0.4, cz0, cz1, bevel=0.04)
    k.vbox("Canopy", "lamp", cx0 + 0.5, cx1 - 0.5, cy - 0.04, cy, cz0 + 0.3, cz0 + 0.45, 0.0)
    for x in range(int(cx0) + 3, int(cx1), 6):
        k.ramp("CanopyBracket", "rib", (x, cy - 2.2, cz1 - 0.1), (x, cy, cz1 - 2.8), 0.3, thick=0.3, collide=False)


# ---------------------------------------------------------------- Smelting tower (landmark)

def tower(k):
    cx, cz = L.TOWER_C
    Y0 = L.PIT_Y
    # Plinth: flared skirt, rust body, furnace windows, stepped buttresses at the corners.
    k.prism("TowerBase", "tower_base", cx, cz, Y0, Y0 + 2.0, L.TOWER_BASE_R + 1.0, r_top=L.TOWER_BASE_R + 0.6)
    k.prism("TowerBase", "tower_base", cx, cz, Y0 + 2.0, L.BASE_TOP, L.TOWER_BASE_R)
    k.prism("TowerBase", "rib", cx, cz, Y0 + 1.9, Y0 + 2.3, L.TOWER_BASE_R + 0.2, bevel=0.05)
    k.prism("TowerBase", "tower", cx, cz, L.BASE_TOP, L.BASE_TOP + 1.2, L.TOWER_BASE_R, r_top=L.TOWER_R + 0.3)
    # Octagonal collision matching the model (a square box would leave invisible corners on the diagonals).
    k.col_prism("PillarTowerSkirt", cx, cz, Y0, Y0 + 2.0, L.TOWER_BASE_R + 1.0, r_top=L.TOWER_BASE_R + 0.6)
    k.col_prism("PillarTowerBase", cx, cz, Y0 + 2.0, L.BASE_TOP, L.TOWER_BASE_R)
    k.col_prism("PillarTowerTaper", cx, cz, L.BASE_TOP, L.BASE_TOP + 1.2, L.TOWER_BASE_R, r_top=L.TOWER_R + 0.3)
    ap = L.TOWER_BASE_R                          # Octagon apothem.
    side = 2 * ap * math.tan(math.pi / 8)
    for i in range(8):
        a = i * 45.0                             # Face normals: 0 = east, 90 = south.
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        yaw = a
        # Furnace window: glowing recess, frame and three louvers.
        wy = L.BASE_TOP - 2.2                    # Eye level from the ground floor (concept).
        k.vbox_c("Furnace", "molten", (cx + ca * (ap - 0.05), wy, cz + sa * (ap - 0.05)), (0.2, 1.9, side * 0.55), 0,
                 yaw_deg=yaw)
        for dy in (-0.6, -0.2, 0.2, 0.6):
            k.vbox_c("Furnace", "tower", (cx + ca * (ap + 0.06), wy + dy, cz + sa * (ap + 0.06)),
                     (0.12, 0.12, side * 0.55), 0.02, yaw_deg=yaw)
        for s in (-1, 1):
            off = s * side * 0.31
            k.vbox_c("Furnace", "tower", (cx + ca * (ap + 0.1) - sa * off, wy, cz + sa * (ap + 0.1) + ca * off),
                     (0.25, 2.3, 0.18), 0.03, yaw_deg=yaw)
        k.vbox_c("Furnace", "tower", (cx + ca * (ap + 0.1), wy + 1.15, cz + sa * (ap + 0.1)),
                 (0.25, 0.18, side * 0.7), 0.03, yaw_deg=yaw)
        # Corner buttress (stepped).
        ac = math.radians(a + 22.5)
        rc = ap / math.cos(math.pi / 8)
        bx, bz = cx + math.cos(ac) * rc, cz + math.sin(ac) * rc
        k.vbox_c("Buttress", "tower", (bx, (Y0 + L.BASE_TOP) / 2 + 0.5, bz), (1.5, L.BASE_TOP - Y0 + 1.0, 1.5), 0.12,
                 yaw_deg=a + 22.5)
        k.vbox_c("Buttress", "tower", (cx + math.cos(ac) * (rc - 0.4), L.BASE_TOP + 1.5, cz + math.sin(ac) * (rc - 0.4)),
                 (1.1, 3.0, 1.1), 0.1, yaw_deg=a + 22.5)
    # Shaft with horizontal bands and the brick-red stripe facing south (toward the spawn view).
    k.prism("Tower", "tower", cx, cz, L.BASE_TOP + 1.2, L.TOWER_TOP, L.TOWER_R)
    k.col_prism("PillarTower", cx, cz, L.BASE_TOP + 1.2, L.TOWER_TOP, L.TOWER_R)
    for y in (5.0, 12.5, 18.0):
        k.prism("TowerBand", "rib", cx, cz, y - 0.25, y + 0.25, L.TOWER_R + 0.18, bevel=0.05)
    for a in (90.0, -90.0):                      # South and north faces.
        sa = math.sin(math.radians(a))
        k.vbox_c("TowerStripe", "tower_band", (cx, 11.5, cz + sa * (L.TOWER_R + 0.06)), (1.3, 17.0, 0.12), 0.03)
    # Vertical seams on every face.
    for i in range(8):
        ac = math.radians(i * 45.0 + 22.5)
        rc = L.TOWER_R / math.cos(math.pi / 8)
        k.vbox_c("TowerSeam", "rib", (cx + math.cos(ac) * rc, 11.5, cz + math.sin(ac) * rc), (0.3, 16.0, 0.3), 0.05,
                 yaw_deg=i * 45.0 + 22.5)
    # Crown platform at 9 m: walkable ring, brackets, light strip, lamps.
    k.ring("Crown", "plat", cx, cz, L.CROWN - 0.5, L.CROWN, L.TOWER_R - 0.05, L.CROWN_R)
    k.ring("Crown", "plat_side", cx, cz, L.CROWN - 0.9, L.CROWN - 0.5, L.TOWER_R - 0.05, L.CROWN_R - 0.2)
    k.ring_collision("PlatCrown", cx, cz, L.CROWN - 0.5, L.CROWN, L.TOWER_R - 0.05, L.CROWN_R)
    for i in range(8):
        a = math.radians(i * 45.0)
        r = (L.TOWER_R + L.CROWN_R) / 2
        k.vbox_c("CrownBrace", "tower", (cx + math.cos(a) * r, L.CROWN - 2.0, cz + math.sin(a) * r),
                 (L.CROWN_R - L.TOWER_R, 0.5, 0.5), 0.05, yaw_deg=i * 45.0)
        k.vbox_c("CrownBrace", "tower", (cx + math.cos(a) * (L.TOWER_R + 0.8), L.CROWN - 3.0, cz + math.sin(a) * (L.TOWER_R + 0.8)),
                 (0.5, 2.0, 0.5), 0.05, yaw_deg=i * 45.0)
        k.vbox_c("CrownLamp", "lamp", (cx + math.cos(a) * (L.CROWN_R - 0.6), L.CROWN - 0.95, cz + math.sin(a) * (L.CROWN_R - 0.6)),
                 (0.8, 0.08, 0.2), 0.0, yaw_deg=i * 45.0 + 90)
    rc = (L.CROWN_R - 0.15) / math.cos(math.pi / 8)
    pts = []
    for i in range(9):
        a = math.radians(-67.5 + i * 45.0)       # From NE corner clockwise to NW corner, skipping north.
        pts.append((cx + math.cos(a) * rc, cz + math.sin(a) * rc))
    for (ax, az), (bx, bz) in zip(pts[:-1], pts[1:]):      # Open all round, light strip on the lip.
        k.vbox_c("CrownGuide", "guide", ((ax + bx) / 2, L.CROWN + 0.01, (az + bz) / 2),
                 (math.hypot(bx - ax, bz - az), 0.03, 0.1), 0, yaw_deg=math.degrees(math.atan2(bz - az, bx - ax)))
    k.vbox_c("CrownGuide", "guide", (cx, L.CROWN + 0.01, cz - L.CROWN_R + 0.1), (L.BRIDGE_W, 0.03, 0.12), 0)
    # Upper collar and service balconies (decor, unreachable), cap.
    k.ring("Collar", "plat", cx, cz, 15.3, 15.7, L.TOWER_R - 0.05, L.TOWER_R + 1.4)
    for i, y in enumerate((12.4, 14.0, 15.7)):      # The lowest clears heads jumping on the crown.
        a = math.radians(10.0 + i * 12.0)        # Stepped service decks up the east-south face.
        r = L.TOWER_R + 1.0
        px, pz = cx + math.cos(a) * r, cz + math.sin(a) * r
        k.vbox_c("Service", "plat", (px, y - 0.2, pz), (2.0, 0.4, 2.6), 0.05, yaw_deg=math.degrees(a))
        k.vbox_c("Service", "tower", (px - math.cos(a) * 0.4, y - 0.8, pz - math.sin(a) * 0.4), (0.3, 0.9, 0.3), 0.03,
                 yaw_deg=math.degrees(a) + 45)
    k.prism("TowerCap", "tower", cx, cz, L.TOWER_TOP, L.TOWER_TOP + 1.2, L.TOWER_R + 0.3, r_top=L.TOWER_R - 1.0)
    k.prism("TowerCap", "tower_base", cx, cz, L.TOWER_TOP + 1.2, L.TOWER_TOP + 2.0, 2.2)


# ---------------------------------------------------------------- Iron runner, corridor equipment

def runner(k):
    """Tap hole in the tower's south face and the covered runner that takes the iron to the casting room (plausibility
    review 2026-12-25: nothing showed how it gets there). The melt shows only where nobody steps on it: behind the
    louvers of the tap hood and the trough, and where it drops into the channel; covers stay dark, because the molten
    color means damage. Every part joins a batch that already exists nearby (mesh budget)."""
    x0, x1, z0, z1 = L.RUNNER
    a, b, edge, hood = x0 - 0.1, x1 + 0.1, L.PIT[3], z0 + 1.3
    # Pier over the pit: a closed trough, level with the floor, 3.5 m above the pit.
    k.vbox("Furnace", "tower", a, b, L.G - 0.5, L.G - 0.02, z0 - 0.1, edge, 0.05)
    k.col_box("PlatRunner", a, b, L.G - 0.5, L.G, z0 - 0.1, edge)
    k.solid("Furnace", "tower", [(x, y, z) for x in (a, b) for y, z in ((-0.1, z0 - 0.1), (0.6, z0 - 0.1), (-0.1, hood), (0.34, hood))],
            "PlatTapHood")
    k.vbox("Furnace", "molten", -0.75, 0.75, 0.08, 0.27, hood, hood + 0.015, 0.0)
    k.vbox("Furnace", "tower", -0.8, 0.8, 0.155, 0.195, hood, hood + 0.05, 0.0)
    for x, s in ((a, -1), (b, 1)):
        p, q = sorted((x, x + s * 0.015))
        for ya, yb, za, zb, n in ((0.1, 0.3, z0 + 0.3, z0 + 1.0, 2), (-0.38, -0.14, z0 + 1.0, edge - 1.0, 6)):
            k.vbox("Furnace", "molten", p, q, ya, yb, za, zb, 0.0)
            for i in range(n + 1):                  # Louver bars.
                z = za + (zb - za) * i / n
                k.vbox("Furnace", "tower", *sorted((x, x + s * 0.05)), ya - 0.04, yb + 0.04, z - 0.05, z + 0.05, 0.0)
        mapscene.edge_line(k, x - s * 0.05, x - s * 0.05, hood, edge, L.G)
    # Cover plates with a frame, on the pier and on the floors up to the channel. Hall batches, then casting-room ones.
    hall, cast = (("TowerBase", "tower_base"), ("Furnace", "tower")), (("Ladle", "tower_base"), ("Mould", "tower"))
    s0, s1 = L.MAINT_S[2], L.MAINT_S[3]
    for (plate, frame), za, zb in ((hall, hood + 0.1, edge), (hall, edge, H), (cast, s0, s1), (cast, L.CASTING[2], z1 - 0.4)):
        n = round((zb - za) / 1.5)
        for i in range(n):
            pa, pb = za + (zb - za) * i / n + 0.03, za + (zb - za) * (i + 1) / n - 0.03
            k.vbox(*plate, x0 + 0.17, x1 - 0.17, L.G - 0.02, L.G + 0.014, pa, pb, 0.008)
            for dx in (-0.45, 0.45):                # Lifting eyes.
                k.vbox(*frame, dx - 0.1, dx + 0.1, L.G, L.G + 0.022, (pa + pb) / 2 - 0.04, (pa + pb) / 2 + 0.04, 0.0)
        for xa, xb in ((x0 + 0.02, x0 + 0.15), (x1 - 0.15, x1 - 0.02)):
            k.vbox(*frame, xa, xb, L.G - 0.02, L.G + 0.016, za, zb, 0.0)
    # Low steel mouths where the covers run under a wall (the hall side stands around a pilaster).
    for frame, z, s, d in ((hall[1], H, -1, 0.34), (cast[1], s0, 1, 0.2), (cast[1], s1, -1, 0.2), (cast[1], L.CASTING[2], 1, 0.2)):
        for xa, xb, ya, yb, depth in ((-1.3, -1.0, 0.0, 0.42, d), (1.0, 1.3, 0.0, 0.42, d), (-1.0, 1.0, 0.24, 0.42, d),
                                      (-1.0, 1.0, 0.0, 0.24, d - 0.06)):
            k.vbox(*frame, xa, xb, L.G + ya, L.G + yb, *sorted((z, z + s * depth)), 0.02 if yb > 0.3 else 0.0)
    # Outlet: an open spout under the channel's near edge, with the iron falling into the melt.
    k.vbox("Mould", "tower", x0, x1, -0.62, -0.5, z1, z1 + 0.45, 0.02)
    for xa, xb in ((x0, x0 + 0.15), (x1 - 0.15, x1)):
        k.vbox("Mould", "tower", xa, xb, -0.5, -0.12, z1, z1 + 0.45, 0.02)
    k.vbox("Molten", "molten", x0 + 0.15, x1 - 0.15, -0.5, -0.28, z1, z1 + 0.44, 0.0)
    k.vbox("Molten", "molten", x0 + 0.25, x1 - 0.25, -0.8, -0.28, z1 + 0.44, z1 + 0.52, 0.0)


def corridor_gear(k):
    """Wall equipment for the maintenance corridors: valve stations on drops from the copper main, racks of long tongs
    and skimmers. At most 0.25 m deep, so without collision. Placed between the wall trims of mapscene.room."""
    def box(side, mat, c, off, y0, y1, d0, d1, w, group="Cabinet"):
        """Box on the outer wall of a corridor: c along the wall, d0..d1 out from it."""
        lo, hi = c + off - w / 2, c + off + w / 2
        if side == "S":
            k.vbox(group, mat, lo, hi, y0, y1, L.MAINT_S[3] - d1, L.MAINT_S[3] - d0, 0.0)
        elif side == "W":
            k.vbox(group, mat, L.MAINT_W[0] + d0, L.MAINT_W[0] + d1, y0, y1, lo, hi, 0.0)
        else:
            k.vbox(group, mat, L.MAINT_E[1] - d1, L.MAINT_E[1] - d0, y0, y1, lo, hi, 0.0)

    for side, c in (("W", -24.1), ("W", 13.5), ("S", -14.9), ("S", 29.5), ("E", -25.2), ("E", 13.7)):
        box(side, "copper", c, 0.0, 1.0, 3.2, 0.06, 0.22, 0.16, "MaintPipe")
        box(side, "copper", c, 0.0, 1.0, 1.16, 0.0, 0.22, 0.16, "MaintPipe")
        for y in (1.3, 2.6):
            box(side, "rib", c, 0.0, y, y + 0.1, 0.03, 0.25, 0.24)
        for w, h in ((0.5, 0.14), (0.36, 0.36), (0.14, 0.5)):       # Hand wheel.
            box(side, "rib", c, 0.0, 1.95 - h / 2, 1.95 + h / 2, 0.22, 0.25, w)
        box(side, "plat_face", c, 0.0, 1.9, 2.0, 0.22, 0.26, 0.1)
        box(side, "plat_side", c, 0.62, 1.5, 2.2, 0.0, 0.08, 0.56)  # Gauge board.
        for dy in (1.68, 2.02):
            box(side, "plat_face", c, 0.62, dy - 0.12, dy + 0.12, 0.08, 0.1, 0.24)
            box(side, "rib", c, 0.62, dy - 0.02, dy + 0.09, 0.1, 0.11, 0.03)
    for side, c in (("W", -16.3), ("W", 21.3), ("S", -30.7), ("S", 25.5), ("E", -22.0), ("E", 21.4)):
        box(side, "plat_side", c, 0.0, 0.45, 2.7, 0.0, 0.05, 2.2)
        for y in (0.95, 2.3):
            box(side, "rib", c, 0.0, y, y + 0.08, 0.05, 0.16, 2.1)
        for i, (lo, hi, w) in enumerate(((0.6, 2.6, 0.3), (0.75, 2.6, 0.16), (0.55, 2.5, 0.36), (0.8, 2.65, 0.16), (0.6, 2.55, 0.3))):
            off = -0.84 + i * 0.42
            box(side, "plat_face", c, off, lo, hi, 0.09, 0.13, 0.045)
            box(side, "plat_face", c, off, lo - 0.06, lo + 0.1, 0.07, 0.15, w)


# ---------------------------------------------------------------- Platforms and routes

def foundry_identity(k):
    """Show how the furnace works and make the next
    route as easy to see as the tower. Refractory ceramic blocks and horizontal clamps on the vessel above the
    crown, a casting ladle docked on the collar, a clean bright face on each side-platform lip and in front of
    each stair foot, and copper service pipes that drop beside every maintenance door. Visual only except the
    pipe drops (thin collision against the wall)."""
    cx, cz = L.TOWER_C
    R5 = L.TOWER_R
    side = 2 * R5 * math.tan(math.pi / 8)
    for i in range(8):
        a = i * 45.0
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        tx, tz = -sa, ca
        for y0, y1 in ((12.9, 15.1), (16.0, 17.8)):            # Two courses between the bands, two blocks wide.
            for t in (-side / 4, side / 4):
                k.vbox_c("Ceramic", "ceramic", (cx + ca * (R5 + 0.12) + tx * t, (y0 + y1) / 2, cz + sa * (R5 + 0.12) + tz * t),
                         (0.3, y1 - y0 - 0.1, side / 2 - 0.12), 0.08, yaw_deg=a)
        ac = math.radians(a + 22.5)                             # Clamp lugs at the corners.
        rc = R5 / math.cos(math.pi / 8)
        for y in (14.3, 16.4):
            k.vbox_c("Clamp", "flange", (cx + math.cos(ac) * (rc + 0.3), y, cz + math.sin(ac) * (rc + 0.3)), (0.8, 0.7, 0.7), 0.06,
                     yaw_deg=a + 22.5)
    for y in (14.3, 16.4):                                      # Horizontal clamp bands.
        k.prism("Clamp", "tower", cx, cz, y - 0.22, y + 0.22, R5 + 0.32, bevel=0.04)
    # Casting ladle docked on the collar (north-east), with its yoke and pour lip toward the tower.
    a = math.radians(315.0)
    lx, lz = cx + math.cos(a) * (R5 + 2.2), cz + math.sin(a) * (R5 + 2.2)
    k.vbox_c("LadleDock", "tower", (lx, 15.5, lz), (3.4, 0.4, 3.4), 0.05, yaw_deg=315.0)
    k.cyl("LadleTop", "tower_base", (lx, 15.7, lz), (lx, 18.0, lz), 1.45, sides=16)
    k.cyl("LadleTop", "ceramic", (lx, 18.0, lz), (lx, 18.2, lz), 1.55, sides=16)
    k.cyl("LadleTop", "molten", (lx, 18.2, lz), (lx, 18.22, lz), 1.2, sides=16)
    for sg in (-1, 1):
        px, pz = lx + math.cos(a + math.pi / 2) * sg * 1.6, lz + math.sin(a + math.pi / 2) * sg * 1.6
        k.cyl("LadleTop", "flange", (lx, 17.2, lz), (px, 17.2, pz), 0.2, sides=10)          # Trunnions.
        k.vbox_c("LadleTop", "tower", (px, 18.4, pz), (0.35, 2.6, 0.35), 0.04)               # Yoke arms.
    k.vbox_c("LadleTop", "tower", (lx, 19.6, lz), (0.4, 0.4, 3.6), 0.04, yaw_deg=315.0 + 90.0)
    k.vbox_c("LadleTop", "ceramic", (lx - math.cos(a) * 1.5, 18.0, lz - math.sin(a) * 1.5), (0.6, 0.3, 0.7), 0.05,
             yaw_deg=315.0)                                                                   # Pour lip.
    # Bright clean faces: side-platform lips toward the hall and a plate in front of each stair foot.
    x0, x1, z0, z1 = L.EAST_MID
    k.vbox("LipFace", "plat_face", x0 - 0.03, x0, L.G + 0.2, L.M - 0.12, z0, z1, 0.0)
    x0, x1, z0, z1 = L.WEST_LANDING
    k.vbox("LipFace", "plat_face", x1, x1 + 0.03, L.G + 0.2, L.M - 0.12, z0, z1, 0.0)
    x0, x1, z0, z1 = L.WEST_GALLERY
    k.vbox("LipFace", "plat_face", x1, x1 + 0.03, L.M + 0.2, L.U - 0.12, z0, z1, 0.0)
    for (sx0, sx1, _, zfoot, y, sgn) in ((*L.EAST_STAIR[:3], L.EAST_STAIR[3], L.G, 1), (*L.WEST_STAIR[:3], L.WEST_STAIR[3], L.G, 1),
                                         (*L.EAST_STAIR2[:3], L.EAST_STAIR2[3], L.M, 1), (*L.WEST_STAIR2[:3], L.WEST_STAIR2[3], L.M, 1)):
        za, zb = sorted((zfoot, zfoot + sgn * 1.2))
        k.vbox("StairFootPlate", "plat_face", sx0, sx1, y, y + 0.012, za, zb, 0.0)
    # Copper service pipe along the long walls at 4.6 m, dropping to the floor beside every maintenance door.
    # Runs skip the wall stretches where a 3 m deck or stair meets the wall (the pipe would sit at head height), and
    # start 0.7 m past the deck's edge.
    runs = {"W": [(L.WEST_LANDING[3] + 0.7, H - 1.0), (-H + 1.0, L.WEST_STAIR2[2])],
            "E": [(L.EAST_MID[3] + 0.7, H - 1.0), (-H + 1.0, L.EAST_STAIR2[2])]}
    for side, xw, inward in (("W", -H, 1), ("E", H, -1)):
        xp = xw + inward * 0.45
        xin = xw - inward * 0.1                      # Both ends of a run turn into the wall (no stub ends).
        for za, zb in runs[side]:
            k.pipe("ServicePipe", "copper", [(xin, 4.6, za), (xp, 4.6, za), (xp, 4.6, zb), (xin, 4.6, zb)], 0.22,
                   flange_mat="flange", flange_every=6.0)
        for d in L.MAINT_DOORS[side]:
            zp = d - 2.3
            k.pipe("ServicePipe", "copper", [(xp, 4.6, zp), (xp, 0.0, zp)], 0.22, flange_mat="flange", flange_every=1.5)
            k.col_box_c("PillarServicePipe", (xp, 2.3, zp), (0.45, 4.6, 0.45))


def balcony(k):
    bz0, bz1 = L.BALCONY_Z
    k.block("PlatBalcony", "plat_side", -H, H, L.U - 0.6, L.U - 0.08, bz0, bz1)
    k.col_box("PlatBalconyTop", -H, H, L.U - 0.08, L.U, bz0, bz1)
    k.tiles("BalconyDeck", "plat", -H, H, bz0, bz1, L.U)
    for x in (-20.0, -8.0, 8.0, 20.0):           # Pillars in the corridor's line (cover + structure).
        k.block("Pillar", "wall_frame", x - 0.6, x + 0.6, L.G, L.U - 0.6, bz1 - 1.2, bz1, bevel=0.08)
        k.vbox("PillarCap", "rib", x - 0.8, x + 0.8, L.U - 1.2, L.U - 0.6, bz1 - 1.4, bz1 + 0.2, 0.06)
    for x in range(-27, 30, 6):                  # Under-balcony light bars (concept: ivory strips).
        k.vbox("BalconyLamp", "lamp", x - 0.8, x + 0.8, L.U - 0.66, L.U - 0.6, bz1 - 3.0, bz1 - 2.8, 0)
    bw = L.BRIDGE_W / 2
    mapscene.edge_line(k, L.WEST_GALLERY[1], -bw, bz1 - 0.06, bz1 - 0.06, L.U)
    mapscene.edge_line(k, bw, L.EAST_STAIR2[0], bz1 - 0.06, bz1 - 0.06, L.U)
    k.vbox("Guide", "guide", -H, H, L.U - 0.2, L.U - 0.1, bz1, bz1 + 0.04, 0)
    # Bridge: flat 6 m, stairs to 9 m, flat to the crown.
    s0, s1 = L.BRIDGE_STAIR_Z
    crown_n = L.TOWER_C[1] - L.CROWN_R + 0.3
    k.block("PlatBridge", "plat", -bw, bw, L.U - 0.5, L.U, bz1, s0)
    k.stairs("BridgeStair", "stair", -bw, bw, s0, s1, L.U, L.CROWN, "south", edge_mat="guide", ramp=True)
    k.block("PlatBridgeHi", "plat", -bw, bw, L.CROWN - 0.5, L.CROWN, s1, crown_n)
    k.rail("BridgeRail", "rail", [(bw, bz1, L.U), (bw, s0, L.U), (bw, s1, L.CROWN), (bw, crown_n, L.CROWN)], L.U,
           why="narrow")
    k.vbox("BridgeGirder", "tower", -bw + 0.2, bw - 0.2, L.U - 1.3, L.U - 0.5, bz1, s0, 0.05)
    k.vbox("BridgeGirder", "tower", -bw + 0.2, bw - 0.2, L.CROWN - 1.3, L.CROWN - 0.5, s1, crown_n, 0.05)


def west(k):
    x0, x1, zh, zl = L.WEST_STAIR
    k.stairs("WestStair", "stair", x0, x1, zh, zl, L.G, L.M, "north", edge_mat="guide")
    lx0, lx1, lz0, lz1 = L.WEST_LANDING
    k.block("PlatWestLanding", "plat_side", lx0, lx1, L.G, L.M - 0.08, lz0, lz1)
    k.col_box("PlatWestLandingTop", lx0, lx1, L.M - 0.08, L.M, lz0, lz1)
    k.tiles("LandingDeck", "plat", lx0, lx1, lz0, lz1, L.M)
    s2x0, s2x1, s2z0, s2z1 = L.WEST_STAIR2
    k.stairs("WestStair2", "stair", s2x0, s2x1, s2z0, s2z1, L.M, L.U, "north", edge_mat="guide")
    stair_base(k, s2x0, s2x1, s2z0, s2z1, front=0.5)
    # Platform edges and stair sides are open (owner 2026-12-25): dropping off them is a route.
    mapscene.edge_line(k, lx1 - 0.06, lx1 - 0.06, lz0, lz1, L.M)
    mapscene.edge_line(k, s2x1, lx1, lz0 + 0.06, lz0 + 0.06, L.M)
    mapscene.edge_line(k, x1, lx1, lz1 - 0.06, lz1 - 0.06, L.M)
    gx0, gx1, gz0, gz1 = L.WEST_GALLERY
    k.block("PlatWestGallery", "plat_side", gx0, gx1, L.U - 0.6, L.U - 0.08, gz0, gz1)
    k.col_box("PlatWestGalleryTop", gx0, gx1, L.U - 0.08, L.U, gz0, gz1)
    k.tiles("GalleryDeck", "plat", gx0, gx1, gz0, gz1, L.U)
    for z in (-18.0, -10.0):
        k.vbox("GalleryBrace", "tower", gx0, gx1 - 1.0, 2.5, L.U - 0.6, z - 0.3, z + 0.3, 0.05)
    mapscene.edge_line(k, gx1 - 0.06, gx1 - 0.06, L.BALCONY_Z[1], gz1, L.U)


def stair_base(k, x0, x1, z0, z1, front=0.0):
    """Closes the space under an upper stair flight (3 -> 6 m, against a side wall), which was a dead end 8 m deep and
    2.8 m high, with a panel on each open face. front: extra depth at the head, up to a door beside it."""
    k.block("PlatStairBase", "plat_side", x0, x1, L.G, L.M - 0.18, z0, z1, bevel=0.0)
    if front:
        k.block("PlatStairBase", "plat_side", x0, x1, L.G, L.U - 0.6, z0 - front, z0, bevel=0.0)
    k.vbox("WallPanel", "wall_panel", x0 + 0.5, x1 - 0.5, 0.6, L.U - 1.2, z0 - front - 0.08, z0 - front, 0.03)
    xa, xb = (x1, x1 + 0.08) if x0 < 0 else (x0 - 0.08, x0)
    for i in range(2):
        za = z0 + (z1 - z0) * i / 2
        k.vbox("WallPanel", "wall_panel", xa, xb, 0.6, L.M - 0.6, za + 0.4, za + (z1 - z0) / 2 - 0.4, 0.03)


def east(k):
    x0, x1, z0, z1 = L.EAST_MID
    k.block("PlatEastMid", "plat_side", x0, x1, L.G, L.M - 0.08, z0, z1)
    k.col_box("PlatEastMidTop", x0, x1, L.M - 0.08, L.M, z0, z1)
    k.tiles("EastDeck", "plat", x0, x1, z0, z1, L.M)
    sx0, sx1, sz0, sz1 = L.EAST_STAIR
    k.stairs("EastStair", "stair", sx0, sx1, sz0, sz1, L.G, L.M, "north", edge_mat="guide")
    t0, t1, u0, u1 = L.EAST_STAIR2
    k.stairs("EastStair2", "stair", t0, t1, u0, u1, L.M, L.U, "north", edge_mat="guide")
    stair_base(k, t0, t1, u0, u1)
    # Open edges; the channel pad (L.PADS) also flies in over the west lip.
    mapscene.edge_line(k, x0 + 0.06, x0 + 0.06, z0, z1, L.M)
    mapscene.edge_line(k, x0, sx0, z1 - 0.06, z1 - 0.06, L.M)
    mapscene.edge_line(k, sx1, x1, z1 - 0.06, z1 - 0.06, L.M)
    mapscene.edge_line(k, x0, t0, z0 + 0.06, z0 + 0.06, L.M)
    # Cover crates on the east platform (ground) and south floor.
    for (cx, cz, w, d, h) in ((26.0, 24.0, 3.0, 2.2, 1.4), (-14.0, 24.0, 2.4, 2.4, 2.4), (-4.0, 26.5, 3.0, 2.0, 1.4)):
        crate(k, cx, cz, w, d, h)


def crate(k, cx, cz, w, d, h):
    """Cargo crate: sand body with ribbed frame (cover block, collision)."""
    k.block("Cover", "plat", cx - w / 2, cx + w / 2, L.G, h, cz - d / 2, cz + d / 2, bevel=0.08)
    for s in (-1, 1):
        k.vbox("CoverRib", "plat_side", cx + s * (w / 2 - 0.12) - 0.1, cx + s * (w / 2 - 0.12) + 0.1, L.G, h + 0.02,
               cz - d / 2 - 0.03, cz + d / 2 + 0.03, 0.03)


def sign_and_lights(k):
    """Render-only: zone sign paint, interior lights, planet and sky. The game builds these itself."""
    k.text("01 C3", (-H + 0.32, 9.2, 15.0), 90.0, 2.2, "sign_paint")     # West wall, facing east.
    k.text("FOUNDRY", (-H + 0.32, 7.8, 15.0), 90.0, 1.1, "sign_paint")

    def light(name, kind, pos, energy, color, size=0.5):
        ld = bpy.data.lights.new(name, kind)
        ld.energy = energy
        ld.color = color
        if kind == "POINT":
            ld.shadow_soft_size = size
        ob = bpy.data.objects.new(name, ld)
        ob.location = to_bl(*pos)
        k.render_only.objects.link(ob)
        return ob

    for x in (-6.0, 0.0, 6.0):                   # Casting room: molten glow from the channel.
        light("CastGlow", "POINT", (x, 0.2, 46.0), 600.0, (0.9, 0.35, 0.12), 1.0)
    for x in (-20.0, 0.0):                       # Under the south canopy.
        light("CanopyFill", "POINT", (x, 4.8, 27.0), 300.0, (1.0, 0.9, 0.75), 1.0)
    sun = light("Sun", "SUN", (0, 30, 0), 4.0, (1.0, 0.93, 0.85))
    d = Vector(to_bl(0.35, -0.9, 0.25)).normalized()       # mapgen sun_dir (direction of travel).
    sun.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    sun.data.angle = math.radians(1.0)
    molten = (0.78, 0.31, 0.12)
    for p in ((8, -2.5, 8), (-8, -2.5, 8), (8, -2.5, -8), (-8, -2.5, -8), (16, -2.5, 20)):
        light("Furnace", "POINT", p, 2500.0, molten, 1.0)
    for x in (-18, 0, 18):
        light("Balcony", "POINT", (x, 4.5, -25), 900.0, (1.0, 0.9, 0.75), 0.8)
    for p in ((-22, 9, 14), (24, 9, 10), (0, 12, 22), (-16, 12, -6), (16, 12, -6)):
        light("Fill", "POINT", p, 2200.0, (1.0, 0.92, 0.82), 2.0)

    # Gas giant beyond the glazing: banded ochre sphere with a red storm (render-only stand-in for
    # maps/space_sky.gdshader).
    me = bpy.data.meshes.new("Planet")
    import bmesh
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=96, v_segments=48, radius=900.0)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    pl = bpy.data.objects.new("Planet", me)
    pl.location = to_bl(-300, 200, -1400)
    pl.rotation_euler = (0, math.radians(-14), 0)
    m = bpy.data.materials.new("planet")
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Strength"].default_value = 1.1
    coord = nt.nodes.new("ShaderNodeTexCoord")
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 3.0
    noise.inputs["Detail"].default_value = 6.0
    wave = nt.nodes.new("ShaderNodeTexWave")
    wave.wave_type = "BANDS"
    wave.bands_direction = "Z"
    wave.inputs["Scale"].default_value = 2.2
    wave.inputs["Distortion"].default_value = 3.0
    wave.inputs["Detail"].default_value = 4.0
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    els = ramp.color_ramp.elements
    els[0].position, els[0].color = 0.2, (0.22, 0.07, 0.03, 1)
    els[1].position, els[1].color = 0.85, (0.80, 0.60, 0.38, 1)
    mid = els.new(0.5)
    mid.color = (0.55, 0.22, 0.07, 1)
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "VECTOR"
    mix.inputs["Factor"].default_value = 0.08
    nt.links.new(coord.outputs["Object"], mix.inputs[4])
    nt.links.new(noise.outputs["Color"], mix.inputs[5])
    nt.links.new(mix.outputs[1], wave.inputs["Vector"])
    nt.links.new(wave.outputs["Color"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], em.inputs["Color"])
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    wave.inputs["Scale"].default_value = 0.0028
    noise.inputs["Scale"].default_value = 0.004
    me.materials.append(m)
    k.render_only.objects.link(pl)

    world = bpy.data.worlds.new("Space")
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.012, 0.012, 0.016, 1)
    bg.inputs["Strength"].default_value = 1.0
    bpy.context.scene.world = world


# ---------------------------------------------------------------- Cameras and run

VIEWS = {
    # Concept 01 framing: from the south floor toward the tower, west stairs left, east platform right.
    "concept": ((6.0, 1.9, 21.0), (-1.5, 8.0, -8.0), 14.0),
    "gap": ((-6.0, 1.6, 22.0), (26.0, 1.0, 20.0), 20.0),
    # Round 2c: open lips under the S2 landing (crown south-west) and the channel pad arc.
    "s2land": ((-20.0, 13.0, 15.0), (-4.0, 9.0, 3.0), 15.0),
    "padlip": ((9.0, 8.0, 16.0), (21.0, 3.0, 1.0), 15.0),
    "balcony": ((-14.0, 7.6, -26.0), (6.0, 1.0, 10.0), 18.0),
    "crown": ((3.0, 10.6, 8.5), (-20.0, 4.0, 20.0), 16.0),
    "cutoverview": ((0.0, 34.0, 44.0), (0.0, 0.0, 0.0), 18.0),
    "pit": ((-10.5, -2.4, 10.0), (6.0, 3.0, -6.0), 16.0),
    # Iron runner: the tap hood on its pier, and the covers through the casting room.
    "tap": ((5.5, 1.7, 15.5), (0.0, 0.0, 7.5), 16.0),
    "runner": ((0.0, 1.7, 36.2), (0.0, 0.0, 46.0), 14.0),
    # Balcony corner with the railgun, once under a 2 m ceiling.
    "corner": ((-18.0, 7.7, -24.0), (-29.0, 8.4, -28.0), 14.0),
    "gear": ((-33.6, 1.7, -8.0), (-34.8, 1.7, -24.0), 14.0),
    "corridor": ((-33.0, 1.7, 33.0), (-33.0, 1.6, -10.0), 14.0),
    "casting": ((-11.0, 1.9, 36.4), (4.0, 0.8, 44.0), 14.0),
    "southpair": ((-29.0, 1.7, 33.0), (-10.0, 1.5, 33.4), 14.0),
    "rise": ((33.0, 1.7, 14.0), (33.0, 2.6, -6.0), 14.0),
    "risedoor": ((21.5, 4.7, 5.0), (30.0, 4.6, -3.5), 14.0),
    # Round 2c foundry identity: the vessel (ceramic, clamps, ladle) and the maintenance-door pipes.
    "vessel": ((9.0, 10.7, 9.0), (0.0, 15.5, 0.0), 14.0),
    "doors": ((-14.0, 1.7, 22.0), (-30.0, 2.8, 27.0), 15.0),
    "canopy": ((-27.0, 1.7, 26.5), (10.0, 2.5, 25.0), 15.0),
    # Round 3: south end of the east channel, closed below the floor.
    "channelS": ((16.0, -2.2, 18.0), (16.0, -2.0, 30.0), 15.0),
}


def build(k):
    materials(k)
    floors(k)
    walls(k)
    tower(k)
    balcony(k)
    west(k)
    east(k)
    interiors(k)
    runner(k)
    corridor_gear(k)
    foundry_identity(k)


mapscene.run("foundry2", L, build, VIEWS, sign_and_lights,
             cutaway=("Roof", "Rib", "Lamp", "WallS", "Band", "Canopy", "WallCanopy", "CanopyBracket", "Gantry", "Ladle",
                      "MaintPipe"),
             plan=(0.0, 7.0, 90.0))
