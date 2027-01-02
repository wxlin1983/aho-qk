"""Hydroponics (hydro2). Look and routes: docs/MAP_PLAN.md.
Layout numbers: tools/layouts/hydro2.py. Run headless:

    blender -b -P tools/blender/maps/build_hydro2.py -- [--render <dir>] [--views concept,...|all]
        [--samples N] [--res WxH] [--glb <file.glb>] [--save <file.blend>]
"""
import math

import bmesh
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "blender"))
sys.path.insert(0, os.path.join(ROOT, "tools", "layouts"))

import mapscene  # noqa: E402
from mapkit import to_bl  # noqa: E402
import hydro2 as L  # noqa: E402

H = L.HALF
RND = random.Random(5)


def materials(k):
    """Concept 05: warm concrete-gray (faint magenta bounce), muted leaf green, pale soil, white tubes."""
    k.mat("floor", "#5C5552", metallic=0.15, roughness=0.75)
    k.mat("deck", "#6A6260", metallic=0.15, roughness=0.75)
    k.mat("plat", "#8C8480", metallic=0.1, roughness=0.75)
    k.mat("plat_side", "#6E6662", metallic=0.15, roughness=0.75)
    k.mat("wall_frame", "#7A716E", metallic=0.2, roughness=0.7)
    k.mat("wall_panel", "#625A58", metallic=0.15, roughness=0.75)
    k.mat("stair", "#ABA29C", metallic=0.05, roughness=0.8)
    k.mat("bed", "#7E7672", metallic=0.1, roughness=0.8)
    k.mat("soil", "#4A403A", roughness=0.95)
    k.mat("leaf", "#5E7A3C", roughness=0.7)
    k.mat("leaf_dark", "#3F5A2C", roughness=0.75)
    k.mat("leaf_light", "#7E9A52", roughness=0.7)
    k.mat("stem", "#7A4A5A", roughness=0.7)                         # Chard stems (dusty magenta).
    k.mat("stalk", "#7A8450", roughness=0.75)                       # Round 2c: T3 grain stalks.
    k.mat("fruit", "#A89670", roughness=0.6)                        # Round 2c: T4 pods (S 33%, not a player hue).
    mapscene.room_mats(k, wall="#5F6A60", trim="#3F4842", ceil="#4B544C")
    k.mat("water", "#3E5A60", metallic=0.0, roughness=0.02, alpha=0.55)
    k.mat("tube", "#F4F2EA", emission=2.0)                          # Linear white grow lamps.
    k.mat("tube_housing", "#5A5452", metallic=0.4, roughness=0.5)
    k.mat("rib", "#6A6260", metallic=0.3, roughness=0.6)
    k.mat("roof", "#3E3836", metallic=0.2, roughness=0.75)
    k.mat("grow", "#9A4A78", emission=0.5)                          # Theme grow light (dim, ART_STYLE).
    k.mat("screen", "#9A4A78", emission=0.5)                        # Same look; tools/bake adds no light for it.


def floor_at(x, z):
    for x0, x1, z0, z1, top in L.TERRACES:
        if x0 <= x <= x1 and z0 <= z <= z1:
            return top
    return 0.0


# ---------------------------------------------------------------- Terraces, stairs, channel

