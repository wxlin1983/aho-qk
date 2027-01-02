"""Cargo Dock (dock2). Look and routes: docs/MAP_PLAN.md.
Layout numbers: tools/layouts/dock2.py. Run headless:

    blender -b -P tools/blender/maps/build_dock2.py -- [--render <dir>] [--views concept,...|all]
        [--samples N] [--res WxH] [--glb <file.glb>] [--save <file.blend>]

Around the main space (docs/MAP_PLAN.md): crew corridor, control rooms,
mezzanine canopy, broken aperture (live: maps/hazard.gd).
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
import dock2 as L  # noqa: E402

HX, HZ = L.HALF_X, L.HALF_Z


def materials(k):
    """Concept 03: slate steel, cool white floodlights, sand crates, faded white runway chevrons."""
    k.mat("floor", "#3E4145", metallic=0.35, roughness=0.65)
    k.mat("deck", "#4B4E53", metallic=0.4, roughness=0.6)
    k.mat("paint_white", "#B8B6AE", roughness=0.85)
    k.mat("paint_yellow", "#8C7A3A", roughness=0.8)
    k.mat("wall_frame", "#62666C", metallic=0.35, roughness=0.6)
    k.mat("wall_panel", "#4C5056", metallic=0.3, roughness=0.65)
    k.mat("plat", "#7E7C76", metallic=0.2, roughness=0.7)
    k.mat("plat_side", "#585A5D", metallic=0.3, roughness=0.65)
    k.mat("stair", "#A8A49A", metallic=0.1, roughness=0.75)
    mapscene.room_mats(k, wall="#5C6066", trim="#3E4146", ceil="#4A4D52")
    k.mat("rib", "#6A6D72", metallic=0.4, roughness=0.55)
    k.mat("roof", "#2E3033", metallic=0.3, roughness=0.7)
    k.mat("truss", "#45484C", metallic=0.5, roughness=0.55)
    k.mat("flood", "#E8F0FF", emission=1.5)                         # Cool white floodlights (theme #9FB0C0).
    k.mat("field", "#B8D0E8", metallic=0.0, roughness=0.0, alpha=0.04)   # Pressure field.
    k.mat("field_edge", "#C8DCF0", emission=0.6)


# ---------------------------------------------------------------- Floor and runway

CHASM = L.CHASM                             # (x0, x1, z0, z1) cut out of the floor.


def minus_chasm(x0, x1, z0, z1):
    """Rectangles covering x0..x1 / z0..z1 except the chasm."""
    cx0, cx1, cz0, cz1 = CHASM
    if cx1 <= x0 or cx0 >= x1 or cz1 <= z0 or cz0 >= z1:
        return [(x0, x1, z0, z1)]
    out = [(x0, x1, z0, max(z0, cz0)), (x0, x1, min(z1, cz1), z1),
           (x0, max(x0, cx0), max(z0, cz0), min(z1, cz1)), (min(x1, cx1), x1, max(z0, cz0), min(z1, cz1))]
    return [r for r in out if r[1] - r[0] > 0.01 and r[3] - r[2] > 0.01]


def floor(k):
    for x0, x1, z0, z1 in minus_chasm(-HX, HX, -HZ, HZ):
        k.block("Floor", "floor", x0, x1, -1.0, L.G - 0.08, z0, z1, bevel=0.0)
        k.col_box("FloorTop", x0, x1, L.G - 0.08, L.G, z0, z1)
    for x0, x1, z0, z1 in minus_chasm(-L.RAMP_X[0], L.RAMP_X[0], -HZ, HZ):
        k.plates("Deck", "deck", x0, x1, z0, z1, L.G)
    for s in (-1, 1):
        a, b = sorted((s * L.RAMP_X[0], s * L.END_X))
        k.plates("Deck", "deck", a, b, -HZ, L.RUNWAY_Z[0], L.G)
        k.plates("Deck", "deck", a, b, L.RUNWAY_Z[1], HZ, L.G)
    z0, z1 = L.RUNWAY_Z
    # Chevrons every 6 m pointing east, dashed yellow edge lines, drain grates along both edges.
    for x in range(-20, 21, 6):
        for s in (-1, 1):
            k.vbox_c("Chevron", "paint_white", (x - 0.9, L.G + 0.006, s * 1.6), (3.6, 0.012, 0.7), 0.0,
                     yaw_deg=-s * 35.0)
    for x in range(-21, 22, 3):
        for z in (z0 + 0.3, z1 - 0.3):
            k.vbox("RunLine", "paint_yellow", x, x + 1.6, L.G, L.G + 0.01, z - 0.12, z + 0.12, 0)
    for z in (z0 - 0.5, z1 + 0.5):
        if CHASM[2] < z + 0.35:
            continue                                   # The chasm edge replaces the south drain.
        mapscene.grate(k, "Drain", -L.RAMP_X[0], L.RAMP_X[0], z - 0.35, z + 0.35, L.G + 0.005, along="x")
    # End ramps 0 -> 3 m (the runway climbs onto the end platforms) with side stringers.
    for s in (-1, 1):
        a = (s * L.RAMP_X[0], L.G, 0.0)
        b = (s * L.RAMP_X[1], L.M, 0.0)
        k.ramp("RampEnd", "deck", a, b, z1 - z0, thick=3.2)
        for x in (s * 23.5, s * 25.5, s * 27.5):
            t = (abs(x) - L.RAMP_X[0]) / (L.RAMP_X[1] - L.RAMP_X[0])
            for zz in (-1.6, 1.6):
                k.vbox_c("Chevron", "paint_white", (x, L.G + 3 * t + 0.02, zz), (1.8, 0.012, 0.6), 0.0,
                         yaw_deg=(-1 if zz > 0 else 1) * 35.0 * s)
        for z in (z0 - 0.15, z1 + 0.15):
            k.ramp("RampEnd", "plat_side", (s * L.RAMP_X[0], L.G + 0.25, z), (s * L.RAMP_X[1], L.M + 0.25, z), 0.3,
                   thick=3.5, collide=False)


# ---------------------------------------------------------------- Ends, mezzanine, south bank

def ends(k):
    z0, z1 = L.RUNWAY_Z
    for s in (-1, 1):
        x0, x1 = sorted((s * L.END_X, s * HX))
        k.block("PlatEnd", "plat_side", x0, x1, L.G, L.M - 0.08, -HZ, HZ)
        k.col_box("PlatEndTop", x0, x1, L.M - 0.08, L.M, -HZ, HZ)
        k.plates("EndDeck", "plat", x0, x1, -HZ, HZ, L.M)
        xf = s * L.END_X
        # Front face panels and a guide strip on the open runway lip.
        for z in range(-17, 18, 3):
            if z0 - 1 < z < z1 + 1:
                continue
            k.vbox_c("EndPanel", "wall_panel", (xf - s * 0.06, 1.45, z), (0.12, 2.4, 2.4), 0.03)
        k.vbox("Guide", "guide", min(xf, xf - s * 0.12), max(xf, xf - s * 0.12), L.M - 0.08, L.M + 0.01, -HZ, HZ, 0)
        # Side stairs (south half) floor -> end platform.
        k.stairs_c("EndStair", "stair", (s * (L.END_X - 6.0), 10.5), 0.0 if s > 0 else 180.0, 4.0, 6.0, L.G, L.M,
                   edge_mat="guide")
        # Join the south bank to the stair flank: the old 1 m slot exactly matched the player's box width.
        # A visible 0.5 m apron removes opposing contacts that could pin a falling body between the two sides.
        ax0, ax1 = sorted((s * (L.END_X - 6.0), s * L.END_X))
        k.block("PlatBankApron", "plat_side", ax0, ax1, L.G - 0.2, L.WALKWAY_Y, 12.5, L.WALKWAY_Z[0], bevel=0.0)
        k.plates("BankApronDeck", "plat", ax0, ax1, 12.5, L.WALKWAY_Z[0], L.WALKWAY_Y + 0.01)
        # Upper deck: west on the north half, east on the south half; stair along the end wall.
        ux0, ux1 = sorted((s * L.END_UPPER, s * HX))
        uz0, uz1 = (-HZ, -4.0) if s < 0 else (4.0, HZ)
        k.block("PlatUpper", "plat_side", ux0, ux1, L.M, L.U - 0.08, uz0, uz1)
        k.col_box("PlatUpperTop", ux0, ux1, L.U - 0.08, L.U, uz0, uz1)
        k.plates("UpperDeck", "plat", ux0, ux1, uz0, uz1, L.U)
        sx = s * (HX - 2.0)                          # As wide as the deck: its corner stood 0.5 m out beside the stair.
        if s < 0:
            k.stairs_c("UpperStair", "stair", (sx, 2.0), 270.0, 4.0, 6.0, L.M, L.U, edge_mat="guide")
            mapscene.edge_line(k, ux1 - 0.06, ux1 - 0.06, uz0, uz1, L.U)
        else:
            k.stairs_c("UpperStair", "stair", (sx, -2.0), 90.0, 4.0, 6.0, L.M, L.U, edge_mat="guide")
            mapscene.edge_line(k, ux0 + 0.06, ux0 + 0.06, uz0, uz1, L.U)
        k.vbox_c("UpperPier", "wall_frame", (s * (L.END_UPPER + 0.3), (L.M + L.U) / 2, (uz0 + uz1) / 2),
                 (0.6, L.U - L.M, uz1 - uz0), 0.06)


def mezzanine(k):
    z0, z1 = L.MEZZ_Z
    x0, x1 = L.MEZZ_X
    k.block("PlatMezz", "plat_side", x0, x1, L.G, L.M - 0.08, z0, z1)
    k.col_box("PlatMezzTop", x0, x1, L.M - 0.08, L.M, z0, z1)
    k.plates("MezzDeck", "plat", x0, x1, z0, z1, L.M)
    # Face: recessed bays with lamps under the lip (concept: lit stair foot, balcony undersides).
    for x in range(int(x0) + 2, int(x1) - 1, 4):
        k.vbox_c("MezzBay", "wall_panel", (x + 0.0, 1.35, z1 + 0.05), (3.2, 2.3, 0.1), 0.03)
        k.vbox_c("MezzLamp", "flood", (x, 2.72, z1 + 0.1), (1.0, 0.06, 0.08), 0.0)
    k.vbox_c("MezzLip", "rib", ((x0 + x1) / 2, L.M - 0.15, z1 + 0.15), (x1 - x0, 0.3, 0.3), 0.04)
    open_x = [(a, b) for a, b, _ in L.MEZZ_STAIRS]
    edges = []
    cur = x0
    for a, b in sorted(open_x):
        edges.append((cur, a))
        cur = b
    edges.append((cur, x1 - 0.2))
    for a, b in edges:
        mapscene.edge_line(k, a, b, z1 - 0.06, z1 - 0.06, L.M)
    k.vbox("Guide", "guide", x1 - 0.12, x1, L.M - 0.08, L.M + 0.01, z0, z1, 0)     # S2 take-off lip.
    for a, b, dirn in L.MEZZ_STAIRS:
        start = (b, -11.75) if dirn == "west" else (a, -11.75)
        k.stairs_c("MezzStair", "stair", start, 180.0 if dirn == "west" else 0.0, 2.5, b - a, L.G, L.M,
                   edge_mat="guide")
    # South bank along the apertures.
    wz0, wz1 = L.WALKWAY_Z
    k.block("PlatWalkway", "plat_side", -L.END_X, L.END_X, L.G, L.WALKWAY_Y, wz0, wz1, bevel=0.04)
    k.plates("WalkDeck", "plat", -L.END_X, L.END_X, wz0, wz1, L.WALKWAY_Y + 0.01)
    for x in range(-28, 29, 4):
        k.vbox_c("WalkLamp", "flood", (x, L.WALKWAY_Y - 0.2, wz0 - 0.03), (0.9, 0.12, 0.05), 0.0)


def crates(k):
    for x, z, w, d, h, yaw in L.CRATES:
        mapscene.crate(k, x, z, w, d, h, yaw=yaw)
    for x, z in L.CRATE_TOPS:
        mapscene.crate(k, x + 0.2, z, 2.2, 2.0, 1.3, y=2.4, yaw=8.0)   # Second tier on the tall stacks.


# ---------------------------------------------------------------- Walls, apertures, roof

def shell_point(t, inset=0.0):
    """Inner surface of the hall cross-section: quarter ellipse from the walkway (t = 0, z = 18) to the
    roof (t = pi / 2, z = -10)."""
    a, b = 28.0 - inset, L.ROOF_Y - L.WALKWAY_Y - inset
    return -10.0 + a * math.cos(t), L.WALKWAY_Y + b * math.sin(t)


def walls(k):
    T = 1.0
    # North wall with the three corridor doors (3 m floor, 3.6 m high).
    cur = -HX - T
    for x in sorted(L.CORRIDOR_DOORS_X):
        k.block("WallN", "wall_frame", cur, x - 1.5, L.G - 0.3, L.ROOF_Y + 1, -HZ - T, -HZ)
        k.block("WallN", "wall_frame", x - 1.5, x + 1.5, L.G - 0.3, L.M, -HZ - T, -HZ)
        k.block("WallN", "wall_frame", x - 1.5, x + 1.5, L.M + 3.6, L.ROOF_Y + 1, -HZ - T, -HZ)
        door_frame(k, "x", x, L.M, -HZ + 0.06)
        cur = x + 1.5
    k.block("WallN", "wall_frame", cur, HX + T, L.G - 0.3, L.ROOF_Y + 1, -HZ - T, -HZ)
    for s in (-1, 1):
        x0, x1 = sorted((s * HX, s * (HX + T)))
        zd = L.CONTROL_DOORS_Z[s]
        k.block("WallEnd", "wall_frame", x0, x1, L.G - 0.3, L.ROOF_Y + 1, -HZ, zd - 1.5)
        k.block("WallEnd", "wall_frame", x0, x1, L.G - 0.3, L.U, zd - 1.5, zd + 1.5)
        k.block("WallEnd", "wall_frame", x0, x1, L.U + 3.6, L.ROOF_Y + 1, zd - 1.5, zd + 1.5)
        k.block("WallEnd", "wall_frame", x0, x1, L.G - 0.3, L.ROOF_Y + 1, zd + 1.5, HZ + 1)
        door_frame(k, "z", zd, L.U, s * (HX - 0.06))
        # Big cargo doors (closed) on the end walls. Round 2c: the west one is a heavy airlock, the east
        # one a loader head (see end_identity), so the two ends of the runway read apart.
        k.vbox_c("EndDoor", "wall_panel", (s * (HX - 0.05), 10.0, 0.0), (0.12, 8.0, 12.0), 0.04)
        if s > 0:
            for z in (-6.2, 6.2):
                k.vbox_c("EndDoor", "rib", (s * (HX - 0.15), 9.8, z), (0.3, 8.4, 0.6), 0.05)
            k.vbox_c("EndDoor", "hazard", (s * (HX - 0.12), 5.8, 0.0), (0.06, 0.4, 12.0), 0.0)
    # North wall: panels, pilasters every 8 m, copper mains along the top with drops (concept left).
    for x in range(-36, 37, 8):
        k.vbox_c("WallPilaster", "rib", (x, L.ROOF_Y / 2, -HZ + 0.17), (1.2, L.ROOF_Y, 0.34), 0.08)
        for y0, y1 in ((3.4, 8.6), (9.4, 14.0)):
            if y0 < 5 and any(x < d < x + 8 for d in L.CORRIDOR_DOORS_X):
                continue
            k.vbox("WallPanel", "wall_panel", x + 0.8, min(x + 7.2, HX), y0, y1, -HZ, -HZ + 0.12, 0.03)
    k.pipe("Pipe", "copper", [(-HX, 12.6, -HZ + 1.4), (HX, 12.6, -HZ + 1.4)], 0.8, flange_mat="flange", flange_every=4.0)
    for x in (-20.0, 12.0):
        k.pipe("Pipe", "copper", [(x, 12.6, -HZ + 1.4), (x, 12.6, -HZ + 2.6), (x, L.CANOPY[4] + 0.6, -HZ + 2.6)],
               0.5, flange_mat="flange")
    # Cross-section ribs every bay: north wall top across the roof and down the south side.
    for x in range(-36, 37, int(L.BAY)):
        k.arch("Rib", "rib", "z", float(x), -10.0, 56.0 + 1.0, L.ROOF_Y - L.WALKWAY_Y + 0.5, L.WALKWAY_Y - 0.0, 1.1,
               1.3, segs=20, t0=0.0, t1=math.pi / 2,
               collide_y=(L.M, L.U + 4.0) if abs(x) > L.END_X else None)            # Stands on the end platforms.
        k.vbox("Rib", "rib", x - 0.65, x + 0.65, L.ROOF_Y - 1.1, L.ROOF_Y + 0.5, -HZ, -10.0, 0.06)
        k.vbox("RibFoot", "rib", x - 0.9, x + 0.9, L.G, 1.6, HZ - 0.6, HZ + 0.6, 0.1)
        if abs(x) > L.END_X:
            k.vbox("RibFoot", "field_edge", x - 0.66, x + 0.66, 0.7, 0.8, HZ - 0.62, HZ - 0.58, 0.0)
            continue
        # On the south bank a fairing with sloped sides covers the rib up to above a jumping head: the bare rib let the
        # camera in, and a flat collision would stop people running along the apertures.
        y0 = L.WALKWAY_Y - 0.1
        pts = []
        for y, out in ((y0, 0.0), (2.0, 0.0), (3.5, 0.0), (4.3, 0.75)):       # The top slopes back into the rib.
            z = shell_point(math.asin(max(0.0, y - L.WALKWAY_Y) / (L.ROOF_Y - L.WALKWAY_Y)))[0]
            pts += [(x + s * hw, y, zz) for s in (-1, 1) for hw, zz in ((1.6 - out, z + 0.1), (0.85, z - 0.8 + out))]
        k.solid("RibFoot", "rib", pts, "PillarRibFoot")
        k.vbox("RibFoot", "field_edge", x - 0.6, x + 0.6, 0.7, 0.8, HZ - 0.83, HZ - 0.79, 0.0)
    # Pressure-field panes between the ribs (lower part) and solid roof panels above.
    tg = 0.95
    for x in range(-36, 36, int(L.BAY)):
        xc = x + L.BAY / 2
        if L.BROKEN_BAY[0] < xc < L.BROKEN_BAY[1]:   # Broken aperture: no field, hazard paint and beacons.
            mapscene.hazard_stripes(k, "VoidEdge", x + 0.7, x + L.BAY - 0.7, HZ, HZ + 0.8, L.WALKWAY_Y + 0.42, along="x")
            for xx in (x + 0.6, x + L.BAY - 0.6):
                k.vbox_c("VoidBeacon", "hazard", (xx, 2.6, HZ - 0.3), (0.3, 0.5, 0.3), 0.04)
                k.vbox_c("VoidBeacon", "field_edge", (xx, 3.2, HZ - 0.3), (0.2, 0.2, 0.2), 0.0)
            zz, yy = shell_point(tg, 0.05)
            k.vbox_c("FieldEdge", "hazard", (xc, yy, zz), (L.BAY - 1.2, 0.12, 0.12), 0.0)
        else:
            k.arch("Field", "field", "z", xc, -10.0, 56.0, L.ROOF_Y - L.WALKWAY_Y, L.WALKWAY_Y, 0.04, L.BAY - 1.2,
                   segs=10, t0=0.0, t1=tg)
        for t in (0.02, tg):                    # Faint glass-like edge lines (concept).
            if L.BROKEN_BAY[0] < xc < L.BROKEN_BAY[1]:
                continue
            zz, yy = shell_point(t, 0.05)
            k.vbox_c("FieldEdge", "field_edge", (xc, yy, zz), (L.BAY - 1.2, 0.05, 0.05), 0.0)
        k.arch("Roof", "roof", "z", xc, -10.0, 56.0 + 0.6, L.ROOF_Y - L.WALKWAY_Y + 0.3, L.WALKWAY_Y, 0.3, L.BAY + 0.02,
               segs=12, t0=tg, t1=math.pi / 2)
    k.vbox("Roof", "roof", -HX, HX, L.ROOF_Y + 0.3, L.ROOF_Y + 0.6, -HZ, -10.0, 0)
    k.vbox("Roof", "roof", -HX, HX, L.ROOF_Y + 0.5, L.ROOF_Y + 0.8, -11.0, -9.0, 0)      # Laps the seam to the curved part: the sun came through.
    # South sill under the apertures and the parapet rail.
    k.block("WallSill", "wall_frame", -HX, HX, L.G - 0.3, L.WALKWAY_Y + 0.4, HZ, HZ + 0.8)
    k.rail("FieldRail", "rail", [(L.BROKEN_BAY[1] + 0.3, HZ - 0.2), (L.END_X - 0.5, HZ - 0.2)], L.WALKWAY_Y + 0.4,
           why="boundary")
    # Collision: convex slabs along the curved shell (glass + roof) keep rocket jumps inside.
    n = 8
    b0, b1 = L.BROKEN_BAY
    for xa, xb, broken in ((-HX, b0, False), (b0, b1, True), (b1, HX, False)):
        for i in range(n):
            ta, tb = (math.pi / 2) * i / n, (math.pi / 2) * (i + 1) / n
            pts = []
            for t in (ta, tb):
                zi, yi = shell_point(t)
                zo, yo = shell_point(t, -0.5)
                for x in (xa, xb):
                    pts += [to_bl(x, yi, zi), to_bl(x, yo, zo)]
            if broken and i < 5:
                continue                         # Open to space: maps/hazard.gd kills whoever falls out.
            k.hulls.append((k._unique("Glass" if i < 5 else "Clip"), pts))
        if not broken:
            k.col_box("Glass", xa, xb, L.G, L.WALKWAY_Y + 1.0, HZ, HZ + 0.8)
    k.col_box("Clip", -HX, HX, L.ROOF_Y, L.ROOF_Y + 1, -HZ, -10.0)
    # Invisible shaft outside the broken aperture: everyone who leaves drops into the VoidBay hazard and
    # nobody lands on the outside of the hull.
    _, _, y_low, _, _, z_far = L.HAZARDS[0][2]
    y_top = shell_point((math.pi / 2) * 5 / n)[1]
    for xa, xb in ((b0 - 1.0, b0), (b1, b1 + 1.0)):
        k.col_box("Clip", xa, xb, y_low, L.WALKWAY_Y, HZ + 0.8, z_far)
        for i in range(5):
            pts = []
            for t in ((math.pi / 2) * i / n, (math.pi / 2) * (i + 1) / n):
                z, y = shell_point(t)
                for x in (xa, xb):
                    pts += [to_bl(x, y, z), to_bl(x, y, z_far)]
            k.hulls.append((k._unique("Clip"), pts))
    k.col_box("Clip", b0 - 1.0, b1 + 1.0, y_low, y_top + 1.0, z_far, z_far + 1.0)
    k.col_box("Clip", b0 - 1.0, b1 + 1.0, y_top, y_top + 1.0, shell_point((math.pi / 2) * 5 / n)[0], z_far)


def roof_trusses(k):
    """Ceiling trusses between ribs and the line of floodlights (concept: lamp boxes down the hall)."""
    for x in range(-36, 37, 8):
        for z in (-14.0, -6.0):
            y = L.ROOF_Y - 1.4
            k.vbox_c("Truss", "truss", (x, y, z), (0.5, 0.6, 8.0), 0.03)
    for z in (-14.0, -10.0, -6.0, -2.0):
        k.vbox("Truss", "truss", -HX, HX, L.ROOF_Y - 1.1, L.ROOF_Y - 0.7, z - 0.25, z + 0.25, 0.03)
    for x in range(-32, 33, 8):
        zz, yy = shell_point(1.25, 1.2)
        for z in (-6.0,):
            k.vbox_c("Flood", "truss", (x, L.ROOF_Y - 1.75, z), (1.6, 0.4, 1.1), 0.05)
            k.vbox_c("Flood", "flood", (x, L.ROOF_Y - 1.97, z), (1.3, 0.04, 0.8), 0.0)


def outside(k):
    """Exterior: hull lip below the apertures, cargo crane with a hanging container (visual only)."""
    k.vbox("Hull", "wall_frame", -HX - 4, HX + 4, -6.0, L.WALKWAY_Y, HZ + 0.8, HZ + 6.0, 0.1)
    k.vbox("Hull", "rib", -HX - 4, HX + 4, -3.0, -2.0, HZ + 6.0, HZ + 7.0, 0.1)
    # Crane tower (south-east) and boom running west above the container.
    tx, tz = 22.0, 40.0
    for dx in (-2.0, 2.0):
        for dz in (-2.0, 2.0):
            k.vbox_c("Crane", "truss", (tx + dx, 6.0, tz + dz), (0.8, 40.0, 0.8), 0.05)
    for y in range(-12, 26, 4):
        k.vbox_c("Crane", "truss", (tx, y, tz), (4.8, 0.4, 4.8), 0.03)
    k.vbox_c("Crane", "wall_frame", (tx, 27.0, tz), (6.0, 2.4, 6.0), 0.1)
    k.vbox_c("Crane", "wall_frame", (tx + 2.0, 29.5, tz), (3.0, 2.6, 3.0), 0.08)
    k.vbox_c("Crane", "flood", (tx - 3.05, 27.3, tz), (0.05, 0.4, 3.0), 0.0)
    for y in (24.6, 26.0):
        k.vbox("Crane", "truss", -6.0, tx + 6.0, y, y + 0.5, tz - 1.6, tz - 1.0, 0.03)
        k.vbox("Crane", "truss", -6.0, tx + 6.0, y, y + 0.5, tz + 1.0, tz + 1.6, 0.03)
    for x in range(-6, int(tx) + 6, 2):
        k.vbox_c("Crane", "truss", (x, 25.3, tz), (0.2, 1.8, 3.0), 0.0)
    cx = 4.0
    k.vbox_c("Crane", "wall_frame", (cx, 24.0, tz), (2.2, 1.2, 3.4), 0.06)
    for dz in (-0.6, 0.6):
        k.cyl("Crane", "truss", (cx, 23.4, tz + dz), (cx, 13.6, tz + dz), 0.05, sides=6)
    k.vbox_c("Crane", "paint_yellow", (cx, 13.3, tz), (1.6, 0.6, 1.6), 0.05)
    for dx in (-2.6, 2.6):
        k.cyl("Crane", "truss", (cx, 13.0, tz), (cx + dx, 11.6, tz), 0.05, sides=6)
    mapscene.crate(k, cx, tz, 6.0, 2.6, 2.6, y=9.0, name="CraneLoad")
    # Rock debris drifting outside.


def end_identity(k):
    """West end = heavy airlock (thick chamfered
    frame, circular pressure door, powered locking hub, seal lamps); east end = loader head with exposed grippers hanging
    over the end platform (bottom 9.65 m: 6.65 m over the 3 m deck). Frames and the loader have collision."""
    xw = -HX
    d = 0.5                                          # Frame depth into the hall.
    for z0, z1 in ((-7.4, -6.0), (6.0, 7.4)):        # Jambs.
        k.vbox("Airlock", "rib", xw, xw + d, 5.2, 14.6, z0, z1, 0.06)
        k.col_box("WallAirlock", xw, xw + d, 5.2, 14.6, z0, z1)
        for z, out in ((z0, -1), (z1, 1)):           # Sloped sides: people run along this wall on the upper deck.
            k.solid("Airlock", "rib", [(x, y, zz) for y in (5.2, 9.0) for x, zz in ((xw, z), (xw + d, z), (xw, z + out * d))],
                    "WallAirlock")
    k.vbox("Airlock", "rib", xw, xw + d, 13.6, 15.0, -7.4, 7.4, 0.06)       # Head.
    k.vbox("Airlock", "rib", xw, xw + 0.34, 5.2, 6.2, -7.4, 7.4, 0.06)      # Sill, at eye level from the stair: too shallow to look into.
    for z, y in ((-5.4, 13.0), (5.4, 13.0), (-5.4, 6.8), (5.4, 6.8)):       # Chamfered corners.
        sgn = 1 if (z < 0) == (y > 10) else -1
        dd = d if y > 10 else 0.34
        k.vbox_c("Airlock", "rib", (xw + dd / 2, y, z), (dd, 0.9, 2.2), 0.05, pitch_deg=45.0 * sgn)
    circular_airlock(k, xw)
    k.cyl("AirlockWheel", "flange", (xw + 0.2, 9.9, 0.0), (xw + 0.45, 9.9, 0.0), 1.3, sides=24)
    k.cyl("AirlockWheel", "wall_panel", (xw + 0.45, 9.9, 0.0), (xw + 0.5, 9.9, 0.0), 1.0, sides=24)
    # Round 3: a powered locking hub, not a hand wheel 10 m up. Its locking beam runs across both leaves into
    # the jambs, and the door is worked from a control panel on the 6 m deck beside it.
    k.vbox("AirlockWheel", "flange", xw + 0.2, xw + 0.34, 9.75, 10.05, -6.0, 6.0, 0.02)
    for z in (-5.6, 5.6):
        k.vbox_c("AirlockWheel", "flange", (xw + 0.3, 9.9, z), (0.2, 0.7, 0.5), 0.03)
    zp = L.CONTROL_DOORS_Z[-1] - 2.4                 # On the wall past the control room door (it hung in the doorway).
    k.vbox_c("Airlock", "rib", (xw + 0.12, 7.3, zp), (0.24, 1.1, 0.8), 0.03)
    k.vbox_c("AirlockLamp", "flood", (xw + 0.25, 7.45, zp), (0.02, 0.35, 0.55), 0.0)
    k.vbox_c("LoaderClaw", "paint_yellow", (xw + 0.25, 7.0, zp), (0.03, 0.18, 0.5), 0.0)
    mapscene.hazard_stripes(k, "AirlockSill", xw + 0.05, xw + 0.34, -7.4, 7.4, 6.2, along="z", width=0.7)
    for z in (-6.7, 6.7):
        k.vbox_c("AirlockLamp", "flood", (xw + d + 0.02, 10.0, z), (0.04, 6.0, 0.12), 0.0)

    # East loader head: gantry rails on the wall, a carriage, two gripper arms with open claws.
    xe = HX
    for y in (13.0, 14.2):
        k.vbox("Loader", "truss", xe - 0.9, xe, y, y + 0.5, -9.0, 9.0, 0.03)
    for z in (-9.0, -4.5, 0.0, 4.5, 9.0):           # Wall brackets holding the rails, end stops at both ends.
        k.vbox_c("Loader", "wall_frame", (xe - 0.25, 13.85, z), (0.5, 2.0, 0.4), 0.03)
    for z in (-9.2, 9.2):
        k.vbox_c("Loader", "hazard", (xe - 0.7, 13.85, z), (0.6, 1.9, 0.3), 0.03)
    k.vbox("Loader", "wall_frame", xe - 5.0, xe - 0.9, 12.2, 14.6, -3.2, 3.2, 0.1)           # Carriage.
    k.vbox("Loader", "hazard", xe - 5.03, xe - 4.98, 12.6, 13.0, -3.0, 3.0, 0.0)
    k.vbox("Loader", "truss", xe - 4.6, xe - 1.2, 14.6, 15.0, -2.6, 2.6, 0.03)
    for z in (-2.0, 2.0):
        k.vbox_c("Loader", "truss", (xe - 3.6, 11.5, z), (0.7, 1.6, 0.7), 0.05)                  # Arm.
        k.vbox_c("LoaderClaw", "paint_yellow", (xe - 3.6, 10.5, z), (2.4, 0.6, 1.0), 0.05)     # Claw body.
        for dx, sg in ((-1.05, 1), (1.05, -1)):                                               # Open fingers.
            k.vbox_c("LoaderClaw", "truss", (xe - 3.6 + dx, 10.0, z), (0.25, 0.8, 0.8), 0.03, yaw_deg=0.0)
            k.vbox_c("LoaderClaw", "truss", (xe - 3.6 + dx + sg * 0.15, 9.75, z), (0.5, 0.2, 0.8), 0.02)
    k.cyl("Loader", "flange", (xe - 2.4, 12.2, -2.8), (xe - 2.4, 12.2, 2.8), 0.22, sides=10)
    k.col_box("PlatLoader", xe - 5.0, xe, 9.65, 15.0, -3.2, 3.2)


def circular_airlock(k, xw):
    """Closed circular pressure door inside the existing rectangular frame (R5 dock B).
    Keep new faces within 0.245 m of the wall, behind the existing sill and jamb collision.
    The powered locking beam and reachable controls remain in end_identity()."""
    cy = 9.9
    k.vbox("Airlock", "wall_frame", xw + 0.1, xw + 0.12, 6.2, 13.6, -6.0, 6.0, 0.0)
    k.cyl("AirlockWheel", "wall_panel", (xw + 0.12, cy, 0.0), (xw + 0.18, cy, 0.0), 3.35, sides=32)
    # Faceted steel seal rim in the YZ plane, using the existing Airlock/rib batch.
    for i in range(32):
        aa, ab = (2.0 * math.pi * j / 32 for j in (i, i + 1))
        k.solid("Airlock", "rib", [(xw + d, cy + r * math.cos(a), r * math.sin(a))
                                   for d in (0.16, 0.24) for r in (3.3, 3.65) for a in (aa, ab)])
    k.vbox("Airlock", "roof", xw + 0.18, xw + 0.19, cy - 3.2, cy + 3.2, -0.025, 0.025, 0.0)
    for i in range(8):
        a = 2.0 * math.pi * (i + 0.5) / 8
        y, z = cy + 3.48 * math.cos(a), 3.48 * math.sin(a)
        k.cyl("AirlockWheel", "flange", (xw + 0.22, y, z), (xw + 0.245, y, z), 0.12, sides=8)


def crew_porticos(k):
    """Round 2c: each crew-corridor door onto the mezzanine gets a recessed portico (pylons, lintel, an
    inner stepped frame), so the way to the north corridor reads from the runway. Pylons have collision."""
    zf = -HZ
    for x in L.CORRIDOR_DOORS_X:
        for sgn in (-1, 1):
            c = (x + sgn * 2.3, (L.M + 7.4) / 2, zf + 0.45)
            k.vbox_c("Portico", "wall_frame", c, (0.8, 7.4 - L.M, 0.9), 0.08)
            k.col_box_c("PillarPortico", c, (0.8, 7.4 - L.M, 0.9))
            # Sloped jamb into the doorway and sloped outer side, so nobody running along the wall stops at a pylon.
            for a, b in ((1.9, 1.5), (2.7, 3.6)):
                k.solid("Portico", "rib", [(x + sgn * p, y, z) for y in (L.M, 7.0)
                                           for p, z in ((a, zf + 0.9), (a, zf), (b, zf))], "PillarPortico")
        k.vbox_c("Portico", "wall_frame", (x, 7.0, zf + 0.45), (5.4, 0.8, 0.9), 0.08)
        k.vbox_c("Portico", "rib", (x, L.M + 4.05, zf + 0.25), (3.8, 0.3, 0.5), 0.03)
        k.vbox_c("Portico", "paint_white", (x, 6.95, zf + 0.91), (2.6, 0.35, 0.02), 0.0)       # Blank sign band.
        k.vbox_c("PorticoLamp", "flood", (x, 6.55, zf + 0.6), (2.0, 0.06, 0.4), 0.0)


def freighter(k):
    """Round 2c: a docked bulk freighter silhouette outside the apertures (south), far enough to read as a
    shape, low poly. Visual only."""
    zc, yc = 95.0, 4.0
    k.vbox_c("Freighter", "wall_frame", (0.0, yc, zc), (110.0, 14.0, 22.0), 0.6)                # Hull.
    k.vbox_c("Freighter", "wall_panel", (0.0, yc + 9.0, zc), (90.0, 4.0, 18.0), 0.4)            # Upper deck.
    for x in range(-40, 41, 16):                                                              # Cargo pods.
        k.vbox_c("Freighter", "crate", (x, yc + 13.5, zc), (12.0, 5.0, 14.0), 0.3)
    k.vbox_c("Freighter", "rib", (-62.0, yc + 2.0, zc), (16.0, 10.0, 16.0), 0.8, pitch_deg=0.0)  # Bow block.
    k.vbox_c("Freighter", "wall_frame", (48.0, yc + 15.0, zc), (10.0, 9.0, 12.0), 0.3)          # Bridge.
    k.vbox_c("Freighter", "flood", (42.9, yc + 16.5, zc), (0.1, 0.8, 9.0), 0.0)
    for z in (-6.0, 6.0):                                                                      # Engines.
        k.cyl("Freighter", "truss", (55.0, yc, zc + z), (66.0, yc, zc + z), 4.5, sides=12)
        k.cyl("Freighter", "roof", (66.0, yc, zc + z), (66.5, yc, zc + z), 3.6, sides=12)
    for x in (-20.0, 20.0):                                                                    # Docking arms.
        k.vbox("Freighter", "truss", x - 1.0, x + 1.0, yc + 2.0, yc + 3.5, HZ + 7.0, zc - 11.0, 0.05)


def chasm(k):
    """A void chasm south of the runway (kill volume in the layout's HAZARDS), a Mega island on a pillar and a
    narrow railless bridge from the south bank."""
    cx0, cx1, cz0, cz1 = CHASM
    deep = -14.0
    k.block("ChasmWall", "wall_frame", cx0, cx1, deep, -1.0, cz0 - 1.0, cz0, bevel=0.0)
    k.block("ChasmWall", "wall_frame", cx0, cx1, deep, -1.0, cz1, cz1 + 1.0, bevel=0.0)
    for x0, x1 in ((cx0 - 1.0, cx0), (cx1, cx1 + 1.0)):
        k.block("ChasmWall", "wall_frame", x0, x1, deep, -1.0, cz0 - 1.0, cz1 + 1.0, bevel=0.0)
    # In the airlock sill's group: a batch of its own would exceed MESH_BUDGET.
    mapscene.hazard_stripes(k, "AirlockSill", cx0, cx1, cz0 - 0.5, cz0, L.G + 0.005, along="x")
    mapscene.hazard_stripes(k, "AirlockSill", cx0, cx1, cz1, cz1 + 0.5, L.WALKWAY_Y + 0.015, along="x")
    for xa, xb in ((cx0 - 0.5, cx0), (cx1, cx1 + 0.5)):
        mapscene.hazard_stripes(k, "AirlockSill", xa, xb, cz0, cz1, L.G + 0.015, along="z")
    ix0, ix1, iz0, iz1, top = L.ISLAND
    k.block("PlatIsland", "plat_side", ix0, ix1, deep, top - 0.08, iz0, iz1, bevel=0.04)
    k.col_box("PlatIslandTop", ix0, ix1, top - 0.08, top, iz0, iz1)
    mapscene.grate(k, "LoadGrate", ix0 + 0.3, ix1 - 0.3, iz0 + 0.3, iz1 - 0.3, top + 0.01)
    for za, zb in ((iz0, iz0 + 0.28), (iz1 - 0.28, iz1)):
        mapscene.hazard_stripes(k, "AirlockSill", ix0, ix1, za, zb, top + 0.012, along="x")
    for xa, xb in ((ix0, ix0 + 0.28), (ix1 - 0.28, ix1)):
        mapscene.hazard_stripes(k, "AirlockSill", xa, xb, iz0 + 0.28, iz1 - 0.28, top + 0.012, along="z")
    bx, bw = L.ISLAND_BRIDGE
    k.ramp("RampIslandBridge", "stair", (bx, L.WALKWAY_Y, cz1), (bx, top, iz1), bw, thick=0.3)
    rise, run = top - L.WALKWAY_Y, cz1 - iz1
    for i in range(4):                               # Stripes down both sides of the bridge, on its slope.
        t = (i + 0.5) / 4
        for s in (-1, 1):
            k.vbox_c("AirlockSill", "hazard" if i % 2 else "hazard_dark",
                     (bx + s * (bw / 2 - 0.12), L.WALKWAY_Y + rise * t + 0.012, cz1 - run * t),
                     (0.24, 0.02, math.hypot(rise, run) / 4), 0.0, pitch_deg=math.degrees(math.atan2(rise, run)))
    loading_well(k, deep)


def loading_well(k, deep):
    """Plausibility review 2026-12-25 (owner choice): the chasm reads as a cargo loading well. Containers come
    in from ships under the dock through a cargo port at the bottom (a pressure field like the hull apertures,
    see-through, not standable; the kill volume ends well above it), ride guide rails up the well walls, and an
    overhead travelling crane lifts them to the deck. The island is the well's service platform, braced to the
    walls below the kill plane (-3 m) so nothing crosses the jump space. Every part joins an existing
    (group, material) batch and none collides."""
    cx0, cx1, cz0, cz1 = CHASM
    ix0, ix1, iz0, iz1, top = L.ISLAND
    # Guide rails up both long walls every bay, with a work lamp near the top of every other one.
    x = cx0 + L.BAY / 2
    i = 0
    while x < cx1:
        for z, sz in ((cz0, 1.0), (cz1, -1.0)):
            k.vbox("Hull", "rib", x - 0.25, x + 0.25, deep, -0.4, min(z, z + sz * 0.25), max(z, z + sz * 0.25), 0.04)
            if i % 2 == 0:
                k.vbox_c("Flood", "flood", (x + 1.0, -1.6, z + sz * 0.04), (0.9, 0.12, 0.05), 0.0)
        x += L.BAY
        i += 1
    # Cross beams under the island (inside the kill volume) and struts from the island pillar to the walls.
    for y in (-6.0, -11.0):
        k.vbox("Hull", "rib", ix0 - 0.2, ix1 + 0.2, y - 0.4, y, cz0, cz1, 0.04)
    for z0, z1 in ((iz0, cz0), (iz1, cz1)):
        for xx in (ix0 + 0.6, ix1 - 0.6):
            k.ramp("Hull", "rib", (xx, -4.0, z0), (xx, -8.0, z1), 0.35, thick=0.35, collide=False)
    # Cargo port at the bottom: frame, edge glow and a pressure field across the well.
    k.vbox("Hull", "rib", cx0, cx1, deep, deep + 0.4, cz0, cz0 + 0.6, 0.04)
    k.vbox("Hull", "rib", cx0, cx1, deep, deep + 0.4, cz1 - 0.6, cz1, 0.04)
    for zz in (cz0 + 0.62, cz1 - 0.62):
        k.vbox_c("FieldEdge", "field_edge", ((cx0 + cx1) / 2, deep + 0.3, zz), (cx1 - cx0, 0.06, 0.06), 0.0)
    k.vbox("Field", "field", cx0, cx1, deep + 0.15, deep + 0.19, cz0 + 0.6, cz1 - 0.6, 0.0)
    # Overhead travelling crane: runway beams hung from the roof along both well edges, a bridge girder
    # across the well, a trolley, and a container on its hoist ropes 7.5 m up (clear of pad arcs and jumps).
    ry = 11.5
    for z in (cz0 - 0.3, cz1 + 0.3):
        k.vbox("Crane", "wall_frame", cx0, cx1, ry - 0.5, ry, z - 0.3, z + 0.3, 0.04)
        hx = cx0 + 2.0
        while hx < cx1:
            k.vbox_c("Crane", "wall_frame", (hx, (ry + L.ROOF_Y) / 2, z), (0.15, L.ROOF_Y - ry, 0.15), 0.0)
            hx += L.BAY
    gx = L.MONORAIL_X[-1]                       # At the west monorail; clear of the pads (x -14, 10), the island and the S3 line.
    k.vbox("Crane", "wall_frame", gx - 0.5, gx + 0.5, ry - 1.1, ry - 0.5, cz0 - 0.6, cz1 + 0.6, 0.04)
    for z in (cz0 - 0.3, cz1 + 0.3):
        k.vbox_c("FieldEdge", "hazard", (gx, ry - 0.3, z), (1.4, 0.4, 0.8), 0.02)       # End carriages.
    tz = (cz0 + cz1) / 2 + 1.0
    k.vbox_c("Crane", "wall_frame", (gx, ry - 1.4, tz), (1.6, 0.6, 1.8), 0.05)          # Trolley.
    k.vbox_c("Crane", "flood", (gx, ry - 1.72, tz), (0.8, 0.04, 0.8), 0.0)
    for dx in (-0.6, 0.6):
        k.vbox_c("Crane", "wall_frame", (gx + dx, (ry - 1.7 + 10.0) / 2, tz), (0.06, ry - 1.7 - 10.0, 0.06), 0.0)
    k.vbox_c("Crane", "wall_frame", (gx, 9.9, tz), (2.8, 0.2, 0.3), 0.02)               # Spreader.
    k.vbox_c("Crane", "wall_frame", (gx, 8.7, tz), (2.4, 2.4, 6.0), 0.08)               # Container.
    k.vbox_c("FieldEdge", "hazard", (gx, 8.7, tz - 3.02), (2.42, 2.42, 0.04), 0.0)


def monorails(k):
    """Plausibility review 2026-12-25: the end doors sit 6 m up over a 3 m platform, so cargo travels hanging. A monorail
    runs from each door over the runway and bends onto the bridge of the well crane (an underhung crane takes trolleys
    from such spurs). Visual only, at least 9.6 m up; every part joins a batch that exists."""
    ya, yb = L.MONORAIL_Y
    r, z_end = 3.5, CHASM[2] - 0.7                   # Bend radius; the crane's bridge starts at CHASM z0 - 0.6.

    def rail(a, b):
        """I-beam between two (x, z) points."""
        ln, yaw = math.hypot(b[0] - a[0], b[1] - a[1]), math.degrees(math.atan2(b[1] - a[1], b[0] - a[0]))
        c = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
        for grp, mat, y0, y1, w in (("FieldEdge", "hazard", ya, ya + 0.1, 0.5), ("Crane", "wall_frame", yb - 0.08, yb, 0.44),
                                    ("Crane", "wall_frame", ya + 0.1, yb, 0.12)):   # Painted below: gray is lost against the roof.
            k.vbox_c(grp, mat, (c[0], (y0 + y1) / 2, c[1]), (ln, y1 - y0, w), 0.0, yaw_deg=yaw)

    def hanger(x, z):
        top = shell_point(math.acos((z + 10.0) / 28.0), 0.9)[1]
        for dz in (-0.16, 0.16):
            k.vbox_c("Crane", "wall_frame", (x, (yb + top) / 2, z + dz), (0.12, top - yb, 0.1), 0.0)
        k.vbox_c("Crane", "wall_frame", (x, yb + 0.05, z), (0.5, 0.1, 0.6), 0.0)

    def trolley(x, drop):
        """Trolley under the rail at z = 0 with a hoist; drop: height of the spreader, or None for a bare hook."""
        for dx in (-0.45, 0.45):
            k.vbox_c("Crane", "wall_frame", (x + dx, ya + 0.12, 0.0), (0.5, 0.34, 0.6), 0.04)
        k.vbox_c("Crane", "wall_frame", (x, ya - 0.22, 0.0), (1.7, 0.36, 0.8), 0.05)
        k.vbox_c("FieldEdge", "hazard", (x, ya - 0.22, 0.0), (0.5, 0.38, 0.82), 0.0)
        if drop is None:
            return
        for dx in (-0.6, 0.6):
            k.vbox_c("Crane", "wall_frame", (x + dx, (ya - 0.3 + drop) / 2, 0.0), (0.06, ya - 0.3 - drop, 0.06), 0.0)
        k.vbox_c("LoaderClaw", "paint_yellow", (x, drop, 0.0), (5.6, 0.18, 0.34), 0.02)       # Empty spreader.
        for dx in (-2.7, 2.7):
            k.vbox_c("LoaderClaw", "paint_yellow", (x + dx, drop, 0.0), (0.26, 0.18, 2.2), 0.02)
            for dz in (-1.0, 1.0):
                k.vbox_c("LoaderClaw", "truss", (x + dx, drop - 0.12, dz), (0.2, 0.14, 0.2), 0.0)

    for s, xs in L.MONORAIL_X.items():
        door = s * (HX - (1.9 if s < 0 else 2.6))    # East: ends between the loader's two claws.
        x1 = xs + s * r
        rail((door, 0.0), (x1, 0.0))
        arc = [(x1 - s * r * math.sin(math.radians(a)), r - r * math.cos(math.radians(a))) for a in range(0, 91, 10)]
        for a, b in zip(arc, arc[1:]):
            rail(a, b)
        rail((xs, r), (xs, z_end))
        k.vbox_c("FieldEdge", "hazard", (xs, (ya + yb) / 2, z_end - 0.25), (0.6, yb - ya + 0.1, 0.3), 0.0)       # Interlock.
        for x in range(-36, 37, 8):                  # From every rib it passes.
            if min(door, x1) < x < max(door, x1):
                hanger(float(x), 0.0)
        hanger(xs, r + 0.2)
    # West: the last piece folds up, so that the airlock can close; its hinge and a stay.
    hx = -(HX - 1.9)
    k.vbox_c("FieldEdge", "hazard", (hx, yb + 0.02, 0.0), (0.3, 0.3, 0.6), 0.02)
    for w, h in ((0.44, 0.08), (0.12, 0.3)):
        k.vbox_c("Crane", "wall_frame", (hx - 0.05, yb + 0.85, 0.0), (h, 1.5, w), 0.0)
    trolley(-32.0, 9.75)
    trolley(HX - 3.6, None)


def build(k):
    materials(k)
    floor(k)
    chasm(k)
    ends(k)
    mezzanine(k)
    crates(k)
    walls(k)
    interiors(k)
    roof_trusses(k)
    outside(k)
    end_identity(k)
    monorails(k)
    crew_porticos(k)
    freighter(k)


def door_frame(k, along, c, y, face):
    """Frame and lamp for a 3 m wide, 3.6 m high door in a hall wall (`along` = axis of the wall)."""
    if along == "x":
        for e in (c - 1.65, c + 1.65):
            k.vbox_c("DoorFrame", "rib", (e, y + 1.9, face), (0.3, 3.8, 0.25), 0.04)
        k.vbox_c("DoorFrame", "rib", (c, y + 3.75, face), (3.6, 0.3, 0.25), 0.04)
        k.vbox_c("DoorFrame", "flood", (c, y + 4.0, face), (2.0, 0.08, 0.1), 0.0)
    else:
        for e in (c - 1.65, c + 1.65):
            k.vbox_c("DoorFrame", "rib", (face, y + 1.9, e), (0.25, 3.8, 0.3), 0.04)
        k.vbox_c("DoorFrame", "rib", (face, y + 3.75, c), (0.25, 0.3, 3.6), 0.04)
        k.vbox_c("DoorFrame", "flood", (face, y + 4.0, c), (0.1, 0.08, 2.0), 0.0)


def interiors(k):
    """Crew corridor (3 m) and the two control rooms (6 m) with their stair pits (round 2)."""
    cool = (0.82, 0.9, 1.0)
    x0, x1, z0, z1 = L.CORRIDOR
    k.block("FloorCorridor", "plat_side", x0, x1, L.G, L.M - 0.06, z0, z1, bevel=0.0)
    k.plates("CorridorDeck", "plat", x0, x1, z0, z1, L.M)
    k.col_box("FloorCorridorTop", x0, x1, L.M - 0.06, L.M, z0, z1)
    mapscene.room(k, "Corridor", x0, x1, z0, z1, L.M, 4.0, walls="nwe", light=900.0, light_color=cool)
    # One continuous line wall to wall (it used to be 7 m pieces with open 1 m gaps).
    k.pipe("CorridorPipe", "copper", [(x0, L.M + 3.4, z0 + 0.4), (x1, L.M + 3.4, z0 + 0.4)], 0.2)
    # Lamps, switch cabinets and kick plates in the bays between the pilasters. Within 0.2 m of the walls: visual only.
    step = (x1 - x0 + 0.8) / 23
    for i in range(23):
        xc = x0 - 0.4 + step * (i + 0.5)
        near = lambda side, d: any(s == side and abs(xc - x) < d for s, x in L.CORRIDOR_BAFFLES)
        if not near("n", 1.5):
            k.vbox_c("Cabinet", "wall_frame", (xc, L.M + 0.72, z0 + 0.04), (3.2, 0.9, 0.08), 0.02)
            if i % 2:
                k.vbox_c("RoomLamp", "lamp", (xc, L.M + 2.4, z0 + 0.03), (2.2, 0.14, 0.06), 0.0)
            elif i % 4 == 0:
                k.vbox_c("Cabinet", "wall_frame", (xc, L.M + 2.0, z0 + 0.09), (1.8, 1.5, 0.18), 0.04)
                k.vbox_c("Cabinet", "paint_yellow", (xc, L.M + 2.55, z0 + 0.185), (1.3, 0.12, 0.01), 0.0)
                k.vbox_c("Cabinet", "wall_frame", (xc + 0.5, L.M + 3.0, z0 + 0.08), (0.14, 0.7, 0.14), 0.02)
        if not near("s", 1.5) and not any(abs(xc - x) < 3.6 for x in L.CORRIDOR_DOORS_X):
            k.vbox_c("Cabinet", "wall_frame", (xc, L.M + 0.5, z1 - 0.04), (3.4, 1.0, 0.08), 0.02)
            k.vbox_c("RoomLamp", "lamp", (xc, L.M + 2.4, z1 - 0.03), (2.2, 0.14, 0.06), 0.0)
    for side, x in L.CORRIDOR_BAFFLES:
        # The free end is pointed: people cutting the corner slide off instead of stopping at a flat end.
        tip, wall, out = (z0 + L.BAFFLE_W, z0, 1.0) if side == "n" else (z1 - L.BAFFLE_W, z1, -1.0)
        neck = tip - out * 0.4
        k.vbox("CorridorBaffle", "room_wall", x - 0.2, x + 0.2, L.M - 0.15, L.M + 4.0, min(wall, neck), max(wall, neck), 0.03)
        k.col_box("WallCorridorBaffle", x - 0.2, x + 0.2, L.M, L.M + 4.0, min(wall, neck), max(wall, neck))
        k.solid("CorridorBaffle", "room_trim", [(px, y, pz) for y in (L.M, L.M + 4.0)
                                                for px, pz in ((x - 0.2, neck), (x + 0.2, neck), (x, tip))], "WallCorridorBaffle")
        zg = neck - out * 0.1
        k.vbox("CorridorBaffle", "guide", x - 0.23, x + 0.23, L.M + 1.0, L.M + 2.2, zg - 0.05, zg + 0.05, 0.0)
    pw = L.CONTROL_PIT_X
    for s, (rx0, rx1, rz0, rz1) in ((-1, L.CONTROL_W), (1, L.CONTROL_E)):
        px0, px1 = (rx0, rx0 + pw) if s < 0 else (rx1 - pw, rx1)
        fx0, fx1 = (px1, rx1) if s < 0 else (rx0, px0)
        sz1 = rz0 + 6.0
        k.block("FloorControl", "plat_side", px0, px1, L.G, L.M, rz0, sz1, bevel=0.0)
        xo = px0 - 0.4 if s < 0 else px1                 # Outer wall below the room beside the stair pit.
        k.block("WallControlPit", "room_wall", xo, xo + 0.4, L.M - 0.3, L.U, rz0, sz1, bevel=0.0)
        k.stairs(f"ControlStair{s}", "stair", px0, px1, rz0, sz1, L.M, L.U, "south", edge_mat="guide")
        k.block("FloorControl", "plat_side", fx0, fx1, L.G, L.U - 0.06, rz0, sz1, bevel=0.0)
        k.block("FloorControl", "plat_side", rx0, rx1, L.G, L.U - 0.06, sz1, rz1, bevel=0.0)
        k.col_box("FloorControlTop", fx0, fx1, L.U - 0.06, L.U, rz0, sz1)
        k.col_box("FloorControlTop", rx0, rx1, L.U - 0.06, L.U, sz1, rz1)
        k.plates("ControlDeck", "plat", fx0, fx1, rz0, sz1, L.U)
        k.plates("ControlDeck", "plat", rx0, rx1, sz1, rz1, L.U)
        xe = fx0 + 0.06 if s < 0 else fx1 - 0.06
        mapscene.edge_line(k, xe, xe, rz0, sz1, L.U)    # No rail (owner 2026-12-26): its end caught everybody on the stair.
        side = "e" if s < 0 else "w"
        walls = ("w" if s < 0 else "e") + "s" + side
        mapscene.room(k, f"Control{s}", rx0, rx1, rz0, rz1, L.U, 4.0, walls=walls,
                      doors={side: [(L.CONTROL_DOORS_Z[s], 3.0)]}, light=1100.0, light_color=cool)
        # Header where the corridor ceiling (7 m) meets the room ceiling (10 m).
        k.block("RoomWall", "room_wall", rx0 - 0.4, rx1 + 0.4, L.M + 4.0, L.U + 4.4, rz0 - 0.2, rz0 + 0.2, bevel=0.0)
        k.col_box("WallControlHeader", rx0 - 0.4, rx1 + 0.4, L.M + 4.0, L.U + 4.4, rz0 - 0.2, rz0 + 0.2)
        # The teleporter gate fills the end of the room from wall to wall (1.1 m beside it led nowhere).
        gx, gz = next((g[0], g[2]) for _, g, *_ in L.TELEPORTS if rx0 < g[0] < rx1)
        for xa, xb, za in ((rx0, gx - 1.7, gz - 0.4), (gx - 1.7, gx + 1.7, gz + 0.38), (gx + 1.7, rx1, gz - 0.4)):
            k.block("WallTeleSide", "room_wall", xa, xb, L.U, L.U + 4.0, za, rz1, bevel=0.0)
        # Consoles along the wall to the hall (cover) and a window strip over the upper deck.
        xc = rx1 - 0.5 if s < 0 else rx0 + 0.5
        for zc in ((-4.0,) if s < 0 else (rz0 + 9.0, 4.0)):        # Clear of the deck door and the teleporter.
            k.vbox_c("Console", "wall_frame", (xc, L.U + 0.6, zc), (1.0, 1.2, 2.8), 0.05)
            k.col_box_c("CoverConsole", (xc, L.U + 0.6, zc), (1.0, 1.2, 2.8))
            k.vbox_c("Console", "field_edge", (xc, L.U + 1.22, zc), (0.7, 0.03, 2.4), 0.0)
    # Mezzanine canopy.
    cx0, cx1, cz0, cz1, cy = L.CANOPY
    k.block("WallCanopy", "rib", cx0, cx1, cy, cy + 0.4, cz0, cz1, bevel=0.04)
    k.vbox("Canopy", "flood", cx0 + 0.5, cx1 - 0.5, cy - 0.04, cy, cz1 - 0.5, cz1 - 0.35, 0.0)
    for x in range(int(cx0) + 2, int(cx1), 4):
        k.ramp("CanopyBracket", "rib", (x, cy - 2.0, cz0 + 0.1), (x, cy, cz0 + 2.5), 0.3, thick=0.3, collide=False)
        mapscene.light(k, "CanopyLamp", "POINT", (x, cy - 0.6, (cz0 + cz1) / 2), 120.0, cool, 0.3)


def strip_crane_collision(k):
    """The hanging container is scenery: drop the collision crate() added for it."""
    k.cols = [c for c in k.cols if not c[0].startswith("CraneLoad")]


def scene(k):
    k.text("03 D4", (-HX + 3.0, 9.2, -HZ + 0.16), 0.0, 2.4, "sign_paint")
    k.text("CARGO DOCK", (-HX + 3.0, 7.9, -HZ + 0.16), 0.0, 1.1, "sign_paint")
    k.text("03 D4", (HX - 9.0, 9.2, -HZ + 0.16), 0.0, 2.4, "sign_paint")
    mapscene.sun(k, (-0.45, -0.45, -0.77), energy=5.0)
    cool = (0.82, 0.9, 1.0)
    for x in range(-32, 33, 8):
        mapscene.light(k, "Flood", "SPOT", (x, L.ROOF_Y - 2.2, -6.0), 2600.0, cool, 0.6).data.spot_size = math.radians(110)
    for x in range(-30, 31, 12):
        mapscene.light(k, "Fill", "POINT", (x, 6.0, -12.0), 600.0, cool, 1.5)
        mapscene.light(k, "Fill", "POINT", (x, 5.0, 12.0), 500.0, cool, 1.5)
    mapscene.light(k, "EndFill", "POINT", (-34.0, 7.0, 0.0), 700.0, cool, 1.5)
    mapscene.light(k, "EndFill", "POINT", (34.0, 7.0, 0.0), 700.0, cool, 1.5)
    mapscene.planet(k, (1100, 250, 1500), 1000.0, tilt_deg=-20.0)
    mapscene.asteroids(k, (0, 0, 160), (140, 40, 60), n=16, size=(1.5, 6.0))
    mapscene.space_world()


VIEWS = {
    "tele": ((-43.6, 7.7, -8.0), (-42.2, 7.4, 2.6), 15.0),
    "teleexit": ((40.6, 7.7, 1.0), (43.4, 6.4, 11.0), 15.0),
    # Concept 03: low wide view down the hall from the west end; mezzanine stair left, apertures right.
    "concept": ((-20.5, 1.8, -4.2), (20.0, 4.8, 1.5), 14.0),
    "mezz": ((-24.0, 4.7, -15.5), (28.0, 2.0, 0.0), 16.0),
    "walkway": ((26.0, 2.2, 16.3), (-20.0, 4.0, 4.0), 16.0),
    "end": ((34.0, 7.6, 14.0), (-20.0, 1.0, -4.0), 16.0),
    "corridor": ((-36.0, 4.7, -21.0), (20.0, 4.0, -21.0), 14.0),
    "control": ((42.2, 7.7, -10.0), (42.0, 6.5, 12.0), 14.0),
    "broken": ((-19.0, 2.4, 11.0), (-29.0, 0.8, 19.0), 15.0),
    "chasm": ((-24.0, 4.0, 4.0), (10.0, -2.0, 10.0), 15.0),
    "island": ((8.0, 3.0, -2.0), (0.0, 0.5, 11.0), 16.0),
    # Round 2c: the two ends, the crew porticos, the freighter.
    "airlock": ((-12.0, 4.2, 4.0), (-38.0, 9.0, 0.0), 15.0),
    "monorail": ((-22.0, 1.8, -4.0), (-4.0, 9.5, 6.0), 14.0),
    "loader": ((14.0, 4.2, -3.0), (38.0, 10.0, 0.0), 15.0),
    "portico": ((-8.0, 1.8, -6.0), (2.0, 5.0, -18.0), 15.0),
    "freighter": ((-10.0, 2.2, 13.0), (10.0, 8.0, 60.0), 14.0),
}


def build_all(k):
    build(k)
    strip_crane_collision(k)


def main():
    mapscene.run("dock2", L, build_all, VIEWS, scene, cutaway=("Roof", "Rib", "Truss", "Flood", "Field", "FieldEdge",
                                                               "Crane", "Pipe", "Ceil", "Canopy", "WallCanopy",
                                                               "CanopyBracket"), plan=(0.0, -2.0, 96.0))


if __name__ == "__main__":
    main()
