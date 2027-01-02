"""Mine Shaft (mineshaft2). Look and routes: docs/MAP_PLAN.md.
Layout numbers: tools/layouts/mineshaft2.py. Run headless:

    blender -b -P tools/blender/maps/build_mineshaft2.py -- [--render <dir>] [--views concept,...|all]
        [--samples N] [--res WxH] [--glb <file.glb>] [--save <file.blend>]

Around the main space (docs/MAP_PLAN.md): lower ring, maintenance
tunnel and stairwell, Ring 3 canopy, carts.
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
import mineshaft2 as L  # noqa: E402

N = L.SIDES
CART_R = 24.2                # Ring 3 carts and their track: 24.5 left only 2.3 m behind them.
ORE_GATE = 112.5             # Closed freight gate in the facade where the cart track leaves the ring (degrees).


def materials(k):
    """Concept 02: pale concrete-steel rings, basalt, amber sodium light, yellow-black drill stripes."""
    k.mat("floor", "#3C3A37", metallic=0.3, roughness=0.7)
    k.mat("plat", "#8A8780", metallic=0.15, roughness=0.7)          # Pale ring decks (concept).
    k.mat("plat_side", "#5E5B56", metallic=0.25, roughness=0.7)
    k.mat("riser", "#55524D", metallic=0.3, roughness=0.65)
    k.mat("wall_frame", "#737069", metallic=0.3, roughness=0.65)
    k.mat("wall_panel", "#4E4B47", metallic=0.25, roughness=0.7)
    k.mat("stair", "#B8AE9C", metallic=0.05, roughness=0.75)
    k.mat("drill", "#6E675C", metallic=0.45, roughness=0.55)
    k.mat("drill_dark", "#3E3A35", metallic=0.5, roughness=0.5)
    k.mat("yoke", "#7E786D", metallic=0.35, roughness=0.6)
    k.mat("sodium", "#FFB45A", emission=1.5)                        # Amber sodium (theme #A8783A as light).
    k.mat("rust_red", "#7D4A33", metallic=0.35, roughness=0.6)     # Ore carts.
    k.mat("recess", "#2A2724", metallic=0.2, roughness=0.8)
    k.mat("ore_vein", "#5C7470", metallic=0.35, roughness=0.45)     # Round 2c ore seam: muted green-gray, no glow.
    mapscene.room_mats(k, wall="#5A5650", trim="#3C3935", ceil="#46433E")


# ---------------------------------------------------------------- Rings and sump

def open_arcs(a_open, a0=0.0, a1=360.0):
    """Complement of open intervals [(lo, hi)] within [a0, a1] -> closed arcs [(lo, hi)]."""
    iv = sorted((lo % 360, hi % 360 if hi % 360 > lo % 360 else hi % 360 + 360) for lo, hi in a_open)
    out, cur = [], a0
    for lo, hi in iv:
        if lo > cur:
            out.append((cur, lo))
        cur = max(cur, hi)
    if cur < a1:
        out.append((cur, a1))
    return out


def half_deg(width, r):
    return math.degrees(math.asin(width / 2 / r))


def ring_edges(k, r, y, opens):
    """Light strip along a ring's inner edge, except where stairs arrive or other strips already lie. It stands proud
    of the riser edge, which has fewer sides and would cover it between the corners."""
    for lo, hi in open_arcs(opens):
        if hi - lo > 1:
            mapscene.edge_ring(k, r - 0.05, y + 0.01, lo, hi, sides=N * 4)


def bore_hatch(k):
    """Round 3 (owner review): the drill used to point at a plain floor. Under it is now a closed bore hatch:
    two leaves split east-west, wide enough for the screw, set in a steel collar, with the leaves' hinge
    housings on the north and south edges and a little drill spoil around the rim. Flush with the floor
    (all visual, the sump floor is the collision); nothing rises more than 0.2 m. Its parts join the drill's
    existing meshes (Yoke, Housing, Ram, SumpRock) so the hatch adds no draw calls."""
    y, r = L.SUMP_Y, L.BORE_R
    # Collar: dark steel ring with a hazard band, bolts and two amber warning lamps set flush.
    k.ring("Yoke", "drill_dark", 0, 0, y, y + 0.05, r, r + 0.7, sides=N, bevel=0.02)
    k.ring("Yoke", "hazard", 0, 0, y + 0.05, y + 0.06, r + 0.25, r + 0.5, sides=N, bevel=0.0)
    for i in range(24):
        a = math.radians(i * 15.0 + 7.5)
        k.vbox_c("Ram", "flange", (math.cos(a) * (r + 0.12), y + 0.07, math.sin(a) * (r + 0.12)),
                 (0.12, 0.04, 0.12), 0.0, yaw_deg=i * 15.0)
    for a in (0.0, 180.0):
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        k.vbox_c("Yoke", "sodium", (ca * (r + 0.6), y + 0.065, sa * (r + 0.6)), (0.15, 0.02, 0.9), 0.0, yaw_deg=a)
    # Two leaves (north and south halves), a dark seam between them, and chevrons along both seam edges.
    for a0, a1 in ((0.0, 180.0), (180.0, 360.0)):
        k.ring("Housing", "drill", 0, 0, y, y + 0.03, 0.08, r, sides=N, a0=a0, a1=a1, bevel=0.0)
    k.vbox_c("Yoke", "drill_dark", (0.0, y + 0.035, 0.0), (2 * r, 0.01, 0.16), 0.0)
    for s in (-1, 1):
        n = 14                                       # Hazard blocks on a dark leaf (no extra material).
        for i in range(0, n, 2):
            x = -r + 0.4 + (2 * r - 0.8) * (i + 0.5) / n
            k.vbox_c("Yoke", "hazard", (x, y + 0.036, s * 0.35), ((2 * r - 0.8) / n, 0.012, 0.5), 0.0)
        # Leaf ribs: each leaf is a thick plate, so its top shows stiffener ribs parallel to the seam.
        for dz in (1.6, 2.8):
            half = math.sqrt(max(0.0, r * r - dz * dz)) - 0.25
            k.vbox_c("Yoke", "drill_dark", (0.0, y + 0.05, s * dz), (2 * half, 0.04, 0.22), 0.01)
        # Hinge housings on the collar where each leaf swings up (north and south).
        k.vbox_c("Yoke", "drill_dark", (0.0, y + 0.1, s * (r + 0.35)), (3.2, 0.2, 0.6), 0.04)
        for x in (-1.2, 1.2):
            k.cyl("Ram", "flange", (x - 0.25, y + 0.1, s * (r + 0.35)), (x + 0.25, y + 0.1, s * (r + 0.35)),
                  0.11, sides=12)
    # Drill spoil: small chips heaped against the collar on the east and west (clear of the pad, stairs, items).
    import random
    rnd = random.Random(47)
    for a in (-25.0, -8.0, 12.0, 168.0, 186.0, 204.0, 220.0):
        for j in range(3):
            aa = math.radians(a + rnd.uniform(-5.0, 5.0))
            rr = r + 0.85 + rnd.uniform(0.0, 0.6)
            k.rock("SumpRock", "rock_lit", (math.cos(aa) * rr, y + 0.05, math.sin(aa) * rr), rnd.uniform(0.18, 0.3),
                   seed=int(a * 7) + j, collide=False, subdiv=1, squash=(1.0, 0.45, 1.0), jag=0.3)


def rings(k):
    # The pad on the sump floor is drawn by maps/jump_pad.gd.
    k.prism("Sump", "floor", 0, 0, L.SUMP_Y - 1.0, L.SUMP_Y - 0.06, L.R_SUMP + 0.3, sides=N, bevel=0.0)
    k.ring_deck("SumpDeck", "floor", 0, 0, L.SUMP_Y - 0.06, L.SUMP_Y, 0.02, L.R_SUMP + 0.3, sides=N)
    k.col_prism("FloorSump", 0, 0, L.SUMP_Y - 1.0, L.SUMP_Y, L.R_SUMP + 0.3, sides=N)
    bore_hatch(k)

    # Three rings: solid from the sump floor up, so each ring's inner face is the riser below it.
    # Round 2: the ring blocks are split around the lower ring corridor and its tunnels.
    lr0, lr1 = L.LOW_RING[0] - 0.4, L.LOW_RING[1] + 0.4
    w1 = [(a - half_deg(4.0, L.RING1[0]), a + half_deg(4.0, L.RING1[0])) for a in L.SUMP_TUNNELS]
    w2 = [(a - half_deg(4.0, L.RING2[0]), a + half_deg(4.0, L.RING2[0])) for a in L.SUMP_TUNNELS]
    # ring_room cuts the low-ring door with degrees(width / r) at r = 20, not asin. asin at
    # r = 21 is a smaller angle, so the Ring 3 slab crossed that jamb by ~0.1 m (SNAG).
    door_half = math.degrees(4.0 / L.LOW_RING[1]) / 2.0
    w3 = [(L.OUT_TUNNEL - door_half, L.OUT_TUNNEL + door_half)]
    wo = [(L.OUT_TUNNEL - door_half, L.OUT_TUNNEL + door_half)]
    lo_y = L.SUMP_Y - 0.4
    pieces = {   # name: [(r0, r1, windows, roof_y)]: full height outside the windows; floor + roof inside.
        "Ring1": [(L.RING1[0], L.RING1[1] + 0.6, w1, -0.5)],
        "Ring2": [(L.RING2[0], lr0, w2, 0.0), (lr0, lr1, [(0.0, 360.0)], 0.0), (lr1, L.RING2[1] + 0.6, wo, -0.5)],
        "Ring3": [(L.RING3[0], L.RING3[1] + 0.6, w3, -0.5)],
    }
    for name, (r0, r1), y in (("Ring1", L.RING1, L.G), ("Ring2", L.RING2, L.M), ("Ring3", L.RING3, L.U)):
        for pr0, pr1, wins, roof in pieces[name]:
            for lo, hi in open_arcs(wins) if wins != [(0.0, 360.0)] else []:
                k.ring(name, "plat_side", 0, 0, lo_y, y - 0.1, pr0, pr1, sides=N * 2, a0=lo, a1=hi, bevel=0.0)
                k.ring_collision("Floor" + name, 0, 0, lo_y, y, pr0, pr1, sides=N * 2, a0=lo, a1=hi, exact_ends=True)
            for lo, hi in wins:
                k.ring(name, "floor", 0, 0, lo_y, L.SUMP_Y, pr0, pr1, sides=N * 4, a0=lo, a1=hi, bevel=0)
                k.ring_collision("FloorUnder" + name, 0, 0, lo_y, L.SUMP_Y, pr0, pr1, sides=N * 4, a0=lo, a1=hi,
                                 exact_ends=True)
                k.ring(name, "plat_side", 0, 0, roof, y - 0.1, pr0, pr1, sides=N * 4, a0=lo, a1=hi, bevel=0)
                k.ring_ceiling("plat_side", 0, 0, roof, pr0, pr1, N * 4, lo, hi)
                k.ring_collision("Floor" + name, 0, 0, roof, y, pr0, pr1, sides=N * 4, a0=lo, a1=hi, exact_ends=True)
        # Round 2c: Ring 1 is an open grating (dark pan), Rings 2 and 3 stay pale decks (see ring_identity).
        if name == "Ring1":
            k.ring(name + "Deck", "grate", 0, 0, y - 0.1, y, r0 + 0.04, r1 + 0.6, sides=N, bevel=0.02)
        else:
            k.ring_deck(name + "Deck", "plat", 0, 0, y - 0.1, y, r0 + 0.04, r1 + 0.6, sides=N)
        k.ring(name + "Edge", "riser", 0, 0, y - 0.02, y + 0.01, r0, r0 + 0.35, sides=N, bevel=0.0)
        # Riser face: pilasters every 15 degrees, lamp boxes and recessed doors in between.
        lo = {"Ring1": L.SUMP_Y, "Ring2": L.G, "Ring3": L.M}[name]
        h = y - lo
        for i in range(24):
            a = i * 15.0 + 7.5
            if name == "Ring1" and min(abs((a - t + 180) % 360 - 180) for t in L.SUMP_TUNNELS) < 13:
                continue                                 # Tunnel mouths.
            ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
            k.vbox_c("RiserPilaster", "wall_frame", (ca * (r0 - 0.12), lo + h / 2, sa * (r0 - 0.12)),
                     (0.3, h, 0.8), 0.05, yaw_deg=a)
            if i % 2 == 0:
                b = a + 7.5
                cb, sb = math.cos(math.radians(b)), math.sin(math.radians(b))
                k.vbox_c("RiserLamp", "sodium", (cb * (r0 - 0.05), y - 0.8, sb * (r0 - 0.05)), (0.08, 0.18, 0.9),
                         0.0, yaw_deg=b)
            elif name != "Ring1":
                b = a + 7.5                         # Recessed maintenance door (concept riser doors).
                cb, sb = math.cos(math.radians(b)), math.sin(math.radians(b))
                k.vbox_c("RiserDoor", "recess", (cb * (r0 - 0.02), lo + 1.15, sb * (r0 - 0.02)), (0.06, 2.3, 1.5), 0.0,
                         yaw_deg=b)
                k.vbox_c("RiserDoor", "wall_frame", (cb * (r0 - 0.1), lo + 2.4, sb * (r0 - 0.1)), (0.2, 0.2, 1.9),
                         0.03, yaw_deg=b)
                k.vbox_c("RiserDoor", "sodium", (cb * (r0 - 0.06), lo + 2.0, sb * (r0 - 0.06)), (0.05, 0.08, 0.5),
                         0.0, yaw_deg=b)
    # Open inner edges; strips skip the places where stairs arrive, at S1 and at the pad landing.
    ring_edges(k, L.RING1[0] + 0.02, L.G, [(a0, a1) for _, _, a0, a1 in L.STAIRS_SUMP])
    ring_edges(k, L.RING2[0] + 0.02, L.M,
              [(min(a0, a1), max(a0, a1)) for _, _, a0, a1 in L.STAIRS_R1] + [(82.0, 98.0)])
    ring_edges(k, L.RING3[0] + 0.02, L.U,
              [(min(a0, a1), max(a0, a1)) for _, _, a0, a1 in L.STAIRS_R2] + [(L.PIPE_STEP[2], L.PIPE_STEP[3]),
                                                                            (-5.0, 5.0)])
    for a0, a1 in ((82.0, 98.0), (L.PIPE_STEP[2], L.PIPE_STEP[3])):       # Wider strips at S1 and the pad landing.
        for r, y in ((L.RING2[0], L.M), (L.RING3[0], L.U)):
            k.ring("Guide", "guide", 0, 0, y - 0.05, y + 0.022, r - 0.03, r + 0.14, sides=N * 4, a0=a0, a1=a1, bevel=0)


def ring_identity(k):
    """Read the ring from what is underfoot
    and at its edge. Ring 1 = open grating (concentric bars over the dark pan), Ring 2 = solid deck with a
    closed kick-plate parapet under the rail, Ring 3 = cart track in the deck and an overhead transport beam
    hung from the canopy. Only the beam has collision (rocket jumps), above Ring 3 headroom."""
    y = L.G
    r0, r1 = L.RING1
    r = r0 + 0.35
    while r < r1 - 0.05:
        k.ring("Ring1Grate", "grate_frame", 0, 0, y, y + 0.015, r - 0.03, r + 0.03, sides=N, bevel=0)
        r += 0.32
    for i in range(48):
        a = i * 7.5
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        k.vbox_c("Ring1Grate", "grate_frame", (ca * (r0 + r1) / 2, y + 0.01, sa * (r0 + r1) / 2), (r1 - r0, 0.03, 0.1), 0.0,
                 yaw_deg=a)
    # Ring 2: kick plates under the rail (same openings as RailRing2).
    opens = [(min(a0, a1), max(a0, a1)) for _, _, a0, a1 in L.STAIRS_R1] + [(82.0, 98.0)]
    for lo, hi in open_arcs(opens):
        if hi - lo > 2:
            k.ring("Ring2Parapet", "wall_frame", 0, 0, L.M, L.M + 0.55, L.RING2[0] + 0.05, L.RING2[0] + 0.22, sides=N * 2,
                   a0=lo, a1=hi, bevel=0.02)
    # Ring 3: cart track (two rails and sleepers) under the carts.
    rt = CART_R
    for rr in (rt - 0.6, rt + 0.6):
        k.ring("Ring3Track", "flange", 0, 0, L.U, L.U + 0.06, rr - 0.04, rr + 0.04, sides=N * 2, bevel=0)
    for i in range(120):
        a = i * 3.0
        if any(lo < a < hi for lo, hi in ((L.CANOPY_CUTS[0][0], L.CANOPY_CUTS[0][1]), (354.0, 360.0), (0.0, 6.0))):
            continue
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        k.vbox_c("Ring3Track", "drill_dark", (ca * rt, L.U + 0.01, sa * rt), (1.7, 0.02, 0.22), 0.0, yaw_deg=a)
    track_branch(k)
    # Overhead transport beam at r 23.5 hung from the canopy (cut like the canopy).
    rb, yb = 23.5, L.CANOPY[2]
    for lo, hi in open_arcs(L.CANOPY_CUTS):
        # Collision boxes of a ring stick past the flat faces. The skin covers that lip.
        k.ring("Ring3Beam", "drill_dark", 0, 0, yb, yb + 0.56, rb - 0.42, rb + 0.42, sides=N * 2, a0=lo, a1=hi,
               bevel=0.0)
        k.ring("Ring3Beam", "hazard", 0, 0, yb - 0.02, yb, rb - 0.25, rb + 0.25, sides=N * 2, a0=lo, a1=hi, bevel=0)
        k.ring_collision("WallBeam", 0, 0, yb, yb + 0.5, rb - 0.25, rb + 0.25, sides=N * 2, a0=lo, a1=hi,
                         exact_ends=True)
    for i in range(24):
        a = i * 15.0
        if any(lo - 2 < a % 360 < hi + 2 or lo - 2 < a % 360 - 360 < hi + 2 for lo, hi in L.CANOPY_CUTS):
            continue
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        k.ramp("Ring3BeamHanger", "wall_frame", (ca * rb, yb + 0.4, sa * rb), (ca * (L.CANOPY[0] + 0.3), yb + 0.45, sa * (L.CANOPY[0] + 0.3)),
               0.25, thick=0.25, collide=False)


def track_branch(k):
    """The way out of the ring for the carts: a turnout from the ring track through the ore gate."""
    g = math.radians(ORE_GATE)
    t0 = -4.8                                          # Tangential distance from the gate where the branch starts.
    u0 = math.sqrt(CART_R ** 2 - t0 ** 2)
    p0, p1, p2 = (u0, t0), (u0 + t0 * t0 / u0, 0.0), (L.R_WALL - 0.02, 0.0)      # Radial, tangential.

    def at(t, off=0.0):
        """Point of the branch (x, z), off metres to its side, and its heading in degrees."""
        u, v = (sum(w * p[i] for w, p in zip(((1 - t) ** 2, 2 * t * (1 - t), t * t), (p0, p1, p2))) for i in (0, 1))
        du, dv = (2 * (1 - t) * (p1[i] - p0[i]) + 2 * t * (p2[i] - p1[i]) for i in (0, 1))
        n = math.hypot(du, dv)
        u, v = u - dv / n * off, v + du / n * off
        return (math.cos(g) * u - math.sin(g) * v, math.sin(g) * u + math.cos(g) * v,
                ORE_GATE + math.degrees(math.atan2(dv, du)))
    n = 16
    for off in (-0.6, 0.6):
        for i in range(n):
            pts = [(x, y, z) for t in (i / n, (i + 1) / n) for d in (-0.04, 0.04)
                   for x, z, _ in [at(t, off + d)] for y in (L.U, L.U + 0.06)]
            k.solid("Ring3Track", "flange", pts)
    for t in (0.5, 0.6, 0.7, 0.8, 0.9):                # Clear of the sleepers of the ring.
        x, z, yaw = at(t)
        k.vbox_c("Ring3Track", "drill_dark", (x, L.U + 0.012, z), (0.22, 0.024, 1.7), 0.0, yaw_deg=yaw)


def ore_gate(k):
    """Two closed leaves with ribs and a striped sill, in the portal frame of the facade. Within 0.2 m of the wall: visual only."""
    ca, sa = math.cos(math.radians(ORE_GATE)), math.sin(math.radians(ORE_GATE))

    def box(mat, out, y, along, size, bevel=0.02):
        r = L.R_WALL - out
        k.vbox_c("WallDoor", mat, (ca * r - sa * along, L.U + y, sa * r + ca * along), size, bevel, yaw_deg=ORE_GATE)
    for s in (-1, 1):
        box("wall_frame", 0.06, 1.62, s * 0.64, (0.1, 3.1, 1.24))
        for y in (0.75, 1.6, 2.45):
            box("drill_dark", 0.12, y, s * 0.64, (0.06, 0.16, 1.2))
        for along in (0.09, 1.19):
            box("drill_dark", 0.12, 1.62, s * along, (0.06, 3.06, 0.12))
    for i in range(10):
        box("hazard" if i % 2 else "hazard_dark", 0.125, 0.25, -1.125 + i * 0.25, (0.07, 0.26, 0.25), 0.0)


def headframe(k):
    """Two vertical headframe towers on the west rim mark the shaft mouth. Visual only, outside the playable shell."""
    R = L.R_WALL
    for a in (165.0, 195.0):
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        tx, tz = -sa, ca
        base = (ca * (R + 2.5), sa * (R + 2.5))
        for t in (-1.2, 1.2):
            for d in (0.0, 2.2):
                x, z = base[0] + tx * t + ca * d, base[1] + tz * t + sa * d
                k.vbox_c("Headframe", "wall_frame", (x, (L.WALL_TOP + 32.0) / 2, z), (0.45, 32.0 - L.WALL_TOP, 0.45), 0.05)
        for yy in range(int(L.WALL_TOP) + 2, 32, 3):
            k.vbox_c("Headframe", "drill_dark", (base[0] + ca * 1.1, yy, base[1] + sa * 1.1), (2.6, 0.25, 2.9), 0.03,
                     yaw_deg=a)
        k.vbox_c("Headframe", "hazard", (base[0] + ca * 1.1, 31.0, base[1] + sa * 1.1), (2.8, 1.2, 3.1), 0.06, yaw_deg=a)
    # Sheave wheel beam spanning the two towers.
    p0 = (math.cos(math.radians(165.0)) * (R + 3.6), 30.2, math.sin(math.radians(165.0)) * (R + 3.6))
    p1 = (math.cos(math.radians(195.0)) * (R + 3.6), 30.2, math.sin(math.radians(195.0)) * (R + 3.6))
    k.pipe("Headframe", "drill_dark", [p0, p1], 0.35)
    mid = ((p0[0] + p1[0]) / 2, 30.2, (p0[2] + p1[2]) / 2)
    k.cyl("HeadframeSheave", "yoke", (mid[0], mid[1], mid[2] - 0.2), (mid[0], mid[1], mid[2] + 0.2), 2.0, sides=24)
    # Round 3 (owner review): the sheave used to turn nothing. The rope drops from its inner side to a hoist
    # cage hanging above the clip, and its outer side runs down to a winder house on the rock behind.
    xi, xo = mid[0] + 2.0, mid[0] - 2.0
    k.cyl("Headframe", "drill_dark", (xi, 30.2, mid[2]), (xi, 27.3, mid[2]), 0.06, sides=6)
    k.vbox_c("Headframe", "drill_dark", (xi, 26.1, mid[2]), (1.6, 2.4, 1.8), 0.04)                  # Cage.
    k.vbox_c("Headframe", "hazard", (xi, 27.2, mid[2]), (1.7, 0.2, 1.9), 0.02)
    k.vbox_c("Headframe", "wall_frame", (xi, 24.85, mid[2]), (1.7, 0.1, 1.9), 0.02)
    wx = mid[0] - 15.0
    k.cyl("Headframe", "drill_dark", (xo, 30.2, mid[2]), (wx + 2.0, 24.6, mid[2]), 0.06, sides=6)
    k.vbox_c("Headframe", "wall_frame", (wx, 22.5, mid[2]), (6.0, 5.0, 8.0), 0.12)            # Winder house.
    k.vbox_c("Headframe", "drill_dark", (wx, 25.2, mid[2]), (6.6, 0.6, 8.6), 0.08)
    k.vbox_c("Yoke", "sodium", (wx + 3.02, 23.0, mid[2]), (0.04, 0.4, 3.0), 0.0)


def stairs(k):
    for i, (r0, r1, a0, a1) in enumerate(L.STAIRS_SUMP):
        # Square segment ends stuck out of the visual and read as a seam from the sump.
        k.arc_stairs(f"SumpStair{i}", "stair", 0, 0, r0, r1, a0, a1, L.SUMP_Y, L.G, edge_mat="guide",
                     exact_ends=True)
    for i, (r0, r1, a0, a1) in enumerate(L.STAIRS_R1):
        k.arc_stairs(f"Ring1Stair{i}", "stair", 0, 0, r0, r1, a0, a1, L.G, L.M, edge_mat="guide")
    for i, (r0, r1, a0, a1) in enumerate(L.STAIRS_R2):
        k.arc_stairs(f"Ring2Stair{i}", "stair", 0, 0, r0, r1, a0, a1, L.M, L.U, edge_mat="guide")
    # S1 pipe step: a heavy copper main along the Ring 3 riser, flat collision on top.
    r0, r1, a0, a1, top = L.PIPE_STEP
    pts = [(x, top - 0.6, z) for x, z in k.arc(0, 0, (r0 + r1) / 2 + 0.15, a0 + 2, a1 - 2, 6)]   # Within its collision.
    rin = L.RING3[0] + 0.1                          # Both ends turn into the Ring 3 riser (no open stubs).
    ends = [(math.cos(math.radians(a)) * rin, top - 0.6, math.sin(math.radians(a)) * rin) for a in (a0 + 2, a1 - 2)]
    pts = [ends[0]] + pts + [ends[1]]
    k.pipe("PipeStep", "copper", pts, 0.62, flange_mat="flange", flange_every=2.5)
    k.ring_collision("PlatPipeStep", 0, 0, L.M, top, r0, r1, sides=N, a0=a0, a1=a1)
    for a in (a0 + 5, (a0 + a1) / 2, a1 - 5):       # Saddle brackets.
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        k.vbox_c("PipeStep", "flange", (ca * 20.6, L.M + 0.45, sa * 20.6), (0.6, 0.9, 0.35), 0.05, yaw_deg=a)


# ---------------------------------------------------------------- Outer wall, rock, annex

def cliff(k, R):
    """East rock face above 10.6 m: one faceted sheet with ledges, a broken rim and the ore seam in the same surface.
    It stays within 0.35 m of the wall collision until the lid, where nobody gets any more."""
    import random
    rnd = random.Random(23)
    cols, y0, lid = 72, 10.6, L.CLIP_Y
    heights = [y0, 11.6, 12.8, 14.0, 15.2, 16.4, 17.6, 18.8, 20.0, 21.2, 22.4, 23.6, 25.0]
    waves = [(rnd.uniform(0.05, 0.16), rnd.uniform(0.3, 0.9), rnd.uniform(0.0, 6.3)) for _ in range(5)]
    grid, seam, step = [], [], 0.0
    for i in range(cols + 1):
        end = i in (0, cols)
        a = -90.0 + 180.0 * (i + (0.0 if end else rnd.uniform(-0.3, 0.3))) / cols
        if i % 5 == 0:
            step = rnd.uniform(-0.8, 0.8)                # The rim breaks off in blocks, not in a saw-tooth.
        rim = 25.6 + 1.1 * math.sin(a * 0.11 + 1.0) + step + rnd.uniform(-0.2, 0.2)
        col, ore = [], []
        for j, h in enumerate(heights):
            y = h if j == 0 else h + rnd.uniform(-0.35, 0.35) if h < lid else rim
            bulge = sum(math.sin(a * f + y * g + p) for f, g, p in waves) / len(waves)
            d = 0.12 + 0.35 * bulge + rnd.uniform(-0.16, 0.16)           # Toward the shaft.
            d = max(-0.1, min(0.35, d)) * min(1.0, j / 2.0)
            if h > lid:
                d = rnd.uniform(-0.9, 0.5)
            col.append((a, R - d, y))
            ore.append(abs(y - (13.0 + (a + 90.0) / 180.0 * 8.5 + 0.7 * math.sin(a * 0.19))))
        # Behind the rim: a top 2-3 m deep, then straight down, so that the sheet is a solid rock for the sun.
        col += [(a, R + 1.4, rim + rnd.uniform(0.0, 0.3)), (a, R + 3.0, rim - 0.8), (a, R + 3.0, y0)]
        grid.append(col)
        seam.append(ore)
    parts = {"rock": bmesh.new(), "ore_vein": bmesh.new()}

    def face(mat, points):
        bm = parts[mat]
        bm.faces.new([bm.verts.new(to_bl(math.cos(math.radians(a)) * r, y, math.sin(math.radians(a)) * r))
                      for a, r, y in points])
    rows = len(grid[0])
    for i in range(cols):
        for j in range(rows):
            n = (j + 1) % rows
            quad = [(i, j), (i + 1, j), (i + 1, n), (i, n)]              # Faces the shaft.
            if (i + j) % 2:
                quad = quad[1:] + quad[:1]
            for tri in ((quad[0], quad[1], quad[2]), (quad[0], quad[2], quad[3])):
                width = 0.95 + 0.3 * math.sin(i * 0.45)             # Thick and thin stretches.
                in_seam = all(q < len(heights) for _, q in tri) and sum(seam[p][q] for p, q in tri) / 3 < width
                face("ore_vein" if in_seam else "rock", [grid[p][q] for p, q in tri])
    face("rock", grid[0])
    face("rock", grid[-1][::-1])
    for mat, group in (("rock", "WallE"), ("ore_vein", "OreVein")):
        k._append(group, mat, parts[mat])


def outer_wall(k):
    R = L.R_WALL
    an = math.degrees(math.asin(L.ANNEX[3] / R))     # Half-angle of the annex opening.
    lo_open = [(180 - an, 180 + an)]
    # Collision: full shell up to the lid, except the annex opening below its ceiling.
    hd = half_deg(2.6, R)
    doors = [(a - hd, a + hd) for a in L.MAINT_DOORS]
    for lo, hi in open_arcs(lo_open + doors):
        k.ring_collision("WallShell", 0, 0, L.U, 14.0, R, R + 1.0, sides=N * 2, a0=lo, a1=hi, exact_ends=True)
    for lo, hi in doors:
        k.ring_collision("WallShell", 0, 0, L.U + 3.5, 14.0, R, R + 1.0, sides=N * 8, a0=lo, a1=hi,
                         exact_ends=True)
        k.ring("WallW", "wall_panel", 0, 0, L.U + 3.5, L.WALL_TOP, R, R + 1.0, sides=N * 8, a0=lo, a1=hi)
    k.ring_collision("WallShell", 0, 0, 14.0, L.WALL_TOP, R, R + 1.0, sides=N)
    # Above the steel facade this is only a rocket lid. Name it Clip so the seam scan
    # treats the open sky the same way as the horizontal Clip box.
    k.ring_collision("ClipRim", 0, 0, L.WALL_TOP, L.CLIP_Y + 1, R, R + 1.0, sides=N)
    k.col_box("Clip", -40, 40, L.CLIP_Y, L.CLIP_Y + 1, -40, 40)
    # West facade (steel): panels, pilasters, bands, doors and lamps, between 90 and 270 degrees.
    for lo, hi in open_arcs(lo_open + doors, 90.0, 270.0):
        k.ring("WallW", "wall_panel", 0, 0, L.U - 0.3, L.WALL_TOP, R, R + 1.0, sides=N * 2, a0=lo, a1=hi, bevel=0.0)
    k.ring("WallW", "wall_panel", 0, 0, 14.0, L.WALL_TOP, R, R + 1.0, sides=N, a0=180 - an, a1=180 + an, bevel=0.0)
    for lo, hi in open_arcs(lo_open, 90.0, 270.0):
        k.ring("WallBand", "wall_frame", 0, 0, 10.8, 11.4, R - 0.25, R, sides=N, a0=lo, a1=hi)
    k.ring("WallBand", "wall_frame", 0, 0, L.WALL_TOP - 0.6, L.WALL_TOP, R - 0.25, R, sides=N, a0=90, a1=270)
    for i in range(13):
        a = 90.0 + i * 15.0
        if abs(a - 180) < an + 1:
            continue
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        k.vbox_c("WallPilaster", "wall_frame", (ca * (R - 0.17), (L.U + L.WALL_TOP) / 2, sa * (R - 0.17)),
                 (0.34, L.WALL_TOP - L.U, 1.4), 0.08, yaw_deg=a)
        if i % 2 == 1:
            b = a + 7.5                                 # Portal frames (concept: lit doorways in the facade).
            cb, sb = math.cos(math.radians(b)), math.sin(math.radians(b))
            if b == ORE_GATE:
                ore_gate(k)
            elif b not in L.MAINT_DOORS:               # Real doors (round 2) stay open.
                k.vbox_c("WallDoor", "recess", (cb * (R - 0.02), L.U + 1.6, sb * (R - 0.02)), (0.06, 3.2, 2.6), 0.0,
                         yaw_deg=b)
            for s in (-1, 1):
                k.vbox_c("WallDoor", "wall_frame", (cb * (R - 0.2) - sb * s * 1.5, L.U + 1.8, sb * (R - 0.2) + cb * s * 1.5),
                         (0.4, 3.6, 0.4), 0.06, yaw_deg=b)
            k.vbox_c("WallDoor", "wall_frame", (cb * (R - 0.2), L.U + 3.7, sb * (R - 0.2)), (0.4, 0.5, 3.4), 0.06,
                     yaw_deg=b)
            k.vbox_c("WallLamp", "sodium", (cb * (R - 0.08), L.U + 3.2, sb * (R - 0.08)), (0.06, 0.12, 1.6), 0.0,
                     yaw_deg=b)
    # Copper pipes climbing the facade (concept left side), with elbows into the wall.
    for a, rr in ((128.0, 0.45), (131.0, 0.45), (222.0, 0.5)):
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        r = R - 0.7
        k.pipe("WallPipe", "copper", [(ca * R, L.U + 0.8, sa * R), (ca * r, L.U + 0.8, sa * r),
                                      (ca * r, L.WALL_TOP - 0.6, sa * r), (ca * (R + 0.3), L.WALL_TOP - 0.6, sa * (R + 0.3))],
               rr, flange_mat="flange")                   # Top end turns back into the facade.
        k.col_box_c("PillarWallPipe", (ca * r, L.U + 2.5, sa * r), (2 * rr, 5.0, 2 * rr), yaw_deg=a)
    # Huge leaning buttresses at the rim (concept top-left).
    for a in (115.0, 150.0, 210.0, 245.0):
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        foot, head = (ca * (R + 4.5), 12.2, sa * (R + 4.5)), (ca * (R - 3.0), 27.0, sa * (R - 3.0))
        k.ramp("Buttress", "wall_frame", (foot[0], foot[1], foot[2]), (head[0], head[1], head[2]), 2.4, thick=2.0,
               collide=False, bevel=0.15)
    # East half: raw asteroid rock (concept right). Boulders sit outside r = 28.5 so Ring 3 stays clear.
    # Inner face sits on the wall collision. The old R+1.2 start left the collider in front of the rock.
    # The maintenance tunnel sits behind this arc, so the tall rock used to start at 10.6 m and left
    # the shell collider bare from the ring deck up to it.
    k.ring("WallE", "rock", 0, 0, L.U - 0.05, 10.65, R, R + 1.15, sides=N * 2, a0=-90, a1=-14, bevel=0)
    k.ring("WallE", "rock", 0, 0, L.U - 0.2, 10.65, R, R + 1.15, sides=N * 2, a0=-14, a1=90, bevel=0)
    cliff(k, R)
    import random
    rnd = random.Random(7)
    a = -98.0
    while a < 98.0:                                 # Boulders behind the rim; the cliff hides everything lower.
        for y in (21.5, 25.0):
            size = rnd.uniform(3.0, 4.6)
            r = R + 2.2 + size + rnd.uniform(0.0, 1.5)
            ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
            k.rock("Rock", "rock" if rnd.random() < 0.7 else "rock_lit", (ca * r, y + rnd.uniform(-1, 1), sa * r),
                   size, seed=int(a * 10 + y), collide=False, squash=(0.8, 1.3, 1.0), jag=0.34)
        a += rnd.uniform(6.0, 9.0)
    # Rock rim above the west facade.
    a = 90.0
    while a < 270.0:
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        k.rock("Rock", "rock", (ca * (R + 3.5), L.WALL_TOP + 3.5, sa * (R + 3.5)), rnd.uniform(3.0, 4.2),
               seed=int(a * 7), collide=False, squash=(1.0, 0.9, 1.0))
        a += rnd.uniform(10.0, 14.0)
    # Sump walls: rock outcrops behind the Ring 1 riser on the east (concept: rocky sump).
    for a in range(-80, 81, 20):
        if a == 0 or any(a0 - 12 < a % 360 < a1 + 12 for _, _, a0, a1 in L.STAIRS_SUMP):
            continue                                     # Tunnel mouth, and beside the sump stairs: they stuck out onto them.
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        k.rock("SumpRock", "rock_lit", (ca * 10.6, L.SUMP_Y + 1.2, sa * 10.6), 1.4, seed=a + 500, collide=True,
               squash=(0.7, 1.6, 1.2))


def annex(k):
    """West bay behind the facade: red armour floor (6 m), a stair to the 10 m back deck, and the S2
    balcony that runs out over Ring 3 and Ring 2 toward the crown."""
    x0, x1, z0, z1 = L.ANNEX
    top = 14.0
    k.block("FloorAnnex", "plat_side", x0, x1, L.SUMP_Y, L.U, z0, z1, bevel=0.0)
    k.plates("AnnexDeck", "plat", x0, -L.R_WALL + 0.5, z0, z1, L.U + 0.02, thick=0.018, bevel=0.0)
    # Cover the seam seen from the annex side of the north door, including the tunnel floor just outside.
    k.vbox("AnnexThreshold", "plat", -34.5, -27.2, L.U - 0.5, L.U, z0 - 1.2, z0 + 0.8, bevel=0.0)
    k.block("WallAnnex", "wall_frame", x0 - 1, x0, L.U - 0.3, top + 1, z0 - 1, z1 + 1)
    k.block("WallAnnex", "wall_frame", x0, -32.4, L.U - 0.3, top + 1, z0 - 1, z0)          # North wall, door to the
    # East jamb. A square end at x=-28.2 stuck 0.1 m past the tunnel wall and stopped anyone
    # running along it. The west face slopes back behind that wall (passage_check SNAG).
    yb0, yb1 = L.U - 0.3, top + 1
    k.solid("WallAnnex", "wall_frame", [(x, y, z) for y in (yb0, yb1) for x, z in (
        (-28.35, z0), (-27.6, z0), (-27.6, z0 - 1.0), (-27.5, z0 - 1.0))], "WallAnnex")
    k.block("WallAnnex", "wall_frame", -32.4, -28.2, L.U + 3.6, top + 1, z0 - 1, z0)       # maintenance tunnel.
    k.block("WallAnnex", "wall_frame", x0, x1 - 0.6, L.U - 0.3, top + 1, z1, z1 + 1)
    k.block("WallAnnexRoof", "wall_frame", x0, x1 - 0.6, top, top + 1, z0, z1, bevel=0.0)
    for z in (z0 + 0.1, z1 - 0.1):                   # Wall panels and lamps inside the bay.
        for x in (-35.5, -31.5):
            low = L.U + 3.7 if z < 0 and x > -33.0 else 7.0             # Above the door to the maintenance tunnel.
            k.vbox_c("AnnexPanel", "wall_panel", (x, (low + 13.0) / 2, z), (3.4, 13.0 - low, 0.1), 0.03)
    k.vbox("AnnexLamp", "sodium", x0 + 0.5, x1 - 1.5, top - 0.12, top - 0.04, -0.3, 0.3, 0)
    dx0, dx1 = L.ANNEX_DECK_X
    k.block("PlatAnnexDeck", "plat_side", x0, dx1, L.U, L.BALCONY_Y - 0.08, z0, z1)
    k.col_box("PlatAnnexDeckTop", x0, dx1, L.BALCONY_Y - 0.08, L.BALCONY_Y, z0, z1)
    k.plates("AnnexHiDeck", "plat", x0, dx1, z0, z1, L.BALCONY_Y)
    for za, zb in L.ANNEX_STAIR_Z:
        k.stairs_c("AnnexStair", "stair", (-L.R_WALL, (za + zb) / 2), 180.0, zb - za, -L.R_WALL - dx1,
                   L.U, L.BALCONY_Y, edge_mat="guide", ramp=True)
    # Pier under the balcony inside the bay (no 2.5 m crawl space).
    bw = L.BALCONY_W / 2
    k.block("WallAnnexPier", "plat_side", dx1, -L.R_WALL - 0.4, L.U, L.BALCONY_Y - 0.4, -bw, bw)
    mapscene.edge_line(k, dx1 - 0.06, dx1 - 0.06, z0, -bw, L.BALCONY_Y)
    mapscene.edge_line(k, dx1 - 0.06, dx1 - 0.06, bw, z1 - 3.5, L.BALCONY_Y)
    # Balcony: thin deck with a truss underside, open edges with light strips.
    xe = -L.BALCONY_END_R
    k.block("PlatBalcony", "plat", dx1, xe, L.BALCONY_Y - 0.35, L.BALCONY_Y, -bw, bw, bevel=0.04)
    k.plates("BalconyDeck", "plat", -L.R_WALL, xe, -bw, bw, L.BALCONY_Y + 0.02)
    for s in (-1, 1):
        k.vbox("BalconyTruss", "drill_dark", dx1, xe, L.BALCONY_Y - 1.1, L.BALCONY_Y - 0.35, s * bw - 0.15 * s - 0.15,
               s * bw - 0.15 * s + 0.15, 0.04)
        mapscene.edge_line(k, -L.R_WALL, xe, s * (bw - 0.06), s * (bw - 0.06), L.BALCONY_Y + 0.02)
    x = -L.R_WALL
    while x < xe - 0.5:
        for s in (-1, 1):
            k.vbox_c("BalconyTruss", "drill_dark", (x + 0.9, L.BALCONY_Y - 0.72, s * (bw - 0.15)), (2.2, 0.12, 0.12),
                     0.0, pitch_deg=0)
        x += 2.0
    k.vbox("Guide", "guide", xe - 0.14, xe, L.BALCONY_Y - 0.1, L.BALCONY_Y + 0.03, -bw, bw, 0)


# ---------------------------------------------------------------- Round-2 interiors

def interiors(k):
    amber = (1.0, 0.66, 0.32)
    y0 = L.SUMP_Y
    # Lower ring corridor under Ring 2 (ceiling 0 = Ring 2 slab), doors to the three tunnels.
    r0, r1 = L.LOW_RING
    mapscene.ring_room(k, "LowRing", r0, r1, 0.0, 360.0, y0, L.LOW_H, walls=("in", "out"), ceil=False, sides=N * 2,
                       doors_in=[(a, 4.0) for a in L.SUMP_TUNNELS], doors_out=[(L.OUT_TUNNEL, 4.0)], light=0,
                       exact_ends=True, inner_into_room=True)
    # The ring floor's collision boxes step 0.1 m past the outer wall. This skin covers that step
    # and stops on the same angle as the door, so it does not cross the tunnel.
    hd = math.degrees(4.0 / r1) / 2.0
    for lo, hi in open_arcs([(L.OUT_TUNNEL - hd, L.OUT_TUNNEL + hd)]):
        k.ring_collision("WallLowRing", 0, 0, y0, y0 + L.LOW_H, r1 + 0.35, r1 + 0.55, sides=N * 2, a0=lo, a1=hi,
                         exact_ends=True)
    for i in range(8):
        a = math.radians(i * 45.0 + 22.5)
        mapscene.light(k, "LowRing", "POINT", (math.cos(a) * 18.0, y0 + 3.2, math.sin(a) * 18.0), 220.0, amber, 0.3)
    for i in range(24):
        a = i * 15.0
        k.ring("LowRingLamp", "sodium", 0, 0, y0 + 3.85, y0 + 3.95, 17.8, 18.2, sides=N * 8, a0=a + 3, a1=a + 6, bevel=0)
    # Tunnels: lamps in the sump tunnels, and the bridging box of the outward tunnel past Ring 3.
    for a in L.SUMP_TUNNELS:
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        mapscene.light(k, "Tunnel", "POINT", (ca * 13.0, y0 + 2.8, sa * 13.0), 200.0, amber, 0.3)
        k.vbox_c("TunnelGuide", "guide", (ca * 13.0, y0 + 0.01, sa * 13.0), (6.0, 0.02, 0.15), 0.0, yaw_deg=a)
    a = L.OUT_TUNNEL
    ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
    tx, tz = -sa, ca
    # Inner end stays outside the ring deck. The old box reached r = 27.7 and its flat end stopped runners.
    r_in, r_out = 28.45, L.MAINT_R[0] - 0.15
    rm, ln = (r_in + r_out) / 2, r_out - r_in
    k.vbox_c("FloorOutTunnel", "floor", (ca * rm, y0 - 0.2, sa * rm), (ln, 0.4, 4.0), 0.0, yaw_deg=a)
    k.col_box_c("FloorOutTunnel", (ca * rm, y0 - 0.2, sa * rm), (ln, 0.4, 4.0), yaw_deg=a)
    k.vbox_c("WallOutTunnel", "wall_panel", (ca * rm, -0.25, sa * rm), (ln, 0.5, 4.8), 0.0, yaw_deg=a)
    k.col_box_c("WallOutTunnelTop", (ca * rm, -0.25, sa * rm), (ln, 0.5, 4.8), yaw_deg=a)
    # Same angle as the low-ring jamb (degrees(width / r) at r = 20). The slab's collision
    # hull reaches ~2 cm past the mesh at that corner (a leak: the view from inside the
    # window hits FloorRing and no triangle). A visual cap sits on that face. The side wall
    # still slopes back to the 4 m tunnel; a flat end there was a 0.5 m snag.
    half = math.degrees(4.0 / L.LOW_RING[1]) / 2.0
    jamb = r_in * math.sin(math.radians(half))
    for sign in (-1.0, 1.0):
        edge = math.radians(L.OUT_TUNNEL + sign * half)
        front = edge - sign * (0.012 / 28.5)            # Just in front of the collision plane.
        bury = edge + sign * (0.25 / 28.5)
        cap = []
        for ang in (front, bury):
            for rad in (27.9, 28.9):
                for y in (y0 - 0.55, 4.2):
                    cap.append((math.cos(ang) * rad, y, math.sin(ang) * rad))
        k.solid("Ring3", "plat_side", cap)              # Mesh only: collision is the existing slab.
        # The window floor's end hull is one sector wide and its outer face sits past the
        # mesh. A cap only on the jamb plane leaves that face visible (FloorUnderRing leak).
        skin = []
        for ang in (edge - sign * math.radians(2.6), edge + sign * math.radians(0.4)):
            for rad in (28.35, 28.95):
                for y in (y0 - 0.6, y0 + 0.15):
                    skin.append((math.cos(ang) * rad, y, math.sin(ang) * rad))
        k.solid("Ring3", "floor", skin)                 # Mesh only, below eye height.
    for s_ in (-1, 1):
        yb0, yb1 = y0 - 0.2, y0 + 3.7

        def at(along, cross, y, sign=s_):
            c = cross * sign
            return (ca * along + tx * c, y, sa * along + tz * c)

        k.solid("WallOutTunnel", "wall_panel", [at(along, cross, y) for y in (yb0, yb1) for along, cross in (
            (r_in, jamb + 0.35), (r_in, jamb + 0.9),
            (r_in + 0.7, jamb - 0.15), (r_in + 0.7, jamb + 0.9),
            (r_in + 1.5, 2.0), (r_in + 1.5, 3.15), (r_out, 2.0), (r_out, 3.15))],
                "WallOutTunnel")
    mapscene.light(k, "Tunnel", "POINT", (ca * 25.0, y0 + 2.8, sa * 25.0), 260.0, amber, 0.3)
    # Maintenance tunnel at 6 m (a0 opens into the annex) and its stairwell section down to -4.
    m0, m1 = L.MAINT_R
    a0, a1 = L.MAINT_A
    k.ring("FloorMaint", "plat_side", 0, 0, L.U - 0.46, L.U - 0.06, m0 - 0.12, m1 + 0.08, sides=N * 2, a0=a0,
           a1=a1, bevel=0.0)
    k.ring_deck("MaintDeck", "plat", 0, 0, L.U - 0.06, L.U + 0.02, m0 - 0.12, m1 + 0.08, sides=N * 2, a0=a0, a1=a1)
    k.ring_collision("FloorMaint", 0, 0, L.U - 0.4, L.U, m0, m1, sides=N * 2, a0=a0, a1=a1, exact_ends=True)
    # ring_room cuts `degrees(width / r)`. The shell door is a radial plane at asin(1.3 / R),
    # which is wider. Match that plane and add a little, so the tunnel jamb stays behind the shell.
    shell_half = math.asin(1.3 / L.R_WALL)
    maint_door = m0 * (2 * shell_half) + 0.45
    mapscene.ring_room(k, "Maint", m0, m1, a0, a1, L.U, 4.0, walls=("in", "out"), sides=N * 2,
                       doors_in=[(d, maint_door, 3.5) for d in L.MAINT_DOORS], light=1400.0, light_color=amber,
                       exact_ends=True)
    for lo, hi in open_arcs([(d - math.degrees(shell_half), d + math.degrees(shell_half)) for d in L.MAINT_DOORS],
                            a0, a1):
        k.ring_collision("WallMaint", 0, 0, L.U, L.U + 4.0, L.R_WALL, m0 - 0.25, sides=N * 2, a0=lo, a1=hi,
                         exact_ends=True)
    # Equipment on the outer wall, which has no doors. Within 0.2 m of the wall, the pipe above head height: visual only.
    def on_wall(group, mat, a, y, out, size, bevel=0.02):
        r = m1 - out
        k.vbox_c(group, mat, (math.cos(math.radians(a)) * r, L.U + y, math.sin(math.radians(a)) * r), size, bevel, yaw_deg=a)
    run = [(x, L.U + 3.45, z) for x, z in k.arc(0, 0, m1 - 0.2, a0 + 1.5, a1 - 0.5, 3.75)]
    ends = [(x * (m1 + 0.2) / (m1 - 0.2), y, z * (m1 + 0.2) / (m1 - 0.2)) for x, y, z in (run[0], run[-1])]    # Into the wall.
    k.pipe("MaintPipe", "copper", [ends[0], *run, ends[1]], 0.14, flange_mat="flange", flange_every=4.4)
    for i in range(14):
        a = 198.25 + i * 7.5
        on_wall("RoomTrim", "room_trim", a, 2.0, 0.08, (0.16, 4.0, 0.5))
        if i == 13:
            break
        b = a + 3.75
        on_wall("RoomTrim", "wall_frame", b, 0.72, 0.03, (0.1, 0.9, 3.5))                     # Kick plate.
        if i % 2 == 0:
            on_wall("RoomLamp", "lamp", b, 2.4, 0.04, (0.08, 0.14, 2.2), 0.0)
        elif i % 4 == 1:                                                                   # Switch cabinet.
            on_wall("RoomTrim", "wall_frame", b, 2.05, 0.09, (0.2, 1.5, 1.9), 0.04)
            on_wall("RoomTrim", "room_trim", b, 2.05, 0.195, (0.02, 1.4, 0.04), 0.0)
            on_wall("RoomTrim", "sodium", b, 2.6, 0.195, (0.02, 0.08, 1.3), 0.0)
            on_wall("RoomTrim", "wall_frame", b, 3.1, 0.08, (0.12, 0.7, 0.16))
        else:                                                                              # Tool board: hoses and a rust-red hydrant box.
            on_wall("RoomTrim", "rust_red", b - 1.0, 1.95, 0.09, (0.18, 1.1, 1.0), 0.03)
            on_wall("RoomTrim", "room_trim", b - 1.0, 1.95, 0.185, (0.02, 0.9, 0.8), 0.0)
            for o in (0.55, 0.95, 1.35):
                on_wall("RoomTrim", "wall_frame", b + o, 2.3, 0.07, (0.14, 2.2, 0.14), 0.04)
    sa0, sa1 = L.MAINT_STAIR_A
    k.arc_stairs("MaintStair", "stair", 0, 0, m0, m1, sa0, sa1, y0, L.U, edge_mat="guide")
    # The 6 m door reaches past MAINT_END, and that end wall then stands in the tunnel (0.2 m SNAG).
    # Stop the radial wall just outside the door edge, on the tunnel wall's outer face.
    door_edge = L.OUT_TUNNEL + math.degrees(6.0 / m0) / 2.0
    well_end = door_edge + math.degrees(0.25 / m0)
    k.ring("FloorMaintLanding", "floor", 0, 0, y0 - 0.46, y0 - 0.04, m0 - 0.12, m1 + 0.12, sides=N * 4,
           a0=sa0, a1=well_end, bevel=0)
    k.ring_deck("MaintLandingDeck", "floor", 0, 0, y0 - 0.04, y0 + 0.02, m0 - 0.12, m1 + 0.12, sides=N * 4,
                a0=sa0, a1=well_end)
    k.ring_collision("FloorMaintLanding", 0, 0, y0 - 0.4, y0, m0, m1, sides=N * 4, a0=sa0, a1=well_end,
                     exact_ends=True)
    mapscene.ring_room(k, "MaintWell", m0, m1, a1, well_end, y0, L.U + 4.0 - y0, walls=("in", "out", "a1"),
                       sides=N * 2, doors_in=[(L.OUT_TUNNEL, 6.0)], light=1200.0, light_color=amber,
                       exact_ends=True)
    # Shaft side of the tunnel on the east half: raw rock face like the rest of that wall.
    k.ring("WallE", "rock", 0, 0, L.U - 0.4, 10.8, m0 - 0.55, m0 - 0.4, sides=N * 2, a0=270.0, a1=346.0, bevel=0)
    k.rail("MaintStairRail", "rail", k.arc(0, 0, m0 + 0.15, sa1, sa0, 4, y=lambda t: L.U + (y0 - L.U) * t), L.U,
           why="hole")
    # Ring 3 canopy over the outer edge, ore carts as cover.
    c0, c1, cy = L.CANOPY
    for lo, hi in open_arcs(L.CANOPY_CUTS):
        for m_lo, m_hi, mat in ((lo, min(hi, 90.0), "rock"), (max(lo, 90.0), min(hi, 270.0), "wall_frame"),
                                (max(lo, 270.0), hi, "rock")):
            if m_hi - m_lo > 0.5:
                k.ring("Canopy", mat, 0, 0, cy, cy + 0.45, c0, c1 + 0.5, sides=N * 2, a0=m_lo, a1=m_hi, bevel=0.0)
                if mat == "wall_frame":
                    k.ring_ceiling(mat, 0, 0, cy, c0, c1 + 0.5, N * 2, m_lo, m_hi)
        k.ring_collision("WallCanopy", 0, 0, cy, cy + 0.45, c0, c1 + 0.5, sides=N * 2, a0=lo, a1=hi)
        k.ring("Canopy", "sodium", 0, 0, cy - 0.04, cy, c0 + 0.3, c0 + 0.42, sides=N * 2, a0=lo, a1=hi, bevel=0)
    for i in range(24):
        a = i * 15.0 + 7.5
        if any(lo - 2 < a % 360 < hi + 2 or lo - 2 < a % 360 - 360 < hi + 2 for lo, hi in L.CANOPY_CUTS):
            continue
        if 90.0 < a < 270.0 and i % 2 == 1:
            continue                                     # Doors in the facade.
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        k.vbox_c("CanopyBracket", "wall_frame", (ca * (c1 - 0.04), cy - 1.7, sa * (c1 - 0.04)), (0.16, 0.8, 0.6), 0.03, yaw_deg=a)
        k.ramp("CanopyBracket", "wall_frame", (ca * (c1 + 0.1), cy - 1.6, sa * (c1 + 0.1)), (ca * (c0 + 0.4), cy, sa * (c0 + 0.4)),
               0.3, thick=0.3, collide=False)
    for a in L.CARTS:
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        mapscene.ore_cart(k, ca * CART_R, L.U, sa * CART_R, "rust_red", "drill_dark", "flange", "rock_lit",
                          yaw_deg=a, seed=int(a))


# ---------------------------------------------------------------- Drill, crown, bridge

def helix(k, group, mat, edge_mat, y_top, y_bot, r_top, r_bot, fin, turns, thick=0.3, segs_per_turn=48):
    """Helical drill flight: a ribbon wound around a cone, outer lip in edge_mat."""
    n = int(turns * segs_per_turn)
    for part, m, w0, w1 in (("body", mat, 0.0, 0.82), ("lip", edge_mat, 0.82, 1.0)):
        bm = bmesh.new()
        rows = []
        for i in range(n + 1):
            t = i / n
            a = 2 * math.pi * turns * t
            y = y_top + (y_bot - y_top) * t
            rc = r_top + (r_bot - r_top) * t
            f = fin * (1 - 0.75 * t)
            row = []
            for w in (w0, w1):
                rr = rc + f * w
                for dy in (0.0, -thick * (1 - 0.6 * t)):
                    row.append(bm.verts.new(to_bl(math.cos(a) * rr, y + dy - f * 0.35 * w, math.sin(a) * rr)))
            rows.append(row)                     # [in_top, in_bot, out_top, out_bot].
        for i in range(n):
            p, q = rows[i], rows[i + 1]
            bm.faces.new((p[0], q[0], q[2], p[2]))
            bm.faces.new((p[1], p[3], q[3], q[1]))
            bm.faces.new((p[2], q[2], q[3], p[3]))
            bm.faces.new((p[0], p[1], q[1], q[0]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        k._append(group, m, bm)


def cast_claw(k, yaw, r, y0, y1, w, d):
    """One segment of a clamping yoke as a steel casting: a core 0.07 m behind a frame of corner posts, flanges
    and ribs, with bolts on the flanges. The frame fills the collider's box; beveled outer corners would show as seams.
    r: distance of the center from the drill; w: width along the crown's edge; d: depth."""
    ca, sa = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
    h, inset = y1 - y0, 0.07

    def part(mat, out, y, side, size):
        """out: from the center away from the drill; side: along the crown's edge."""
        k.vbox_c("Yoke", mat, (ca * (r + out) - sa * side, y, sa * (r + out) + ca * side), size, 0.0, yaw_deg=yaw)
    part("yoke", 0.0, (y0 + y1) / 2, 0.0, (d - 2 * inset, h - 0.1, w - 2 * inset))
    post, flange = 0.26, 0.24
    for i in (-1, 1):
        for j in (-1, 1):
            part("yoke", i * (d - post) / 2, (y0 + y1) / 2, j * (w - post) / 2, (post, h - 2 * flange, post))
    levels = [y0 + flange / 2, y1 - flange / 2]
    if h > 4.0:                                      # Two more flanges divide the tall claw.
        levels += [y0 + h * 0.36, y0 + h * 0.68]
    for yy in levels:
        part("yoke", 0.0, yy, 0.0, (d, flange, w))
    for i in (-1, 1):                                # A rib down the middle of each face.
        part("yoke", i * (d / 2 - inset), (y0 + y1) / 2, 0.0, (2 * inset - 0.03, h - 2 * flange, 0.2))
        part("yoke", 0.0, (y0 + y1) / 2, i * (w / 2 - inset), (0.2, h - 2 * flange, 2 * inset - 0.03))
    for yy in levels:
        for i in (-1, 1):
            for off in (-0.36, -0.12, 0.12, 0.36):
                part("flange", off * d, yy, i * (w / 2 + 0.012), (0.1, 0.1, 0.03))
                part("flange", i * (d / 2 + 0.012), yy, off * w, (0.03, 0.1, 0.1))