def terraces(k):
    cx0, cx1, cz0, cz1, cy = L.CHANNEL
    for i, (x0, x1, z0, z1, top) in enumerate(L.TERRACES):
        if top == L.T1:
            # T1 is split by the irrigation channel, with the way out of it cut into the east bank.
            rx0, rx1, rz0, rz1 = L.CHANNEL_RAMP
            for a, b, c, d in ((x0, cx0, z0, z1), (cx1, x1, z0, rz0), (rx1, x1, rz0, z1)):
                k.block("FloorT1", "plat_side", a, b, -1.5, top - 0.08, c, d, bevel=0.03)
                k.col_box("FloorT1Top", a, b, top - 0.08, top, c, d)
                k.plates("T1Deck", "deck", a, b, c, d, top)
            k.stairs("ChannelRamp", "stair", rx0, rx1, rz0, rz1, cy, top, "east", edge_mat="guide", ramp=True)
            continue
        cuts = [c[1:] for c in L.CUTS if c[0] == i]
        if not cuts:
            k.block(f"FloorT{i}", "plat_side", x0, x1, -1.5, top - 0.08, z0, z1, bevel=0.03)
            k.col_box(f"FloorT{i}Top", x0, x1, top - 0.08, top, z0, z1)
            k.plates(f"Deck{i}", "deck", x0, x1, z0, z1, top)
            continue
        # Grid split around the cuts (rooms or a hatch below the deck).
        xs = sorted({x0, x1} | {v for c in cuts for v in c[0:2]})
        zs = sorted({z0, z1} | {v for c in cuts for v in c[2:4]})
        for xa, xb in zip(xs, xs[1:]):
            for za, zb in zip(zs, zs[1:]):
                xm, zm = (xa + xb) / 2, (za + zb) / 2
                cut = next((c for c in cuts if c[0] < xm < c[1] and c[2] < zm < c[3]), None)
                if cut is None:
                    k.block(f"FloorT{i}", "plat_side", xa, xb, -1.5, top - 0.08, za, zb, bevel=0.0)
                    k.col_box(f"FloorT{i}Top", xa, xb, top - 0.08, top, za, zb)
                    k.plates(f"Deck{i}", "deck", xa, xb, za, zb, top)
                    continue
                k.block(f"FloorCut{i}", "wall_panel", xa, xb, -1.5, cut[4], za, zb, bevel=0.0)
                if cut[5] is not None:
                    k.block(f"FloorT{i}", "plat_side", xa, xb, cut[5], top - 0.08, za, zb, bevel=0.0)
                    k.col_box(f"FloorT{i}Top", xa, xb, top - 0.08, top, za, zb)
                    k.plates(f"Deck{i}", "deck", xa, xb, za, zb, top)
    # Channel: floor, water surface, the T2 waterfall and grated footbridge.
    k.block("FloorChannel", "wall_panel", cx0, cx1, -1.5, cy, cz0, cz1, bevel=0.0)
    k.vbox("Water", "water", cx0 + 0.02, cx1 - 0.02, cy, -0.7, cz0, cz1, 0.0)
    rx0, rx1, rz0, rz1 = L.CHANNEL_RAMP
    k.vbox("Water", "water", cx1 - 0.02, rx0 + (rx1 - rx0) * 0.3, -0.72, -0.7, rz0, rz1, 0.0)      # Up to where the ramp surfaces.
    for a, b, c, d in ((cx0 - 0.3, cx0, cz0, cz1), (cx1, cx1 + 0.3, cz0, rz0), (cx1 + 0.3, rx1, rz0 - 0.3, rz0)):   # Coping stones.
        k.vbox("ChannelLip", "bed", a, b, -0.1, 0.06, c, d, 0.02)
    fz0, fz1 = L.FOOTBRIDGE_Z
    k.block("PlatFootbridge", "plat_side", cx0 - 0.1, cx1 + 0.1, -0.3, 0.12, fz0, fz1, bevel=0.03)
    mapscene.grate(k, "BridgeGrate", cx0 + 0.2, cx1 - 0.2, fz0 + 0.15, fz1 - 0.15, 0.13, along="x")
    for z in (fz0 + 0.1, fz1 - 0.1):
        mapscene.hazard_stripes(k, "BridgeEdge", cx0 - 0.1, cx1 + 0.1, z - 0.1, z + 0.1, 0.12, along="x", width=0.5)
    # The water's way (plausibility review 2026-12-25): the return pipes from the pump room fill a weir box on T2, which
    # spills over T2's edge into the channel; the channel runs back through the tunnel to the pumps' sump.
    wx0, wx1, wz0, wz1 = L.WEIR
    lip = cz0 + 0.45                                # The fall drops clear of the tunnel's frame.
    k.col_box("PlatWeir", wx0, wx1, L.T2 - 0.1, L.T2 + 0.45, wz0, wz1)
    k.vbox("Spout", "bed", wx0, wx1, L.T2 - 0.1, L.T2 + 0.34, wz0, wz1, 0.02)
    for a, b, c, d, y in ((wx0, wx1, wz0, wz0 + 0.1, 0.45), (wx0, wx0 + 0.1, wz0, wz1, 0.45), (wx1 - 0.1, wx1, wz0, wz1, 0.45),
                          (wx0, cx0 + 0.4, wz1 - 0.1, wz1, 0.45), (cx1 - 0.4, wx1, wz1 - 0.1, wz1, 0.45)):
        k.vbox("Spout", "bed", a, b, L.T2 + 0.3, L.T2 + y, c, d, 0.02)
    k.vbox("Waterfall", "water", wx0 + 0.1, wx1 - 0.1, L.T2 + 0.36, L.T2 + 0.4, wz0 + 0.1, wz1 - 0.1, 0.0)
    k.vbox("Waterfall", "water", cx0 + 0.4, cx1 - 0.4, L.T2 + 0.03, L.T2 + 0.4, wz1 - 0.1, wz1 + 0.03, 0.0)
    k.vbox("Waterfall", "water", cx0 + 0.4, cx1 - 0.4, L.T2, L.T2 + 0.03, wz1, lip + 0.15, 0.0)
    k.vbox("Waterfall", "water", cx0 + 0.4, cx1 - 0.4, -0.7, L.T2, lip, lip + 0.15, 0.0)
    for a in (cx0 + 0.28, cx1 - 0.4):
        k.vbox("ChannelLip", "bed", a, a + 0.12, L.T2 - 0.05, L.T2 + 0.06, wz1, lip - 0.03, 0.01)
    for i in range(2):                              # Up the riser beside the tunnel mouth, under the deck, up into the box.
        x = -1.55 - 0.5 * i
        k.pipe("PumpPortalPipe", "copper", [(x, -0.3, 12.18), (x, L.T2 - 0.4, 12.18), (x, L.T2 - 0.4, 11.6)], 0.16, flange_mat="flange")
        x, z = wx0 + 0.32 + 0.42 * i, (wz0 + wz1) / 2
        k.cyl("PumpPortalPipe", "copper", (x, L.T2 + 0.2, z), (x, L.T2 + 0.6, z), 0.13, sides=12)
        k.cyl("PumpPortalPipe", "flange", (x, L.T2 + 0.54, z), (x, L.T2 + 0.61, z), 0.17, sides=12)
        k.cyl("Waterfall", "water", (x, L.T2 + 0.4, z), (x, L.T2 + 0.66, z), 0.16, sides=8)
    # Riser faces: panels with hazard chevrons and light strips (concept).
    for x0, x1, z0, z1, top in L.TERRACES[1:]:
        lo = L.T1 if z1 == 12.0 else L.T2
        if top == L.T2 and z0 == -20.0:
            continue
        for x in range(int(x0) + 1, int(x1) - 1, 6):
            if (z1 == 12.0 and x + 0.2 < L.TUNNEL[1] and x + 5.6 > L.TUNNEL[0]) or (z1 == -20.0 and x + 5.6 > 10.0):
                continue                                # Tunnel mouth / east control room front.
            k.vbox("RiserPanel", "wall_panel", x + 0.2, x + 5.6, lo + 0.4, top - 0.5, z1, z1 + 0.08, 0.03)
            k.vbox("RiserPanel", "hazard", x + 3.6, x + 5.2, lo + 0.7, lo + 1.1, z1 + 0.07, z1 + 0.1, 0.0)
        k.vbox("RiserCap", "bed", x0, x1, top - 0.3, top + 0.02, z1 - 0.1, z1 + 0.15, 0.03)
    # Round 2c: the tunnel mouth in the T2 riser reads as the pump-room entrance (frame, sign band). The west jamb slopes
    # back into the riser and the east one reaches the stair beside it, so nobody running along the riser stops dead.
    tx0, tx1 = L.TUNNEL[0], L.TUNNEL[1]
    stair = min(s[0] for s in L.STAIRS if s[4] == L.T1 and s[0] > tx1) - 0.4
    for pts in (((tx0 - 0.1, 12.0), (tx0 - 0.1, 12.4), (tx0 - 0.6, 12.4), (tx0 - 1.0, 12.0)),
                ((tx1 + 0.1, 12.0), (tx1 + 0.1, 12.4), (stair, 12.4), (stair, 12.0))):
        k.solid("PumpPortal", "wall_frame", [(x, y, z) for x, z in pts for y in (L.PUMP_Y, L.T2)], "PillarPumpPortal")
    k.vbox_c("PumpPortal", "wall_frame", ((tx0 + tx1) / 2, L.T2 - 0.25, 12.2), (tx1 - tx0 + 1.2, 0.5, 0.4), 0.06)
    k.vbox("PumpPortalSign", "hazard", tx0 - 0.4, tx1 + 0.4, L.T2 - 0.95, L.T2 - 0.6, 12.4, 12.43, 0.0)
    # T3's east face toward the bay.
    k.vbox("RiserCap", "bed", 9.85, 10.15, L.T3 - 0.3, L.T3 + 0.02, -20.0, -6.0, 0.03)


