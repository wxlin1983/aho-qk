"""Layout numbers for the Hydroponics (hydro2).
Shared by tools/blender/maps/build_hydro2.py and tools/make_maps.py.
Design rules and overview: docs/MAP_PLAN.md.

Coordinates follow tools/mapgen.py (meters, +x east, +y up, +z south). The terraces climb north; the east
side is one huge curved pressure window (concept right), the west wall carries the copper mains.

Staggered terraces (concept): T1 0 m (south), T2 3 m, T3 6 m only on the west part, an east "bay" at the
T2 level beside T3, and T4 9 m along the north wall. T4 overlooks the bay: the 6 m drop of MAP_PLAN S2.

Around the main space: a service corridor behind the west wall climbs T1 -> T4 with a door onto every terrace and ends in
a seedling room behind the north wall (the north window looks into it). Under T3 a pump room (floor -1)
links the irrigation channel (through a tunnel under T2, behind the waterfall) and the east bay (a stair
up through a hatch in the bay floor). Under the T4 east end a control room opens onto the bay. Pergolas
over T2 west and T1 east are the half-covered spaces.

The water runs in a loop: weir box on T2, waterfall, channel, tunnel, sump in the pump room, pumps, return pipes in
the wall, weir box.
"""
import areas as A
import clips

HALF = 28.0
T1, T2, T3, T4 = 0.0, 3.0, 6.0, 9.0
WEST_WALL_H = 15.0
ROOF_Y = 24.0

# Terrace footprints (x0, x1, z0, z1, top).
TERRACES = [
    (-HALF, HALF, 12.0, HALF, T1),
    (-HALF, HALF, -6.0, 12.0, T2),
    (10.0, HALF, -20.0, -6.0, T2),           # East bay at the T2 level.
    (-HALF, 10.0, -20.0, -6.0, T3),
    (-HALF, HALF, -HALF, -20.0, T4),
]
# Stairs: (x0, x1, z0, z1, from, to, climbing toward).
STAIRS = [
    (-24.0, -20.0, 12.0, 18.0, T1, T2, "north"),
    (6.0, 10.0, 12.0, 18.0, T1, T2, "north"),
    (-12.0, -8.0, -6.0, 0.0, T2, T3, "north"),
    (10.0, 16.0, -15.0, -11.0, T2, T3, "west"),
    (-22.0, -18.0, -20.0, -14.0, T3, T4, "north"),
    (0.0, 4.0, -20.0, -14.0, T3, T4, "north"),
]
# Irrigation channel across T1 (S1: jump the 4 m instead of using the footbridge), fed by a waterfall
# from T2. Bottom at -1.0 (a jump gets you out), water surface drawn at -0.7.
CHANNEL = (0.0, 4.0, 12.0, HALF, -1.0)
FOOTBRIDGE_Z = (19.0, 21.5)
# Way out of the channel on foot, at its south end, climbing east (LEVEL_DESIGN: two exits that need no jump; the other
# is the tunnel). It leads along the south wall toward the red armor.
CHANNEL_RAMP = (4.0, 6.5, 25.5, HALF)
S2_OPENING_X = (14.0, 24.0)               # Grated strip at T4's edge that marks the S2 drop into the bay (6 m, no fall damage).

# Planting beds (cover, 1.2 m: jumpable): (x0, x1, z0, z1, terrace top).
BED_H = 1.2
# Round 2c: beds keep >= 4 m clear in front of every stair foot and off the stair footprints (Codex review), and 2.5 m
# from walls, doors and each other.
BEDS = [
    (-16.0, -6.0, 21.0, 23.4, T1), (11.0, 17.4, 15.5, 17.9, T1), (9.0, 18.0, 23.0, 25.4, T1),
    (-14.0, -6.0, 15.0, 17.4, T1), (19.9, 24.9, 15.5, 17.9, T1),
    (-24.0, -14.0, 4.0, 6.4, T2), (-4.0, 6.0, 4.5, 6.9, T2), (12.0, 22.0, 2.0, 4.4, T2), (14.0, 24.0, 7.5, 9.9, T2),
    (-15.9, -12.1, -12.1, -7.6, T3), (-7.5, -1.5, -12.5, -10.1, T3),
    (21.0, 27.0, -15.9, -13.5, T2),
    (-14.0, -6.0, -25.5, -23.1, T4), (12.8, 21.8, -25.5, -23.1, T4),
]

