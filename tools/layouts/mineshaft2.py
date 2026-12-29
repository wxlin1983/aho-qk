"""Layout numbers for the Mine Shaft (mineshaft2).
Shared by tools/blender/maps/build_mineshaft2.py and tools/make_maps.py.
Design rules and overview: docs/MAP_PLAN.md.

Coordinates follow tools/mapgen.py: meters, +x east, +y up, +z south. Angles are Godot headings in degrees
measured from +x (east) toward +z (south): 0 = east, 90 = south, 180 = west, 270 = north.

Concept: an inverted amphitheatre. Three walkable rings step DOWN toward the centre (outer ring highest),
a sump at the bottom, a helical drill hanging from a walkable crown, one narrow bridge to the crown and a
separate strafe gap. The east half of the outer wall is raw asteroid rock.

Around the main space: a lower ring corridor at -4 m runs under Ring 2 (two tunnels from the sump at 0 and 180 degrees);
a maintenance tunnel at 6 m behind the west and north wall links the annex, two doors onto Ring 3 and a
curved stairwell down to an outward tunnel from the lower ring (340 degrees). Ring 3 gets a canopy over
its outer edge and two ore carts as cover.
"""
import math
import areas as A
import clips

SUMP_Y = -4.0
G, M, U, CROWN = 0.0, 3.0, 6.0, 9.0
BALCONY_Y = 10.0             # S2 launch balcony: 1 m above the crown so the 8.5 m gap is a strafe jump,
                             # and 3.5 m headroom over Ring 3 below it (LEVEL_DESIGN).

R_SUMP = 10.0                # Sump floor radius (-4 m).
RING1 = (10.0, 15.0)         # 0 m (inner, lowest).
RING2 = (15.0, 21.0)         # 3 m.
RING3 = (21.0, 28.0)         # 6 m (outer, highest).
R_WALL = 28.0                # Outer wall inner face.
WALL_TOP = 18.0              # Steel facade height (west half); rock above and on the east half.
CLIP_Y = 24.0                # Invisible lid: crown 9 m + rocket jump 11.2 m = 20.2 m.
SIDES = 48                   # Ring polygon resolution.

# Drill (landmark) and its crown platform at 9 m: Mega.
CROWN_R = (3.2, 7.5)         # Walkable crown ring (inner = drill column).
DRILL_TIP_Y = -0.5           # 3.5 m above the sump floor, so the sump stays walkable under it.
BORE_R = 4.2                 # Closed split hatch in the sump floor under the drill: wider than the whole screw
                             # (SCREW_TOP_R), so the screw could be lowered through it (no drilling into floor).
HOUSING_R = 5.2              # Clamp housing under the crown (7.7 -> 6 m): wider than the bore, so it is the
                             # stroke stop and stays at the crown while the screw goes down.
SCREW_TOP_Y = 6.0
SCREW_TOP_R = 4.0            # Widest point of the screw flight (its top); was 5.7, wider than the bore.
SCREW_FIN = 1.5              # Flight width at the top; the core is SCREW_TOP_R - SCREW_FIN there.

# Bridge: Ring 3 (6 m, east) ramp up to the crown (9 m). Ring 2 headroom >= 3 m (thin truss deck).
BRIDGE_ANGLE = 0.0
BRIDGE_W = 3.0
BRIDGE_R = (24.0, 7.5)       # Ramp from r = 24 (on Ring 3) to the crown edge.

# S2 balcony (west) at 10 m, ending 8.5 m from the crown edge; run-up starts in the west annex.
BALCONY_ANGLE = 180.0
BALCONY_W = 4.0
BALCONY_END_R = 16.0
ANNEX = (-37.0, -27.0, -8.0, 8.0)          # Bay behind the west wall: floor 6 m, x0, x1, z0, z1.
ANNEX_DECK_X = (-37.0, -33.0)              # Back deck at 10 m (start of the run-up).
ANNEX_STAIR_Z = ((4.5, 8.0),)              # Stair 6 -> 10 m, rising west; the north side is the tunnel door.