def stairs(k):
    for i, (x0, x1, z0, z1, a, b, dirn) in enumerate(L.STAIRS):
        k.stairs(f"Stair{i}", "stair", x0, x1, z0, z1, a, b, dirn, edge_mat="guide")
        # Keep stringers inside the tread footprint; an overhang creates a shoulder-height wedge beside the stair.
        low, high = (a, b) if dirn in ("south", "east") else (b, a)          # Heights at the z0 / x0 end and the other.
        ends = [((x, low + 0.45, z0), (x, high + 0.45, z1)) for x in (x0 + 0.2, x1 - 0.2)] if dirn in ("north", "south") \
            else [((x0, low + 0.45, z), (x1, high + 0.45, z)) for z in (z0 + 0.2, z1 - 0.2)]
        for p, q in ends:
            k.ramp("Parapet", "bed", p, q, 0.4, thick=1.2, skin=0.015)


def terrace_edges(k):
    """Terrace edges: open all along so players can drop a level anywhere (owner 2026-12-25), with a light strip.
    The strips stop at the stair tops, the channel and the S2 opening."""
    tops = {}
    for x0, x1, z0, z1, a, b, dirn in L.STAIRS:
        tops.setdefault(b, []).append((x0 - 0.4, x1 + 0.4))

    def edge(xa, xb, z, y, opens):
        cur = xa
        for lo, hi in sorted(opens):
            if lo > cur + 0.5:
                mapscene.edge_line(k, cur, lo, z, z, y)
            cur = max(cur, hi)
        if xb > cur + 0.5:
            mapscene.edge_line(k, cur, xb, z, z, y)

    cx0, cx1 = L.CHANNEL[0], L.CHANNEL[1]
    edge(-H, H, 12.15, L.T2, tops[L.T2] + [(cx0 - 1.6, cx1 + 1.6)])
    edge(-H, 10.0, -6.15, L.T3, tops[L.T3])
    edge(-H, H, -19.85, L.T4, tops[L.T4] + [L.S2_OPENING_X])
    mapscene.edge_line(k, 9.85, 9.85, -19.9, -15.4, L.T3)
    mapscene.edge_line(k, 9.85, 9.85, -10.6, -6.2, L.T3)
    # S2: a grated strip marks the drop into the bay (its frame went when all edges were opened).
    a, b = L.S2_OPENING_X
    mapscene.grate(k, "S2Grate", a, b, -21.0, -20.0, L.T4 + 0.01, along="x")
    k.vbox("Guide", "guide", a, b, L.T4 - 0.1, L.T4 + 0.01, -20.1, -19.98, 0)


# ---------------------------------------------------------------- Beds and plants

def plant(k, x, y, z, s=1.0):
    """One leafy vegetable: a few faceted leaf lumps, sometimes with magenta stems."""
    n = RND.randint(3, 5)
    for i in range(n):
        a = RND.uniform(0, 2 * math.pi)
        r = RND.uniform(0.05, 0.25) * s
        m = RND.choice(("leaf", "leaf", "leaf_dark", "leaf_light"))
        k.rock("Plant", m, (x + math.cos(a) * r, y + RND.uniform(0.15, 0.32) * s, z + math.sin(a) * r),
               RND.uniform(0.22, 0.34) * s, seed=RND.randint(0, 99999), collide=False, squash=(1.2, 0.55, 0.9),
               subdiv=1, jag=0.4)
    if RND.random() < 0.3:
        k.vbox_c("Plant", "stem", (x, y + 0.12, z), (0.05, 0.24 * s, 0.05), 0.0, yaw_deg=RND.uniform(0, 90))


def beds(k):
    for x0, x1, z0, z1, top in L.BEDS:
        k.block("Cover", "bed", x0, x1, top, top + L.BED_H, z0, z1, bevel=0.1)
        k.vbox("Soil", "soil", x0 + 0.2, x1 - 0.2, top + L.BED_H - 0.1, top + L.BED_H + 0.02, z0 + 0.2, z1 - 0.2, 0.0)
        mapscene.hazard_stripes(k, "BedStripe", x0 + 0.5, x0 + 2.3, z1 - 0.01, z1 + 0.01, top + 0.25, along="x",
                                width=0.45)
        for zf in (z0 - 0.01, z1 + 0.01):
            k.vbox("BedRim", "plat_side", x0, x1, top, top + 0.18, min(zf, zf + 0.04), max(zf, zf + 0.04), 0.0)
        crop(k, x0, x1, z0, z1, top)


def crop(k, x0, x1, z0, z1, top):
    """Round 2c (Codex review): four growth stages read the terrace from its silhouette. T1 seedling trays,
    T2 leafy heads (the original plants), T3 upright grain stalks, T4 mature bushes with pods. All stay
    within 0.8 m above the 1.2 m bed so the visual edge matches the collision box (no fake cover)."""
    y = top + L.BED_H
    zs = (z0 + 0.65, (z0 + z1) / 2, z1 - 0.65)
    if top == L.T1:                                  # Seedling trays: low rows of small sprouts.
        xs = x0 + 0.4
        while xs < x1 - 0.3:
            k.vbox("Seedling", "bed", xs - 0.3, xs + 0.3, y, y + 0.06, z0 + 0.3, z1 - 0.3, 0.01)
            for zz in (z0 + 0.5, z0 + 0.95, (z0 + z1) / 2, z1 - 0.95, z1 - 0.5):
                k.rock("Seedling", RND.choice(("leaf_light", "leaf")), (xs + RND.uniform(-0.1, 0.1), y + 0.12, zz), 0.1,
                       seed=RND.randint(0, 99999), collide=False, squash=(1.3, 0.6, 1.3), subdiv=1, jag=0.3)
            xs += 0.7
    elif top == L.T3:                                # Grain stalks: thin stems, two blades, a seed head.
        xs = x0 + 0.4
        while xs < x1 - 0.3:
            for zz in zs:
                px, pz = xs + RND.uniform(-0.12, 0.12), zz + RND.uniform(-0.12, 0.12)
                hh = RND.uniform(0.55, 0.75)
                k.cyl("Stalk", "stalk", (px, y, pz), (px, y + hh, pz), 0.025, sides=5, caps=False)
                yaw = RND.uniform(0, 180)
                for sg in (-1, 1):
                    k.vbox_c("Stalk", "leaf", (px, y + hh * 0.45, pz), (0.03, 0.04, 0.42), 0.0, yaw_deg=yaw,
                             pitch_deg=sg * 35.0)
                k.rock("StalkHead", "fruit", (px, y + hh + 0.06, pz), 0.07, seed=RND.randint(0, 99999), collide=False,
                       squash=(0.7, 1.6, 0.7), subdiv=1, jag=0.2)
            xs += 0.5
    elif top == L.T4:                                # Mature bushes with pale pods.
        xs = x0 + 0.7
        while xs < x1 - 0.5:
            for zz in (z0 + 0.8, z1 - 0.8):
                px, pz = xs + RND.uniform(-0.1, 0.1), zz + RND.uniform(-0.1, 0.1)
                plant(k, px, y, pz, RND.uniform(1.35, 1.6))
                for _ in range(3):
                    k.rock("Pod", "fruit", (px + RND.uniform(-0.3, 0.3), y + RND.uniform(0.3, 0.55), pz + RND.uniform(-0.3, 0.3)),
                           0.08, seed=RND.randint(0, 99999), collide=False, squash=(0.8, 1.3, 0.8), subdiv=1, jag=0.15)
            xs += 1.0
    else:                                            # T2 (and the T2 east bay): leafy heads.
        xs = x0 + 0.6
        while xs < x1 - 0.4:
            for zz in zs:
                plant(k, xs + RND.uniform(-0.15, 0.15), y, zz + RND.uniform(-0.1, 0.1), RND.uniform(0.85, 1.3))
            xs += 0.75