def drill(k):
    c0, c1 = L.CROWN_R
    y = L.CROWN
    # Crown deck, skirt and collision.
    k.ring_deck("CrownDeck", "plat", 0, 0, y - 0.45, y, c0, c1, sides=N)
    # Skirt reaches the collision's outer radius. It used to stop 0.25 m short and left a seam at y = 7.7.
    k.ring("Crown", "yoke", 0, 0, y - 1.3, y - 0.45, c0, c1, sides=N, bevel=0.0)
    k.ring_collision("PlatCrown", 0, 0, y - 1.3, y, c0, c1, sides=24)
    k.ring("CrownEdge", "hazard", 0, 0, y - 0.02, y + 0.012, c1 - 0.5, c1 - 0.1, sides=N, bevel=0)
    for lo, hi in ((10.0, 150.0), (210.0, 350.0)):       # Open edge; the S2 landing (west) has its own strip.
        mapscene.edge_ring(k, c1 - 0.1, y, lo, hi, sides=N * 4)
    k.ring("Guide", "guide", 0, 0, y - 0.05, y + 0.02, c1 - 0.1, c1 + 0.02, sides=N * 2, a0=150, a1=210, bevel=0)
    # Column up to the gantry, banded, with four hydraulic rams standing on the crown (cover).
    k.prism("DrillColumn", "drill", 0, 0, y, 27.0, c0, sides=16, bevel=0.06)
    k.col_prism("PillarDrillColumn", 0, 0, y, L.CLIP_Y, c0, sides=16)
    for yy in (11.5, 15.0, 18.5, 22.0):
        k.prism("DrillColumn", "drill_dark", 0, 0, yy - 0.35, yy + 0.35, c0 + 0.25, sides=16, bevel=0.05)
    for i in range(4):
        a = math.radians(45.0 + i * 90.0)
        px, pz = math.cos(a) * (c0 + 0.75), math.sin(a) * (c0 + 0.75)
        k.cyl("Ram", "drill_dark", (px, y, pz), (px, y + 3.0, pz), 0.75, sides=16)
        k.cyl("Ram", "flange", (px, y + 3.0, pz), (px, 25.0, pz), 0.42, sides=16)
        k.cyl("Ram", "hazard", (px, y + 2.2, pz), (px, y + 2.8, pz), 0.74, sides=16)
        # Flats stay inside the cylinder. The old square caught rays that missed the ram.
        k.col_prism("PillarRam", px, pz, y, y + 3.0, 0.70, sides=16)
    # Housing under the crown and the four segmented clamping yokes.
    hb = L.SCREW_TOP_Y
    k.prism("Housing", "drill", 0, 0, hb, y - 1.3, L.HOUSING_R, sides=16, bevel=0.08)
    k.prism("Housing", "drill_dark", 0, 0, hb + 0.9, hb + 1.4, L.HOUSING_R + 0.25, sides=16, bevel=0.05)
    k.prism("Housing", "drill_dark", 0, 0, hb - 0.6, hb, L.HOUSING_R - 0.3, sides=16, r_top=L.HOUSING_R, bevel=0.05)
    k.col_prism("PillarHousing", 0, 0, hb - 0.6, y - 1.3, L.HOUSING_R, sides=16)
    # Four segmented clamping yokes on the crown rim (concept: claws flanking the drill). Above the deck
    # they are 2.2 m cover blocks; below they hang down beside the screw.
    for i in range(4):
        a = 45.0 + i * 90.0
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        # The crown deck between a ram and this yoke was 2.1 m. The upper claw sits further out.
        segs = ((c1 + 0.85, y - 4.6, y + 2.2, 2.2, 2.0), (c1 - 0.2, y - 7.4, y - 4.4, 2.0, 1.6),
                (c1 - 1.1, y - 9.4, y - 7.2, 1.4, 1.2))
        for seg in segs:
            cast_claw(k, a, *seg)
        for upper, lower in zip(segs, segs[1:]):             # A pin through every joint, its heads outside the plates.
            r, yy, w = (upper[0] + lower[0]) / 2, (upper[1] + lower[2]) / 2, upper[3] / 2 + 0.12
            k.cyl("Yoke", "flange", (ca * r + sa * w, yy, sa * r - ca * w), (ca * r - sa * w, yy, sa * r + ca * w), 0.42, sides=12)
        r = segs[0][0] + segs[0][4] / 2 - 0.05
        k.vbox_c("Yoke", "hazard", (ca * r, y - 1.0, sa * r), (0.06, 2.0, 1.4), 0, yaw_deg=a)
        for (r, y0, y1, w, d) in segs:
            k.col_box_c("PillarYoke", (ca * r, (y0 + y1) / 2, sa * r), (d, y1 - y0, w), yaw_deg=a)
    # Screw: tapered core plus a 3-turn flight with a yellow lip; at most SCREW_TOP_R wide, so it fits the bore
    # hatch below (plausibility review 2026-12-25: the old flight reached 5.7 m against a 4.2 m bore).
    core = L.SCREW_TOP_R - L.SCREW_FIN
    k.prism("Screw", "drill_dark", 0, 0, L.DRILL_TIP_Y, hb, 0.15, sides=16, r_top=core, bevel=0)
    helix(k, "Screw", "drill", "hazard", hb, L.DRILL_TIP_Y + 0.3, core, 0.15, L.SCREW_FIN, 3.0, thick=0.5)
    k.col_prism("PillarScrew", 0, 0, L.DRILL_TIP_Y, hb, 0.3, sides=8, r_top=L.SCREW_TOP_R)
    # Gantry overhead: four trusses from the rim to the column head.
    for i in range(4):
        a = 45.0 + i * 90.0
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        for yy in (25.2, 27.2):
            k.vbox_c("Gantry", "drill_dark", (ca * 17.0, yy, sa * 17.0), (28.0, 0.5, 0.8), 0.05, yaw_deg=a)
        for t in range(1, 7):
            r = 3.0 + t * 4.0
            k.vbox_c("Gantry", "drill_dark", (ca * r, 26.2, sa * r), (0.3, 2.0, 0.6), 0.02, yaw_deg=a)
    k.prism("Gantry", "yoke", 0, 0, 24.5, 28.5, c0 + 1.2, sides=16, bevel=0.1)
    # Bridge: thin truss ramp from Ring 3 (6 m) up to the crown (9 m).
    r0, r1 = L.BRIDGE_R
    bw = L.BRIDGE_W / 2
    a, b = (r0, L.U, 0.0), (r1 - 0.1, L.CROWN, 0.0)
    k.ramp("RampBridge", "plat", a, b, L.BRIDGE_W, thick=0.3)
    for s in (-1, 1):
        k.ramp("BridgeTruss", "drill_dark", (r0, L.U - 0.3, s * (bw - 0.12)), (r1, L.CROWN - 0.3, s * (bw - 0.12)), 0.22,
               thick=0.9, collide=False)
        if s > 0:
            k.rail("BridgeRail", "rail", [(r0 + 0.3, s * (bw - 0.1), L.U), (r1 + 0.2, s * (bw - 0.1), L.CROWN)], L.U,
                   why="narrow")
            # The rail collider is a solid slab. Fill it or the gaps between bars read as seams.
            k.ramp("BridgeSkirt", "rail", (r0 + 0.3, L.U + 1.0, s * (bw - 0.1)), (r1 + 0.2, L.CROWN + 1.0, s * (bw - 0.1)),
                   0.12, thick=1.0, collide=False, bevel=0.0)
    n = 8
    for i in range(n + 1):
        t = i / n
        x = r0 + (r1 - r0) * t
        yy = L.U + (L.CROWN - L.U) * t
        k.vbox_c("BridgeTruss", "drill_dark", (x, yy - 0.75, 0), (0.18, 0.18, L.BRIDGE_W - 0.2), 0.0)
        k.vbox_c("BridgeTruss", "guide", (x, yy + 0.005, 0), (0.06, 0.02, L.BRIDGE_W - 0.6), 0.0)


