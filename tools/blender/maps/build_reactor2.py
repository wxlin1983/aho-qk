"""Reactor (reactor2). Look and routes: docs/MAP_PLAN.md.
Layout numbers: tools/layouts/reactor2.py. Run headless:

    blender -b -P tools/blender/maps/build_reactor2.py -- [--render <dir>] [--views concept,...|all]
        [--samples N] [--res WxH] [--glb <file.glb>] [--save <file.blend>]

Around the main space (docs/MAP_PLAN.md): wall rooms, gallery cabinets,
canopy.
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "blender"))
sys.path.insert(0, os.path.join(ROOT, "tools", "layouts"))

import mapscene  # noqa: E402
from mapkit import to_bl  # noqa: E402
import reactor2 as L  # noqa: E402

N = L.SIDES


def materials(k):
    """Concept 04: charcoal steel, chalk-gray decks and stairs, muted dark teal seams (#3A7C86)."""
    k.mat("floor", "#34373A", metallic=0.35, roughness=0.65)
    k.mat("plat", "#8A8A86", metallic=0.15, roughness=0.7)          # Chalk-gray decks.
    k.mat("plat_side", "#5A5C5E", metallic=0.3, roughness=0.65)
    k.mat("wall_frame", "#55585C", metallic=0.35, roughness=0.6)
    k.mat("wall_panel", "#43464A", metallic=0.3, roughness=0.65)
    k.mat("stair", "#A9A8A2", metallic=0.1, roughness=0.75)
    k.mat("column", "#2E3134", metallic=0.5, roughness=0.5)
    k.mat("column_band", "#46494D", metallic=0.45, roughness=0.5)
    k.mat("teal", "#3A7C86", emission=1.2)                          # MAP_PLAN rule 3: darkened teal.
    k.mat("teal_dim", "#2C5E66", emission=0.6)
    k.mat("ceramic", "#A6A39C", metallic=0.05, roughness=0.85)      # Round 2c: containment rings.
    k.mat("truss", "#3E4144", metallic=0.5, roughness=0.55)
    k.mat("rib", "#4C4F53", metallic=0.4, roughness=0.55)
    k.mat("roof", "#2A2C2F", metallic=0.3, roughness=0.7)


def arcs_between(opens, a0=0.0, a1=360.0):
    iv = sorted(opens)
    out, cur = [], a0
    for lo, hi in iv:
        if lo > cur:
            out.append((cur, lo))
        cur = max(cur, hi)
    if cur < a1:
        out.append((cur, a1))
    return out


def half_angle(width, r):
    return math.degrees(math.asin(width / 2 / r))


# ---------------------------------------------------------------- Island, band, gallery, bridges

def levels(k):
    ir = L.ISLAND_R
    g0, g1 = L.GALLERY
    # Maintenance band floor and the island block (with the inspection ledge ring).
    k.ring("Band", "floor", 0, 0, L.LOW_Y - 1.0, L.LOW_Y - 0.06, ir - 0.2, g0 + 0.2, sides=N, bevel=0)
    k.ring_deck("BandDeck", "floor", 0, 0, L.LOW_Y - 0.06, L.LOW_Y, ir - 0.2, g0 + 0.2, sides=N)
    k.ring_collision("FloorBand", 0, 0, L.LOW_Y - 1.0, L.LOW_Y, ir - 0.2, g0 + 0.2, sides=N)
    l0, l1, ly = L.LEDGE
    k.ring("Ledge", "plat_side", 0, 0, L.LOW_Y, ly, l0, l1, sides=N)
    k.ring("Ledge", "hazard", 0, 0, ly - 0.01, ly + 0.01, l1 - 0.3, l1 - 0.05, sides=N, bevel=0)
    k.ring_collision("PlatLedge", 0, 0, L.LOW_Y, ly, l0, l1, sides=N)
    k.prism("Island", "plat_side", 0, 0, L.LOW_Y - 1.0, L.G - 0.1, ir, sides=N, bevel=0.05)
    k.col_prism("FloorIsland", 0, 0, L.LOW_Y - 1.0, L.G, ir, sides=N)
    k.ring_deck("IslandDeck", "plat", 0, 0, L.G - 0.1, L.G, L.COLLAR_R[1] - 0.2, ir, sides=N)
    for i in range(12):                              # Island skirt ribs and teal slots (seen from the band).
        a = i * 30.0
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        k.vbox_c("IslandSkirt", "wall_frame", (ca * (ir + 0.1), -1.2, sa * (ir + 0.1)), (0.3, 2.2, 0.9), 0.05, yaw_deg=a)
        b = a + 15.0
        cb, sb = math.cos(math.radians(b)), math.sin(math.radians(b))
        k.vbox_c("IslandSkirt", "teal_dim", (cb * (ir + 0.02), -1.0, sb * (ir + 0.02)), (0.05, 0.25, 1.8), 0.0, yaw_deg=b)
    # Outer gallery: solid ring whose inner face is the band's outer wall.
    k.ring("Gallery", "plat_side", 0, 0, L.LOW_Y - 1.0, L.G - 0.1, g0, g1 + 0.5, sides=N)
    k.ring_deck("GalleryDeck", "plat", 0, 0, L.G - 0.1, L.G, g0, g1 + 0.5, sides=N)
    k.ring_collision("FloorGallery", 0, 0, L.LOW_Y - 1.0, L.G, g0, g1 + 0.5, sides=N)
    # Band outer wall: pilasters, copper mains, teal-lit windows (concept: machinery visible in the gaps).
    for i in range(24):
        a = i * 15.0 + 7.5
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        k.vbox_c("BandWall", "wall_frame", (ca * (g0 - 0.15), -2.0, sa * (g0 - 0.15)), (0.3, 4.0, 1.0), 0.05, yaw_deg=a)
        b = a + 7.5
        cb, sb = math.cos(math.radians(b)), math.sin(math.radians(b))
        k.vbox_c("BandWindow", "teal_dim", (cb * (g0 - 0.03), -1.6, sb * (g0 - 0.03)), (0.05, 0.9, 2.2), 0.0, yaw_deg=b)
        k.vbox_c("BandWindow", "wall_frame", (cb * (g0 - 0.08), -1.6, sb * (g0 - 0.08)), (0.12, 1.1, 2.5), 0.02,
                 yaw_deg=b)
    for y in (-3.2, -2.6):
        k.pipe("BandPipe", "copper", [(math.cos(math.radians(a)) * (g0 - 0.1), y, math.sin(math.radians(a)) * (g0 - 0.1))
                                      for a in range(0, 361, 5)], 0.2)      # Half sunk: they ran at eye height.
    # Island and gallery edges are open (owner 2026-12-25: too many rails), marked by light strips that stop at the
    # bridge heads, pad landings and band stairs.
    bh = half_angle(L.BRIDGE_W + 0.4, ir)
    opens = [(a - bh, a + bh) for a in L.BRIDGE_ANGLES] + [(360 - bh, 360)]
    pad_angles = [math.degrees(math.atan2(land[2], land[0])) % 360 for _, _, land in L.PADS]
    opens += [(a - 9, a + 9) for a in pad_angles]
    for lo, hi in arcs_between([(max(0, lo), hi) for lo, hi in opens]):
        if hi - lo > 2:
            k.ring("Guide", "guide", 0, 0, L.G - 0.05, L.G + 0.01, ir - 0.12, ir, sides=N * 4, a0=lo, a1=hi, bevel=0)
    for a in pad_angles:
        k.ring("Guide", "guide", 0, 0, L.G - 0.05, L.G + 0.01, ir - 0.12, ir, sides=N * 4, a0=a - 9, a1=a + 9, bevel=0)
    gh = half_angle(L.BRIDGE_W + 0.4, g0)
    opens = [(a - gh, a + gh) for a in L.BRIDGE_ANGLES] + [(360 - gh, 360)]
    opens += [(min(a0, a1) - 1, max(a0, a1) + 1) for _, _, a0, a1 in L.LOW_STAIRS]
    for lo, hi in arcs_between([(max(0, lo), hi) for lo, hi in opens]):
        if hi - lo > 2:
            k.ring("Guide", "guide", 0, 0, L.G - 0.05, L.G + 0.01, g0, g0 + 0.12, sides=N * 4, a0=lo, a1=hi, bevel=0)


def bridge_profile(kind, r0, r1):
    """Deck runs for one bridge: a list of runs, each a list of (r, y) points along the bridge (round 2b)."""
    if kind == "broken":
        g0, g1 = L.BROKEN_GAP_R
        return [[(r0, L.G), (g0, L.G)], [(g1, L.G), (r1, L.G)]]
    if kind == "arched":
        return [[(r0, L.G)] + list(L.ARCH_PROFILE) + [(r1, L.G)]]
    return [[(r0, L.G), (r1, L.G)]]


def bridges(k):
    ir, g0 = L.ISLAND_R, L.GALLERY[0]
    w = L.BRIDGE_W
    for a in L.BRIDGE_ANGLES:
        kind = L.BRIDGE_KINDS.get(a, "plain")
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        tx, tz = -sa, ca
        r0, r1 = ir - 0.3, g0 + 0.3
        at = lambda r, y, off=0.0: (ca * r + tx * off, y, sa * r + tz * off)
        for run in bridge_profile(kind, r0, r1):
            for (ra, ya), (rb, yb) in zip(run, run[1:]):
                if abs(yb - ya) < 1e-6:
                    rm, ln = (ra + rb) / 2, rb - ra
                    k.vbox_c("PlatBridge", "plat", at(rm, ya - 0.25), (ln, 0.5, w), 0.04, yaw_deg=a)
                    k.col_box_c("PlatBridge", at(rm, ya - 0.25), (ln, 0.5, w), yaw_deg=a)
                else:
                    k.ramp("PlatBridgeRamp", "plat", at(ra, ya), at(rb, yb), w, thick=0.5)
            ra, rb = run[0][0], run[-1][0]
            rm, ln = (ra + rb) / 2, rb - ra
            for s in (-1, 1):                        # Side trusses (concept: deep girders, visual only).
                off = s * (w / 2 - 0.2)
                ta = max(ra, L.LEDGE[1] + 0.4)       # Not over the inspection ledge: it hung at eye height there.
                tl = rb - ta
                if tl > 0.5:
                    k.vbox_c("BridgeTruss", "truss", at(ta + tl / 2, L.G - 0.95, off), (tl, 0.25, 0.25), 0.02, yaw_deg=a)
                    n = max(1, round(tl / 1.5))
                    for i in range(n + 1):
                        k.vbox_c("BridgeTruss", "truss", at(ta + tl * i / n, L.G - 0.72, off), (0.2, 0.5, 0.2), 0.0, yaw_deg=a)
            for r, y in run:                         # Guide strips along the deck centre at the run's flat points.
                if run[0][0] + 1.0 < r < run[-1][0] - 1.0:
                    k.vbox_c("BridgeLamp", "guide", at(r, y + 0.008), (0.9, 0.012, 0.12), 0.0, yaw_deg=a)
        for r in (r0 + 0.3, r1 - 0.3):               # Hazard bands at both bridge heads.
            k.vbox_c("BridgeHead", "hazard", at(r, L.G + 0.006), (0.5, 0.012, w - 0.6), 0.0, yaw_deg=a)
        if kind != "arched":
            for i in range(4):                       # Guide strips along the deck centre (concept light bars).
                r = r0 + 1.5 + i * (r1 - r0 - 3.0) / 3
                if kind == "broken" and L.BROKEN_GAP_R[0] - 0.6 < r < L.BROKEN_GAP_R[1] + 0.6:
                    continue
                k.vbox_c("BridgeLamp", "guide", at(r, L.G + 0.008), (0.9, 0.012, 0.12), 0.0, yaw_deg=a)
        k.vbox_c("BridgeGrate", "grate", at(r0 + 2.4, L.G + 0.008), (1.8, 0.012, 1.8), 0.0, yaw_deg=a)
        if kind == "broken":
            for r, d in ((L.BROKEN_GAP_R[0], -1), (L.BROKEN_GAP_R[1], 1)):
                k.vbox_c("Guide", "guide", at(r + d * 0.06, L.G - 0.02), (0.12, 0.05, w), 0.0, yaw_deg=a)
                k.vbox_c("BridgeHead", "hazard", at(r + d * 0.45, L.G + 0.006), (0.5, 0.012, w - 0.6), 0.0, yaw_deg=a)
                k.vbox_c("BridgeStub", "truss", at(r + d * 0.3, L.G - 0.8, 0.0), (0.6, 0.6, w - 0.8), 0.03, yaw_deg=a)
        if kind == "broken":                         # Round 2c: bold end stops at both lips (beside the deck).
            for r, d in ((L.BROKEN_GAP_R[0], -1), (L.BROKEN_GAP_R[1], 1)):
                for s in (-1, 1):
                    c = at(r + d * 0.35, L.G + 0.6, s * (w / 2 + 0.35))
                    k.vbox_c("BridgeEndStop", "hazard", c, (0.7, 1.2, 0.5), 0.06, yaw_deg=a)
                    k.col_box_c("PillarBridgeEndStop", c, (0.7, 1.2, 0.5), yaw_deg=a)
                    k.vbox_c("BridgeEndStop", "lamp", at(r + d * 0.02, L.G + 1.05, s * (w / 2 + 0.35)), (0.04, 0.12, 0.4), 0.0,
                             yaw_deg=a)
                k.vbox_c("BridgeEndStop", "truss", at(r + d * 0.2, L.G - 0.5, 0.0), (0.4, 1.0, w + 1.2), 0.04, yaw_deg=a)
        if kind == "arched":                         # Round 2c: bowstring arches on both sides, a clear hump.
            ra, rb = L.ARCH_PROFILE[0][0] - 1.0, L.ARCH_PROFILE[-1][0] + 1.0
            n = 10
            for s in (-1, 1):
                off = s * (w / 2 + 0.35)
                pts = []
                for i in range(n + 1):
                    t = i / n
                    pts.append(at(ra + (rb - ra) * t, L.G + 0.2 + 3.4 * math.sin(math.pi * t), off))
                k.pipe("BridgeBow", "truss", pts, 0.18, sides=8)
                for p in (pts[0], pts[-1]):            # Bearing shoes: the bow ends sit on the deck.
                    k.vbox_c("BridgeBow", "truss", (p[0], L.G + 0.15, p[2]), (0.6, 0.3, 0.6), 0.03, yaw_deg=a)
                for i in range(1, n):
                    t = i / n
                    rr = ra + (rb - ra) * t
                    y = L.G + 0.2 + 3.4 * math.sin(math.pi * t)
                    k.cyl("BridgeBow", "flange", at(rr, L.G, off), at(rr, y, off), 0.05, sides=6)
                # Collision follows the bow tube segment by segment (Codex 2d review: one 3.8 m box filled the
                # open space under the arch). The 0.05 m hangers stay visual only.
                for (pa, pb) in zip(pts, pts[1:]):
                    hp = []
                    for p in (pa, pb):
                        for dy in (-0.18, 0.18):
                            for do in (-0.18, 0.18):
                                hp.append(to_bl(p[0] + tx * do, p[1] + dy, p[2] + tz * do))
                    k.hulls.append((k._unique("PillarBridgeBow"), hp))
        if kind == "covered":
            y0, y1 = L.COVERED_ROOF
            for r in (r0 + 0.5, r1 - 0.5):            # Round 2c: thick portal frames at both ends.
                for s in (-1, 1):
                    c = at(r, (L.G + y1) / 2, s * (w / 2 + 0.45))
                    k.vbox_c("BridgePortal", "column", c, (0.8, y1 - L.G, 0.7), 0.08, yaw_deg=a)
                    k.col_box_c("PillarBridgePortal", c, (0.8, y1 - L.G, 0.7), yaw_deg=a)
                k.vbox_c("BridgePortal", "column", at(r, y1 + 0.2, 0.0), (0.8, 0.8, w + 1.6), 0.08, yaw_deg=a)
                k.vbox_c("BridgePortal", "hazard", at(r + (0.41 if r < 15 else -0.41), y1 - 0.1, 0.0), (0.02, 0.3, w), 0.0,
                         yaw_deg=a)
            rm, ln = (r0 + r1) / 2, r1 - r0
            k.vbox_c("BridgeRoof", "truss", at(rm, (y0 + y1) / 2), (ln - 1.0, y1 - y0, w + 0.8), 0.06, yaw_deg=a)
            k.col_box_c("WallBridgeRoof", at(rm, (y0 + y1) / 2), (ln - 1.0, y1 - y0, w + 0.8), yaw_deg=a)
            for i in range(4):
                r = r0 + 1.0 + i * (ln - 2.0) / 3
                for s in (-1, 1):
                    k.vbox_c("BridgePost", "truss", at(r, (L.G + y0) / 2, s * (w / 2 + 0.25)), (0.3, y0 - L.G, 0.3), 0.03,
                             yaw_deg=a)
                    k.col_box_c("PillarBridgePost", at(r, (L.G + y0) / 2, s * (w / 2 + 0.25)), (0.3, y0 - L.G, 0.3),
                                yaw_deg=a)
                k.vbox_c("BridgeRoofLamp", "lamp", at(r, y0 - 0.03), (1.2, 0.05, 0.2), 0.0, yaw_deg=a)
    # Band stairs (-4 -> 0) against the gallery wall.
    for i, (r0, r1, a0, a1) in enumerate(L.LOW_STAIRS):
        k.arc_stairs(f"BandStair{i}", "stair", 0, 0, r0, r1, a0, a1, L.LOW_Y, L.G, edge_mat="guide")


# ---------------------------------------------------------------- Reactor column (landmark)

def column(k):
    c0, c1 = L.COLLAR_R
    top = L.DOME_TOP + 3.0
    # Collars: two stacked rings (1.2 m step-on and 3.4 m), grilles, then the segmented column.
    k.prism("Collar", "column_band", 0, 0, L.G, 1.2, c1, sides=16, bevel=0.08)
    k.prism("Collar", "column", 0, 0, 1.2, 3.4, c1 - 1.2, sides=16, bevel=0.08)
    k.prism("Collar", "column_band", 0, 0, 3.4, 4.0, c1 - 1.6, sides=16, r_top=c0 + 0.3, bevel=0.05)
    k.col_prism("PillarCollar", 0, 0, L.G, 1.2, c1, sides=16)
    k.col_prism("PillarCollar2", 0, 0, 1.2, 3.4, c1 - 1.2, sides=16)
    for i in range(8):
        a = i * 45.0 + 22.5
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        k.vbox_c("CollarGrille", "teal_dim", (ca * (c1 - 1.18), 2.1, sa * (c1 - 1.18)), (0.05, 0.9, 1.4), 0.0, yaw_deg=a)
        k.vbox_c("CollarGrille", "column", (ca * (c1 - 1.15), 2.1, sa * (c1 - 1.15)), (0.08, 1.1, 1.6), 0.02, yaw_deg=a)
        k.vbox_c("CollarStep", "plat_side", (ca * (c1 + 0.05), 0.6, sa * (c1 + 0.05)), (0.15, 1.0, 2.0), 0.02, yaw_deg=a)
    # Column: octagonal, stacked segments with offset notches and teal seams on four faces.
    k.prism("Column", "column", 0, 0, 4.0, top, c0, sides=8, bevel=0.1)
    k.col_prism("PillarColumn", 0, 0, L.G, 20.0, c0, sides=8)
    y = 4.0
    seg = 0
    while y < top - 1:
        h = 3.6 if seg % 2 == 0 else 2.6
        k.prism("ColumnBand", "column_band", 0, 0, y + h - 0.35, y + h, c0 + 0.18, sides=8, bevel=0.05)
        for i in range(8):
            a = i * 45.0
            ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
            off = 0.5 if (seg + i) % 2 else -0.5
            k.vbox_c("ColumnPlate", "column", (ca * (c0 + 0.06) - sa * off, y + h / 2, sa * (c0 + 0.06) + ca * off),
                     (0.14, h - 0.8, 1.4), 0.04, yaw_deg=a)
        y += h
        seg += 1
    for i in range(4):
        a = i * 90.0 + 22.5
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        rv = c0 / math.cos(math.pi / 8)
        k.vbox_c("ColumnSeam", "teal_dim", (ca * (rv - 0.02), (4.0 + top) / 2, sa * (rv - 0.02)), (0.12, top - 5.0, 0.22),
                 0.0, yaw_deg=a)                     # Round 2c: dark teal (Codex review), not a bright bar.
    # Segmented ceramic containment rings with gaps, and exposed
    # copper busbars on the four faces between the seams. Visual only (above the collars, inside the column's
    # reach: nothing walkable is near these heights).
    for yc in (8.0, 12.6, 17.2):
        for i in range(8):
            a0 = i * 45.0 + 4.0
            k.ring("ColumnCeramic", "ceramic", 0, 0, yc - 0.6, yc + 0.6, c0 + 0.1, c0 + 0.75, sides=32, a0=a0, a1=a0 + 37.0,
                   bevel=0.08)
        k.ring("ColumnCeramic", "column_band", 0, 0, yc - 0.75, yc - 0.6, c0, c0 + 0.85, sides=32, bevel=0.02)
    for i in range(4):
        a = i * 90.0 + 67.5
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        tx, tz = -sa, ca
        for j in (-0.35, 0.0, 0.35):
            k.vbox_c("ColumnBusbar", "copper", (ca * (c0 + 0.32) + tx * j, 14.0, sa * (c0 + 0.32) + tz * j), (0.08, 17.0, 0.16),
                     0.0, yaw_deg=a)
        # Keep the lower clamp below the R5 porcelain sleeve instead of crossing its ribs.
        for y in (6.0, 8.85, 14.9, 19.5):
            k.vbox_c("ColumnBusbar", "column_band", (ca * (c0 + 0.3), y, sa * (c0 + 0.3)), (0.3, 0.3, 1.2), 0.03, yaw_deg=a)
    # Copper duct bundles: four bundles of five pipes from the column down over the collars to the deck.
    for b in range(4):
        a = b * 90.0 + 45.0
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        tx, tz = -sa, ca
        for j in range(5):
            off = (j - 2) * 0.42
            r_a, r_b, r_c = c0 + 0.35, c1 - 0.4, c1 + 0.5
            pts = [(ca * (c0 - 0.1) + tx * off, 9.0 + j * 0.2, sa * (c0 - 0.1) + tz * off),   # Out of the column.
                   (ca * r_a + tx * off, 9.0 + j * 0.2, sa * r_a + tz * off),
                   (ca * (r_a + 0.9) + tx * off, 7.6 + j * 0.15, sa * (r_a + 0.9) + tz * off),
                   (ca * r_b + tx * off, 4.4, sa * r_b + tz * off),
                   (ca * r_c + tx * off, 1.5, sa * r_c + tz * off),
                   (ca * r_c + tx * off, 0.05, sa * r_c + tz * off)]
            k.pipe("Duct", "copper", pts, 0.17, sides=10)
        k.col_box_c("PillarDuct", (ca * (c1 + 0.5), 0.75, sa * (c1 + 0.5)), (0.5, 1.5, 2.3), yaw_deg=a)
        for s in (-1, 1):                            # Sloped guards beside the bundle: a flat side stops whoever circles it.
            k.solid("DuctGuard", "column_band", [(ca * r + tx * t * s, y, sa * r + tz * t * s) for y in (L.G, 1.5)
                                                 for r, t in ((c1 + 0.75, 1.15), (c1 - 0.2, 1.15), (c1 - 0.2, 2.1))], "PillarDuct")


def column_insulators(k):
    """Four pale ribbed bushings around the middle copper conductors (R5 reactor B).
    The side conductors stay exposed; the ceramic sleeves sit between existing containment rings.
    Both materials join existing column batches, without collision or additional lights."""
    r = L.COLLAR_R[0] + 0.32
    for i in range(4):
        a = math.radians(i * 90.0 + 67.5)
        x, z = math.cos(a) * r, math.sin(a) * r
        k.cyl("ColumnCeramic", "ceramic", (x, 9.1, z), (x, 11.5, z), 0.18, sides=12)
        for j in range(8):
            y = 9.3 + j * 0.28
            k.cyl("ColumnCeramic", "ceramic", (x, y, z), (x, y + 0.09, z), 0.26, sides=12)
        for y in (9.0, 11.5):
            k.cyl("ColumnBusbar", "copper", (x, y, z), (x, y + 0.12, z), 0.21, sides=12)


# ---------------------------------------------------------------- Outer wall, portals, corridor, dome

def wall_and_portals(k):
    R = L.R_WALL
    ph = half_angle(L.PORTAL_W, R)
    c0, c1 = L.CORRIDOR
    opens = [(a - ph, a + ph) for a in L.PORTAL_ANGLES]
    opens += [(max(0.0, a - L.ROOM_HALF), a + L.ROOM_HALF) for a in L.ROOM_ANGLES]
    opens += [(360.0 - L.ROOM_HALF, 360.0) for a in L.ROOM_ANGLES if a == 0.0]
    for lo, hi in arcs_between(opens):
        k.ring("Wall", "wall_panel", 0, 0, L.G - 0.3, L.WALL_H, R, c0, sides=N, a0=lo, a1=hi)
        k.ring_collision("WallMain", 0, 0, L.G, L.WALL_H, R, c0, sides=N, a0=lo, a1=hi,
                         exact_ends=True)               # Square ends stood in the portals.
    for a in L.PORTAL_ANGLES:                       # Above the portals.
        k.ring("Wall", "wall_panel", 0, 0, L.PORTAL_H, L.WALL_H, R, R + 1.0, sides=N * 4, a0=a - ph, a1=a + ph)
        k.ring_collision("WallMain", 0, 0, L.PORTAL_H, L.WALL_H, R, R + 1.0, sides=N * 4, a0=a - ph, a1=a + ph)
    k.ring_collision("WallMain", 0, 0, L.WALL_H, 21.0, R, R + 1.0, sides=N)
    k.col_box("Clip", -40, 40, 20.0, 21.0, -40, 40)
    # Wall face: pilasters, horizontal band, vertical lamp slots (concept: ivory bars beside the portals).
    for i in range(24):
        a = i * 15.0
        if min(abs((a - p + 180) % 360 - 180) for p in L.PORTAL_ANGLES) < 6:
            continue
        if min(abs((a - (c + L.ROOM_DOOR) + 180) % 360 - 180) for c in L.ROOM_ANGLES) < 5:
            continue
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        k.vbox_c("WallPilaster", "wall_frame", (ca * (R - 0.2), L.WALL_H / 2, sa * (R - 0.2)), (0.4, L.WALL_H, 1.2), 0.06,
                 yaw_deg=a)
    k.ring("WallBand", "wall_frame", 0, 0, 6.4, 7.0, R - 0.25, R, sides=N)
    k.ring("WallCap", "rib", 0, 0, L.WALL_H - 0.6, L.WALL_H + 0.4, R - 0.6, R + 1.0, sides=N)
    # Portals: octagonal frames, stairs climbing out through the wall, sloped ceilings, side walls.
    s0, s1 = L.PORTAL_STAIR_R
    hw = L.PORTAL_W / 2
    for i, a in enumerate(L.PORTAL_ANGLES):
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        tx, tz = -sa, ca
        fr = R - 0.35
        for s in (-1, 1):
            k.vbox_c("Portal", "rib", (ca * fr + tx * s * (hw + 0.4), 1.8, sa * fr + tz * s * (hw + 0.4)), (0.7, 3.6, 0.8),
                     0.08, yaw_deg=a)
            k.col_box_c("PillarPortal", (ca * fr + tx * s * (hw + 0.4), 1.8, sa * fr + tz * s * (hw + 0.4)), (0.7, 3.6, 0.8),
                        yaw_deg=a)
            k.solid("Portal", "rib", [(ca * r + tx * s * t, y, sa * r + tz * s * t) for y in (L.G, 3.6)      # Sloped side.
                                      for r, t in ((R - 0.7, hw + 0.8), (R + 0.1, hw + 0.8), (R + 0.1, hw + 1.6))],
                    "PillarPortal")
            # Chamfered upper corners of the octagonal frame.
            k.vbox_c("Portal", "rib", (ca * fr + tx * s * (hw - 0.1), L.PORTAL_H - 0.55, sa * fr + tz * s * (hw - 0.1)),
                     (0.7, 0.8, 1.7), 0.06, yaw_deg=a, pitch_deg=0)
            k.vbox_c("PortalLamp", "lamp", (ca * (R - 0.75) + tx * s * (hw + 0.85), 2.2, sa * (R - 0.75) + tz * s * (hw + 0.85)),
                     (0.06, 1.4, 0.14), 0.0, yaw_deg=a)
        k.vbox_c("Portal", "rib", (ca * fr, L.PORTAL_H + 0.25, sa * fr), (0.7, 0.7, L.PORTAL_W - 0.6), 0.06, yaw_deg=a)
        k.vbox_c("Portal", "hazard", (ca * (R - 0.72), L.PORTAL_H - 0.05, sa * (R - 0.72)), (0.04, 0.3, L.PORTAL_W - 1.2),
                 0.0, yaw_deg=a)
        k.stairs_c(f"PortalStair{i}", "stair", (ca * s0, sa * s0), a, L.PORTAL_W, s1 - s0, L.G, L.M, edge_mat="guide", ramp=True)
        # Tunnel walls (lining) and the sloped ceiling: 4.8 m at the mouth, 7.5 m at the corridor.
        for s in (-1, 1):
            off = s * (hw + 0.15)
            # Same box as the collision. A larger collider showed through the lining as a seam,
            # and a bevelled lining let the eye into the mesh.
            k.vbox_c("PortalLining", "wall_frame", (ca * (s0 + s1) / 2 + tx * off, 3.8, sa * (s0 + s1) / 2 + tz * off),
                     (s1 - s0, 7.6, 0.3), 0.0, yaw_deg=a)
            k.col_box_c("PillarPortalLining", (ca * (s0 + s1) / 2 + tx * off, 3.8, sa * (s0 + s1) / 2 + tz * off),
                        (s1 - s0, 7.6, 0.3), yaw_deg=a)
        k.ramp("PortalCeil", "wall_frame", (ca * s0, L.PORTAL_H + 0.4, sa * s0), (ca * s1, L.CORRIDOR_TOP + 0.4, sa * s1),
               L.PORTAL_W + 0.6, thick=0.4, collide=False)
        k.hulls.append((k._unique("ClipPortal"), [to_bl(ca * r + tx * s * (hw + 0.3), y, sa * r + tz * s * (hw + 0.3))
                                                  for r, y0 in ((s0, L.PORTAL_H), (s1, L.CORRIDOR_TOP))
                                                  for s in (-1, 1) for y in (y0, y0 + 0.4)]))
        k.vbox_c("PortalLamp", "lamp", (ca * (s0 + 3.0), 6.0, sa * (s0 + 3.0)), (1.6, 0.06, 0.3), 0.0, yaw_deg=a)
    # Ring corridor behind the wall at 3 m.
    k.ring("Corridor", "plat_side", 0, 0, L.LOW_Y - 1.0, L.M - 0.08, c0, c1, sides=N)
    k.ring_deck("CorridorDeck", "plat", 0, 0, L.M - 0.08, L.M, c0, c1, sides=N)
    k.ring_collision("FloorCorridor", 0, 0, L.LOW_Y - 1.0, L.M, c0, c1, sides=N)
    k.ring("CorridorRoof", "wall_frame", 0, 0, L.CORRIDOR_TOP - 0.05, L.CORRIDOR_TOP + 0.65, s1 - 0.6, c1 + 1.1, sides=N, bevel=0.0)
    k.ring_ceiling("wall_frame", 0, 0, L.CORRIDOR_TOP - 0.05, s1 - 0.6, c1 + 1.1, N)
    k.ring_collision("WallCorridorRoof", 0, 0, L.CORRIDOR_TOP, L.CORRIDOR_TOP + 0.6, s1 - 0.5, c1 + 1.0, sides=N)
    k.ring("CorridorWall", "wall_frame", 0, 0, L.M - 0.3, L.CORRIDOR_TOP, c1, c1 + 1.0, sides=N)
    k.ring_collision("WallCorridor", 0, 0, L.M, L.CORRIDOR_TOP, c1, c1 + 1.0, sides=N)
    for i in range(48):
        a = i * 7.5
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        k.vbox_c("CorridorRib", "wall_frame", (ca * (c1 - 0.1), 5.2, sa * (c1 - 0.1)), (0.2, 4.4, 0.6), 0.03, yaw_deg=a)
        if i % 2:
            k.vbox_c("CorridorLamp", "lamp", (ca * (c0 + c1) / 2, L.CORRIDOR_TOP - 0.05, sa * (c0 + c1) / 2), (0.3, 0.05, 1.8),
                     0.0, yaw_deg=a)
        # Equipment of the bays on the outer wall, which has no doors. Within 0.2 m of the wall: visual only.
        b = a + 3.75
        cb, sb = math.cos(math.radians(b)), math.sin(math.radians(b))

        def bay(group, mat, y, off, size, along=0.0, bevel=0.02):
            r = c1 - off
            k.vbox_c(group, mat, (cb * r - sb * along, y, sb * r + cb * along), size, bevel, yaw_deg=b)
        bay("Cabinet", "wall_frame", L.M + 0.5, 0.0, (0.16, 1.0, 4.0))                      # Kick plate.
        bay("Cabinet", "wall_frame", 6.75, 0.08, (0.24, 0.22, 4.7), bevel=0.0)              # Cable tray.
        if i % 2 == 0:
            bay("CorridorLamp", "lamp", 5.3, 0.05, (0.14, 0.14, 2.4), bevel=0.0)
        elif i % 4 == 1:                                                                    # Switch cabinet.
            bay("Cabinet", "wall_frame", 4.95, 0.05, (0.26, 1.6, 1.8), bevel=0.04)
            bay("Cabinet", "teal_dim", 5.45, 0.19, (0.02, 0.1, 1.2), bevel=0.0)
        else:                                                                               # Risers from the tray.
            for o in (-0.7, -0.25, 0.7):
                bay("Cabinet", "wall_frame", 5.35, 0.05, (0.2, 2.7, 0.26), o, 0.05)


def wall_rooms(k):
    """Control rooms inside the outer wall (round 2): floor 3, curved stair to a gallery door."""
    R = L.R_WALL
    c0 = L.CORRIDOR[0]
    q0, q1 = L.ROOM_R
    s0, s1 = L.ROOM_STAIR_R
    top = L.ROOM_TOP
    def ring(group, mat, y0, y1, r0, r1, a0, a1, col=None, bevel=0.02):
        k.ring(group, mat, 0, 0, y0, y1, r0, r1, sides=N * 4, a0=a0, a1=a1, bevel=bevel)
        if col:                                      # Exact ends: square ones stand in the doors.
            k.ring_collision(col, 0, 0, y0, y1, r0, r1, sides=N * 2, a0=a0, a1=a1, exact_ends=True)
    for i, c in enumerate(L.ROOM_ANGLES):
        a0, a1 = c - L.ROOM_HALF, c + L.ROOM_HALF
        d_in = half_angle(L.ROOM_DOOR_W, R)
        di0, di1 = c + L.ROOM_DOOR - d_in, c + L.ROOM_DOOR + d_in
        d_out = half_angle(3.0, c0)
        do0, do1 = c - 8.0 - d_out, c - 8.0 + d_out
        # Extend square wall bottoms below the landing to hide the wall/floor seam.
        # Mass under the floor, the landing slab, the stair.
        ring("Wall", "wall_panel", L.G - 0.15, L.M - 0.06, q0, c0, a0, c + 4.0, "WallRoomBase", bevel=0.0)
        ring("Wall", "wall_panel", L.G - 0.15, L.M - 0.06, s1, c0, c + 4.0, a1, "WallRoomBase", bevel=0.0)
        k.ring_collision("FloorRoom", 0, 0, L.M - 0.06, L.M, q0, q1, sides=N * 2, a0=a0, a1=c + 4.0)
        k.ring_collision("FloorRoom", 0, 0, L.M - 0.06, L.M, s1, q1, sides=N * 2, a0=c + 4.0, a1=a1)
        k.ring_deck("WallRoomDeck", "plat", 0, 0, L.M - 0.06, L.M, q0, q1, sides=N * 4, a0=a0, a1=c + 4.0)
        k.ring_deck("WallRoomDeck", "plat", 0, 0, L.M - 0.06, L.M, s1, q1, sides=N * 4, a0=c + 4.0, a1=a1)
        ring("Landing", "plat", -0.5, L.G, R - 0.5, s1, c + 16.0, a1, "FloorRoomLanding", bevel=0.0)
        k.arc_stairs(f"RoomStair{i}", "stair", 0, 0, s0, s1, c + 16.0, c + 4.0, L.G, L.M, edge_mat="guide")
        mapscene.edge_ring(k, s1, L.M, c + 4.0, a1)      # No rail (owner 2026-12-26): it left 2.1 m beside the stair.
        # Inner wall (gallery face) with the door, outer wall with the corridor door, ceiling mass.
        ring("Wall", "wall_panel", L.G - 0.3, L.WALL_H, R, q0, a0, di0, "WallRoomIn")
        ring("Wall", "wall_panel", 3.6, L.WALL_H, R, q0, di0, di1, "WallRoomIn")
        for lo, hi in ((a0, do0), (do1, a1)):
            ring("Wall", "wall_panel", L.M, L.WALL_H, q1, c0, lo, hi, "WallRoomOut")
        ring("Wall", "wall_panel", L.M + 3.6, L.WALL_H, q1, c0, do0, do1, "WallRoomOut")
        ring("Wall", "wall_panel", top, L.WALL_H, q0, q1, a0, a1, "WallCeilRoom")
        k.ring_ceiling("wall_panel", 0, 0, top, q0, q1, N * 4, a0, a1)
        # Door frames and lamps.
        for e0, e1, y0, rr in ((di0, di1, L.G, (R - 0.1, q0 + 0.1)), (do0, do1, L.M, (q1 - 0.1, c0 + 0.1))):
            for e in (e0, e1):
                ring("Door", "rib", y0, y0 + 3.8, rr[0], rr[1], e - 0.5, e + 0.5)
            ring("Door", "lamp", y0 + 3.85, y0 + 3.95, rr[0], rr[1], e0, e1)
        # Interior: ceiling lamp strips, consoles (cover 1.2 m), screens on the outer wall.
        a = a0 + 3.0
        while a < a1 - 2.0:
            ring("RoomLamp", "lamp", top - 0.05, top, (q0 + q1) / 2 - 0.12, (q0 + q1) / 2 + 0.12, a, a + 2.5)
            a += 7.0
        for ang in (c - 15.0, c - 5.0):                  # Against the inner wall, 2.5 m clear of the stair head.
            ca, sa = math.cos(math.radians(ang)), math.sin(math.radians(ang))
            cc = (ca * (q0 + 0.5), L.M + 0.6, sa * (q0 + 0.5))
            k.vbox_c("Console", "wall_frame", cc, (1.0, 1.2, 2.6), 0.06, yaw_deg=ang)
            k.col_box_c("CoverConsole", cc, (1.0, 1.2, 2.6), yaw_deg=ang)
            k.vbox_c("Console", "teal_dim", (ca * (q0 + 1.02), L.M + 1.0, sa * (q0 + 1.02)), (0.04, 0.35, 2.2), 0.0, yaw_deg=ang)
        ring("RoomScreen", "teal_dim", L.M + 1.4, L.M + 2.6, q1 - 0.04, q1, c - 4.0, c + 2.0)
        m = math.radians(c)
        mapscene.light(k, f"Room{i}", "POINT", (math.cos(m) * 29.0, top - 0.8, math.sin(m) * 29.0), 700.0,
                       (0.85, 0.95, 1.0), 1.0)
        m = math.radians(c + 12.0)
        mapscene.light(k, f"RoomStair{i}", "POINT", (math.cos(m) * 28.0, 4.8, math.sin(m) * 28.0), 250.0,
                       (0.85, 0.95, 1.0), 0.5)


def gallery_cover(k):
    """Gallery cabinets (2.4 m blocking cover) against the wall and the outer canopy (round 2)."""
    for ang in L.CABINET_ANGLES:
        ca, sa = math.cos(math.radians(ang)), math.sin(math.radians(ang))
        c = (ca * L.CABINET_R, 1.2, sa * L.CABINET_R)
        k.vbox_c("Cabinet", "wall_frame", c, (1.4, 2.4, 2.6), 0.08, yaw_deg=ang)
        k.col_box_c("CoverCabinet", c, (1.4, 2.4, 2.6), yaw_deg=ang)
        k.vbox_c("Cabinet", "teal_dim", (ca * (L.CABINET_R - 0.71), 1.7, sa * (L.CABINET_R - 0.71)), (0.04, 0.5, 1.8), 0.0,
                 yaw_deg=ang)
        k.vbox_c("Cabinet", "hazard", (ca * (L.CABINET_R - 0.71), 0.3, sa * (L.CABINET_R - 0.71)), (0.04, 0.2, 2.4), 0.0,
                 yaw_deg=ang)
    r0, r1, y = L.CANOPY
    k.ring("Canopy", "wall_frame", 0, 0, y, y + 0.35, r0, r1 + 0.5, sides=N * 2)
    k.ring_ceiling("wall_frame", 0, 0, y, r0, r1 + 0.5, N * 2)
    k.ring_collision("WallCanopy", 0, 0, y, y + 0.35, r0, r1 + 0.5, sides=N * 2)
    k.ring("Canopy", "lamp", 0, 0, y - 0.04, y, r0 + 0.3, r0 + 0.45, sides=N * 2, bevel=0)
    for i in range(24):
        a = i * 15.0 + 7.5
        if min(abs((a - p + 180) % 360 - 180) for p in L.PORTAL_ANGLES) < 5:
            continue
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        k.ramp("CanopyBracket", "rib", (ca * (r1 - 0.1), y - 1.4, sa * (r1 - 0.1)), (ca * (r0 + 0.3), y, sa * (r0 + 0.3)), 0.3,
               thick=0.3, collide=False)


def portal_landmarks(k):
    """Round 2c: one piece of equipment over each portal (L.PORTAL_NAMES), mounted on the wall face between
    the portal head (PORTAL_H) and the dome ribs, so the six sectors read apart from the island. Visual
    only: everything sits within 1.6 m of the wall and above 5 m."""
    R = L.R_WALL
    for name, a in zip(L.PORTAL_NAMES, L.PORTAL_ANGLES):
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        tx, tz = -sa, ca

        def at(d, y, t):                             # d: metres in from the wall face, t: along the wall.
            return (ca * (R - d) + tx * t, y, sa * (R - d) + tz * t)

        if name == "PUMP":                          # Twin copper risers into a horizontal drum pump.
            for t in (-1.8, 1.8):
                k.pipe("LmPump", "copper", [at(0.6, 5.2, t), at(0.6, 9.6, t), at(-0.2, 9.6, t)], 0.34, flange_mat="flange",
                       flange_every=1.4)
            k.cyl("LmPump", "plat", at(1.1, 6.9, -1.3), at(1.1, 6.9, 1.3), 1.0, sides=24)
            for t in (-1.4, 1.4):
                k.cyl("LmPump", "flange", at(1.1, 6.9, t - 0.1), at(1.1, 6.9, t + 0.1), 1.12, sides=24)
        elif name == "CABLE":                       # Cable bundles fanning up from a junction box.
            k.vbox_c("LmCable", "plat", at(0.5, 5.9, 0.0), (1.8, 1.3, 0.9), 0.06, yaw_deg=a + 90.0)
            for i, t in enumerate((-3.0, -1.8, -0.6, 0.6, 1.8, 3.0)):
                k.pipe("LmCable", "copper", [at(0.5, 6.4, t * 0.25), at(0.45, 8.2 + 0.25 * abs(t), t), at(0.45, 9.6, t)],
                       0.14)                         # Up into the cable tray (it used to stop short of it).
            k.vbox_c("LmCable", "column_band", at(0.35, 9.6, 0.0), (7.0, 0.35, 0.6), 0.03, yaw_deg=a + 90.0)
        elif name == "FAN":                         # Round extract fan: pale housing, dark well, grille cross.
            k.cyl("LmFan", "plat", at(0.0, 7.0, 0.0), at(0.8, 7.0, 0.0), 1.8, sides=28)
            k.cyl("LmFan", "roof", at(0.8, 7.0, 0.0), at(0.82, 7.0, 0.0), 1.5, sides=28)
            for yaw in (0.0, 45.0, 90.0, 135.0):
                rr = math.radians(yaw)
                k.pipe("LmFan", "column", [at(0.86, 7.0 + math.sin(rr) * 1.5, math.cos(rr) * 1.5),
                                            at(0.86, 7.0 - math.sin(rr) * 1.5, -math.cos(rr) * 1.5)], 0.07)
            k.cyl("LmFan", "flange", at(0.82, 7.0, 0.0), at(1.0, 7.0, 0.0), 0.35, sides=16)
        elif name == "VALVE":                       # Copper header with a big dark-yellow hand wheel.
            # The header comes out of the wall and goes back into it (it used to end in the air at both ends).
            k.pipe("LmValve", "copper", [at(-0.2, 6.0, -3.2), at(0.7, 6.0, -3.2), at(0.7, 6.0, 3.2), at(-0.2, 6.0, 3.2)],
                   0.4, flange_mat="flange",
                   flange_every=1.6)
            k.cyl("LmValve", "flange", at(0.7, 6.0, 0.0), at(0.7, 7.8, 0.0), 0.14, sides=12)
            cx, _, cz = at(0.7, 0.0, 0.0)
            k.ring("LmValve", "hazard", cx, cz, 7.8, 7.98, 1.0, 1.2, sides=24)
            for yaw in (0.0, 60.0, 120.0):
                k.vbox_c("LmValve", "hazard", (cx, 7.89, cz), (2.1, 0.1, 0.12), 0.0, yaw_deg=a + yaw)
        elif name == "POWER":                       # Transformer: pale finned box with three white insulators on top.
            k.vbox_c("LmXfmr", "plat", at(0.75, 6.6, 0.0), (3.4, 2.6, 1.5), 0.08, yaw_deg=a + 90.0)
            for t in (-1.4, -0.7, 0.0, 0.7, 1.4):
                k.vbox_c("LmXfmr", "column", at(1.55, 6.6, t), (0.12, 2.3, 0.16), 0.0, yaw_deg=a + 90.0)
            for t in (-1.0, 0.0, 1.0):
                k.cyl("LmXfmr", "sign_paint", at(0.75, 7.9, t), at(0.75, 8.8, t), 0.16, sides=12)
        elif name == "HOIST":                       # Gantry beam out of the wall with a dark-yellow hook block.
            k.vbox_c("LmHoist", "truss", at(0.8, 9.0, 0.0), (1.6, 0.5, 0.5), 0.03, yaw_deg=a)
            k.vbox_c("LmHoist", "truss", at(0.3, 9.0, 0.0), (5.0, 0.45, 0.45), 0.03, yaw_deg=a + 90.0)
            k.cyl("LmHoist", "flange", at(1.4, 8.8, 0.0), at(1.4, 7.0, 0.0), 0.04, sides=6)
            k.vbox_c("LmHoist", "hazard", at(1.4, 6.6, 0.0), (0.7, 0.8, 0.7), 0.05, yaw_deg=a)
            k.vbox_c("LmHoist", "column", at(1.4, 5.95, 0.0), (0.15, 0.5, 0.4), 0.0, yaw_deg=a)


def dome(k):
    """Ribbed dome from the wall top to the column head; glazed upper band shows space (concept)."""
    R = L.R_WALL
    r_in = L.COLLAR_R[0] + 0.6
    for i in range(12):
        a = i * 30.0 + 15.0
        k.radial_arch("DomeRib", "rib", 0, 0, a, R + 0.4, r_in, L.WALL_H, L.DOME_TOP, 1.1, 1.0, segs=18)
    for i in range(12):
        a0, a1 = i * 30.0 + 15.0, i * 30.0 + 45.0
        k.dome_panel("Roof", "roof", 0, 0, a0, a1, R + 0.4, r_in, L.WALL_H, L.DOME_TOP, 0.0, 0.35, segs=3, asegs=4)
        k.dome_panel("DomeGlass", "glass", 0, 0, a0, a1, R + 0.4, r_in, L.WALL_H, L.DOME_TOP, 0.35, 1.05, segs=6, asegs=4,
                     thick=0.03)
        k.dome_panel("Roof", "roof", 0, 0, a0, a1, R + 0.4, r_in, L.WALL_H, L.DOME_TOP, 1.05, math.pi / 2, segs=4, asegs=4)
    for t in (0.35, 0.7, 1.05):
        a, b = R + 0.4 - r_in, L.DOME_TOP - L.WALL_H
        r = r_in + a * math.cos(t)
        y = L.WALL_H + b * math.sin(t)
        k.ring("DomeRing", "rib", 0, 0, y - 0.25, y + 0.25, r - 0.6, r, sides=N)


def build(k):
    materials(k)
    levels(k)
    bridges(k)
    column(k)
    column_insulators(k)
    wall_and_portals(k)
    wall_rooms(k)
    gallery_cover(k)
    portal_landmarks(k)
    dome(k)


def scene(k):
    a = math.radians(172.0)
    r = L.R_WALL - 0.08
    k.text("04 R1", (math.cos(a) * r, 4.6, math.sin(a) * r), 90.0 - 352.0, 1.8, "sign_paint")
    k.text("REACTOR", (math.cos(a) * r, 3.6, math.sin(a) * r), 90.0 - 352.0, 0.9, "sign_paint")
    for i, pa in enumerate(L.PORTAL_ANGLES):
        b = math.radians(pa + 9.0)
        k.text(f"A{i + 1}", (math.cos(b) * (r - 0.45), 5.4, math.sin(b) * (r - 0.45)), 90.0 - (pa + 9.0 + 180.0), 0.9,
               "sign_paint")
        k.text(L.PORTAL_NAMES[i], (math.cos(b) * (r - 0.45), 4.4, math.sin(b) * (r - 0.45)), 90.0 - (pa + 9.0 + 180.0),
               0.45, "sign_paint")
    mapscene.sun(k, (0.4, -0.75, 0.5), energy=4.0)
    teal = (0.45, 0.85, 0.9)
    for i in range(8):
        aa = math.radians(i * 45.0)
        mapscene.light(k, "Teal", "POINT", (math.cos(aa) * 5.0, 8.0 + (i % 3) * 5, math.sin(aa) * 5.0), 450.0, teal, 0.6)
    for i in range(6):
        aa = math.radians(i * 60.0 + 30.0)
        mapscene.light(k, "BandGlow", "POINT", (math.cos(aa) * 16.0, -2.4, math.sin(aa) * 16.0), 450.0, teal, 1.0)
        mapscene.light(k, "GalleryFill", "POINT", (math.cos(aa) * 23.0, 5.0, math.sin(aa) * 23.0), 700.0,
                       (1.0, 0.95, 0.88), 1.5)
        mapscene.light(k, "CorridorFill", "POINT", (math.cos(aa) * 34.0, 6.0, math.sin(aa) * 34.0), 250.0,
                       (1.0, 0.95, 0.88), 1.0)
    mapscene.light(k, "IslandFill", "POINT", (0.0, 12.0, 9.0), 1500.0, (1.0, 0.95, 0.9), 2.0)
    # Round 2c: the planet is the main backdrop only in dock, radiator and the tower top; here a distant one.
    mapscene.planet(k, (900, 500, -1400), 300.0, tilt_deg=-16.0)
    mapscene.asteroids(k, (-150, 120, -260), (90, 40, 40), n=10, size=(2.0, 6.0))
    mapscene.space_world()


VIEWS = {
    # Concept 04: high oblique over the south-west gallery, down a bridge toward the column.
    "concept": ((-11.5, 15.0, 21.0), (2.0, 1.0, -2.0), 14.0),
    "gallery": ((22.5, 1.7, 6.0), (-6.0, 3.0, -20.0), 16.0),
    "band": ((0.0, -2.3, 16.5), (14.0, -1.0, -6.0), 15.0),
    "portal": ((0.0, 4.7, -34.5), (0.0, 1.5, -12.0), 16.0),
    # Round 3 landmark checks (valve header, cable tray, pump risers).
    "valve": ((-13.0, 5.0, -7.5), (-21.65, 7.0, -12.5), 16.0),
    "cable": ((0.0, 5.0, 15.0), (0.0, 7.5, 25.0), 16.0),
    "pump": ((13.0, 5.0, 7.5), (21.65, 7.5, 12.5), 16.0),
    "island": ((6.0, 1.7, 8.5), (-14.0, 4.0, -10.0), 16.0),
    "room": ((29.0 * 0.94, 4.7, 29.0 * -0.342), (29.0 * 0.94, 3.6, 29.0 * 0.342), 13.0),
    "roomdoor": ((21.0, 1.7, 1.0), (25.0, 1.5, 7.9), 15.0),
    "roomstair": ((29.9, 4.7, -2.0), (26.0, 1.4, 9.5), 14.0),
    # Round 2b: the three bridges that differ (broken 60, covered 240, arched 300), from the island.
    "broken": ((3.0, 2.2, 5.0), (12.0, 0.0, 20.8), 15.0),
    "covered": ((-3.0, 2.2, -5.0), (-11.0, 1.0, -19.0), 15.0),
    "arched": ((3.0, 2.2, -5.0), (11.0, 1.0, -19.0), 15.0),
    # Round 2c: portal landmarks seen from the island.
    "gatesN": ((0.0, 2.0, -10.0), (0.0, 6.0, -26.0), 12.0),
    "gatesS": ((0.0, 2.0, 10.0), (0.0, 6.0, 26.0), 12.0),
}

mapscene.run("reactor2", L, build, VIEWS, scene, cutaway=("DomeRib", "Roof", "DomeGlass", "DomeRing", "CorridorRoof", "PortalCeil",
                                                          "Canopy", "CanopyBracket"),
             plan=(0.0, 0.0, 78.0))