def vines(k):
    """Hanging vines (no collision) along the west wall top, riser caps and the north wall."""
    def strand(x, y, z, length):
        n = int(length / 0.28)
        for i in range(n):
            k.rock("Vine", RND.choice(("leaf", "leaf_dark")), (x + RND.uniform(-0.12, 0.12), y - i * 0.28,
                                                                z + RND.uniform(-0.12, 0.12)),
                   RND.uniform(0.13, 0.22), seed=RND.randint(0, 99999), collide=False, squash=(1.0, 0.8, 0.5), subdiv=1)
    for z in range(-26, 27, 3):
        if RND.random() < 0.6:
            at, length = z + RND.uniform(-1, 1), RND.uniform(2.0, 5.5)
            strand(-H + 0.35, L.WEST_WALL_H - 0.6, at, min(length, 3.0) if 6.0 < at < 15.0 else length)   # Above the sign.
    for x0, x1, z0, z1, top in L.TERRACES[1:]:
        if top == L.T2 and z0 == -20.0:
            continue
        x = x0 + 1.0
        while x < x1 - 1.0:
            if RND.random() < 0.35:
                strand(x, top - 0.1, z1 + 0.2, RND.uniform(0.8, 2.2))
            x += RND.uniform(1.5, 3.5)
    for x in range(-26, 27, 4):
        if RND.random() < 0.5:
            strand(x + RND.uniform(-1, 1), 17.0, -H + 0.35, RND.uniform(2.0, 4.0))


# ---------------------------------------------------------------- Walls, window, roof, lamps

def rib_base(z):
    return floor_at(H - 0.5, z)