ITEMS = [
    ("health_mega", -13.0, T3, -16.5),          # T3 (MAP_PLAN).
    ("armor_body", 25.0, T1, 26.0),             # T1 corner farthest from the Mega.
    ("weapon_sg", -10.0, T1, 26.0),             # T1.
    ("weapon_gl", 0.0, T4, -24.0),              # T4.
    ("weapon_rl", 20.0, T2, -9.0),              # East bay (below the S2 drop).
    ("weapon_lg", -20.0, T2, 0.0),
    ("weapon_rg", -25.0, T4, -24.0),            # T4 west end: looks down the whole hall.
    ("weapon_pg", 20.0, T2, 6.0),
    ("armor_combat", 24.0, T4, -24.0),
    ("health_large", 6.0, T3, -17.0),
    ("health", -18.5, T1, 15.0), ("health", 16.0, T1, 20.0), ("health", 0.0, T2, -3.0), ("health", 24.0, T2, -11.5),
    ("health", -26.0, T3, -8.0),
    ("health_small", 2.0, -1.0, 15.0), ("health_small", 2.0, -1.0, 18.0), ("health_small", 2.0, -1.0, 23.5),
    ("health_small", 2.0, -1.0, 26.5),
    ("armor_shard", 12.0, T4, -21.5), ("armor_shard", 18.0, T4, -21.5), ("armor_shard", 26.0, T4, -21.5),
    ("ammo_sg", -14.0, T1, 26.0), ("ammo_gl", 4.0, T4, -26.0), ("ammo_rl", 24.0, T2, -9.0), ("ammo_rl", -26.0, T2, 10.0),
    ("ammo_lg", -16.0, T2, -2.0), ("ammo_rg", -21.0, T4, -26.0), ("ammo_rg", 26.0, T1, 14.0), ("ammo_pg", 24.0, T2, 4.0),
    ("ammo_mg", -2.0, T3, -8.0),
    ("health", 0.0, -1.0, -13.0), ("ammo_lg", -31.5, T2, 6.0), ("ammo_rl", 2.0, T4, -33.0),
    ("health", -28.5, T4, -33.0),
    ("regen", -21.5, 3.0, 11.0),  # West end of T2, away from the Mega terrace.
]
# The middle of T2 and the edge of T3 are seen from every terrace above and below: spawn beside a wall instead.
SPAWNS = [
    ((-20.0, T1, 25.0), (0.0, 0.0)), ((-2.0, T1, 16.0), (0.0, 0.0)), ((16.0, T1, 13.5), (9.1, 17.5)),
    ((-32.0, T2, 8.0), (-29.0, 3.5)), ((-7.0, T2, -5.0), (-2.0, 4.0)), ((-24.5, T2, -4.5), (0.0, 0.0)),
    ((-1.0, T3, -19.0), (-2.0, -8.0)), ((19.0, T2, -22.5), (20.6, -16.0)), ((-20.0, T4, -25.0), (0.0, 0.0)),
    ((5.0, T4, -25.5), (0.0, 0.0)),
]
# Round-2 interiors.
WEST_CORR_X = (-34.0, -29.0)
# (z0, z1, floor at the north end z0, floor at z1): flat when equal, else a stair climbing north.
WEST_SEGS = [(16.0, 28.0, T1, T1), (10.0, 16.0, T2, T1), (-2.0, 10.0, T2, T2), (-8.0, -2.0, T3, T2),
             (-14.0, -8.0, T3, T3), (-20.0, -14.0, T4, T3), (-29.0, -20.0, T4, T4)]