# Ring stairs: (r_in, r_out, a0, a1) climbing from a0 to a1.
STAIRS_SUMP = [(7.2, 9.9, 50.0, 100.0), (7.2, 9.9, 230.0, 280.0)]          # -4 -> 0.
STAIRS_R1 = [(12.4, 14.95, 100.0, 136.0), (12.4, 14.95, 220.0, 256.0), (12.4, 14.95, 340.0, 376.0)]  # 0 -> 3.
STAIRS_R2 = [(18.4, 20.95, 40.0, 66.0), (18.4, 20.95, 160.0, 186.0), (18.4, 20.95, 280.0, 306.0)]   # 3 -> 6.

# S1: big copper pipe along the Ring 3 riser; its flat top (4.5 m) is a step from Ring 2 up to Ring 3.
PIPE_STEP = (19.3, 21.0, 200.0, 236.0, 4.5)   # r_in, r_out, a0, a1, top.

# Round-2 interiors.
LOW_RING = (16.0, 20.0)                 # Lower ring corridor at the sump level, ceiling 0 (Ring 2 slab above).
LOW_H = 4.0
SUMP_TUNNELS = [0.0, 180.0]             # Radial tunnels sump -> lower ring through Ring 1 (4 m wide).
OUT_TUNNEL = 340.0                      # Radial tunnel lower ring -> stairwell, under Ring 3.
MAINT_R = (29.5, 33.5)                  # Maintenance tunnel behind the wall.
MAINT_A = (195.3, 300.0)                # Flat part at 6 m (ceiling 10 m); a0 opens into the annex.
MAINT_STAIR_A = (336.0, 300.0)          # Curved stair -4 -> 6 climbing from 336 to 300 degrees.
MAINT_END = 344.0                       # Landing 336..344 at -4, door to the outward tunnel at 340.
MAINT_DOORS = [232.5, 262.5]            # Doors through the facade onto Ring 3 (the old fake doors).
CANOPY = (25.0, 28.0, 9.6)              # Ring 3 outer canopy: r0, r1, underside (cut at the annex and bridge).
CANOPY_CUTS = [(163.0, 197.0), (-6.0, 6.0)]
CARTS = [150.0, 320.0]                  # Ore carts on Ring 3 (r 24.5, 2.4 m: cover).