def walls(k):
    T = 1.0
    door_wall(k, "WallW", "z", -H - T, -H, -H - T, H + T, [(z, 3.0, y) for z, y in L.WEST_DOORS], -H + 0.05)
    k.block("WallS", "wall_frame", -H, H + T, -1.5, L.ROOF_Y + 1, H, H + T)
    door_wall(k, "WallN", "x", -H - T, -H, -H, H + T, [(x, 3.0, L.T4) for x in L.NORTH_DOORS_X], -H + 0.05)
    k.col_box("Clip", -H, H, L.ROOF_Y, L.ROOF_Y + 1, -H, H)
    # West wall: panels, pilasters, copper mains (concept left).
    for z in range(-28, 28, 7):
        k.vbox("WallPilaster", "rib", -H, -H + 0.35, -1.5, L.WEST_WALL_H + 2, z - 0.5, z + 0.5, 0.06)
        if any(z < dz < z + 7 for dz, _ in L.WEST_DOORS):
            continue
        k.vbox("WallPanel", "wall_panel", -H, -H + 0.1, floor_at(-H + 1, z + 3.5) + 0.5, L.WEST_WALL_H - 0.5,
               z + 0.9, z + 6.1, 0.03)
    for z in (21.0, -2.0):
        k.pipe("Pipe", "copper", [(-H + 0.9, -0.5 + floor_at(-27, z), z), (-H + 0.9, 13.0, z), (-H + 0.9, 14.2, z + 1.2),
                                  (-H + 0.9, 14.2, z + 6.0), (-H - 0.1, 14.2, z + 6.0)], 0.6, flange_mat="flange")
        k.pipe("Pipe", "copper", [(-H + 2.0, -0.5 + floor_at(-27, z), z + 1.6), (-H + 2.0, 12.0, z + 1.6),
                                  (-H + 0.6, 12.0, z + 1.6)], 0.35, flange_mat="flange")
        k.col_box("PillarMains", -H, -H + 2.35, floor_at(-27, z), 12.0, z - 0.6, z + 1.95)
    # Follows the west and north walls (it used to cut diagonally across the corner and stop in mid-air).
    k.pipe("Pipe", "copper", [(-H - 0.1, 6.0, -16.0), (-H + 0.6, 6.0, -16.0), (-H + 0.6, 6.0, -H + 0.6),
                              (2.0, 6.0, -H + 0.6), (2.0, 6.0, -H - 0.1)], 0.25)
    # North wall: framed window onto a lit scaffold bay (concept far wall), panels.
    k.vbox("NorthFrame", "rib", -8.0, 8.0, L.T4 + 0.5, L.T4 + 0.9, -H, -H + 0.34, 0.06)
    k.vbox("NorthFrame", "rib", -8.0, 8.0, L.T4 + 6.5, L.T4 + 7.0, -H, -H + 0.34, 0.06)
    for x in (-8.0, -2.7, 2.7, 8.0):
        k.vbox("NorthFrame", "rib", x - 0.3, x + 0.3, L.T4 + 0.5, L.T4 + 7.0, -H, -H + 0.34, 0.05)
    k.vbox("NorthGlass", "glass", -8.0, 8.0, L.T4 + 0.9, L.T4 + 6.5, -H + 0.1, -H + 0.15, 0.0)
    # Curved east window: ribs across the hall (quarter ellipse from the east floor up to the roof).
    rib_z = [-24.5, -17.5, -10.5, -3.5, 3.5, 10.5, 17.5, 24.5]
    for z in rib_z:
        base = rib_base(z)
        k.arch("Rib", "rib", "x", z, -8.0, 72.0 + 1.2, L.ROOF_Y - base + 0.6, base, 1.0, 1.0, segs=20, t0=0.0,
               t1=math.pi / 2)
        k.vbox("Rib", "rib", -H, -8.0, L.ROOF_Y - 0.4, L.ROOF_Y + 0.6, z - 0.5, z + 0.5, 0.05)
    tg = 1.05
    # Glass panels meet between ribs, except that a seam moves onto any z where the floor along the window
    # changes height: each panel's foot follows the floor at its rib, so a panel spanning a terrace step
    # either cut into the higher terrace (a wedge that trapped bots on T4, round 3) or left a gap above the
    # lower one's sill (an opening out of the map above T1).
    steps = sorted({z for x0, x1, z0, z1, top in L.TERRACES if x1 == H for z in (z0, z1)} - {-H, H})
    steps = [z for z in steps if abs(floor_at(H - 0.5, z - 0.5) - floor_at(H - 0.5, z + 0.5)) > 0.1]
    edges = [-H] + [(rib_z[i] + rib_z[i + 1]) / 2 for i in range(len(rib_z) - 1)] + [H]
    for st in steps:
        i = min(range(1, len(edges) - 1), key=lambda i: abs(edges[i] - st))
        edges[i] = st
    for i, z in enumerate(rib_z):
        za, zb = edges[i], edges[i + 1]
        base = rib_base(z)
        zc, w = (za + zb) / 2, zb - za
        k.arch("Window", "glass", "x", zc, -8.0, 72.0, L.ROOF_Y - base, base, 0.04, w, segs=10, t0=0.0, t1=tg)
        k.arch("Roof", "roof", "x", zc, -8.0, 72.0 + 0.5, L.ROOF_Y - base + 0.3, base, 0.3, w + 0.02, segs=10, t0=tg,
               t1=math.pi / 2)
        for t in (0.35, 0.7):                        # Horizontal glazing bars.
            x = -8.0 + 36.0 * math.cos(t)
            y = base + (L.ROOF_Y - base) * math.sin(t)
            k.vbox_c("WindowBar", "rib", (x, y, zc), (0.3, 0.3, w), 0.03)
        # Collision: convex slabs along the curve (glass) up to the roof clip.
        n = 6
        for j in range(n):
            ta, tb = (math.pi / 2) * j / n, (math.pi / 2) * (j + 1) / n
            pts = []
            for t in (ta, tb):
                for k2 in (0.0, -0.5):
                    x = -8.0 + (36.0 - k2) * math.cos(t)
                    y = base + (L.ROOF_Y - base - k2) * math.sin(t)
                    for zz in (za, zb):
                        pts.append(to_bl(x, y, zz))
            k.hulls.append((k._unique("Glass" if j < 4 else "Clip"), pts))
    # At a terrace step the panel on the higher floor stands outside the lower one, leaving a crescent gap
    # between the two curves that opened onto the back of the lower panel (a bot walked through it from T4
    # and fell out of the map, round 3). A glass end plate fills it, set on the lower side so it is hidden
    # behind the lower panel and flush with the higher one.
    for st in steps:
        lo, hi = sorted((floor_at(H - 0.5, st - 0.5), floor_at(H - 0.5, st + 0.5)))
        side = 1.0 if floor_at(H - 0.5, st + 0.5) < floor_at(H - 0.5, st - 0.5) else -1.0
        zz = (st, st + side * 0.1)
        n = 12
        for j in range(n):
            ta, tb = (math.pi / 2) * j / n, (math.pi / 2) * (j + 1) / n
            pts = []
            for t in (ta, tb):
                for base in (lo, hi):
                    x = -8.0 + 36.0 * math.cos(t)
                    y = base + (L.ROOF_Y - base) * math.sin(t)
                    for z in zz:
                        pts.append(to_bl(x, y, z))
            bm = bmesh.new()
            for v in pts:
                bm.verts.new(v)
            res = bmesh.ops.convex_hull(bm, input=bm.verts)
            loose = {v for v in res["geom_interior"] + res["geom_unused"] if isinstance(v, bmesh.types.BMVert)}
            bmesh.ops.delete(bm, geom=list(loose), context="VERTS")
            k._append("Window", "glass", bm)
            k.hulls.append((k._unique("Clip"), pts))
    # Laps over the curved part: edge to edge, the sun shone through the seam onto the west wall.
    k.vbox("Roof", "roof", -H, -7.0, L.ROOF_Y + 0.3, L.ROOF_Y + 0.6, -H, H, 0)
    # Sill along the window foot (per terrace) with a faint grow-light strip.
    for x0, x1, z0, z1, top in L.TERRACES:
        if x1 == H:
            k.vbox("Sill", "bed", H - 0.6, H, top, top + 0.8, z0, z1, 0.04)
            k.col_box("WallSill", H - 0.6, H, top, top + 0.8, z0, z1)
            k.vbox("SillLamp", "grow", H - 0.62, H - 0.58, top + 0.5, top + 0.6, z0 + 0.2, z1 - 0.2, 0.0)


def door_wall(k, name, along, a0, a1, b0, b1, doors, face):
    """Hall wall slab (thickness a0..a1 across, b0..b1 along `along`) with door holes [(center, width,
    floor)] 3.6 m high; frames on the hall face."""
    y0, y1 = -1.5, L.ROOF_Y + 1
    def box(c0, c1, ya, yb, group="Wall", mat="wall_frame", col=True, a=(a0, a1)):
        if c1 - c0 < 0.01 or yb - ya < 0.01:
            return
        if along == "z":
            k.block(group, mat, a[0], a[1], ya, yb, c0, c1, bevel=0.0, collide=False)
            if col:
                k.col_box(name, a[0], a[1], ya, yb, c0, c1)
        else:
            k.block(group, mat, c0, c1, ya, yb, a[0], a[1], bevel=0.0, collide=False)
            if col:
                k.col_box(name, c0, c1, ya, yb, a[0], a[1])
    cur = b0
    for c, w, fy in sorted(doors):
        box(cur, c - w / 2, y0, y1)
        box(c - w / 2, c + w / 2, y0, fy)
        box(c - w / 2, c + w / 2, fy + 3.6, y1)
        fa = (face, face + 0.12) if face > a1 - 0.5 else (face - 0.12, face)
        for e0, e1 in ((c - w / 2 - 0.25, c - w / 2), (c + w / 2, c + w / 2 + 0.25)):
            box(e0, e1, fy, fy + 3.85, "DoorFrame", "rib", False, fa)
        box(c - w / 2 - 0.25, c + w / 2 + 0.25, fy + 3.6, fy + 3.85, "DoorFrame", "rib", False, fa)
        box(c - w / 2 + 0.2, c + w / 2 - 0.2, fy + 3.95, fy + 4.07, "DoorFrame", "grow", False, fa)
        cur = c + w / 2
    box(cur, b1, y0, y1)