def build(k):
    materials(k)
    rings(k)
    ring_identity(k)                                 # Round 2c: replaces the Ring 3 grating sectors.
    stairs(k)
    outer_wall(k)
    headframe(k)
    annex(k)
    interiors(k)
    drill(k)


def scene(k):
    a = math.radians(150.0)
    r = L.R_WALL - 0.05
    k.text("02 M2", (math.cos(a) * r, 14.0, math.sin(a) * r), 90.0 - 330.0, 2.4, "sign_paint")
    k.text("MINE SHAFT", (math.cos(a) * r, 12.5, math.sin(a) * r), 90.0 - 330.0, 1.1, "sign_paint")
    mapscene.sun(k, (0.55, -0.55, 0.62), energy=5.0, color=(1.0, 0.95, 0.88))
    amber = (1.0, 0.66, 0.32)
    for i in range(8):
        a = math.radians(i * 45.0 + 22.5)
        for r, y, e in ((12.5, 2.2, 350.0), (18.0, 5.2, 450.0), (24.5, 8.5, 550.0)):
            mapscene.light(k, "Sodium", "POINT", (math.cos(a) * r, y, math.sin(a) * r), e, amber, 1.0)
    for i in range(4):
        a = math.radians(i * 90.0)
        mapscene.light(k, "SumpGlow", "POINT", (math.cos(a) * 7.0, -2.5, math.sin(a) * 7.0), 800.0, amber, 1.0)
    mapscene.light(k, "CrownFill", "POINT", (0.0, 13.0, 0.0), 1800.0, (1.0, 0.9, 0.78), 2.0)
    mapscene.light(k, "AnnexFill", "POINT", (-32.0, 12.0, 0.0), 900.0, amber, 1.5)
    # Round 2c: the planet is the main backdrop only in dock, radiator and the tower top; here a distant one.
    mapscene.planet(k, (900, 900, -1500), 330.0, tilt_deg=-18.0)
    mapscene.asteroids(k, (300, 120, -500), (250, 80, 120), n=12)
    mapscene.space_world()