# Items: (item_id, x, y, z). Proposal only; checked with tools/layouts/layout_checks.py.
ITEMS = [
    ("health_mega", 0.0, CROWN, 5.4),           # Crown, south side.
    ("armor_body", -30.5, U, -5.0),             # West annex floor: 31 m from the Mega, S2 run-up start.
    ("armor_combat", 9.0, M, -15.6),            # Ring 2 north-east.
    ("weapon_rl", -12.7, M, 12.7),              # Ring 2 south-west (MAP_PLAN: rocket on Ring 2).
    ("weapon_rg", 0.0, U, -24.5),               # Ring 3 north: long sightline across the shaft.
    ("weapon_lg", 5.8, G, -10.0),               # Ring 1 north-east.
    ("weapon_sg", -10.9, G, 4.0),               # Ring 1 west.
    ("weapon_gl", -6.0, SUMP_Y, -4.0),          # Sump.
    ("weapon_pg", 17.3, U, 17.3),               # Ring 3 south-east, by the rock.
    ("health_large", 5.0, SUMP_Y, -5.0),
    ("health", 24.0, U, -6.0), ("health", -24.0, U, -12.0), ("health", 0.0, M, -18.0),
    ("health", 11.2, G, 4.5), ("health", -18.0, M, -5.0),
    ("health_small", -5.5, CROWN, 0.0), ("health_small", -17.5, 10.0, 0.0), ("health_small", -21.0, 10.0, 0.0),
    ("health_small", -27.0, 10.0, 0.0),
    ("armor_shard", 12.0, 8.18, 0.0), ("armor_shard", 16.0, 7.45, 0.0), ("armor_shard", 20.0, 6.73, 0.0),
    ("ammo_rl", -16.0, M, 9.5), ("ammo_rl", 18.0, M, 4.0), ("ammo_rg", 4.0, U, -25.0), ("ammo_rg", -24.0, U, 14.0),
    ("ammo_lg", 9.0, G, -8.0), ("ammo_sg", -11.5, G, 8.0), ("ammo_gl", -3.0, SUMP_Y, -5.0),
    ("ammo_pg", 21.0, U, 14.0), ("ammo_mg", 0.0, G, 12.5),
    ("armor_shard", 18.0, SUMP_Y, 0.0), ("armor_shard", -18.0, SUMP_Y, 0.0), ("health", 0.0, SUMP_Y, -18.0),
    ("ammo_lg", 0.0, SUMP_Y, 18.0),
    ("health_large", 31.5 * math.cos(math.radians(250)), U, 31.5 * math.sin(math.radians(250))),
    ("ammo_rg", 31.5 * math.cos(math.radians(215)), U, 31.5 * math.sin(math.radians(215))),
    ("haste", 16.5, -4.0, -6.0),  # Lower ring corridor: a detour from the pads and the red armor.
]
SPAWNS = [
    ((-8.4, U, 23.0), (0.0, 0.0)), ((-8.4, U, -23.0), (0.0, 0.0)), ((5.5, U, -31.0), (-12.0, -27.9)),
    ((-12.6, M, -11.4), (0.0, 0.0)), ((16.9, M, 6.2), (0.0, 0.0)), ((-2.4, M, -16.9), (0.0, 0.0)),
    ((-10.8, G, 6.25), (0.0, 0.0)), ((-9.0, SUMP_Y, 15.6), (-16.3, 5.6)), ((5.5, SUMP_Y, 3.0), (0.0, 0.0)),
    ((-17.3, U, 17.3), (0.0, 0.0)),
]
PADS = [("PadSump", (0.0, SUMP_Y, 6.2), (0.0, M, 18.0))]     # Sump -> Ring 2 south; clear of the bore hatch
                                                             # (r 4.2) and the south sump stair (r 7.2).
PLAYER_CLIPS = [                                             # The four clamping yokes on the crown (clips.py).
    (f"Yoke{a}", [(math.cos(math.radians(a)) * r - math.sin(math.radians(a)) * w,
                   math.sin(math.radians(a)) * r + math.cos(math.radians(a)) * w)
                  for r, w in ((CROWN_R[1] - 0.15, -1.0), (CROWN_R[1] + 1.85, -1.0), (CROWN_R[1] + 1.85, 1.0), (CROWN_R[1] - 0.15, 1.0))],
     CROWN + 2.2, CLIP_Y) for a in (45, 135, 225, 315)]
SHORTCUTS = [
    ("S1", (-17.0, -9.0), (-22.0, -12.0), "Ring 2 踩銅管頂 (4.5 m) 跳上 Ring 3"),
    ("S2", (-35.0, 0.0), (-7.5, 0.0), "西側陽台 10 m strafe 跳過 8.5 m 到鑽頭頂 9 m (23 m 助跑)"),
]

_canopy = A.ring(CANOPY[0], CANOPY[1]) * (1 - sum(b - a for a, b in CANOPY_CUTS) / 360.0)
_under = BALCONY_W * (R_WALL - BALCONY_END_R) + BRIDGE_W * (BRIDGE_R[0] - BRIDGE_R[1])
_tun = 4.0 * (LOW_RING[0] - RING1[0]) * len(SUMP_TUNNELS) + 4.0 * (MAINT_R[0] - LOW_RING[1])
AREAS = [
    ("open", A.ring(0, R_SUMP) + A.ring(*RING1) + A.ring(*RING2) + A.ring(*RING3) + A.ring(*CROWN_R) - _canopy - _under,
     "集水坑、三圈環道、鑽頭頂"),
    ("semi", _canopy + _under, "Ring 3 雨遮下、陽台和橋底下"),
    ("closed", A.rect(*ANNEX), "西側凹室"),
    ("closed", A.ring(*LOW_RING) + _tun, "下層環形走道和隧道"),
    ("closed", A.ring(*MAINT_R, MAINT_A[0], MAINT_END), "維修隧道和樓梯井"),
]
AREA_TARGET = (55, 15, 30)