# ---------------------------------------------------------------- Round-2 interiors

def interiors(k):
    cx0, cx1 = L.WEST_CORR_X
    # West service corridor: flat segments and north-climbing stairs; ceilings 4 m above the highest floor.
    for i, (z0, z1, ya, yb) in enumerate(L.WEST_SEGS):
        top = max(ya, yb)
        k.block("FloorCorr", "wall_panel", cx0, cx1, -1.5, min(ya, yb) if ya != yb else ya, z0, z1, bevel=0.0)
        if ya != yb:
            k.stairs(f"CorrStair{i}", "stair", cx0, cx1, z0, z1, yb, ya, "north", edge_mat="guide")
        h = 4.5 if i == len(L.WEST_SEGS) - 1 else top + 4.0 - min(ya, yb)
        walls = "w" + ("s" if i == 0 else "")
        mapscene.room(k, f"Corr{i}", cx0, cx1, z0, z1, min(ya, yb), h, walls=walls, light=500.0,
                      light_color=(0.92, 1.0, 0.9))
        if i > 0:                                        # Header where the ceiling steps at z1.
            prev = L.WEST_SEGS[i - 1]
            pt = max(prev[2], prev[3]) + 4.0
            if abs(pt - (top + 4.0)) > 0.01:
                lo_, hi_ = sorted((pt, top + 4.0))
                # 0.9 m deep: mapscene.room ceilings overhang their room by 0.4 m, and a thinner header left the
                # lower ceiling's top as a 0.2 m ledge in the taller segment, where hopping bots landed and
                # stayed (round-3 map_stats).
                k.block("RoomWall", "room_wall", cx0, cx1, lo_, hi_ + 0.4, z1 - 0.45, z1 + 0.45, bevel=0.0)
        if ya == yb:
            k.plates("CorrDeck", "deck", cx0, cx1, z0, z1, ya + 0.02)
    # Seedling room behind the north wall (window onto the hall), at T4.
    x0, x1, z0, z1 = L.NORTH_ROOM
    k.block("FloorNorth", "wall_panel", x0, x1, -1.5, L.T4, z0, z1, bevel=0.0)
    k.plates("NorthDeck", "deck", x0, x1, z0, z1, L.T4 + 0.02)
    mapscene.room(k, "North", x0, x1, z0, z1, L.T4, 4.5, walls="nwe", light=1600.0, light_color=(0.9, 1.0, 0.88))
    for x in L.RACKS_X:                                # Seedling racks against the wall (cover, 2.4 m): three planted shelves.
        y = L.T4
        k.col_box("CoverRack", x - 2.0, x + 2.0, y, y + 2.4, z0, z0 + 1.2)
        k.vbox("Rack", "tube_housing", x - 2.0, x + 2.0, y, y + 2.4, z0, z0 + 0.2, 0.0)
        k.vbox("Rack", "tube_housing", x - 2.0, x + 2.0, y, y + 0.2, z0 + 0.2, z0 + 1.15, 0.02)
        k.vbox("Rack", "tube_housing", x - 2.0, x + 2.0, y + 2.3, y + 2.4, z0 + 0.2, z0 + 1.2, 0.02)
        for a in (x - 2.0, x + 1.9):
            k.vbox("Rack", "tube_housing", a, a + 0.1, y, y + 2.4, z0, z0 + 1.2, 0.02)
        for s in (0.2, 0.9, 1.6):
            k.vbox("Rack", "bed", x - 1.9, x + 1.9, y + s, y + s + 0.16, z0 + 0.2, z0 + 1.2, 0.02)
            k.vbox("Rack", "tube", x - 1.7, x + 1.7, y + s + 0.66, y + s + 0.7, z0 + 1.05, z0 + 1.12, 0.0)
            for i in range(8):
                k.rock("Seedling", RND.choice(("leaf_light", "leaf")), (x - 1.65 + i * 0.47, y + s + 0.3, z0 + 0.85 + RND.uniform(-0.06, 0.06)),
                       RND.uniform(0.24, 0.3), seed=RND.randint(0, 99999), collide=False, squash=(1.1, 0.8, 1.0), subdiv=1, jag=0.35)
    # Pump room under T3, its tunnel to the channel and the hatch stair to the east bay.
    px0, px1, pz0, pz1 = L.PUMP_ROOM
    tx0, tx1, tz0, tz1 = L.TUNNEL
    bx0, bx1, bz0, bz1 = L.BAY_STAIR
    mapscene.room(k, "Pump", px0, px1, pz0, pz1, L.PUMP_Y, L.PUMP_H, walls="nsew", ceil=False, light=1500.0,
                  light_color=(0.85, 1.0, 0.9), doors={"s": [((tx0 + tx1) / 2, tx1 - tx0)], "e": [((bz0 + bz1) / 2, bz1 - bz0)]})
    sx0, sx1, sz0, sz1 = L.SUMP
    for a, b, c, d in ((px0, sx0, pz0, pz1), (sx1, px1, pz0, pz1), (sx0, sx1, pz0, sz0)):
        k.plates("PumpDeck", "deck", a, b, c, d, L.PUMP_Y + 0.02)
    # Sump: water under a grating, level with the floor. Dark cover strips lead from it to the pumps.
    k.vbox("BridgeGrate", "grate", sx0, sx1, L.PUMP_Y - 0.05, L.PUMP_Y + 0.004, sz0, sz1, 0.0)
    k.vbox("TunnelWater", "water", sx0, sx1, L.PUMP_Y, L.PUMP_Y + 0.012, sz0, sz1, 0.0)
    mapscene.grate(k, "BridgeGrate", sx0, sx1, sz0, sz1, L.PUMP_Y + 0.045, along="x")
    for a, b, c, d in ((L.PUMPS[2][0] + 1.0, sx0, sz0 + 0.1, sz0 + 0.8), (1.65, 2.35, L.PUMPS[1][1], sz0),
                       (L.PUMPS[0][0] + 1.0, L.PUMPS[1][0] - 1.0, L.PUMPS[1][1] - 0.35, L.PUMPS[1][1] + 0.35)):
        k.vbox("Pump", "tube_housing", a, b, L.PUMP_Y, L.PUMP_Y + 0.035, c, d, 0.01)
    main_y, main_z = L.PUMP_Y + 4.5, pz0 + 0.55
    for x, z in L.PUMPS:                               # Pump housings (cover, 2.6 m), each with a delivery pipe to the main.
        k.cyl("Pump", "tube_housing", (x, L.PUMP_Y, z), (x, L.PUMP_Y + 2.6, z), 1.3, sides=16)
        k.col_box_c("CoverPump", (x, L.PUMP_Y + 1.3, z), (2.3, 2.6, 2.3))
        k.pipe("PumpPipe", "copper", [(x, L.PUMP_Y + 2.5, z), (x, main_y, z), (x, main_y, main_z)], 0.3, flange_mat="flange")
        k.vbox_c("Pump", "grow", (x, L.PUMP_Y + 1.8, z + 1.31), (0.8, 0.12, 0.04), 0.0)
    # Main along the north wall, back along the west and south walls and down into the wall beside the tunnel; the
    # pipes come out of the riser at the tunnel's other end (inside the tunnel there is no headroom for them).
    k.pipe("PumpPipe", "copper", [(px1 + 0.1, main_y, main_z), (px0 + 0.35, main_y, main_z), (px0 + 0.35, main_y, pz1 - 0.2),
                                  (tx0 - 0.8, main_y, pz1 - 0.2)], 0.3, flange_mat="flange")
    for x in (tx0 - 0.8, tx0 - 1.4):
        k.pipe("PumpPipe", "copper", [(x, main_y, pz1 - 0.2), (x, L.PUMP_Y + 0.9, pz1 - 0.2), (x, L.PUMP_Y + 0.9, pz1 + 0.2)], 0.18,
               flange_mat="flange")
    mapscene.room(k, "Tunnel", tx0, tx1, tz0, tz1, L.PUMP_Y, L.TUNNEL_H, walls="ew", ceil=False, light=500.0,
                  light_color=(0.8, 1.0, 0.95))
    k.vbox("TunnelWater", "water", tx0 + 0.6, tx1 - 0.6, L.PUMP_Y, L.PUMP_Y + 0.05, pz1, tz1, 0.0)
    for a in (tx0 + 0.48, tx1 - 0.6):                  # Low curbs make it a gutter.
        k.vbox("ChannelLip", "bed", a, a + 0.12, L.PUMP_Y - 0.05, L.PUMP_Y + 0.08, pz1, tz1, 0.01)
    k.stairs("BayStair", "stair", bx0, bx1, bz0, bz1, L.PUMP_Y, L.T2, "east", edge_mat="guide")
    for z in (bz0 - 0.06, bz1 + 0.06):                 # Open hatch: drop in from either side.
        mapscene.edge_line(k, bx0, bx1, z, z, L.T2)
    # Control room under the T4 east end, two doors onto the bay.
    ex0, ex1, ez0, ez1 = L.EAST_ROOM
    mapscene.room(k, "Control", ex0, ex1, ez0, ez1, L.T2, L.EAST_ROOM_H, walls="nsew", ceil=False, light=1200.0,
                  doors={"s": [(x, 3.0) for x in L.EAST_DOORS_X]})
    # Desk with a sloped panel toward the operator on its south side, who looks at the screens on the north wall.
    dx0, dx1, dz0, dz1 = L.CONSOLE
    k.col_box("CoverConsole", dx0, dx1, L.T2, L.T2 + 1.2, dz0, dz1)
    k.solid("Console", "tube_housing", [(x, L.T2 + y, z) for x in (dx0, dx1)
                                        for y, z in ((0.0, dz0), (0.0, dz1), (1.2, dz0), (1.2, dz0 + 0.45), (0.95, dz1))])
    slope = lambda t: (L.T2 + 1.2 - 0.25 * t + 0.012, dz0 + 0.45 + (dz1 - dz0 - 0.45) * t)      # Down the panel, t = 0..1.
    for i in range(4):
        a = dx0 + 0.25 + i * 0.92
        for t0, t1, w in ((0.15, 0.4, 0.75), (0.6, 0.68, 0.5)):
            (ya, za), (yb, zb) = slope(t0), slope(t1)
            k.solid("Console", "screen", [(x, y + dy, z) for x in (a, a + w) for y, z in ((ya, za), (yb, zb)) for dy in (0.0, -0.02)])
    a = 13.95                                          # One board between two wall trims: the terraces' growth, water and light.
    k.vbox("Console", "tube_housing", a, a + 2.9, L.T2 + 1.4, L.T2 + 2.8, ez0, ez0 + 0.12, 0.03)
    for i, bars in enumerate(((0.3, 0.55, 0.8, 1.05), (0.9, 0.65, 0.8, 0.5), (0.5, 1.0, 0.35, 0.7))):
        for j, hgt in enumerate(bars):
            x = a + 0.17 + i * 0.95 + j * 0.2
            k.vbox("Console", "screen", x, x + 0.13, L.T2 + 1.55, L.T2 + 1.55 + hgt, ez0 + 0.12, ez0 + 0.13, 0.0)
    # Pergolas (half-covered): posts collide, beams collide, slats and vines are visual.
    for (x0, x1, z0, z1, y), posts in zip(L.PERGOLAS, L.PERGOLA_POSTS):
        hgt = y + L.PERGOLA_H
        xs = (x0 + 0.3, x1 - 0.3)
        for x, z in posts:
            k.vbox_c("Pergola", "rib", (x, y + L.PERGOLA_H / 2, z), (0.3, L.PERGOLA_H, 0.3), 0.04)
            k.col_box_c("PillarPergola", (x, y + L.PERGOLA_H / 2, z), (0.3, L.PERGOLA_H, 0.3))
        for x in xs:                                   # Beams run into a wall beside them.
            k.block("PlatPergolaBeam", "rib", x - 0.15, x + 0.15, hgt - 0.3, hgt, z0 + 0.15, z1 if z1 == H else z1 - 0.15, bevel=0.03)
        for z in (z0 + 0.3, z1 - 0.3):
            k.block("PlatPergolaBeam", "rib", x0 if x0 == -H else x0 + 0.15, x1 - 0.15, hgt - 0.3, hgt, z - 0.15, z + 0.15, bevel=0.03)
        z = z0 + 0.8
        while z < z1 - 0.5:
            k.vbox("PergolaSlat", "bed", x0 + 0.2, x1 - 0.2, hgt, hgt + 0.1, z - 0.1, z + 0.1, 0.0)
            z += 0.9
        for _ in range(int((x1 - x0) * (z1 - z0) / 18)):
            k.vbox_c("PergolaLeaf", "leaf", (RND.uniform(x0 + 1, x1 - 1), hgt + 0.15, RND.uniform(z0 + 1, z1 - 1)),
                     (RND.uniform(1.0, 2.5), 0.25, RND.uniform(1.0, 2.0)), 0.08)
        for x, z in posts[::2]:
            k.cyl("PergolaVine", "leaf", (x + 0.2, y, z), (x + 0.2, hgt, z), 0.12, sides=6)
    # Wall planters under grow strips along the service corridor, so it reads as part of the farm (at most 0.25 m deep).
    for y, zs in ((L.T1, (20.5, 23.5, 26.5)), (L.T2, (-0.5, 2.5, 5.5, 8.5)), (L.T3, (-12.5, -9.5)), (L.T4, (-27.5, -21.5))):
        for z in zs:
            k.vbox("Rack", "bed", cx0, cx0 + 0.24, y + 0.95, y + 1.15, z - 1.0, z + 1.0, 0.02)
            k.vbox("Rack", "tube_housing", cx0, cx0 + 0.05, y + 1.15, y + 1.85, z - 1.0, z + 1.0, 0.0)
            k.vbox("Rack", "grow", cx0 + 0.05, cx0 + 0.12, y + 1.78, y + 1.83, z - 0.9, z + 0.9, 0.0)
            for i in range(7):
                k.rock("Seedling", RND.choice(("leaf_light", "leaf")), (cx0 + 0.13, y + 1.25, z - 0.84 + i * 0.28), RND.uniform(0.12, 0.16),
                       seed=RND.randint(0, 99999), collide=False, squash=(0.7, 1.1, 1.0), subdiv=1, jag=0.35)