WEST_DOORS = [(24.5, T1), (3.5, T2), (-10.5, T3), (-24.5, T4)]   # (z, floor) through the west wall.
NORTH_ROOM = (-34.0, 14.0, -36.0, -29.0)                       # At T4, 4.5 m high.
NORTH_DOORS_X = [-20.0, 11.0]
PUMP_ROOM = (-9.6, 9.6, -19.5, -6.4)                           # Floor -1, ceiling 5.5 (T3 slab above).
PUMP_Y, PUMP_H = -1.0, 6.5
TUNNEL = (0.0, 4.0, -6.0, 12.0)                                # Floor -1, ceiling 2.5 (under T2).
TUNNEL_H = 3.5
PUMPS = [(-5.0, -15.0), (5.0, -15.0), (-5.0, -10.0)]
SUMP = (0.0, 4.0, -10.4, -6.4)                                 # Grated, level with the floor: the tunnel's water ends here.
WEIR = (-0.6, 4.6, 10.0, 10.7)                                 # Box on T2 that feeds the waterfall, 0.45 m high (a step).
BAY_STAIR = (10.0, 18.0, -19.5, -16.5)                         # -1 -> 3 climbing east, open hatch above.
EAST_ROOM = (10.4, 27.6, -27.6, -20.4)                         # Floor 3 under T4 (ceiling 8.4).
EAST_ROOM_H = 5.4
EAST_DOORS_X = [21.0, 25.5]
CONSOLE = (13.0, 17.0, -24.6, -23.4)                           # Desk in the middle of the control room, 1.2 m high.
RACKS_X = [-24.0, -14.0, -2.0, 6.0]                            # Seedling racks along the north wall, 4 m long, 1.2 m deep.
# 4.2 m high. The beams run into any wall beside them, so posts (x, z) stand on the open sides only.
PERGOLAS = [(-28.0, -13.0, -5.0, 11.0, T2), (10.0, 28.0, 14.0, 28.0, T1)]
PERGOLA_POSTS = [[(-13.3, -4.7), (-13.3, 3.0), (-13.3, 10.7)],
                 [(10.3, 14.3), (10.3, 20.5), (27.7, 14.3), (27.7, 20.5), (27.7, 26.7)]]
PERGOLA_H = 4.2
# Cuts in the terrace blocks: (terrace index, x0, x1, z0, z1, floor top, ceiling or None for open).
CUTS = [
    (1, -0.4, 4.4, -6.0, 12.0, -1.0, 2.5),
    (3, -10.0, 10.0, -20.0, -6.0, -1.0, 5.5),
    (2, 10.0, 18.0, -19.5, -16.5, -1.0, None),
    (4, 10.0, 28.0, -28.0, -20.0, T2, 8.4),
]

PADS = []
# The seedling room now links the upper rail route to the pump-room escape route instead of being a same-level detour.
TELEPORTS = [
    ("TeleSeedling", (-14.0, T4, -32.0), 270.0, (0.0, PUMP_Y, -16.0), 90.0),
    # In the south-east corner, clear of the tunnel mouth and the pumps; the east post sits inside the wall so it
    # does not stop anyone running along it.
    ("TelePump", (8.25, PUMP_Y, -6.9), 90.0, (-8.0, T4, -32.0), 0.0),
]
STAT_ZONES = [
    ("ColdSeedling", (-18.5, 13.5, 8.5, 11.5, -35.3, -29.5)),
    ("ColdPump", (-9.0, 1.0, -1.5, 1.5, -19.0, -7.0)),
]
# Bots: jump out of the irrigation channel south of the footbridge (1 m).
NAVLINKS = [((1.0, -1.0, 25.0), (-1.2, T1, 25.0)), ((3.0, -1.0, 23.5), (5.2, T1, 23.5))]
PLAYER_CLIPS = [clips.box("Mains", -HALF, -HALF + 2.35, -2.6, -0.05, 12.0, ROOF_Y)]              # clips.py
SHORTCUTS = [
    ("S1", (-3.0, 24.0), (7.0, 24.0), "跳過 4 m 灌溉水槽，不繞到小橋"),
    ("S2", (19.0, -22.0), (19.0, -16.0), "T4 往下跳到東側低區 (6 m，不扣血)"),
]

_r = lambda b: A.rect(*b[:4])
_pg = sum(_r(p) for p in PERGOLAS)
AREAS = [
    ("open", A.rect(-HALF, HALF, -HALF, HALF) - _pg - A.rect(10, 28, -28, -20), "大廳 (梯田)"),
    ("semi", _pg, "兩座棚架"),
    ("closed", A.rect(*WEST_CORR_X, -29.0, 28.0), "西側維修走道"),
    ("closed", _r(NORTH_ROOM), "北側育苗室"),
    ("closed", _r(PUMP_ROOM) + _r(TUNNEL), "泵浦室和隧道"),
    ("closed", _r(EAST_ROOM), "東側控制室"),
]
AREA_TARGET = (60, 10, 30)
