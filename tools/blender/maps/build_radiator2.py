"""Radiator Array (radiator2). Look and routes: docs/MAP_PLAN.md.
Layout numbers: tools/layouts/radiator2.py. Run headless:

    blender -b -P tools/blender/maps/build_radiator2.py -- [--render <dir>] [--views concept,...|all]
        [--samples N] [--res WxH] [--glb <file.glb>] [--save <file.blend>]

Around the main space (docs/MAP_PLAN.md): tunnels, duct, lane cover, void
gaps in the end walls (live: maps/hazard.gd).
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

import mapscene  # noqa: E402
from mapkit import to_bl  # noqa: E402
import radiator2 as L  # noqa: E402

HX, HZ = L.HALF_X, L.HALF_Z
RND = random.Random(11)


def materials(k):
    """Concept 06: muted slate-blue structural paint, steel-silver fin edges, dark crust rock."""
    k.mat("floor", "#4A4E55", metallic=0.35, roughness=0.65)
    k.mat("deck", "#575C64", metallic=0.4, roughness=0.6)
    k.mat("slate", "#56606E", metallic=0.35, roughness=0.6)         # Slate blue paint.
    k.mat("slate_dark", "#3C434E", metallic=0.4, roughness=0.6)
    k.mat("fin", "#9AA2AC", metallic=0.7, roughness=0.35)           # Steel-silver fins.
    k.mat("fin_dark", "#6E7680", metallic=0.6, roughness=0.4)
    k.mat("plat", "#7E838A", metallic=0.25, roughness=0.65)
    k.mat("stair", "#A6A8AA", metallic=0.1, roughness=0.75)
    mapscene.room_mats(k, wall="#4E5058", trim="#34363C", ceil="#3E4048")
    k.mat("orange_line", "#B0703A", roughness=0.7)                  # Concept's thin orange lane lines.


def tri_prism(k, group, mat, x0, x1, apex_y, z0, z1, base_y=0.0, collide_name=None):
    """Triangular prism along z: base from x0 to x1 at base_y, ridge at apex_y over the middle."""
    xm = (x0 + x1) / 2
    pts = [to_bl(x, y, z) for z in (z0, z1) for (x, y) in ((x0, base_y), (x1, base_y), (xm, apex_y))]
    bm = bmesh.new()
    for p in pts:
        bm.verts.new(p)
    bmesh.ops.convex_hull(bm, input=bm.verts)
    k._append(group, mat, bm)
    if collide_name:
        k.hulls.append((k._unique(collide_name), pts))


# ---------------------------------------------------------------- Ground, lanes, trench

# Side faces move back this far. Lip faces (the stair foot looks straight at them) move back past the
# 2.5 m stair clearance. The walk slab (y -0.6..0) stays; the bottom of a lip notch keeps a floor.
_NOTCH_LIP = 2.6


def _near(a, b):
    return abs(a - b) < 1e-3


def _subtract(rects, hole):
    hx0, hx1, hz0, hz1 = hole
    out = []
    for x0, x1, z0, z1 in rects:
        ix0, ix1 = max(x0, hx0), min(x1, hx1)
        iz0, iz1 = max(z0, hz0), min(z1, hz1)
        if ix1 - ix0 < 1e-4 or iz1 - iz0 < 1e-4:
            out.append((x0, x1, z0, z1))
            continue
        if ix0 - x0 > 1e-4:
            out.append((x0, ix0, z0, z1))
        if x1 - ix1 > 1e-4:
            out.append((ix1, x1, z0, z1))
        if iz0 - z0 > 1e-4:
            out.append((ix0, ix1, z0, iz0))
        if z1 - iz1 > 1e-4:
            out.append((ix0, ix1, iz1, z1))
    return out


def _emit_deck(k, xa, xb, za, zb):
    """Full deck cell, with a notch behind the foot of each trench stair. Beside the stair the deck face stays closed:
    the widened foot reaches it, and a notch there was a pocket that held a player in the air (map_wedge HANG)."""
    holes = []
    if _near(za, -12.0) and xb > 0.4 and xa < 4.6:
        holes.append((max(xa, 0.4), min(xb, 4.6), za, min(zb, za + _NOTCH_LIP)))
    if _near(zb, 12.0) and xb > -4.6 and xa < -0.4:
        holes.append((max(xa, -4.6), min(xb, -0.4), max(za, zb - _NOTCH_LIP), zb))
    rects = [(xa, xb, za, zb)]
    for hole in holes:
        rects = _subtract(rects, hole)
    for x0, x1, z0, z1 in rects:
        k.block("Floor", "floor", x0, x1, -4.5, L.G, z0, z1, bevel=0.0)
    for x0, x1, z0, z1 in holes:
        if x1 - x0 < 1e-4 or z1 - z0 < 1e-4:
            continue
        # Floor only, below the 0.7 m body ray, so the stair foot sees the back wall 2.6 m away
        # and not a slope in front of it. A walkable wedge there was a 0.9 m STAIR block.
        k.block("Floor", "floor", x0, x1, -4.5, -4.05, z0, z1, bevel=0.0)
        k.block("Floor", "floor", x0, x1, -0.6, L.G, z0, z1, bevel=0.0)


def ground(k):
    """Deck slab over the terrace with cuts: lane B trenches and stairwells open to the sky, tunnels and the
    duct roofed by the 0.6 m slab. Grid split so every piece is a box."""
    cuts = [(x0, x1, z0, z1, None) for x0, x1, z0, z1, _ in L.STAIRWELLS]
    cuts += [(x0, x1, z0, z1, None) for x0, x1, z0, z1 in L.TRENCHES]
    # The room wall stands outside this interior. A cut expanded by the wall thickness left the
    # jamb 0.4 m proud of the deck edge (passage_check SNAG). Cut the interior; the wall sits in the deck.
    cuts += [(x0, x1, z0, z1, -0.6) for x0, x1, z0, z1 in L.TUNNELS]
    d = L.DUCT
    cuts.append((d[0], d[1], d[2], d[3], -0.6))
    xs = sorted({-HX, HX} | {v for c in cuts for v in c[0:2]})
    zs = sorted({-HZ, HZ} | {v for c in cuts for v in c[2:4]})
    for xa, xb in zip(xs, xs[1:]):
        for za, zb in zip(zs, zs[1:]):
            xm, zm = (xa + xb) / 2, (za + zb) / 2
            cut = next((c for c in cuts if c[0] < xm < c[1] and c[2] < zm < c[3]), None)
            if cut is None:
                # Top matches the walk surface. The old 8 cm lip was collision with no mesh.
                # A ramp meeting a full-height deck face reads as a gap under 2 m: the body ray hits the
                # face, and the ramp itself closes the other side. Notch that face back and leave only a
                # slope below the ray, with the walk slab kept.
                _emit_deck(k, xa, xb, za, zb)
                continue
            k.block("FloorUnder", "slate_dark", xa, xb, -4.5, L.UNDER_Y, za, zb, bevel=0.0)
            if cut[4] is not None:
                k.block("Floor", "floor", xa, xb, cut[4], L.G, za, zb, bevel=0.0)
    holes = [c[:4] for c in cuts if c[4] is None]
    for x0, x1 in L.LANES:
        for za, zb in zip([L.BANK_Z[0]] + [h[3] for h in sorted(holes, key=lambda h: h[2]) if h[0] < x1 and h[1] > x0],
                          [h[2] for h in sorted(holes, key=lambda h: h[2]) if h[0] < x1 and h[1] > x0] + [L.BANK_Z[1]]):
            if zb - za > 0.5:
                k.plates("LaneDeck", "deck", x0, x1, max(za, L.BANK_Z[0]), min(zb, L.BANK_Z[1]), L.G + 0.02,
                         thick=0.018, bevel=0.0)
        for x in (x0 + 0.4, x1 - 0.4):              # Orange guide lines along each lane.
            k.vbox("LaneLine", "orange_line", x - 0.06, x + 0.06, L.G, L.G + 0.012, -HZ + 1, HZ - 1, 0)
    for z0, z1 in ((-HZ, L.BANK_Z[0]), (L.BANK_Z[1], HZ)):
        k.plates("PlazaDeck", "deck", -HX, HX, z0, z1, L.G + 0.02, thick=0.018, bevel=0.0)
    # Stairs, light strips and hazard lips around every opening.
    for i, (x0, x1, z0, z1, dirn) in enumerate(L.TRENCH_STAIRS + L.STAIRWELLS):
        k.stairs(f"UnderStair{i}", "stair", x0, x1, z0, z1, L.UNDER_Y, L.G, dirn, edge_mat="guide", ramp=True)
    for i, (x0, x1, z0, z1, dirn) in enumerate(L.TRENCH_STAIRS):
        inner, edge = (x0, -4.0) if x0 < 0 else (x1, 4.0)
        foot, up = (z1, -1.0) if dirn == "north" else (z0, 1.0)
        rise = (L.G - L.UNDER_Y) / (z1 - z0)
        k.solid(f"UnderStair{i}", "stair", [(x, y, foot + up * d) for x in (inner, edge) for d, y in (
            (-0.3, L.UNDER_Y - 0.3 * rise - 0.05), (0.0, L.UNDER_Y), (L.TRENCH_FOOT, L.UNDER_Y + L.TRENCH_FOOT * rise),
            (L.TRENCH_FOOT, L.UNDER_Y - 0.25), (-0.3, L.UNDER_Y - 0.25))], "RampUnderStairFoot")
    for x0, x1, z0, z1, dirn in L.STAIRWELLS:
        for x in (x0 - 0.06, x1 + 0.06):
            mapscene.edge_line(k, x, x, z0, z1, L.G)
        zl = z0 if dirn == "south" else z1                         # Deep end.
        mapscene.hazard_stripes(k, "WellEdge", x0, x1, zl - 0.3 if dirn == "south" else zl, zl if dirn == "south" else zl + 0.3,
                                L.G + 0.01, along="x", width=0.5)
    for (x0, x1, z0, z1), (sx0, sx1, _, _, dirn) in zip(L.TRENCHES, L.TRENCH_STAIRS):
        zl = z1 if dirn == "north" else z0                         # Edge where the stair is deep.
        ze = z0 if dirn == "north" else z1
        for x in (x0, x1):
            mapscene.edge_line(k, x, x, z0, z1, L.G)
        bx0, bx1 = next(b[:2] for b in L.TRENCH_BRIDGES if b[2] == z0)
        k.block("PlatTrenchBridge", "slate", bx0, bx1, L.G - 0.4, L.G, z0, z1, bevel=0.0)
        mapscene.grate(k, "TrenchGrate", bx0 + 0.1, bx1 - 0.1, z0, z1, L.G + 0.02, along="z")
        xi = bx1 if bx0 == x0 else bx0                             # Inner side of the bridge.
        mapscene.edge_line(k, xi, xi, z0, z1, L.G)
        for zz in (zl, ze):
            a, b = sorted((zz, zz + (0.4 if zz == z0 else -0.4)))
            mapscene.hazard_stripes(k, "TrenchEdge", x0, x1, a, b, L.G + 0.01, along="x", width=0.5)


def underground(k):
    """Tunnels and the lane-B duct: rooms with doors where the stairwells and trenches join."""
    y, h = L.UNDER_Y, L.UNDER_H
    warm = (1.0, 0.72, 0.45)
    for i, (x0, x1, z0, z1) in enumerate(L.TUNNELS):
        doors = {"n": [], "s": []}
        for wx0, wx1, wz0, wz1, dirn in L.STAIRWELLS:
            if wz1 <= z0 + 0.01:
                doors["n"].append(((wx0 + wx1) / 2, wx1 - wx0))
            elif wz0 >= z1 - 0.01:
                doors["s"].append(((wx0 + wx1) / 2, wx1 - wx0))
        for tx0, tx1, tz0, tz1 in L.TRENCHES:
            # The ramp used to end on the jamb. 2.4 m of opening past each side of the trench
            # leaves a flat slot beside the ramp instead of a face on the slope.
            span = tx1 - tx0 + 4.8
            if tz1 > z1 and tz0 < z1:
                doors["s"].append(((tx0 + tx1) / 2, span))
            if tz0 < z0 and tz1 > z0:
                doors["n"].append(((tx0 + tx1) / 2, span))
        mapscene.room(k, f"Tunnel{i}", x0, x1, z0, z1, y, h, walls="nsew", ceil=False, doors=doors, light=0)
        k.plates("TunnelDeck", "deck", x0, x1, z0, z1, y + 0.02)
        zc = (z0 + z1) / 2
        for x in (-12.0, 12.0):
            mapscene.light(k, "TunnelLamp", "POINT", (x, y + h - 0.5, zc), 260.0, warm, 0.3)
        for zz in (z0 + 0.5, z1 - 0.5):                            # Coolant mains along the walls.
            k.pipe("TunnelPipe", "copper", [(x0 + 0.3, y + h - 0.45, zz), (x1 - 0.3, y + h - 0.45, zz)], 0.25,
                   flange_mat="flange", flange_every=4.0)
        for x in range(int(x0) + 3, int(x1), 6):
            for zz in (z0 + 0.02, z1 - 0.02):
                k.vbox_c("TunnelLamp", "guide", (x, y + 2.6, zz), (1.2, 0.12, 0.04), 0.0)
    d = L.DUCT
    # Walls stop at the back of the deck notches (see _emit_deck). A wall run out to the trench lip
    # put a vertical end on the ramp bottom (1.5 m gap).
    mapscene.room(k, "Duct", d[0], d[1], -9.4, 9.4, y, h, walls="ew", ceil=False, light=500.0, light_color=warm)
    k.plates("DuctDeck", "deck", d[0], d[1], d[2], d[3], y + 0.02)
    k.pipe("DuctPipe", "copper", [(d[0] - 0.1, y + 0.35, -9.1), (d[0] + 0.3, y + 0.35, -9.1),
                                  (d[0] + 0.3, y + 0.35, 9.1), (d[0] - 0.1, y + 0.35, 9.1)], 0.25)


def cover(k):
    for x, z, w, dd, hh in L.COVER:
        mapscene.crate(k, x, z, w, dd, hh)


def ridges(k):
    """Flat-topped convex ridges across the outer lanes, standing on the deck
    (flat base at 0 m, so nothing reaches the tunnels below). Hazard stripes mark both crest edges.
    Plausibility review 2026-12-25 (owner choice): each ridge is an equipment hood over the coolant headers,
    in the hood modules' slate paint, with panel seams on the slopes; an open end shows an access hatch and
    two risers coming up from the tunnels into it. The slopes stay smooth to run on. Parts join existing
    (group, material) batches."""
    h = L.RIDGE_H
    for x0, x1, za, zb, flat in L.RIDGES:
        # Run on into the fin bank up to its slope: a vertical side there left a trench along the bank.
        x0, x1 = (bank_x(x, h + 0.1) if any(x in b for b in L.BANKS) else x for x in (x0, x1))
        s = (zb - za - flat) / 2
        profile = ((za, 0.0), (za + s, h), (zb - s, h), (zb, 0.0))
        pts = [to_bl(x, y, z) for x in (x0, x1) for z, y in profile]
        bm = bmesh.new()
        for p in pts:
            bm.verts.new(p)
        bmesh.ops.convex_hull(bm, input=bm.verts)
        k._append("HoodPost", "slate", bm)
        # Feet below the deck, like mapkit's stairs(ramp=True): walkers stop dead at a foot that is flush with the floor.
        sunk = 0.3 * h / s + 0.05
        k.hulls.append((k._unique("RampRidge"), pts + [to_bl(x, -sunk, z) for x in (x0, x1) for z in (za - 0.3, zb + 0.3)]))
        for z in (za + s, zb - s - 0.4):                 # Shares the stairwells' batch (MESH_BUDGET).
            mapscene.hazard_stripes(k, "WellEdge", x0, x1, z, z + 0.4, h + 0.01, along="x", width=0.5)
        # Panel seams across both slopes (flush strips, 0.02 m proud).
        ang = math.degrees(math.atan2(h, s))
        n = max(2, int(math.hypot(s, h) / 2.0))
        for i in range(1, n):
            t = i / n
            for zf, sign in ((za + s * t, -1.0), (zb - s * t, 1.0)):
                k.vbox_c("WallBankBase", "slate_dark", ((x0 + x1) / 2, h * t + 0.02, zf), (x1 - x0 - 0.2, 0.04, 0.14),
                         0.0, pitch_deg=sign * ang)
        # Open ends (not against a hood face, a catwalk stair or a fin bank): access hatch and two risers into the hood.
        zc = (za + zb) / 2
        for xe, d in ((x0, -1.0), (x1, 1.0)):
            if min(abs(abs(xe) - x) for x in (L.HOOD_X, L.HOOD_X - 3.0)) < 0.3 or any(b[0] <= xe <= b[1] for b in L.BANKS):
                continue
            k.vbox_c("WallBankBase", "slate_dark", (xe + d * 0.04, 1.0, zc), (0.08, 1.4, min(1.8, flat)), 0.02)
            k.vbox_c("BankLamp", "guide", (xe + d * 0.09, 1.78, zc), (0.03, 0.1, 1.2), 0.0)
            for dz in (-(flat / 2 + s * 0.45), flat / 2 + s * 0.45):
                k.pipe("HoodPipe", "copper", [(xe + d * 0.5, -0.2, zc + dz), (xe + d * 0.5, 0.5, zc + dz),
                                              (xe - d * 0.3, 0.5, zc + dz)], 0.18, flange_mat="flange")


# ---------------------------------------------------------------- Fin banks, hoods

BANK_BASE = 0.5              # Plinth height: one step.


def bank_x(edge, y):
    """The x where the bank slope that starts at a bank edge reaches height y."""
    x0, x1 = next(b for b in L.BANKS if edge in b)
    inward = 1.0 if edge == x0 else -1.0
    return edge + inward * (y - (BANK_BASE - 0.1)) * ((x1 - x0) / 2) / (L.BANK_TOP - (BANK_BASE - 0.1))


def fin_banks(k):
    """A-frame fin banks between the lanes. Players can run over them (owner 2026-12-25): the plinth is one step high
    and the slope 43 degrees. At 46 degrees, just over the walkable limit, everything standing next to a bank
    formed a crevice that held players (tools/map_wedge.gd found 19). Collision follows the fin edges; its foot is
    buried in the plinth, or the seam there stops walking players."""
    base = BANK_BASE
    z0, z1 = L.BANK_Z
    for x0, x1 in L.BANKS:
        xm = (x0 + x1) / 2
        # Base plinth with lamp slots, inner core, accordion fins every 0.8 m, ridge beam.
        k.block("WallBankBase", "slate_dark", x0, x1, L.G - 0.3, base, z0, z1, bevel=0.06)
        for z in range(int(z0) + 2, int(z1) - 1, 4):
            for x in (x0 - 0.01, x1 + 0.01):
                k.vbox_c("BankLamp", "guide", (x, 0.32, z), (0.03, 0.14, 0.9), 0.0)
        shed_z = L.SHED[3] if x0 > 0 else None          # East bank: shed covers z0..shed_z.
        if shed_z is None:
            tri_prism(k, "BankCore", "slate_dark", x0 + 0.5, x1 - 0.5, L.BANK_TOP - 0.4, z0, z1, base_y=base)
            k.hulls.append((k._unique("RampBank"), [to_bl(x, y, z) for z in (z0, z1)
                                                    for x, y in ((x0, base - 0.1), (x1, base - 0.1), (xm, L.BANK_TOP))]))
        else:
            # West slope stays walkable. The east slope is the shed: fill it up to the ceiling
            # so the slope is not a floor under a 1.8 m lid (passage_check HEAD).
            tri_prism(k, "BankCore", "slate_dark", x0 + 0.5, xm, L.BANK_TOP - 0.4, z0, shed_z, base_y=base)
            tri_prism(k, "BankCore", "slate_dark", x0 + 0.5, x1 - 0.5, L.BANK_TOP - 0.4, shed_z, z1, base_y=base)
            # Past the bank edge, so the end cap and the portal cheeks sit inside the shed
            # instead of sticking out of its wall.
            k.block("WallShed", "slate_dark", xm, x1 + 0.55, L.G - 0.3, L.SHED_H, z0 - 0.2, shed_z, bevel=0.0)
            k.hulls.append((k._unique("RampBank"), [to_bl(x, y, z) for z in (z0, shed_z)
                                                    for x, y in ((x0, base - 0.1), (xm, base - 0.1), (xm, L.BANK_TOP))]))
            k.hulls.append((k._unique("RampBank"), [to_bl(x, y, z) for z in (shed_z, z1)
                                                    for x, y in ((x0, base - 0.1), (x1, base - 0.1), (xm, L.BANK_TOP))]))
        z = z0 + 0.4
        while z < z1 - 0.2:
            fx1 = xm if shed_z is not None and z < shed_z else x1 - 0.1
            tri_prism(k, "Fin", "fin", x0 + 0.1, fx1, L.BANK_TOP, z - 0.04, z + 0.04, base_y=base)
            z += 0.8
        k.vbox("BankRidge", "slate", xm - 0.35, xm + 0.35, L.BANK_TOP - 0.35, L.BANK_TOP + 0.02, z0, z1, 0.03)
        for x in (x0 + 0.15, x1 - 0.15):
            k.vbox("BankRail", "fin_dark", x - 0.15, x + 0.15, base, base + 0.05, z0, z1, 0.02)
        # Diagonal chord beams on both slopes every 8 m (concept frame).
        for zz in range(int(z0), int(z1) + 1, 8):
            for xa in (x0 + 0.2, x1 - 0.2):
                k.ramp("BankFrame", "slate", (xa, base + 0.14, zz), (xm, L.BANK_TOP + 0.05, zz), 0.5, thick=0.5, collide=False)
        # End caps: thick slate frames (concept: chunky bank ends).
        for zz in (z0, z1):
            # Keep the cap inside the bank end. The old 0.7 m overhang left 2.3 m in both plazas.
            outer, inner = 0.15, 0.9
            za, zb = (zz - outer, zz + inner) if zz == z0 else (zz - inner, zz + outer)
            tri_prism(k, "BankEnd", "slate", x0 - 0.2, x1 + 0.2, L.BANK_TOP + 0.1, za, zb, base_y=0.3,
                      collide_name="RampBankEnd")
            zc = (za + zb) / 2
            k.vbox_c("BankEnd", "slate_dark", (xm, 0.9, zc), (x1 - x0 + 0.6, 1.8, zb - za), 0.0)
            k.col_box_c("WallBankEndBase", (xm, 0.9, zc), (x1 - x0 + 0.6, 1.8, zb - za))


HOOD_RECESS = 1.12           # The deepest relief part, the posts, stands 1.1 m proud of the relief face.


def hoods(k):
    """Outer hood modules with copper headers at the base. Round 2c (Codex review): the two sides read
    differently. West keeps the concept's arched bays with stacked horizontal louvres and twin headers;
    east has flat-topped bays with vertical baffles, diagonal braces and one large header. Collision is
    the same on both sides (wall block plus the pipe box).
    The whole relief (posts, arches, louvres, baffles) sits in a recess behind the collision face: it used to
    stand 1.1 m proud of it, over the catwalk stairs, and players climbing along the wall walked into it."""
    step = 8.0
    # The lower flight of every catwalk stair takes the place of the sills and headers behind it.
    runs = {s: sorted((zl + math.copysign(6.0, zh - zl), zl) for x0, _, zl, zh in L.CATWALK_STAIRS if x0 * s > 0)
            for s in (-1, 1)}
    for s in (-1, 1):
        face = s * L.HOOD_X
        back = s * HX
        k.col_box("WallHood", min(face, back), max(face, back), L.G - 0.3, 11.0, -HZ, HZ)
        rf = face + s * HOOD_RECESS                  # Relief face: the visual wall behind the posts.
        k.vbox("WallHood", "slate_dark", min(rf, back), max(rf, back), L.G - 0.3, 11.05, -HZ, HZ, bevel=0.0)
        # The relief sits behind the collision face, so a ray over the bays cleared every mesh
        # and still hit the hood. This cap closes that inner top edge; louvres stay below 9 m.
        k.vbox("WallHood", "slate_dark", min(face, rf), max(face, rf), 9.2, 11.05, -HZ, HZ, bevel=0.0)
        z = -HZ
        while z < HZ - 0.1:
            za, zb = z, z + step
            zc = (za + zb) / 2
            for zz in (za, zb):
                k.vbox_c("HoodPost", "slate", (rf - s * 0.4, 5.5, zz), (1.4, 11.0, 1.2), 0.12)
            if s < 0:
                k.arch("HoodArch", "slate", "z", rf - s * 0.45, zc, step + 1.2, 2.6, 9.0, 1.1, 1.3, segs=12)
                y = 1.6
                while y < 9.0:                       # Horizontal louvres stacked inside the arch.
                    k.vbox_c("HoodFin", "fin", (rf - s * 0.35, y, zc), (0.9, 0.12, step - 1.4), 0.02)
                    k.vbox_c("HoodFin", "fin_dark", (rf - s * 0.15, y - 0.12, zc), (0.5, 0.06, step - 1.4), 0.0)
                    y += 0.55
            else:
                k.vbox_c("HoodLintel", "slate", (rf - s * 0.5, 9.9, zc), (1.3, 1.4, step - 1.0), 0.1)
                zf = za + 1.0
                while zf < zb - 0.9:                 # Vertical baffles.
                    k.vbox_c("HoodBaffle", "fin", (rf - s * 0.35, 5.2, zf), (0.9, 7.2, 0.12), 0.02)
                    k.vbox_c("HoodBaffle", "fin_dark", (rf - s * 0.12, 5.2, zf + 0.12), (0.45, 7.2, 0.06), 0.0)
                    zf += 0.6
                for (y0, y1) in ((1.6, 5.2), (5.2, 8.8)):   # Diagonal braces across the bay (one X per half).
                    length = ((y1 - y0) ** 2 + (step - 1.4) ** 2) ** 0.5
                    ang = math.degrees(math.atan2(y1 - y0, step - 1.4))
                    for sign in (1, -1):
                        k.vbox_c("HoodBrace", "slate_dark", (rf - s * 0.85, (y0 + y1) / 2, zc), (0.2, 0.22, length),
                                 0.02, pitch_deg=sign * ang)
            for a, b in mapscene._spans(za + 0.6, zb - 0.6, [((r0 + r1) / 2, r1 - r0) for r0, r1 in runs[s]
                                                              if r0 < zb - 0.6 and r1 > za + 0.6])[0]:
                k.vbox_c("HoodSill", "slate_dark", (face - s * 0.6, 0.6, (a + b) / 2), (1.4, 1.2, b - a), 0.08)
            if not any(r0 - 0.8 < zc < r1 + 0.8 for r0, r1 in runs[s]):
                k.vbox_c("HoodLamp", "guide", (face - s * 1.31, 0.75, zc), (0.03, 0.16, 1.6), 0.0)
            z += step
        headers = ((1.6, 0.42), (2.5, 0.32)) if s < 0 else ((2.0, 0.62),)
        start = -HZ
        for r0, r1 in runs[s] + [(HZ, None)]:        # Headers run into the landing and restart past the stair foot.
            for y, r in headers:
                # Both ends turn into the hood face (the runs at the hall ends used to stop in the open).
                za_, zb_ = (start if start > -HZ else -HZ + 0.8), (r0 if r0 < HZ else HZ - 0.8)
                pts = [(rf, y, za_), (face - s * 1.6, y, za_), (face - s * 1.6, y, zb_), (rf, y, zb_)]
                k.pipe("HoodPipe", "copper", pts, r, flange_mat="flange", flange_every=4.0 if s < 0 else 8.0)
            # The box used to grow 0.7 m back toward the stair and left only 2.3 m at the foot.
            z_lo, z_hi = (start, r0) if start < r0 else (r0, start)
            ix = face - s * 2.1
            k.col_box("WallHoodPipe", min(face, ix), max(face, ix), L.G, 2.9, z_lo, z_hi)
            # Skin the walkway face and the top. A bare box around the round headers reads as a seam.
            k.vbox("WallHood", "slate_dark", min(ix, ix - s * 0.06), max(ix, ix - s * 0.06), L.G, 2.96, z_lo, z_hi, 0.0)
            k.vbox("WallHood", "slate_dark", min(face, ix), max(face, ix), 2.9, 2.96, z_lo, z_hi, 0.0)
            start = (r1 or 0.0) + 3.0             # Room to walk around onto the stair.


# ---------------------------------------------------------------- Catwalks and stairs

def catwalks(k):
    for i, (z0, z1) in enumerate(L.CATWALKS):
        spans = [(-L.HOOD_X, L.HOOD_X)]
        if i == 1:
            g0, g1 = L.CATWALK_GAP_X
            spans = [(-L.HOOD_X, g0), (g1, L.HOOD_X)]
        for x0, x1 in spans:
            k.block("PlatCatwalk", "slate", x0, x1, L.U - 0.45, L.U, z0, z1, bevel=0.0)
            mapscene.grate(k, "CatGrate", x0 + 0.15, x1 - 0.15, z0 + 0.15, z1 - 0.15, L.U + 0.02, along="x")
            stair_in = L.HOOD_X - 3.0                # The stairs arrive on the z1 side beyond this |x|: no edge line.
            mapscene.edge_line(k, x0, x1, z0 + 0.06, z0 + 0.06, L.U)
            mapscene.edge_line(k, max(x0, -stair_in), min(x1, stair_in), z1 - 0.06, z1 - 0.06, L.U)
            for x in range(int(math.ceil(x0)) + 1, int(x1), 3):
                leaf = i == 1 and min(abs(x - g) for g in L.CATWALK_GAP_X) < 3.6     # Below the stowed bridge leaf.
                k.vbox_c("CatLamp", "guide", (x, L.U - (0.73 if leaf else 0.46), (z0 + z1) / 2), (0.9, 0.04, 0.12), 0.0)
            # Truss girders under both edges.
            for z in (z0 + 0.15, z1 - 0.15):
                k.vbox("CatTruss", "slate_dark", x0, x1, L.U - 1.0, L.U - 0.45, z - 0.12, z + 0.12, 0.03)
        if i == 1:
            for x in L.CATWALK_GAP_X:
                k.vbox("Guide", "guide", x - 0.06, x + 0.06, L.U - 0.1, L.U + 0.01, z0, z1, 0)
            bridge_leaves(k, z0, z1)
        # Pylons on the bank ridges (concept: A-frame supports with a junction box).
        for bx0, bx1 in L.BANKS:
            xm = (bx0 + bx1) / 2
            k.vbox_c("CatPylon", "slate", (xm, L.U - 1.4, (z0 + z1) / 2), (1.6, 1.4, z1 - z0 + 0.6), 0.0)
            k.col_box_c("PillarPylon", (xm, L.U - 1.4, (z0 + z1) / 2), (1.6, 1.4, z1 - z0 + 0.6))
            for s in (-1, 1):
                k.ramp("CatPylon", "slate_dark", (xm + s * 3.6, 0.6, (z0 + z1) / 2), (xm + s * 0.6, L.U - 1.6, (z0 + z1) / 2),
                       0.5, thick=0.5, collide=False)
    # Stair runs (0 -> 3 landing -> 6) along the outer hood faces.
    for x0, x1, zl, zh in L.CATWALK_STAIRS:
        sgn = -1 if zh < zl else 1
        za, zb = zl, zl + sgn * 6.0
        zc = zb + sgn * 1.5
        k.stairs(f"CatStairA", "stair", x0, x1, min(za, zb), max(za, zb), L.G, L.M,
                 "north" if sgn < 0 else "south", edge_mat="guide")
        k.block("PlatCatLanding", "plat", x0, x1, L.G, L.M, min(zb, zc), max(zb, zc))
        k.stairs(f"CatStairB", "stair", x0, x1, min(zc, zh), max(zc, zh), L.M, L.U, "north" if sgn < 0 else "south",
                 edge_mat="guide")


def bridge_leaves(k, z0, z1):
    """Why the south catwalk has a gap: a sliding bridge, open. Each half is stowed under the deck with its nose showing; closed,
    the two halves meet on the pylon in the middle. Visual only, no foothold: the nose sticks out 0.25 m."""
    g0, g1 = L.CATWALK_GAP_X
    zm = (z0 + z1) / 2
    ya, yb = L.U - 0.7, L.U - 0.47                     # Between the truss girders; the pylon ends at ya.
    for x, s in ((g0, 1), (g1, -1)):                   # s: toward the gap.
        def box(mat, xa, xb, y0, y1, za, zb, bevel=0.02):
            k.vbox("CatTruss", mat, *sorted((x + s * xa, x + s * xb)), y0, y1, za, zb, bevel)
        box("plat", -3.2, 0.22, ya, yb, z0 + 0.32, z1 - 0.32)                              # Stowed leaf.
        for i in range(8):                                                                 # Its striped nose.
            w = (z1 - z0 - 0.64) / 8
            box("hazard" if i % 2 else "hazard_dark", 0.22, 0.25, ya, yb, z0 + 0.32 + i * w, z0 + 0.32 + (i + 1) * w, 0.0)
        for zz in (zm - 0.8, zm + 0.8):                                                    # Rams that push it out.
            k.cyl("CatTruss", "slate_dark", (x - s * 3.4, ya - 0.14, zz), (x - s * 1.4, ya - 0.14, zz), 0.12, sides=12)
            k.cyl("CatTruss", "fin", (x - s * 1.4, ya - 0.14, zz), (x - s * 0.1, ya - 0.14, zz), 0.06, sides=10)
            box("slate_dark", -0.2, 0.0, ya - 0.26, ya, zz - 0.14, zz + 0.14)
        for zz in (z0 - 0.06, z1 + 0.06):                                                  # Drive housings on the girders.
            box("slate_dark", -2.0, -0.7, L.U - 0.95, L.U - 0.2, zz - 0.1, zz + 0.1, 0.03)
        box("slate_dark", -0.75, -0.08, L.U, L.U + 0.03, z0 + 0.14, z1 - 0.14, 0.0)        # End plate with two latch sockets.
        for zz in (zm - 0.9, zm + 0.9):
            box("fin", -0.55, -0.15, L.U + 0.02, L.U + 0.036, zz - 0.14, zz + 0.14, 0.0)
    xm = (g0 + g1) / 2                                 # Bearing plates on the pylon, one per leaf.
    for s in (-1, 1):
        k.vbox("CatTruss", "fin", *sorted((xm + s * 0.1, xm + s * 0.7)), ya, ya + 0.03, z0 + 0.3, z1 - 0.3, 0.0)


def corners(k):
    for i, (x0, x1, z0, z1) in enumerate(L.CORNERS):
        k.block("PlatCorner", "slate_dark", x0, x1, L.G, L.M, z0, z1, bevel=0.0)
        mapscene.grate(k, "CornerGrate", x0 + 0.3, x1 - 0.3, z0 + 0.3, z1 - 0.3, L.M + 0.02)
        if i == 0:      # South-west: stair down to the plaza heading east. Narrower so the end wall is 2.4 m away.
            k.stairs("CornerStair", "stair", x1, x1 + 6.0, z0, z0 + 2.6, L.G, L.M, "west", edge_mat="guide", bevel=0.0)
            mapscene.edge_line(k, x0 + 3.0, x1, z0 + 0.06, z0 + 0.06, L.M)
        else:
            k.stairs("CornerStair", "stair", x0 - 6.0, x0, z1 - 2.6, z1, L.G, L.M, "east", edge_mat="guide", bevel=0.0)
            mapscene.edge_line(k, x0, x1 - 3.0, z1 - 0.06, z1 - 0.06, L.M)


def lane_identity(k):
    """Round 2b: lane B pump deck (3 m) and the lane C service shed, so the three lanes read differently."""
    x0, x1, z0, z1 = L.PUMP_DECK
    x0 = bank_x(x0, L.M + 0.1)                       # Joins the fin bank, no trench between them.
    k.block("PlatPumpDeck", "slate_dark", x0, x1, L.G, L.M, z0, z1, bevel=0.0)
    k.plates("PumpDeckTiles", "deck", x0, x1, z0, z1, L.M + 0.02, thick=0.018, bevel=0.0)
    sx0, sx1, sz0, sz1, dirn = L.PUMP_STAIR
    k.stairs("PumpStair", "stair", sx0, sx1, sz0, sz1, L.G, L.M, dirn, edge_mat="guide", ramp=True)
    mapscene.edge_line(k, x1 - 0.06, x1 - 0.06, z0, z1, L.M)
    mapscene.edge_line(k, sx1, x1, z0 + 0.06, z0 + 0.06, L.M)
    k.vbox("Guide", "guide", x0, x1, L.M - 0.04, L.M + 0.01, z1 - 0.12, z1, 0)
    x, z, w, d, h = L.PUMP_STEP
    mapscene.crate(k, x, z, w, d, h)
    x, z, w, d, h = L.PUMP_HOUSING
    k.vbox_c("PumpHousing", "slate", (x, L.M + h / 2, z), (w, h, d), 0.12)
    k.col_box_c("CoverPump", (x, L.M + h / 2, z), (w, h, d))
    k.cyl("PumpPipe", "copper", (x, L.M + h, z), (x, L.M + h + 1.2, z), 0.35, sides=16)
    k.vbox_c("PumpLamp", "guide", (x + w / 2 + 0.02, L.M + h - 0.3, z), (0.04, 0.12, d - 0.4), 0.0)
    # Round 2c (Codex review): the deck sits on a heavy cooling manifold instead of plain legs. Round 3 (Codex
    # 2d review): the header used to hang 0.38 m into the ground passage with its bottom at 1.9 m, so jumping
    # players hit it. It now lies against the deck's east face, top under the deck edge, sticking out at most
    # 0.25 m (MAP_PIPELINE rule); the deck block is the collision, so no separate boxes. The risers run down
    # the same face near both ends.
    xm, rm = x1 - 0.15, 0.4
    ym = L.M - 0.08 - rm - 0.05
    k.pipe("PumpManifold", "copper", [(xm, -0.3, z0 + 0.7), (xm, ym, z0 + 0.7), (xm, ym, z1 - 0.7), (xm, -0.3, z1 - 0.7)],
           rm, flange_mat="flange", flange_every=1.8)
    for zz in (z0 + 2.0, (z0 + z1) / 2, z1 - 2.0):          # Clamp straps on the deck face.
        k.vbox_c("PumpSaddle", "slate_dark", (x1 + 0.03, ym, zz), (0.24, 0.9, 0.3), 0.03)
    # Lane C shed: wall on the bank side and against the hood, open north (stairwell inside), door south.
    x0, x1, z0, z1 = L.SHED
    mapscene.room(k, "Shed", x0, x1, z0, z1, L.G, L.SHED_H, walls="wes", doors={"s": [L.SHED_SOUTH_DOOR]},
                  light=900.0, light_color=(1.0, 0.86, 0.7), ceil_bevel=0.0)
    mapscene.hazard_stripes(k, "ShedEdge", x0, x1, z0, z0 + 0.5, L.SHED_H + 0.41, along="x", width=0.5)
    k.vbox("Guide", "guide", x0, x1, L.SHED_H - 0.35, L.SHED_H - 0.25, z0 - 0.45, z0 - 0.4, 0)
    # Round 2c: entrance silhouette on the south door: a deep awning on brackets with a hazard fascia.
    dx, dw = L.SHED_SOUTH_DOOR
    k.vbox("ShedAwning", "slate", dx - dw / 2 - 0.8, dx + dw / 2 + 0.8, 3.35, 3.7, z1, z1 + 1.8, 0.05)
    k.vbox("ShedAwning", "hazard", dx - dw / 2 - 0.8, dx + dw / 2 + 0.8, 3.2, 3.35, z1 + 1.65, z1 + 1.8, 0.0)
    k.vbox("ShedAwning", "lamp", dx - dw / 2, dx + dw / 2, 3.32, 3.35, z1 + 0.6, z1 + 0.75, 0.0)
    for xb in (dx - dw / 2 - 0.5, dx + dw / 2 + 0.5):
        k.ramp("ShedAwningBracket", "slate_dark", (xb, 2.2, z1 + 0.05), (xb, 3.35, z1 + 1.6), 0.2, thick=0.2, collide=False)


def exit_portals(k):
    """Round 2c: every way down to the tunnels gets a frame in its lane's language at the top and at the
    bottom, with the lane letter, so the lane reads from the road and from underground. A = louvred lintel
    (like the west hoods), B = copper pipe arch over the trench (the pump lane), C = baffled lintel with a
    hazard band (the service lane). Posts collide."""
    def frame(lane, x0, x1, z, y, face_south, h, inset=0.0, lintel_lift=0.0):
        zf = z + (-inset if face_south else inset)                      # inset: away from the side it faces.
        # A post on the fin-bank side stands off the slope (gap) and, cut short, still sticks
        # out of the plinth (snag). The lintel used to keep spanning that side with no
        # collision, so an eye on the slope was inside the mesh. Skip that post, and stop
        # the lintel at the bank edge. The lintel that remains has the same collision.
        bank_edges = (-13.0, -4.0, 4.0, 13.0)
        xs = []
        for x in (x0 - 0.25, x1 + 0.25):
            if any(abs(x - edge) < 0.8 for edge in bank_edges):
                continue
            # Lane C north well, road frame. The post stood between the catwalk stair (x=18)
            # and the ridge foot: either place left a gap under 2 m. The bank side already has no post.
            if abs(x - 16.15) < 0.05 and abs(zf - 8.0) < 0.05 and abs(y - L.G) < 0.05:
                continue
            k.vbox_c("ExitPortal", "slate_dark", (x, y + h / 2, zf), (0.4, h, 0.4), 0.0)
            k.col_box_c("PillarExitPortal", (x, y + h / 2, zf), (0.4, h, 0.4))
            xs.append(x)
        if not xs:
            return
        stops = [x0 - 0.7, x1 + 0.7]
        for edge in bank_edges:
            if x0 - 1.0 < edge < x1 + 1.0:
                stops.append(edge + (0.15 if edge < (x0 + x1) / 2 else -0.15))
        lo, hi = max(min(xs) - 0.45, min(stops)), min(max(xs) + 0.45, max(stops))
        if hi - lo < 0.4:
            return
        # lintel_lift: the deep frame's beam sat on the post top and clipped a body on the
        # well slope (0.2 m SNAG). The posts stay; only the beam moves up.
        ly = y + h + 0.3 + lintel_lift
        # Bevel on the raised beam left the collision corner outside the mesh (one leak).
        k.vbox_c("ExitPortal", "slate", ((lo + hi) / 2, ly, zf), (hi - lo, 0.6, 0.45),
                 0.0 if lintel_lift else 0.05)
        k.col_box_c("PillarExitPortal", ((lo + hi) / 2, ly, zf), (hi - lo, 0.6, 0.45))
        if lane == "A":
            for dy in (0.12, 0.3, 0.48):
                k.vbox_c("ExitPortal", "fin", ((lo + hi) / 2, y + h + dy + lintel_lift, zf + (0.24 if face_south else -0.24)),
                         (hi - lo - 0.3, 0.06, 0.12), 0.0)
        else:
            xx = lo + 0.3
            while xx < hi - 0.2:
                k.vbox_c("ExitPortal", "fin", (xx, y + h + 0.3 + lintel_lift, zf + (0.24 if face_south else -0.24)), (0.06, 0.5, 0.1), 0.0)
                xx += 0.4
            k.vbox_c("ExitPortal", "hazard", ((lo + hi) / 2, y + h + 0.66 + lintel_lift, zf), (hi - lo, 0.12, 0.46), 0.0)
        tz = zf + (0.25 if face_south else -0.25)
        tx = (x0 + x1) / 2 + (-0.35 if face_south else 0.35)
        k.text(lane, (tx, y + h + 0.75 + lintel_lift, tz), 0.0 if face_south else 180.0, 1.0, "sign_paint")

    for x0, x1, z0, z1, dirn in L.STAIRWELLS:
        lane = "A" if x0 < 0 else "C"
        top_z, deep_z = (z1, z0) if dirn == "south" else (z0, z1)
        frame(lane, x0, x1, top_z, L.G, top_z > deep_z, 2.8)                # Faces the player arriving on the road.
        # Faces into the tunnel. Set back 0.2 m so the posts stay out of the tunnel: a post corner standing
        # 0.2 m into it snagged bots at the stair foot (map_stats stuck spot, round 3).
        frame(lane, x0, x1, deep_z, L.UNDER_Y, top_z < deep_z, 2.4, inset=0.2, lintel_lift=0.45)
    for (x0, x1, z0, z1), (sx0, sx1, _, _, dirn) in zip(L.TRENCHES, L.TRENCH_STAIRS):
        ze = z0 if dirn == "north" else z1                                 # Arrival edge on the road.
        # No post and no lintel. A post on either side is a slot under 2.5 m (the stair fills
        # one side, the fin slope the other), and an octagon collider wider than its pipe
        # leaked at the corners. The lane is named; the mouth stays open.
        face_south = ze > 0
        k.text("B", ((x0 + x1) / 2 + (-0.35 if face_south else 0.35), 3.4, ze + (0.22 if face_south else -0.22)),
               0.0 if face_south else 180.0, 1.0, "sign_paint")


def crust(k):
    """Asteroid crust around the terrace (visual) and the invisible enclosure."""
    for end, (z0, z1) in ((-1, (-HZ - 1, -HZ)), (1, (HZ, HZ + 1))):
        g0, g1, _ = next(g for g in L.END_GAPS if g[2] == end)
        for x0, x1 in ((-HX - 1, g0), (g1, HX + 1)):
            k.block("WallEnd", "slate_dark", x0, x1, L.G - 0.3, 1.2, z0, z1, bevel=0.06)
        # The gap: a broken edge onto the void, hazard paint and beacons.
        zl = z0 if end < 0 else z1
        zi = -HZ if end < 0 else HZ
        a, b = sorted((zi, zi - end * 0.6))
        mapscene.hazard_stripes(k, "VoidEdge", g0, g1, a, b, L.G + 0.01, along="x", width=0.6)
        for x in (g0, g1):
            k.vbox_c("VoidBeacon", "slate", (x, 0.8, (z0 + z1) / 2), (0.5, 1.6, 1.0), 0.06)
            k.vbox_c("VoidBeacon", "orange_line", (x, 1.7, (z0 + z1) / 2), (0.3, 0.2, 0.3), 0.0)
        k.vbox("VoidLip", "slate_dark", g0, g1, -3.0, L.G - 0.08, min(z0, zl), max(z1, zl), 0.0)
    k.col_box("Clip", -HX, HX, L.LID_Y, L.LID_Y + 1, -HZ, HZ)
    for _, _, (g0, g1, y0, _, h0, h1), _ in L.HAZARDS:
        # The end walls stay closed except at the gap, which opens into an invisible shaft: everyone who leaves
        # drops into the hazard (maps/hazard.gd) and nobody lands on the crust.
        s = -1 if h0 < 0 else 1
        wall, far = s * HZ, h0 if s < 0 else h1
        for x0, x1 in ((-HX - 1, g0), (g1, HX + 1)):
            k.col_box("Clip", x0, x1, L.G, L.LID_Y, *sorted((wall, wall + s)))
        for x0, x1 in ((g0 - 1, g0), (g1, g1 + 1)):
            k.col_box("Clip", x0, x1, y0, L.LID_Y, *sorted((wall + s, far)))
        k.col_box("Clip", g0 - 1, g1 + 1, y0, L.LID_Y, *sorted((far, far + s)))
        k.col_box("Clip", g0 - 1, g1 + 1, L.LID_Y, L.LID_Y + 1, *sorted((wall, far)))
    k.col_box("Clip", -HX - 1, -HX, L.G, L.LID_Y, -HZ, HZ)
    k.col_box("Clip", HX, HX + 1, L.G, L.LID_Y, -HZ, HZ)
    g0, g1, _ = next(g for g in L.END_GAPS if g[2] < 0)
    k.rail("EndRail", "rail", [(-HX + 0.5, -HZ - 0.5), (g0 - 0.3, -HZ - 0.5)], L.G + 1.2, why="boundary")
    k.rail("EndRail", "rail", [(g1 + 0.3, -HZ - 0.5), (HX - 0.5, -HZ - 0.5)], L.G + 1.2, why="boundary")
    for s in (-1, 1):
        z = -HZ - 4
        while z < HZ + 6:
            k.rock("Crust", RND.choice(("rock", "rock_lit")), (s * (HX + 5 + RND.uniform(0, 4)), RND.uniform(-3, 9), z),
                   RND.uniform(4.0, 7.0), seed=RND.randint(0, 99999), collide=False, squash=(1.0, 0.9, 1.2))
            z += RND.uniform(5, 8)
    x = -HX - 6
    while x < HX + 6:
        k.rock("Crust", RND.choice(("rock", "rock_lit")), (x, RND.uniform(-6, 1), HZ + 6 + RND.uniform(0, 5)),
               RND.uniform(4.0, 6.5), seed=RND.randint(0, 99999), collide=False, squash=(1.2, 0.8, 1.0))
        k.rock("Crust", "rock", (x, RND.uniform(-8, -2), -HZ - 8 - RND.uniform(0, 6)), RND.uniform(4.0, 6.5),
               seed=RND.randint(0, 99999), collide=False)
        x += RND.uniform(5, 8)
    # Far terrace edge beyond the north end (the array continues toward space).
    for x0, x1 in ((-40.0, g0 - 2.0), (g1 + 2.0, 40.0)):
        k.vbox("FarDeck", "slate_dark", x0, x1, -4.0, -0.5, -HZ - 40, -HZ - 6, 0.0)


def close_portal_slots(k):
    """Catwalk stairs stop about 1.6 m from the stairwell. Short plugs missed the middle of the
    flight (gaps at z = 23.1 and z = 6.9) and a tall cheek on the fin slope opened a new one.
    Fill the whole slot beside each flight, and stop 2.6 m short of a corner platform."""
    def fill(xa, xb, z0, z1, top=2.2):
        z0, z1 = min(z0, z1), max(z0, z1)
        for _cx0, _cx1, cz0, cz1 in L.CORNERS:
            if cz0 > 0:
                z1 = min(z1, cz0 - 2.6)
            else:
                z0 = max(z0, cz1 + 2.6)
        if z1 - z0 < 0.4 or xb - xa < 0.3:
            return
        k.hulls.append((k._unique("RampBank"), [to_bl(x, y, zz) for zz in (z0, z1) for x, y in (
            (xa, 0.05), (xb, 0.05), (xa, top), (xb, top))]))

    # South-west flight beside the well (x -18 .. -15.9). That strip is 2.1 m, and the post
    # brought it under 2 m. Fill all of it; the 3 m stair is the way through. Stop short of
    # the corner platform (fill() does that).
    fill(-18.02, -15.88, 18.2, 24.3)
    # The north-east plug (x 15.7..18, z 6.3..8.4) stood on the ridge slope and opened a
    # 1.7 m RampBank/RampRidge gap. The 3 m stair is the way through; leave that slot open.


def close_ridge_gaps(k):
    """The mid-lane hood stops 0.9 m short of the header box. Fill above the risers (they turn
    in at 0.5 m) so the slot is not a body-height gap, without swallowing the pipe ends."""
    for x0, x1, za, zb, flat in L.RIDGES:
        span = zb - za
        slope = (span - flat) / 2.0
        for xe, sign in ((x0, -1.0), (x1, 1.0)):
            if abs(abs(xe) - 18.0) > 0.1:
                continue
            box = xe + sign * 0.9            # Header box inner face is 0.9 m out from x = ±18.
            z_flat0, z_flat1 = za + slope, zb - slope
            pts = [(box, 0.7, za), (xe, 0.7, za), (box, 0.7, zb), (xe, 0.7, zb),
                   (box, L.RIDGE_H, z_flat0), (xe, L.RIDGE_H, z_flat0),
                   (box, L.RIDGE_H, z_flat1), (xe, L.RIDGE_H, z_flat1)]
            k.hulls.append((k._unique("RampRidge"), [to_bl(*p) for p in pts]))


def close_stair_undersides(k):
    """The mid-lane hood climbs past the side of the upper catwalk flight, whose underside hangs at 2.8 m: a runner beside
    it got half the body under the flight and stopped. A cheek flush with the flight closes that pocket; its front is
    slanted, so whoever runs along the wall slides past."""
    for x0, x1, za, zb, flat in L.RIDGES:
        for xe, sign in ((x0, -1.0), (x1, 1.0)):
            if abs(abs(xe) - 18.0) > 0.1:
                continue
            back = xe + sign * 0.9                   # Header box, see close_ridge_gaps.
            k.solid("HoodPost", "slate", [(x, y, z) for y in (L.G, 2.8) for x, z in
                                          ((back, za - 1.8), (xe, za - 0.2), (xe, 1.5), (back, 1.5))], "WallHoodCheek")


def build(k):
    materials(k)
    ground(k)
    fin_banks(k)
    hoods(k)
    catwalks(k)
    corners(k)
    underground(k)
    cover(k)
    ridges(k)
    lane_identity(k)
    exit_portals(k)
    close_portal_slots(k)
    close_ridge_gaps(k)
    close_stair_undersides(k)
    crust(k)


def scene(k):
    k.text("06 E5", (-L.HOOD_X + 0.05, 7.0, 26.0), 90.0, 2.2, "sign_paint")
    k.text("RADIATOR ARRAY", (-L.HOOD_X + 0.05, 5.8, 26.0), 90.0, 0.8, "sign_paint")
    # Low star light raking across the lanes: very long fin shadows (concept).
    mapscene.sun(k, (0.45, -0.62, 0.64), energy=5.5, color=(1.0, 0.94, 0.86), angle=0.6)
    mapscene.planet(k, (0, 380, -1100), 850.0, tilt_deg=-12.0, strength=1.2)
    for z in (-20.0, 0.0, 20.0):
        mapscene.light(k, "Bounce", "POINT", (0.0, 8.0, z), 900.0, (0.65, 0.72, 0.9), 4.0)   # Planet-shine fill.
    mapscene.asteroids(k, (-80, 140, -380), (160, 60, 80), n=12, size=(3.0, 10.0))
    mapscene.space_world(strength=1.0, color=(0.016, 0.018, 0.026))


VIEWS = {
    # Concept 06: wide elevated view from the south-west corner along the lanes toward space.
    "concept": ((-17.5, 8.0, 31.5), (3.0, 1.0, -12.0), 13.0),
    "laneB": ((0.0, 1.7, 30.0), (0.0, 3.0, -20.0), 16.0),
    "catwalk": ((-18.0, 7.6, -6.0), (14.0, 4.0, -6.0), 16.0),
    "laneC": ((17.0, 4.7, -29.5), (17.0, 2.0, 10.0), 16.0),
    "tunnel": ((-17.0, -2.3, 16.0), (10.0, -2.8, 16.0), 14.0),
    "duct": ((0.0, -2.3, -11.0), (0.0, -2.5, 10.0), 15.0),
    "trench": ((-3.0, 1.7, 8.0), (1.5, -3.0, 16.5), 15.0),
    "void": ((0.0, 2.2, -22.0), (7.0, 0.0, -40.0), 15.0),
    "ridgeA": ((-17.0, 1.7, -4.0), (-17.0, 2.0, -30.0), 15.0),
    "ridgeMid": ((-17.0, 1.7, 14.0), (-15.0, 1.5, -6.0), 15.0),
    # Round 2b lane identity: lane B pump deck, lane C service shed.
    "pump": ((2.5, 1.7, -14.0), (-1.5, 2.5, 4.0), 15.0),
    "shed": ((17.0, 4.8, -31.0), (17.0, 1.2, -14.0), 14.0),
    "lanes": ((0.0, 14.0, 34.0), (0.0, 0.0, -10.0), 15.0),
    # Round 2c: the two hood sides.
    "hoodW": ((-14.0, 1.7, 22.0), (-21.0, 5.0, 2.0), 14.0),
    "hoodE": ((14.0, 1.7, 22.0), (21.0, 5.0, 2.0), 14.0),
    # Round 2c: lane B manifold, lane A / C exit portals, shed awning, a portal from the tunnel.
    "manifold": ((3.6, 1.7, 12.0), (0.0, 2.0, 0.0), 14.0),
    "exitA": ((-17.5, 1.7, 3.0), (-16.0, 1.5, -10.0), 14.0),
    "shedC": ((17.0, 1.7, -2.0), (17.0, 2.5, -14.0), 14.0),
    "exitTunnel": ((-8.0, -2.3, -16.0), (-16.0, -2.5, -14.0), 14.0),
    # Round 3 fixes: the shed ledge beside fin bank 2, seen from the north catwalk; a lane C stairwell's rails.
    "ledge": ((11.6, 4.2, -9.5), (12.0, 1.2, -22.0), 14.0),
    "wellC": ((17.8, 1.7, 3.0), (14.6, -1.5, 11.0), 14.0),
}

def main():
    mapscene.run("radiator2", L, build, VIEWS, scene, cutaway=(), plan=(0.0, 0.0, 70.0))


if __name__ == "__main__":
    main()