def lamps(k):
    """Linear white grow lamps on rods from the ribs, in rows over the beds (concept)."""
    rib_z = [-24.5, -17.5, -10.5, -3.5, 3.5, 10.5, 17.5, 24.5]
    for z in rib_z:
        base = rib_base(z)
        for x in (-16.0, 8.0):
            t = math.acos(max(-1.0, min(1.0, (x + 8.0) / 36.0))) if x > -8 else math.pi / 2
            ceiling = base + (L.ROOF_Y - base) * math.sin(t) - 1.0 if x > -8 else L.ROOF_Y - 0.4
            y = floor_at(x, z) + 4.6
            if ceiling - y < 0.5:
                continue
            for dx in (-2.2, 2.2):
                k.cyl("LampRod", "tube_housing", (x + dx, y + 0.2, z), (x + dx, ceiling, z), 0.03, sides=6)
            k.vbox_c("Lamp", "tube_housing", (x, y + 0.12, z), (6.2, 0.16, 0.42), 0.03)
            k.vbox_c("Lamp", "tube", (x, y, z), (6.0, 0.07, 0.3), 0.0)


def build(k):
    materials(k)
    terraces(k)
    stairs(k)
    terrace_edges(k)
    beds(k)
    vines(k)
    walls(k)
    interiors(k)
    lamps(k)


