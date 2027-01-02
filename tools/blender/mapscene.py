"""Shared scene plumbing for tools/blender/maps/build_<id>.py (docs/MAP_PIPELINE.md):
planet and space world, render-only lights, item/spawn markers, Cycles previews (perspective views and
an orthographic top-down plan), glTF export and the command line.

    blender -b -P tools/blender/maps/build_<id>.py -- [--render <dir>] [--views a,b|all] [--samples N]
        [--res WxH] [--glb <file.glb>] [--save <file.blend>] [--check-pipes]

--check-pipes lists pipe ends that touch nothing (open pipes hanging in the air) and exits without
rendering or exporting.

A build script calls run(map_id, layout, build, views=..., ...) where build(k) fills a mapkit.Kit.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

import mapkit
from mapkit import Kit, to_bl

# Item marker colors for the plan view (match item_defs.gd).
ITEM_COLORS = {
    "health_small": "#4ce64c", "health": "#ffd933", "health_large": "#ff8c26", "health_mega": "#4c8cff",
    "armor_shard": "#66e666", "armor_combat": "#ffd933", "armor_body": "#f23333",
    "weapon_sg": "#ff994c", "weapon_gl": "#66e666", "weapon_rl": "#ff7333", "weapon_lg": "#99ccff",
    "weapon_rg": "#4cff80", "weapon_pg": "#6699ff",
}
ITEM_SIZE = {"health_mega": 0.9, "armor_body": 0.9, "armor_combat": 0.75, "health_small": 0.3,
             "armor_shard": 0.3, "health": 0.45, "health_large": 0.6}


def common_materials(k):
    """Materials every map shares (ART_STYLE.md guide color, dark-yellow rails, sign paint, glass)."""
    k.mat("rail", "#8C7A3A", metallic=0.4, roughness=0.5)           # Dark yellow (MAP_PLAN rule 1).
    k.mat("hazard", "#8C7A3A", metallic=0.2, roughness=0.7)
    k.mat("hazard_dark", "#3A3A3A", metallic=0.2, roughness=0.7)
    k.mat("guide", "#FFE3B8", emission=1.2)                         # Faint tier: guide strips, stair nosing.
    k.mat("lamp", "#FFE8C8", emission=1.5)
    k.mat("glass", "#A8B8C8", metallic=0.0, roughness=0.05, alpha=0.12)
    k.mat("copper", "#9A5A38", metallic=0.75, roughness=0.38)
    k.mat("flange", "#6E6A66", metallic=0.6, roughness=0.45)
    k.mat("sign_paint", "#D8D6CC", roughness=0.8)
    k.mat("crate", "#9A8C6E", metallic=0.15, roughness=0.75)        # Weathered sand crates (concept 03).
    k.mat("crate_frame", "#5E5648", metallic=0.3, roughness=0.65)
    k.mat("grate", "#2E3034", metallic=0.6, roughness=0.5)
    k.mat("grate_frame", "#5A5C60", metallic=0.4, roughness=0.6)
    k.mat("rock", "#3A3632", metallic=0.0, roughness=0.95)
    k.mat("rock_lit", "#5A5047", metallic=0.0, roughness=0.9)


# ---------------------------------------------------------------- Shared props

def crate(k, cx, cz, w, d, h, y=0.0, yaw=0.0, name="Cover", collide_inset=0.0):
    """Cargo crate: sand body, darker corner posts and ribs, a hazard stripe. Collision box.
    collide_inset shrinks that box so a bevelled body does not leave a see-through seam."""
    k.vbox_c(name, "crate", (cx, y + h / 2, cz), (w, h, d), bevel=0.08, yaw_deg=yaw)
    inset = (w - 2 * collide_inset, h - 2 * collide_inset, d - 2 * collide_inset)
    k.col_box_c(name, (cx, y + h / 2, cz), inset, yaw_deg=yaw)
    ca, sa = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
    for sx in (-1, 1):
        for sz in (-1, 1):
            lx, lz = sx * (w / 2 - 0.1), sz * (d / 2 - 0.1)
            px, pz = cx + lx * ca - lz * sa, cz + lx * sa + lz * ca
            k.vbox_c(name + "Rib", "crate_frame", (px, y + h / 2, pz), (0.26, h + 0.03, 0.26), 0.03, yaw_deg=yaw)
    for t in (-0.25, 0.25):                      # Vertical ribs on the long faces.
        lx = t * w
        for sz in (-1, 1):
            lz = sz * (d / 2 + 0.02)
            k.vbox_c(name + "Rib", "crate_frame", (cx + lx * ca - lz * sa, y + h / 2, cz + lx * sa + lz * ca),
                     (0.14, h - 0.2, 0.06), 0.015, yaw_deg=yaw)
    k.vbox_c(name + "Rib", "crate_frame", (cx, y + h - 0.12, cz), (w + 0.04, 0.12, d + 0.04), 0.02, yaw_deg=yaw)
    lz = d / 2 + 0.03
    k.vbox_c(name + "Rib", "hazard", (cx - lz * sa + 0.0, y + h * 0.3, cz + lz * ca), (w * 0.35, 0.25, 0.02), 0,
             yaw_deg=yaw)


def grate(k, group, x0, x1, z0, z1, y, along="z"):
    """Steel grating: dark pan, frame and bars every 12 cm (visual only; floors keep their own collision)."""
    k.vbox(group, "grate", x0, x1, y - 0.12, y - 0.1, z0, z1, 0)
    if along == "z":
        z = z0
        while z < z1 - 0.06:
            k.vbox(group, "grate", x0, x1, y - 0.08, y - 0.01, z, z + 0.035, 0)
            z += 0.12
    else:
        x = x0
        while x < x1 - 0.06:
            k.vbox(group, "grate", x, x + 0.035, y - 0.08, y - 0.01, z0, z1, 0)
            x += 0.12
    for a, b, c, d in ((x0, x1, z0, z0 + 0.12), (x0, x1, z1 - 0.12, z1), (x0, x0 + 0.12, z0, z1),
                       (x1 - 0.12, x1, z0, z1)):
        k.vbox(group, "grate_frame", a, b, y - 0.1, y, c, d, 0.01)


def hazard_stripes(k, group, x0, x1, z0, z1, y, along="x", width=0.6):
    """Painted dark-yellow / dark-gray diagonal-ish stripes (alternating blocks)."""
    n = max(2, round((x1 - x0 if along == "x" else z1 - z0) / width))
    for i in range(n):
        m = "hazard" if i % 2 == 0 else "hazard_dark"
        if along == "x":
            a, b = x0 + (x1 - x0) * i / n, x0 + (x1 - x0) * (i + 1) / n
            k.vbox(group, m, a, b, y, y + 0.012, z0, z1, 0)
        else:
            a, b = z0 + (z1 - z0) * i / n, z0 + (z1 - z0) * (i + 1) / n
            k.vbox(group, m, x0, x1, y, y + 0.012, a, b, 0)


def edge_line(k, x0, x1, z0, z1, y):
    """Light strip along an open drop, instead of a rail (MAP_PLAN.md: rails only where nobody is meant to jump)."""
    if x1 - x0 > z1 - z0:
        k.vbox("Guide", "guide", x0, x1, y - 0.04, y + 0.012, (z0 + z1) / 2 - 0.04, (z0 + z1) / 2 + 0.04, 0)
    else:
        k.vbox("Guide", "guide", (x0 + x1) / 2 - 0.04, (x0 + x1) / 2 + 0.04, y - 0.04, y + 0.012, z0, z1, 0)


# ---------------------------------------------------------------- Rooms, corridors, hazards

def _spans(lo, hi, cuts):
    """[lo, hi] minus openings [(center, width, ...)] -> (solid spans, [(a, b, opening)])."""
    solid, holes, cur = [], [], lo
    for c in sorted(cuts, key=lambda c: c[0]):
        a, b = max(lo, c[0] - c[1] / 2), min(hi, c[0] + c[1] / 2)
        if a > cur:
            solid.append((cur, a))
        holes.append((a, b, c))
        cur = max(cur, b)
    if cur < hi:
        solid.append((cur, hi))
    return solid, holes


def room_mats(k, wall="#5E5A55", trim="#3E3B38", ceil="#46433F"):
    """Interior palette (ART_STYLE: floors darkest, walls midtone); maps may pass their own colors."""
    k.mat("room_wall", wall, metallic=0.25, roughness=0.7)
    k.mat("room_trim", trim, metallic=0.35, roughness=0.6)
    k.mat("room_ceil", ceil, metallic=0.25, roughness=0.75)


def room(k, name, x0, x1, z0, z1, y, h, doors=None, walls="nsew", ceil=True, t=0.4, door_h=3.6,
         light=900.0, light_color=(1.0, 0.9, 0.78), pilasters=4.0, ceil_bevel=0.02):
    """Enclosed room or corridor: interior x0..x1 / z0..z1, floor y (supplied by the caller), ceiling y + h.
    doors: {side: [(center, width[, height[, sill]])]} (a sill makes a window), side 'n' (z0), 's' (z1), 'w' (x0), 'e' (x1); center is x on
    n/s walls and z on w/e walls. Walls stand outside the interior. Collision: 'Wall<name>' per segment and
    'WallCeil<name>' (a Wall prefix, so rockets and bots treat it as solid; Clip is skipped by bot nav).
    The visual ceiling group 'Ceil' is hidden in the plan view (mapscene.run adds it to the cutaway)."""
    if "room_wall" not in k.mats:
        room_mats(k)
    doors = doors or {}
    top = y + h
    for side in walls:
        along_x = side in "ns"
        lo, hi = (x0 - t, x1 + t) if along_x else (z0, z1)
        solid, holes = _spans(lo, hi, doors.get(side, []))
        fixed = {"n": z0 - t / 2, "s": z1 + t / 2, "w": x0 - t / 2, "e": x1 + t / 2}[side]
        inward = {"n": 1, "s": -1, "w": 1, "e": -1}[side]

        def box(a, b, ya, yb, grp="RoomWall", mat="room_wall", col=True, depth=t, off=0.0):
            if along_x:
                zc = fixed + inward * off
                k.vbox(grp, mat, a, b, ya, yb, zc - depth / 2, zc + depth / 2, 0.03)
                if col:
                    k.col_box(f"Wall{name}", a, b, ya, yb, fixed - t / 2, fixed + t / 2)
            else:
                xc = fixed + inward * off
                k.vbox(grp, mat, xc - depth / 2, xc + depth / 2, ya, yb, a, b, 0.03)
                if col:
                    k.col_box(f"Wall{name}", fixed - t / 2, fixed + t / 2, ya, yb, a, b)

        for a, b in solid:
            box(a, b, y - 0.15, top)                                                        # Foot below the floor: a bevel at floor level shows the sky.
            box(a, b, y, y + 0.25, "RoomTrim", "room_trim", False, 0.12, t / 2 + 0.06)       # Baseboard.
            n = int((b - a) // pilasters)
            for i in range(1, n + 1):
                c = a + (b - a) * i / (n + 1)
                box(c - 0.25, c + 0.25, y, top, "RoomTrim", "room_trim", False, 0.16, t / 2 + 0.08)
            if light and b - a > 2.5:
                c = (a + b) / 2
                box(c - 0.6, c + 0.6, y + 2.2, y + 2.32, "RoomLamp", "lamp", False, 0.04, t / 2 + 0.02)
        for a, b, d in holes:
            dh = min(d[2] if len(d) > 2 else door_h, h)
            sill = d[3] if len(d) > 3 else 0.0                                             # Window: wall below.
            if dh < h:
                box(a, b, y + dh, top)                                                      # Lintel.
            if sill > 0:
                box(a, b, y - 0.15, y + sill)
                box(a - 0.1, b + 0.1, y + sill, y + sill + 0.12, "Door", "room_trim", False, t + 0.2)
            for off in (t / 2 + 0.06, -t / 2 - 0.06):                                        # Frames.
                box(a - 0.18, a, y + sill, y + dh + 0.18, "Door", "room_trim", False, 0.12, off)
                box(b, b + 0.18, y + sill, y + dh + 0.18, "Door", "room_trim", False, 0.12, off)
                box(a - 0.18, b + 0.18, y + dh, y + dh + 0.18, "Door", "room_trim", False, 0.12, off)
            box(a, b, y + dh + 0.24, y + dh + 0.34, "Door", "guide", False, 0.04, t / 2 + 0.03)
    if ceil:
        k.vbox("Ceil", "room_ceil", x0 - t, x1 + t, top, top + 0.4, z0 - t, z1 + t, ceil_bevel)
        k.col_box(f"WallCeil{name}", x0 - t, x1 + t, top, top + 0.4, z0 - t, z1 + t)
        long_x = (x1 - x0) >= (z1 - z0)
        span = (x1 - x0) if long_x else (z1 - z0)
        for i in range(max(1, int(span // 4))):
            c = (x0 if long_x else z0) + span * (i + 0.5) / max(1, int(span // 4))
            if long_x:
                k.vbox("Ceil", "lamp", c - 0.7, c + 0.7, top - 0.05, top, (z0 + z1) / 2 - 0.12, (z0 + z1) / 2 + 0.12, 0)
            else:
                k.vbox("Ceil", "lamp", (x0 + x1) / 2 - 0.12, (x0 + x1) / 2 + 0.12, top - 0.05, top, c - 0.7, c + 0.7, 0)
    if light:
        area = (x1 - x0) * (z1 - z0)
        lt = globals()["light"]
        lt(k, "Room" + name, "POINT", ((x0 + x1) / 2, top - 0.8, (z0 + z1) / 2), min(1600.0, light * area / 60.0),
           light_color, 1.0)


def ring_room(k, name, r0, r1, a0, a1, y, h, doors_in=(), doors_out=(), doors_a0=(), doors_a1=(),
              walls=("in", "out", "a0", "a1"), ceil=True, t=0.4, door_h=3.6, sides=144, cx=0.0, cz=0.0,
              light=900.0, light_color=(1.0, 0.9, 0.78), exact_ends=False, inner_into_room=False):
    """Room on an annulus sector r0..r1, a0..a1 (degrees, a0 < a1), floor y, ceiling y + h.
    doors_in / doors_out: [(angle, width[, height])] in the inner / outer arc wall; doors_a0 / doors_a1:
    [(radius, width[, height])] in the radial walls. Collision and groups as room()."""
    if "room_wall" not in k.mats:
        room_mats(k)
    top = y + h

    def arc_wall(rr, cuts):
        # inner_into_room keeps the inner wall inside the room so its thickness does not step out of the
        # neighbouring floor (passage_check SNAG).
        if rr == r0 and not inner_into_room:
            ra, rb = (rr - t, rr)
        else:
            ra, rb = (rr, rr + t)
        cut_ang = [(c[0], math.degrees(c[1] / rr)) + tuple(c[2:]) for c in cuts]
        solid, holes = _spans(a0, a1, cut_ang)
        for a, b in solid:
            k.ring("RoomWall", "room_wall", cx, cz, y - 0.15, top, ra, rb, sides=sides, a0=a, a1=b, bevel=0.02)   # Foot: see room().
            k.ring_collision(f"Wall{name}", cx, cz, y, top, ra, rb, sides=sides, a0=a, a1=b, exact_ends=exact_ends)
            face = (ra - 0.1, ra) if rr != r0 else (rb, rb + 0.1)
            k.ring("RoomTrim", "room_trim", cx, cz, y, y + 0.25, face[0], face[1], sides=sides, a0=a, a1=b, bevel=0)
            if b - a > 6.0:
                m = (a + b) / 2
                k.ring("RoomLamp", "lamp", cx, cz, y + 2.2, y + 2.32, face[0] - 0.02, face[1] + 0.02, sides=sides * 2,
                       a0=m - 1.5, a1=m + 1.5, bevel=0)
        for a, b, d in holes:
            dh = min(d[2] if len(d) > 2 else door_h, h)
            if dh < h:
                k.ring("RoomWall", "room_wall", cx, cz, y + dh, top, ra, rb, sides=sides, a0=a, a1=b, bevel=0.02)
                k.ring_collision(f"Wall{name}", cx, cz, y + dh, top, ra, rb, sides=sides, a0=a, a1=b,
                                exact_ends=exact_ends)
            k.ring("Door", "guide", cx, cz, y + dh + 0.24, y + dh + 0.34, ra - 0.05, rb + 0.05, sides=sides * 2, a0=a,
                   a1=b, bevel=0)
            for e in (a, b):
                k.ring("Door", "room_trim", cx, cz, y, y + dh + 0.18, ra - 0.08, rb + 0.08, sides=sides * 4,
                       a0=e - 0.6, a1=e + 0.6, bevel=0)

    def radial_wall(ang, cuts):
        ca, sa = math.cos(math.radians(ang)), math.sin(math.radians(ang))
        solid, holes = _spans(r0 - t, r1 + t, cuts)
        segs = [(a, b, y, top) for a, b in solid]
        for a, b, d in holes:
            dh = min(d[2] if len(d) > 2 else door_h, h)
            if dh < h:
                segs.append((a, b, y + dh, top))
            for e in (a, b):
                k.vbox_c("Door", "room_trim", (ca * e, y + (dh + 0.18) / 2, sa * e), (0.18, dh + 0.18, t + 0.24), 0.02,
                         yaw_deg=ang)
            k.vbox_c("Door", "guide", (ca * (a + b) / 2, y + dh + 0.29, sa * (a + b) / 2), (b - a, 0.1, t + 0.06), 0.0,
                     yaw_deg=ang)
        for a, b, ya, yb in segs:
            c = (cx + ca * (a + b) / 2, (ya + yb) / 2, cz + sa * (a + b) / 2)
            foot = 0.15 if ya == y else 0.0                                                 # See room().
            k.vbox_c("RoomWall", "room_wall", (c[0], c[1] - foot / 2, c[2]), (b - a, yb - ya + foot, t), 0.03, yaw_deg=ang)
            k.col_box_c(f"Wall{name}", c, (b - a, yb - ya, t), yaw_deg=ang)

    if "in" in walls:
        arc_wall(r0, doors_in)
    if "out" in walls:
        arc_wall(r1, doors_out)
    if "a0" in walls:
        radial_wall(a0, doors_a0)
    if "a1" in walls:
        radial_wall(a1, doors_a1)
    if ceil:
        k.ring("Ceil", "room_ceil", cx, cz, top, top + 0.4, r0 - t, r1 + t, sides=sides, a0=a0, a1=a1, bevel=0)
        k.ring_ceiling("room_ceil", cx, cz, top, r0 - t, r1 + t, sides, a0, a1)
        k.ring_collision(f"WallCeil{name}", cx, cz, top, top + 0.4, r0 - t, r1 + t, sides=sides, a0=a0, a1=a1)
        a = a0 + 3.0
        while a < a1 - 2.0:
            k.ring("Ceil", "lamp", cx, cz, top - 0.05, top, (r0 + r1) / 2 - 0.12, (r0 + r1) / 2 + 0.12, sides=sides * 2,
                   a0=a, a1=a + 2.0, bevel=0)
            a += 7.0
    if light:
        m = math.radians((a0 + a1) / 2)
        rm = (r0 + r1) / 2
        area = math.pi * (r1 * r1 - r0 * r0) * (a1 - a0) / 360.0
        globals()["light"](k, "Room" + name, "POINT", (cx + math.cos(m) * rm, top - 0.8, cz + math.sin(m) * rm),
                           min(1600.0, light * area / 60.0), light_color, 1.0)


# ---------------------------------------------------------------- Render-only scene

def teleporters(k, L):
    """Teleporter gates and exit plates from L.TELEPORTS: (name, gate (x, y, z), enter_heading, exit (x, y, z),
    exit_heading), one-way like Q3 trigger_teleport -> misc_teleporter_dest. enter_heading is the direction a
    player walks into the gate; exit_heading is the view direction after the jump (the game will push the
    player 400 ups that way, TeleportPlayer in g_misc.c). Look per ART_STYLE.md: the guide color is the only
    scene glow, so a teleporter is told from a jump pad (round disc + light column) by its shape: a framed
    gate with a faint field and a dark back plate. Collision: frame and back plate ('Pillar'); the trigger
    volume (the field, 2.6 x 3.4 m) is built by the game, not here."""
    if not getattr(L, "TELEPORTS", None):
        return
    if "tele_field" not in k.mats:
        k.mat("tele_field", "#FFE3B8", emission=0.5, alpha=0.35)
        k.mat("tele_frame", "#4A4C52", metallic=0.5, roughness=0.5)
    for name, (x, y, z), enter, exit_pos, exit_heading in L.TELEPORTS:
        h = getattr(L, "TELEPORT_H", {}).get(name, 3.4)
        w = 2.6
        c, sn = math.cos(math.radians(enter)), math.sin(math.radians(enter))

        def at(a, up, b):                       # a along the enter direction, b sideways.
            return (x + a * c - b * sn, y + up, z + a * sn + b * c)

        def box(group, mat, center, size, collide=False, bevel=0.04):
            k.vbox_c(group, mat, center, size, bevel, yaw_deg=enter)
            if collide:
                k.col_box_c("Pillar" + name, center, size, yaw_deg=enter)
        for b in (-1, 1):
            box("TeleFrame", "tele_frame", at(0.0, (h + 0.35) / 2, b * (w / 2 + 0.2)), (0.8, h + 0.35, 0.4), True)
            box("TeleFrame", "guide", at(-0.41, h / 2, b * (w / 2 + 0.02)), (0.03, h, 0.05), bevel=0.0)
        box("TeleFrame", "tele_frame", at(0.0, h + 0.2, 0.0), (0.8, 0.4, w + 0.8), True)
        box("TeleFrame", "guide", at(-0.41, h - 0.02, 0.0), (0.03, 0.05, w), bevel=0.0)
        box("TeleFrame", "hazard_dark", at(0.32, h / 2, 0.0), (0.12, h, w), True, bevel=0.0)
        box("TeleField", "tele_field", at(0.12, h / 2, 0.0), (0.02, h - 0.05, w - 0.05), bevel=0.0)
        box("TeleFrame", "grate_frame", at(-0.9, 0.02, 0.0), (1.0, 0.04, w), bevel=0.01)
        light(k, "Tele" + name, "POINT", at(-0.8, h * 0.6, 0.0), 80.0, (1.0, 0.89, 0.72), 0.6)
        # Exit plate: square with a chevron pointing the exit heading.
        ex, ey, ez = exit_pos
        ec, es = math.cos(math.radians(exit_heading)), math.sin(math.radians(exit_heading))
        k.vbox_c("TeleExit", "grate_frame", (ex, ey + 0.02, ez), (1.8, 0.04, 1.8), 0.01, yaw_deg=exit_heading)
        for b in (-1, 1):
            k.vbox_c("TeleExit", "guide", (ex + 0.15 * ec - b * 0.3 * -es, ey + 0.045, ez + 0.15 * es - b * 0.3 * ec),
                     (0.08, 0.01, 0.8), 0.0, yaw_deg=exit_heading - b * 45.0)


def light(k, name, kind, pos, energy, color, size=0.5):
    ld = bpy.data.lights.new(name, kind)
    ld.energy = energy
    ld.color = color
    if kind in ("POINT", "SPOT"):
        ld.shadow_soft_size = size
    elif kind == "AREA":
        ld.size = size
    ob = bpy.data.objects.new(name, ld)
    ob.location = to_bl(*pos)
    k.render_only.objects.link(ob)
    return ob


def sun(k, direction, energy=4.0, color=(1.0, 0.93, 0.85), angle=1.0):
    """Star light; direction is the Godot direction of travel (like mapgen sun_dir)."""
    s = light(k, "Sun", "SUN", (0, 50, 0), energy, color)
    d = Vector(to_bl(*direction)).normalized()
    s.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    s.data.angle = math.radians(angle)
    return s


def planet(k, pos, radius, tilt_deg=-14.0, strength=1.1):
    """Banded ochre gas giant with a red storm (render-only stand-in for maps/space_sky.gdshader)."""
    me = bpy.data.meshes.new("Planet")
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=96, v_segments=48, radius=radius)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    pl = bpy.data.objects.new("Planet", me)
    pl.location = to_bl(*pos)
    pl.rotation_euler = (0, math.radians(tilt_deg), 0)
    pl.visible_shadow = False                    # A sky stand-in: never eclipse the star light.
    pl.visible_diffuse = False
    m = bpy.data.materials.new("planet")
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Strength"].default_value = strength
    coord = nt.nodes.new("ShaderNodeTexCoord")
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 4.0 / radius
    noise.inputs["Detail"].default_value = 6.0
    wave = nt.nodes.new("ShaderNodeTexWave")
    wave.wave_type = "BANDS"
    wave.bands_direction = "Z"
    wave.inputs["Scale"].default_value = 2.5 / radius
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
    # Red storm: a soft spot on the southern hemisphere.
    spot = nt.nodes.new("ShaderNodeTexGradient")
    spot.gradient_type = "SPHERICAL"
    mapn = nt.nodes.new("ShaderNodeMapping")
    mapn.inputs["Location"].default_value = (-0.55 * radius, -0.55 * radius, -0.35 * radius)
    mapn.inputs["Scale"].default_value = (3.2 / radius, 5.0 / radius, 5.0 / radius)
    nt.links.new(coord.outputs["Object"], mapn.inputs["Vector"])
    nt.links.new(mapn.outputs["Vector"], spot.inputs["Vector"])
    smix = nt.nodes.new("ShaderNodeMix")
    smix.data_type = "RGBA"
    smix.inputs[7].default_value = (0.55, 0.12, 0.06, 1)
    nt.links.new(spot.outputs["Fac"], smix.inputs["Factor"])
    nt.links.new(ramp.outputs["Color"], smix.inputs[6])
    nt.links.new(smix.outputs[2], em.inputs["Color"])
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    me.materials.append(m)
    k.render_only.objects.link(pl)
    return pl


def space_world(strength=1.0, color=(0.012, 0.012, 0.016)):
    world = bpy.data.worlds.new("Space")
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = color + (1,)
    bg.inputs["Strength"].default_value = strength
    bpy.context.scene.world = world


def asteroids(k, center, spread, n=14, size=(2.0, 9.0), seed=3):
    """Render-only drifting asteroid chunks (MAP_PLAN shared sky; the game sky lacks them for now)."""
    import random
    rnd = random.Random(seed)
    for i in range(n):
        p = (center[0] + rnd.uniform(-spread[0], spread[0]), center[1] + rnd.uniform(-spread[1], spread[1]),
             center[2] + rnd.uniform(-spread[2], spread[2]))
        k.rock("Asteroid", "rock_lit", p, rnd.uniform(*size), seed=seed * 100 + i, collide=False,
               target=k.render_only)


def markers(k, L):
    """Render-only item spheres and spawn arrows, shown only in the plan view."""
    obs = []
    for iid, x, y, z in getattr(L, "ITEMS", []):
        key = "ammo" if iid.startswith("ammo_") else iid
        col = ITEM_COLORS.get(key, "#d0d0d0")
        mname = "marker_" + key
        if mname not in k.mats:
            k.mat(mname, col, emission=3.0)
        r = ITEM_SIZE.get(iid, 0.7 if iid.startswith("weapon_") else 0.25)
        me = bpy.data.meshes.new("Item")
        bm = bmesh.new()
        if iid.startswith("weapon_"):
            bmesh.ops.create_cube(bm, size=2 * r)
        else:
            bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=6, radius=r)
        bm.to_mesh(me)
        bm.free()
        me.materials.append(k.mats[mname])
        ob = bpy.data.objects.new("Marker_" + iid, me)
        ob.location = to_bl(x, y + 0.6, z)
        k.render_only.objects.link(ob)
        obs.append(ob)
    if "marker_spawn" not in k.mats:
        k.mat("marker_spawn", "#ffffff", emission=3.0)
    for (x, y, z), (lx, lz) in getattr(L, "SPAWNS", []):
        me = bpy.data.meshes.new("Spawn")
        bm = bmesh.new()
        a = math.atan2(lz - z, lx - x)
        pts = [(1.4, 0), (-0.8, 0.8), (-0.8, -0.8)]
        vs = [bm.verts.new(to_bl(x + px * math.cos(a) - pz * math.sin(a), y + 0.3,
                                 z + px * math.sin(a) + pz * math.cos(a))) for px, pz in pts]
        bm.faces.new(vs)
        bm.to_mesh(me)
        bm.free()
        me.materials.append(k.mats["marker_spawn"])
        ob = bpy.data.objects.new("Marker_spawn", me)
        k.render_only.objects.link(ob)
        obs.append(ob)
    if getattr(L, "HAZARDS", None) and "marker_hazard" not in k.mats:
        k.mat("marker_hazard", "#ff2a1a", emission=4.0)
    for hid, kind, (x0, x1, y0, y1, z0, z1), _, *_clear in getattr(L, "HAZARDS", []):   # Optional 5th field.
        me = bpy.data.meshes.new("Hazard")
        bm = bmesh.new()
        w = 0.35
        for a, b, c, d in ((x0, x1, z0, z0 + w), (x0, x1, z1 - w, z1), (x0, x0 + w, z0, z1), (x1 - w, x1, z0, z1)):
            vs = [bm.verts.new(to_bl(px, y1 + 0.4, pz)) for px, pz in ((a, c), (b, c), (b, d), (a, d))]
            bm.faces.new(vs)
        for i in range(int((x1 - x0 + z1 - z0) // 1.5)):          # Diagonal hatch.
            t = i * 1.5
            pa = (x0 + min(t, x1 - x0), z0 + max(0.0, t - (x1 - x0)))
            pb = (x0 + max(0.0, t - (z1 - z0)), z0 + min(t, z1 - z0))
            dx, dz = pb[0] - pa[0], pb[1] - pa[1]
            ln = math.hypot(dx, dz) or 1.0
            nx, nz = -dz / ln * 0.12, dx / ln * 0.12
            vs = [bm.verts.new(to_bl(px, y1 + 0.4, pz)) for px, pz in
                  ((pa[0] - nx, pa[1] - nz), (pb[0] - nx, pb[1] - nz), (pb[0] + nx, pb[1] + nz), (pa[0] + nx, pa[1] + nz))]
            bm.faces.new(vs)
        bm.to_mesh(me)
        bm.free()
        me.materials.append(k.mats["marker_hazard"])
        ob = bpy.data.objects.new("Marker_hazard", me)
        k.render_only.objects.link(ob)
        obs.append(ob)
    if getattr(L, "TELEPORTS", None) and "marker_tele" not in k.mats:
        k.mat("marker_tele", "#b48cff", emission=4.0)
    for name, (gx, gy, gz), enter, (ex, ey, ez), heading in getattr(L, "TELEPORTS", []):
        me = bpy.data.meshes.new("Tele")
        bm = bmesh.new()

        def quad(pts, yy):
            bm.faces.new([bm.verts.new(to_bl(px, yy, pz)) for px, pz in pts])
        yy = max(gy, ey) + 6.0
        c, sn = math.cos(math.radians(enter)), math.sin(math.radians(enter))
        quad([(gx + a * c - b * sn, gz + a * sn + b * c) for a, b in ((-0.6, -1.6), (0.6, -1.6), (0.6, 1.6), (-0.6, 1.6))], yy)
        dx, dz = ex - gx, ez - gz
        ln = math.hypot(dx, dz) or 1.0
        nx, nz = -dz / ln * 0.15, dx / ln * 0.15
        sx, sz = ex - dx / ln * 2.4, ez - dz / ln * 2.4          # Stop short of the exit arrow.
        quad([(gx - nx, gz - nz), (sx - nx, sz - nz), (sx + nx, sz + nz), (gx + nx, gz + nz)], yy)
        a = math.radians(heading)
        quad([(ex + px * math.cos(a) - pz * math.sin(a), ez + px * math.sin(a) + pz * math.cos(a))
              for px, pz in ((1.8, 0), (-0.9, 1.1), (-0.9, -1.1))][::-1] + [], yy)
        bm.to_mesh(me)
        bm.free()
        me.materials.append(k.mats["marker_tele"])
        ob = bpy.data.objects.new("Marker_tele", me)
        k.render_only.objects.link(ob)
        obs.append(ob)
    if getattr(L, "PADS", None) and "marker_pad" not in k.mats:
        k.mat("marker_pad", "#3fe0ff", emission=4.0)
    for name, (px, py, pz), (lx, ly, lz) in getattr(L, "PADS", []):
        # Jump pads (drawn by maps/jump_pad.gd in the game): a disk at the pad, a line to the landing point.
        me = bpy.data.meshes.new("Pad")
        bm = bmesh.new()
        yy = max(py, ly) + 6.0
        bm.faces.new([bm.verts.new(to_bl(px + 1.0 * math.cos(t * math.pi / 8), yy, pz + 1.0 * math.sin(t * math.pi / 8)))
                      for t in range(16)])
        dx, dz = lx - px, lz - pz
        ln = math.hypot(dx, dz) or 1.0
        nx, nz = -dz / ln * 0.15, dx / ln * 0.15
        bm.faces.new([bm.verts.new(to_bl(qx, yy, qz)) for qx, qz in
                      ((px - nx, pz - nz), (lx - nx, lz - nz), (lx + nx, lz + nz), (px + nx, pz + nz))])
        bm.faces.new([bm.verts.new(to_bl(lx + 0.6 * math.cos(t * math.pi / 4), yy, lz + 0.6 * math.sin(t * math.pi / 4)))
                      for t in range(8)])
        bm.to_mesh(me)
        bm.free()
        me.materials.append(k.mats["marker_pad"])
        ob = bpy.data.objects.new("Marker_pad", me)
        k.render_only.objects.link(ob)
        obs.append(ob)
    for ob in obs:
        ob.hide_render = True
    return obs


# ---------------------------------------------------------------- Render and export

def render(k, out_dir, views, samples, res, cutaway, marker_obs, plan):
    sc = bpy.context.scene
    for m in bpy.data.materials:                 # Stand in for in-game bloom.
        b = m.node_tree.nodes.get("Principled BSDF") if m.node_tree else None
        if b and b.inputs["Emission Strength"].default_value > 0 and not m.name.startswith("marker_"):
            b.inputs["Emission Strength"].default_value *= 2.5
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.render.resolution_x, sc.render.resolution_y = res
    items = [i.identifier for i in sc.view_settings.bl_rna.properties["view_transform"].enum_items]
    sc.view_settings.view_transform = "AgX" if "AgX" in items else "Filmic"
    sc.view_settings.look = "None"
    os.makedirs(out_dir, exist_ok=True)
    vis = bpy.data.collections[f"{k.map_id}_visual"].objects
    for name, view in views:
        cd = bpy.data.cameras.new(name)
        cd.clip_end = 5000
        cam = bpy.data.objects.new("Cam_" + name, cd)
        sc.collection.objects.link(cam)
        is_plan = name == "plan"
        if is_plan:
            cx, cz, extent = plan
            cd.type = "ORTHO"
            cd.ortho_scale = extent
            cam.location = to_bl(cx, 120.0, cz)
            cam.rotation_euler = (0, 0, 0)
            sc.render.resolution_x, sc.render.resolution_y = res[1], res[1]
        else:
            eye, target, lens = view
            cd.lens = lens
            e, t = to_bl(*eye), to_bl(*target)
            cam.location = e
            cam.rotation_euler = (t - e).to_track_quat("-Z", "Y").to_euler()
            sc.render.resolution_x, sc.render.resolution_y = res
        sc.camera = cam
        hide = set(cutaway) if (is_plan or name.startswith("cut")) else set()
        for ob in vis:
            ob.hide_render = ob.name.split("_")[0] in hide
        for ob in marker_obs:
            ob.hide_render = not is_plan
        sc.render.filepath = os.path.join(out_dir, f"{k.map_id}_{name}.png")
        bpy.ops.render.render(write_still=True)
        print(f"RENDERED {sc.render.filepath}")


def export_glb(k, path):
    for ob in bpy.data.objects:
        ob.select_set(False)
    for c in (bpy.data.collections[f"{k.map_id}_visual"], bpy.data.collections[f"{k.map_id}_collision"]):
        for ob in c.objects:
            ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_yup=True, export_extras=False, export_lights=False, export_cameras=False)
    print(f"EXPORTED {path} {os.path.getsize(path) / 1e6:.1f} MB")


def record_pipes(k):
    """Wrap k.pipe so each call records its points, radius and the faces it added (per batch)."""
    pipes = []
    orig = k.pipe

    def pipe(group, mat, pts, r, *args, **kw):
        before = {key: len(f) for key, (_, f) in k.batches.items()}
        orig(group, mat, pts, r, *args, **kw)
        own = {key: (before.get(key, 0), len(f)) for key, (_, f) in k.batches.items() if len(f) != before.get(key, 0)}
        pipes.append({"group": group, "pts": [tuple(p) for p in pts], "r": r, "own": own})
    k.pipe = pipe
    return pipes


def check_pipes(map_id, k, pipes, reach=0.3):
    """Report open pipe ends that lead nowhere. An end counts as connected when (a) the pipe is a closed
    loop, (b) it touches another pipe (within that pipe's radius of its axis), (c) something other than the
    pipe itself lies within r + reach straight ahead of the end (a wall, floor, fitting), or (d) the end is
    buried in other geometry. A pipe that just stops beside a wall or in mid-air is reported. Coordinates
    are printed in Godot space (x, y, z)."""
    from mathutils.bvhtree import BVHTree
    from mathutils.geometry import intersect_point_line
    verts, polys, owner = [], [], []
    for key, (vs, fs) in k.batches.items():
        base = len(verts)
        verts.extend(vs)
        for fi, f in enumerate(fs):
            polys.append(tuple(base + i for i in f))
            owner.append((key, fi))
    tree = BVHTree.FromPolygons(verts, polys)

    def foreign(p, idx):
        key, fi = owner[idx]
        lo, hi = p["own"].get(key, (0, 0))
        return not lo <= fi < hi

    segs = [(j, Vector(to_bl(*a)), Vector(to_bl(*b)), q["r"]) for j, q in enumerate(pipes)
            for a, b in zip(q["pts"], q["pts"][1:])]
    loose = []
    for pi, p in enumerate(pipes):
        pts = p["pts"]
        if (Vector(pts[0]) - Vector(pts[-1])).length < 1e-3:
            continue                                           # Closed loop.
        for end, nxt in ((pts[0], pts[1]), (pts[-1], pts[-2])):
            c = Vector(to_bl(*end))
            d = (c - Vector(to_bl(*nxt))).normalized()
            ok = False
            for j, a, b, rj in segs:                            # (b) another pipe.
                if j == pi:
                    continue
                q, t = intersect_point_line(c, a, b)
                t = min(1.0, max(0.0, t))
                if (c - (a + (b - a) * t)).length <= rj + 0.5 * p["r"]:
                    ok = True
                    break
            if not ok:                                          # (c) ahead, from the axis and the rim.
                side = d.orthogonal().normalized() * p["r"] * 0.7
                for o in (Vector(), side, -side, d.cross(side), -d.cross(side)):
                    hit = tree.ray_cast(c + o - d * 0.02, d, p["r"] + reach)
                    if hit[0] is not None and foreign(p, hit[2]):
                        ok = True
                        break
            if not ok:                                          # (d) buried: on a surface, or inside a solid
                ok = any(foreign(p, idx) for (_, _, idx, _) in tree.find_nearest_range(c, p["r"] * 0.6))
            if not ok:                                          # (some ray's first hit is a back face).
                for v in (d, Vector((1, 0, 0)), Vector((-1, 0, 0)), Vector((0, 1, 0)), Vector((0, -1, 0)),
                          Vector((0, 0, 1)), Vector((0, 0, -1))):
                    hit = tree.ray_cast(c + v * 0.01, v, 50.0)
                    if hit[0] is not None and foreign(p, hit[2]) and hit[1].dot(v) > 0.0:
                        ok = True
                        break
            if not ok:
                loose.append((p["group"], end, p["r"]))
    for g, e, r in loose:
        print(f"LOOSE_PIPE {map_id} {g} end=({e[0]:.2f}, {e[1]:.2f}, {e[2]:.2f}) r={r:.2f}")
    print(f"PIPES {map_id} pipes={len(pipes)} loose_ends={len(loose)}")
    return loose


# Per map, measured 2026-12-26 on the RTX 5050 laptop (ART_STYLE.md section 4): split screen with 6 bots still makes
# 120 fps in the slowest 1% of the frames with twice the geometry of dock2 and of tower2.
TRIANGLE_LIMIT = 300_000
# Visual meshes, one per (group, material) batch: roughly draw calls. Raise it only after measuring split screen again.
MESH_LIMIT = 200
MESH_BUDGET = {"training": 80, "gunrange": 60}         # Maps with a lower limit of their own.


def _footprint(c, size, yaw):
    """Blender-space XY corners of a collision box (center, size, yaw as stored in MapKit.cols)."""
    ca, sa = math.cos(-yaw), math.sin(-yaw)
    hx, hy = size.x / 2, size.y / 2
    return [(c.x + px * ca - py * sa, c.y + px * sa + py * ca) for px, py in ((-hx, -hy), (hx, -hy), (hx, hy), (-hx, hy))]


def _overlap_depth(p, q):
    """Smallest penetration of two convex XY polygons along their edge normals (<= 0: apart)."""
    depth = float("inf")
    for poly in (p, q):
        for i in range(len(poly)):
            (x0, y0), (x1, y1) = poly[i], poly[(i + 1) % len(poly)]
            nx, ny = y0 - y1, x1 - x0
            ln = math.hypot(nx, ny)
            if ln < 1e-9:
                continue
            nx, ny = nx / ln, ny / ln
            a = [x * nx + y * ny for x, y in p]
            b = [x * nx + y * ny for x, y in q]
            depth = min(depth, min(max(a), max(b)) - max(min(a), min(b)))
            if depth <= 0:
                return depth
    return depth


def _hull2d(pts):
    """Convex hull (monotone chain) of XY points."""
    pts = sorted(set(pts))
    if len(pts) < 3:
        return pts
    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
    lo, hi = [], []
    for p in pts:
        while len(lo) >= 2 and cross(lo[-2], lo[-1], p) <= 0:
            lo.pop()
        lo.append(p)
    for p in reversed(pts):
        while len(hi) >= 2 and cross(hi[-2], hi[-1], p) <= 0:
            hi.pop()
        hi.append(p)
    return lo[:-1] + hi[:-1]


def blocked_walkways(k, pen=0.05):
    """Cover (collision named Cover*) that sits in a stair step (Stair*) or a ramp (Ramp*): the dock2 end-stair
    crates stood half inside the stairs for two rounds because nothing checked this. Returns messages."""
    covers, walks = [], []
    for name, c, size, yaw in k.cols:
        item = (name, _footprint(c, size, yaw), c.z - size.z / 2, c.z + size.z / 2)
        if name.startswith("Cover"):
            covers.append(item)
        elif name.startswith("Stair"):
            walks.append(item)
    for name, pts in k.hulls:
        if name.startswith("Ramp"):
            walks.append((name, _hull2d([(p.x, p.y) for p in pts]), min(p.z for p in pts), max(p.z for p in pts)))
    out = []
    for cn, cp, cz0, cz1 in covers:
        hit = set()
        for wn, wp, wz0, wz1 in walks:
            if min(cz1, wz1) - max(cz0, wz0) <= pen:
                continue
            if _overlap_depth(cp, wp) > pen:
                hit.add(wn.rstrip("0123456789"))
        if hit:
            cx = sum(x for x, _ in cp) / 4
            cy = sum(y for _, y in cp) / 4
            out.append(f"cover {cn} at Godot ({cx:.1f}, {-cy:.1f}) overlaps {', '.join(sorted(hit))}")
    return out


def collision_tree(k):
    """BVH over every collision box and hull (Blender space), for checks that ray-cast the playable solid."""
    from mathutils.bvhtree import BVHTree
    verts, polys = [], []
    for _, c, size, yaw in k.cols:
        ca, sa = math.cos(-yaw), math.sin(-yaw)
        base = len(verts)
        for dz in (-0.5, 0.5):
            for dx, dy in ((-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)):
                px, py = dx * size.x, dy * size.y
                verts.append(Vector((c.x + px * ca - py * sa, c.y + px * sa + py * ca, c.z + dz * size.z)))
        for f in ((0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)):
            polys.append(tuple(base + i for i in f))
    for _, pts in k.hulls:
        bm = bmesh.new()
        for q in pts:
            bm.verts.new(q)
        bmesh.ops.convex_hull(bm, input=bm.verts)
        bm.verts.index_update()
        base = len(verts)
        verts.extend(v.co.copy() for v in bm.verts)
        polys.extend(tuple(base + v.index for v in f.verts) for f in bm.faces)
        bm.free()
    return BVHTree.FromPolygons(verts, polys)


STAIR_CLEAR = 1.5      # No deadly drop allowed this close beyond either end of a stair.
STAIR_DROP = 0.6       # Floor lower than the stair end by more than this counts as a drop.


def _in_hazard(hazards, x, y, z):
    """Whether falling at (x, z) down to height y ends inside or passes through a hazard box."""
    return any(b[0] <= x <= b[1] and b[4] <= z <= b[5] and y <= b[3] for _, _, b, *_ in hazards)


def stair_exit_problems(k, hazards=(), tree=None):
    """No stair may lead into a deadly fall: beyond each end of every stair (MapKit.stair_runs, sampled at the
    centre and 0.5 m in from both sides), a drop within STAIR_CLEAR metres that ends in the void or in a hazard
    box (layout HAZARDS) is reported, unless a wall or railing closes the way first. Drops onto a floor are fine:
    they hurt nobody and dropping is a route (owner, 2026-12-25). Returns messages."""
    tree = tree or collision_tree(k)
    down = Vector((0.0, 0.0, -1.0))
    out = []
    for name, ends in k.stair_runs:
        for idx, (pts, (ox, oz), y) in enumerate(ends):
            d_bl = Vector((ox, -oz, 0.0))
            worst = None
            for (x, z) in pts:
                edge = Vector(to_bl(x, y + 0.5, z)) + d_bl * 0.02
                dist = 0.25
                while dist <= STAIR_CLEAR + 1e-6:
                    hit = tree.ray_cast(edge, d_bl, dist)
                    if hit[0] is not None:
                        break                                    # Wall or railing closes the exit.
                    p = Vector(to_bl(x + ox * dist, y + 1.2, z + oz * dist))
                    hit = tree.ray_cast(p, down, 1.2 + STAIR_DROP)
                    if hit[0] is None:
                        below = tree.ray_cast(p, down, 200.0)
                        fall = (below[3] - 1.2) if below[0] is not None else float("inf")
                        if below[0] is not None and not _in_hazard(hazards, p.x, below[0].z, -p.y):
                            break                                # Lands on a safe floor.
                        if worst is None or dist < worst[0]:
                            worst = (dist, fall)
                        break
                    dist += 0.25
            if worst is not None:
                cx = sum(p[0] for p in pts) / len(pts)
                cz = sum(p[1] for p in pts) / len(pts)
                which = "start" if idx == 0 else "end"
                fall = "into the void" if worst[1] == float("inf") else f"{worst[1]:.1f} m into a hazard"
                out.append(f"stair {name} {which} at ({cx:.1f}, {y:.1f}, {cz:.1f}) drops {fall} {worst[0]:.2f} m beyond "
                           f"its edge (needs {STAIR_CLEAR} m of floor or a railing)")
    return out


# Edges are open by default and marked with edge_line(); a rail needs one of these reasons (owner, 2026-12-25,
# MAP_PLAN.md). tests/edge_test.gd limits how much of a map's edges they may close.
RAIL_REASONS = {
    "hole": "the opening of an indoor stairwell, where walking through the room must not end in a fall",
    "narrow": "a bridge at most 3 m wide, on one side only",
    "steer": "placed on purpose to steer a route; use crates or solid walls for cover, shots stop at a rail unseen",
    "boundary": "nothing playable behind it",
}


PAD_RISE = 3.5         # Pad apex above the higher end, as in tools/make_maps.py.


def rail_problems(k, layout):
    """Rails without a valid reason, and rails across a shortcut (layout SHORTCUTS) or a jump pad's flight."""
    out = [f"rail {name} at ({pts[0][0]:.1f}, {pts[0][2]:.1f}, {pts[0][1]:.1f}) needs why= one of "
           f"{', '.join(RAIL_REASONS)}" for name, why, pts in k.rails if why not in RAIL_REASONS]
    known = {f"Rail{name}" for name, _, _ in k.rails}
    out += [f"collider {c[0]} is a rail not made by MapKit.rail" for c in k.cols
            if c[0].startswith("Rail") and c[0].rstrip("0123456789") not in {n.rstrip("0123456789") for n in known}]
    segments = [(name, a, b) for name, _, pts in k.rails for a, b in zip(pts, pts[1:])]
    tree = collision_tree(k)
    for sid, start, end, *_ in getattr(layout, "SHORTCUTS", ()):
        floors, top = [], 17.0                          # Every floor level at the start: the layout gives (x, z).
        for _ in range(8):
            hit = tree.ray_cast(Vector(to_bl(start[0], top, start[1])), Vector((0.0, 0.0, -1.0)), 40.0)
            if hit[0] is None:
                break
            floors.append(hit[0].z)
            top = hit[0].z - 0.3
        for name, a, b in segments:
            t = _crossing(start, end, a, b)
            if t is not None and any(abs(a[2] + (b[2] - a[2]) * t - f) < 0.6 for f in floors):
                out.append(f"rail {name} at ({a[0]:.1f}, {a[2]:.1f}, {a[1]:.1f}) crosses shortcut {sid}")
    for pad, p, q in getattr(layout, "PADS", ()):
        top = max(p[1], q[1]) + getattr(layout, "PAD_RISES", {}).get(pad, PAD_RISE)
        up, down = (top - p[1]) ** 0.5, (top - q[1]) ** 0.5
        for i in range(41):                             # Ballistic arc; the body is 1 m wide and 1.75 m tall.
            s = i / 40 * (up + down)
            y = top - (s - up) ** 2
            x, z = (p[j] + (q[j] - p[j]) * i / 40 for j in (0, 2))
            hits = {name for name, a, b in segments if _segment_distance(x, z, a, b) < 0.5 and
                    min(a[2], b[2]) - 1.75 < y < max(a[2], b[2]) + 1.0}
            if hits:
                out.append(f"rail {', '.join(sorted(hits))} is in the flight of pad {pad} at ({x:.1f}, {y:.1f}, {z:.1f})")
                break
    return out


def _crossing(p, q, a, b):
    """Where the segment p-q (x, z) crosses a-b, as the fraction along a-b, or None."""
    rx, rz, sx, sz = q[0] - p[0], q[1] - p[1], b[0] - a[0], b[1] - a[1]
    d = rx * sz - rz * sx
    if abs(d) < 1e-9:
        return None
    t = ((a[0] - p[0]) * sz - (a[1] - p[1]) * sx) / d
    u = ((a[0] - p[0]) * rz - (a[1] - p[1]) * rx) / d
    return u if 0 <= t <= 1 and 0 <= u <= 1 else None


def _segment_distance(x, z, a, b):
    dx, dz = b[0] - a[0], b[1] - a[1]
    t = max(0.0, min(1.0, ((x - a[0]) * dx + (z - a[1]) * dz) / max(dx * dx + dz * dz, 1e-9)))
    return math.hypot(x - a[0] - dx * t, z - a[1] - dz * t)


def edge_ring(k, r, y, a0=0.0, a1=360.0, cx=0.0, cz=0.0, sides=192):
    """edge_line() along a circle: the strip lies between r and r + 0.1."""
    k.ring("Guide", "guide", cx, cz, y - 0.04, y + 0.012, r, r + 0.1, sides=sides, a0=a0, a1=a1, bevel=0)


def ore_cart(k, x, y, z, paint, frame, metal, ore, yaw_deg=0.0, seed=0, rail=0.06):
    """Ore cart on a 1.2 m track with rails of that height on the floor y, rolling along its local z axis: cover of 2.2 x 2.4 x 3.4 m.
    paint, frame, metal and ore are materials of the map."""
    import random
    rnd = random.Random(seed)
    ca, sa = math.cos(math.radians(yaw_deg)), math.sin(math.radians(yaw_deg))

    def at(lx, h, lz):
        return (x + lx * ca - lz * sa, y + rail + h, z + lx * sa + lz * ca)

    def box(mat, lx, h, lz, size, bevel=0.03):
        k.vbox_c("Cart", mat, at(lx, h, lz), size, bevel, yaw_deg=yaw_deg)

    def side(lx, h):
        """Half width and half length of the tub at height h: it widens toward the top."""
        t = (h - 0.78) / 1.5
        return lx * (0.78 + 0.28 * t), 1.25 + 0.4 * t
    for s in (-1, 1):
        box(frame, s * 0.45, 0.62, 0.0, (0.18, 0.26, 3.1))
        box(frame, 0.0, 0.62, s * 1.5, (1.5, 0.3, 0.16))                           # Buffer beam and coupling.
        k.cyl("Cart", metal, at(0.0, 0.62, s * 1.55), at(0.0, 0.62, s * 1.7), 0.14, sides=12)
        k.cyl("Cart", metal, at(-0.72, 0.38, s * 0.95), at(0.72, 0.38, s * 0.95), 0.07, sides=8)
        for w in (-1, 1):                                                          # Wheel, and its flange inside the rail.
            k.cyl("Cart", metal, at(w * 0.54, 0.38, s * 0.95), at(w * 0.7, 0.38, s * 0.95), 0.32, sides=20)
            k.cyl("Cart", metal, at(w * 0.5, 0.38, s * 0.95), at(w * 0.54, 0.38, s * 0.95), 0.37, sides=20)
            k.cyl("Cart", frame, at(w * 0.7, 0.38, s * 0.95), at(w * 0.74, 0.38, s * 0.95), 0.12, sides=12)
    tub = []
    for h in (0.78, 2.28):
        hx, hz = side(1, h)
        tub += [at(sx * hx, h, sz * hz) for sx in (-1, 1) for sz in (-1, 1)]
    k.solid("Cart", paint, tub)
    hx, hz = side(1, 2.28)
    for s in (-1, 1):                                                              # Rim, and ribs that follow the slope.
        box(frame, s * (hx - 0.02), 2.31, 0.0, (0.12, 0.18, 2 * hz + 0.08))
        box(frame, 0.0, 2.31, s * (hz - 0.02), (2 * hx, 0.18, 0.12))
        for lz in (-0.95, 0.0, 0.95):
            k.solid("Cart", frame, [at(side(s, h)[0] + s * o, h, lz + d) for h in (0.78, 2.26) for o in (-0.03, 0.06)
                                    for d in (-0.06, 0.06)])
        for lx in (-0.45, 0.45):
            k.solid("Cart", frame, [at(lx + d, h, s * (side(1, h)[1] + o)) for h in (0.78, 2.26) for o in (-0.03, 0.05)
                                    for d in (-0.06, 0.06)])
    for i in range(3):                                                             # Ore heaped above the rim.
        for j in range(5):
            high = 1.0 - 0.45 * abs(i - 1) - 0.2 * abs(j - 2)
            k.rock("CartOre", ore, at((i - 1) * 0.58 + rnd.uniform(-0.08, 0.08), 2.2 + 0.22 * high, (j - 2) * 0.62),
                   rnd.uniform(0.36, 0.46), seed=seed * 31 + i * 5 + j, collide=False, subdiv=1, jag=0.3)
    k.col_box_c("CoverCart", (x, y + 1.2, z), (2.2, 2.4, 3.4), yaw_deg=yaw_deg)


def budget_problems(map_id, stats):
    """Return why this build is over its triangle or mesh budget (empty when within)."""
    out = []
    if stats["triangles"] > TRIANGLE_LIMIT:
        out.append(f"triangles {stats['triangles']} > {TRIANGLE_LIMIT}")
    limit = MESH_BUDGET.get(map_id, MESH_LIMIT)
    if stats["objects"] > limit:
        out.append(f"meshes {stats['objects']} > {limit}: each new (group, material) batch adds draw calls; "
                   f"put new parts in a group that already uses the material")
    return out


def run(map_id, layout, build, views, scene, cutaway=(), plan=(0.0, 0.0, 80.0)):
    """build(k) adds geometry; scene(k) adds render-only lights/planet/signs. views: {name: (eye, target,
    lens)}; 'plan' (orthographic, top-down over plan=(cx, cz, extent)) is always available. cutaway: visual
    group prefixes hidden in the plan and in views whose name starts with 'cut'."""
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    opt = {"--render": None, "--samples": "48", "--res": "1600x900", "--views": "concept", "--save": None,
           "--glb": None}
    check = "--check-pipes" in argv
    for i, a in enumerate(argv):
        if a in opt and i + 1 < len(argv):
            opt[a] = argv[i + 1]
    mapkit.reset_scene()
    k = Kit(map_id)
    common_materials(k)
    pipes = record_pipes(k)
    build(k)
    teleporters(k, layout)
    loose = check_pipes(map_id, k, pipes)
    if check:
        return
    cutaway = tuple(cutaway) + ("Ceil", "RingCeil")
    stats = k.finish()
    print(f"BUILD {map_id} objects={stats['objects']} triangles={stats['triangles']} colliders={stats['colliders']}")
    problems = budget_problems(map_id, stats)
    for p in problems:
        print(f"BUDGET_FAIL {map_id} {p}")
    blocked = blocked_walkways(k) + stair_exit_problems(k, getattr(layout, "HAZARDS", ()))
    blocked += rail_problems(k, layout)
    blocked += [f"pipe end leads nowhere: {g} at ({e[0]:.2f}, {e[1]:.2f}, {e[2]:.2f})" for g, e, _ in loose]
    for p in blocked:
        print(f"LAYOUT_FAIL {map_id} {p}")
    if problems and opt["--glb"]:
        print(f"BUDGET_FAIL {map_id} not exported: fix the model, or measure on the laptop and raise the budget")
        sys.exit(1)
    if blocked and opt["--glb"]:
        print(f"LAYOUT_FAIL {map_id} not exported: fix the problems above (docs/MAP_PIPELINE.md, model rules)")
        sys.exit(1)
    if opt["--glb"]:
        export_glb(k, os.path.abspath(opt["--glb"]))
    scene(k)
    obs = markers(k, layout)
    if opt["--save"]:
        bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(opt["--save"]))
    if opt["--render"]:
        w, h = (int(v) for v in opt["--res"].split("x"))
        names = list(views) + ["plan"] if opt["--views"] == "all" else opt["--views"].split(",")
        render(k, os.path.abspath(opt["--render"]), [(n, views.get(n)) for n in names], int(opt["--samples"]),
               (w, h), cutaway, obs, plan)