VIEWS = {
    # Concept 02: high oblique from the south rim down into the shaft; rock on the right (east).
    "concept": ((-8.0, 12.5, 26.0), (2.0, 2.5, -3.0), 14.0),
    "ring3": ((-24.0, 7.6, 10.0), (8.0, 4.0, -8.0), 16.0),
    "sump": ((-6.0, -2.4, 7.0), (2.0, 8.0, -3.0), 14.0),
    "bore": ((-4.0, 4.5, 12.5), (0.0, -4.0, 1.0), 15.0),
    "bore2": ((8.0, -2.3, -5.0), (-2.0, -4.0, 3.0), 16.0),
    "balcony": ((-34.0, 11.6, 0.0), (0.0, 9.0, 0.0), 18.0),
    "crown": ((2.0, 10.6, 6.5), (-24.0, 6.0, -12.0), 16.0),
    "lowring": ((17.5, -2.3, 4.0), (8.0, -2.6, 16.0), 15.0),
    "maint": ((-30.5, 7.7, -12.0), (-14.0, 7.2, -28.5), 14.0),
    "well": ((31.5 * 0.927, 7.7, 31.5 * -0.375), (31.5 * 0.81, -2.0, 31.5 * -0.588), 13.0),
    # Round 2c ring identity, ore seam (east) and headframe (west).
    "rings": ((-3.0, 1.7, 12.5), (-14.0, 3.5, -12.0), 14.0),
    "ore": ((-20.0, 8.0, 0.0), (28.0, 14.0, 0.0), 16.0),
    "headframe": ((18.0, 7.7, 4.0), (-30.0, 22.0, 0.0), 15.0),
    "hoist": ((6.0, 10.6, -9.0), (-30.0, 25.0, 0.0), 15.0),        # Round 3: rope, cage and winder house.
}

mapscene.run("mineshaft2", L, build, VIEWS, scene, cutaway=("Gantry", "Rock", "WallE", "Buttress", "WallAnnexRoof", "Ceil",
                                                            "Canopy", "CanopyBracket"),
             plan=(-4.0, 0.0, 80.0))