def scene(k):
    k.text("05 H2", (-H + 0.12, 9.4, 10.5), 90.0, 1.2, "sign_paint")
    k.text("HYDROPONICS", (-H + 0.12, 8.6, 10.5), 90.0, 0.48, "sign_paint")
    mapscene.sun(k, (-0.75, -0.42, 0.35), energy=4.0, color=(1.0, 0.9, 0.85))
    white = (1.0, 0.98, 0.94)
    rib_z = [-24.5, -17.5, -10.5, -3.5, 3.5, 10.5, 17.5, 24.5]
    for z in rib_z[::2]:
        for x in (-20.0, 4.0):
            mapscene.light(k, "Grow", "AREA", (x, floor_at(x, z) + 4.4, z), 260.0, white, 6.0).rotation_euler = (0, 0, 0)
    for p in ((-16, 6, 22), (14, 6, 20), (-12, 9, 2), (16, 9, -2), (-10, 12, -14), (18, 10, -14), (0, 14, -24)):
        mapscene.light(k, "Fill", "POINT", p, 900.0, (1.0, 0.9, 0.92), 2.0)
    # Round 2c: the planet is the main backdrop only in dock, radiator and the tower top; here a distant one.
    mapscene.planet(k, (1500, 350, -300), 300.0, tilt_deg=-22.0)
    mapscene.space_world()


VIEWS = {
    # Concept 05: from the low end (T1, west) up the terraces; stairs left, window right.
    "concept": ((-17.0, 1.7, 26.5), (3.0, 6.5, -6.0), 15.0),
    "t4": ((-24.0, 10.7, -24.0), (12.0, 2.0, 10.0), 16.0),
    "bay": ((24.0, 4.7, -8.0), (2.0, 7.0, -22.0), 16.0),
    "channel": ((9.0, 1.7, 26.0), (0.0, 1.0, 10.0), 16.0),
    "corridor": ((-31.5, 1.7, 26.0), (-31.5, 4.0, 8.0), 13.0),
    "pump": ((7.5, 0.7, -7.5), (-6.0, 1.0, -17.0), 13.0),
    "tunnel": ((2.0, 0.7, 10.5), (2.0, 0.6, -10.0), 15.0),
    "seedling": ((12.5, 10.7, -30.0), (-20.0, 10.0, -33.0), 14.0),
    # Round 2c: the four crop stages up the terraces, the pump-room entrance behind the waterfall.
    "crops": ((-6.0, 5.2, 27.0), (-12.0, 5.0, -18.0), 16.0),
    "pumpdoor": ((2.0, 1.7, 22.0), (2.0, 1.2, 12.0), 15.0),
    # The water's way back: weir box on T2, sump and pumps, and the ramp out of the channel.
    "weir": ((-2.5, 4.7, 7.6), (3.5, 3.0, 12.0), 14.0),
    "sump": ((-8.5, 0.7, -17.5), (3.0, -0.6, -7.5), 13.0),
    "ramp": ((-1.5, 1.7, 22.5), (6.0, -0.4, 27.2), 14.0),
    "control": ((19.0, 4.7, -21.2), (13.5, 3.9, -26.5), 13.0),
    # Round 3: east window seams moved onto the terrace steps (T4 / bay at z -20, T2 / T1 at z 12).
    "seamT4": ((19.0, 10.7, -25.0), (27.5, 9.5, -18.0), 15.0),
    "seamT1": ((21.0, 1.7, 19.0), (27.5, 2.0, 11.0), 15.0),
    # Round 3: west corridor header where the ceiling steps up (z -2).
    "corrHeader": ((-31.5, 4.8, 3.0), (-31.5, 6.5, -6.0), 14.0),
}

mapscene.run("hydro2", L, build, VIEWS, scene, cutaway=("Rib", "Roof", "Window", "WindowBar", "LampRod", "Lamp", "Vine",
                                                        "Ceil", "PergolaSlat", "PergolaLeaf", "PlatPergolaBeam"),
             plan=(0.0, -3.0, 72.0))
