"""Layout numbers for the Command Tower (tower2).
Shared by tools/blender/maps/build_tower2.py and tools/make_maps.py.
Design rules and overview: docs/MAP_PLAN.md.

Coordinates follow tools/mapgen.py (meters, +x east, +y up, +z south). Angles are Godot headings in degrees
from +x toward +z.

Concept: a round tower, four floors stacked around one tall central backbone. 1F-3F have a ring
corridor along the atrium edge plus four rooms per floor behind it; 4F stays the open observation deck with
bowed glazing. East: zigzag ramps in an open shaft. West: a stairwell room per floor with a curved ramp
along the outer wall. Floors are 4 m apart (stacked floors, LEVEL_DESIGN: 3.5 m headroom, 0.5 m slabs).

Round 3: a light well in north room D, a second vertical space beside the atrium. It is the room-D sector
r 17.5..R_WALL, 262..292 degrees, open from 1F to the 4F deck, with offset floors: 2F keeps the west half
(262..277), 3F keeps the east part (280..292), 4F is cut over all of it. A jump pad goes 1F -> 2F, curved ramps go on to 4F.
"""
import math

import areas as A

F1, F2, F3, F4 = 0.0, 4.0, 8.0, 12.0
FLOORS = [F1, F2, F3, F4]
SLAB = 0.5
R_WALL = 25.5                                # Round 2: 44 m -> 51 m across so the rooms are 9-11 m deep.
COLUMN_R = 3.0
ATRIUM_R = {F2: 9.5, F3: 8.0, F4: 11.5}      # 3F sticks out under 4F: the Mega lip and the S2 drop.
LOBBY_R = 9.5                                # 1F: open lobby under the atrium.
ROOM_R = 14.0                                # Corridor wall (13.6..14.0); rooms from 14.0 to the outer wall.
ROOM_H = 3.5                                 # Room height = floor to the slab above.
SIDES = 48
GLAZING_Y = (12.9, 16.0)                     # 4F bowed glazing; the dome springs from 16 m.
DOME_TOP = 30.0
LID_Y = 24.0                                 # 4F 12 m + rocket jump 11.2 m.

# Rooms per floor (1F-3F): (id, a0, a1). The sector -24..24 is the shaft hall in front of the zigzag stairs.
ROOMS = [("A", 24.0, 100.0), ("B", 100.0, 160.0), ("C", 160.0, 255.0), ("D", 255.0, 336.0)]
SHAFT_HALL = (-24.0, 24.0)
ROOM_DOORS = {   # inner arc doors (angle, width); radial doors at a0 / a1 (radius, width).
    "A": {"in": [(62.0, 3.0)], "a0": [(15.3, 2.6)], "a1": [(20.0, 2.6)]},
    "B": {"in": [(130.0, 3.0)], "a1": [(19.0, 2.6)]},
    "C": {"in": [(240.0, 3.0)], "a1": [(18.5, 2.6)]},
    "D": {"in": [(286.0, 4.0)], "a1": [(16.0, 2.6)]},
}

# East open shaft with the zigzag stairs: floors 2F..4F are cut for x > SHAFT_X, |z| < SHAFT_Z.
SHAFT_X = 17.5
SHAFT_Z = 7.6
# Zigzag flights (x0, x1, z_bottom, z_top, y_from, y_to) and landings (x0, x1, z0, z1, y).
# Half a meter between the two columns of flights: closer, and whoever hugs the inner side hits the flight above.
FLIGHTS = [(18.0, 20.5, 4.0, -4.0, F1, F2), (21.0, 23.6, -4.0, 4.0, F2, F3), (18.0, 20.5, 4.0, -4.0, F3, F4)]
LANDINGS = [(16.5, 23.6, -SHAFT_Z, -4.0, F2), (16.5, 23.6, 4.0, SHAFT_Z, F3), (16.5, 23.6, -SHAFT_Z, -4.0, F4)]

# West stairwell (room C): one curved flight per floor along the outer wall, climbing counter-clockwise;
# the floor above is notched over each flight.
SPIRAL = [(170.0, 198.0, F1, F2), (198.0, 226.0, F2, F3), (226.0, 254.0, F3, F4)]
SPIRAL_R = (22.0, 25.2)

S2_OPEN = (75.0, 105.0)                      # 4F atrium rail gap (south) over the 3F Mega lip.
# North light well.
def polar(r, deg, y):
    a = math.radians(deg)
    return (round(r * math.cos(a), 2), y, round(r * math.sin(a), 2))


WELL_R0 = 17.5
WELL_A = (262.0, 292.0)
WELL_CUTS = {F2: (277.0, 292.0), F3: (262.0, 280.0), F4: (262.0, 292.0)}    # Floor removed per level.
# 1F -> 2F is a jump pad (PADS); a curved ramp per storey goes on from there: r0, r1, a_low, a_high, y_low, y_high.
# The first follows the outer wall, the second the inner band, so nothing hangs low over an arrival.
WELL_RAMPS = [
    (22.7, R_WALL, 260.0, 280.0, F2, F3),        # 25 degrees, up to the 3F east half.
    # 23 degrees, across the open west half to the 4F deck. Its inner edge keeps 1 m from the cut (WELL_R0): flush
    # with it, a player on the inner side climbed with half the body under the 4F slab (1.27 m of headroom).
    (18.5, 21.5, 289.0, 262.0, F3, F4),
]


def in_well(x, z, y):
    """True where the floor at level y is cut by the well."""
    cut = WELL_CUTS.get(y)
    if cut is None:
        return False
    r, a = math.hypot(x, z), math.degrees(math.atan2(z, x)) % 360
    return r > WELL_R0 - 0.5 and cut[0] - 1 < a < cut[1] + 1


CABINETS = [(45.0, 17.0), (135.0, 17.0), (200.0, 17.5), (315.0, 17.0)]   # 4F cover: (angle, r), 2.5 m tall.

ITEMS = [
    ("health_mega", 0.0, F3, 9.8),             # 3F lip under the 4F edge: seen from every floor.
    ("armor_body",) + polar(21.0, 292.5, F1),  # Well bottom, under the 3F platform.
    ("weapon_rl", -12.9, F2, 15.3),            # 2F room B.
    ("weapon_rg", 9.5, F4, -16.5),             # 4F observation deck.
    ("weapon_lg", 9.4, F3, 17.7),              # 3F room A.
    ("weapon_sg", 6.0, F1, -4.0),              # 1F lobby.
    ("weapon_gl", -6.0, F1, -4.0),             # 1F lobby.
    ("weapon_pg", 9.8, F2, -17.5),             # 2F room D, off the edge of the well.
    ("armor_combat", -16.9, F4, 6.2),          # 4F west.
    ("health_large", -16.3, F3, -7.6),         # 3F room C.
    ("health", 12.0, F1, 15.0), ("health", -14.6, F1, 12.2), ("health", 9.4, F2, 17.7), ("health", 8.8, F3, -18.0),
    ("health", 0.0, F4, -16.0),
    # Between the struts of the 2F (30, 150 and 270 degrees): players cannot stand under those.
    ("health_small", 5.0, F1, 5.0), ("health_small", -5.0, F1, 5.0), ("health_small", 2.5, F1, -7.0),
    ("armor_shard", 19.5, F2, -6.0), ("armor_shard", 19.5, F3, 6.0), ("armor_shard", 19.5, F4, -6.0),
    ("ammo_rl", -11.0, F2, 6.0), ("ammo_rl", -14.6, F3, 12.2), ("ammo_rg", 3.5, F4, -15.5), ("ammo_rg", -18.0, F1, -3.0),
    ("ammo_lg", 14.5, F3, 13.0), ("ammo_sg", 8.5, F1, 0.0), ("ammo_gl", -8.5, F1, 0.0), ("ammo_pg", 14.5, F2, -14.0),
    ("ammo_mg", -11.0, F2, -6.0),
    ("invis", -13.8, 0.0, -17.7),  # 1F north-west room, far below the rail deck.
]
SPAWNS = [
    ((-17.0, F1, 10.0), (-17.0, 2.0)), ((14.0, F1, 19.0), (0.0, 0.0)), ((-4.0, F1, -20.0), (0.0, 0.0)),
    ((-20.0, F2, -4.0), (0.0, 0.0)), ((16.0, F2, 12.0), (0.0, 0.0)), ((-11.0, F2, -2.0), (0.0, 0.0)),
    ((-1.5, F3, -15.5), (6.2, -13.4)), ((-17.0, F3, 9.0), (0.0, 0.0)), ((13.0, F4, -17.0), (0.0, 0.0)),
    ((16.0, F4, 14.0), (0.0, 0.0)),
]
for _id, _x, _y, _z in ITEMS:
    assert not in_well(_x, _z, _y), _id
for (_x, _y, _z), _ in SPAWNS:
    assert not in_well(_x, _z, _y), (_x, _z)
# Both stand 3 m or more from the edge of the floor they pass (LEVEL_DESIGN: closer ones bump heads).
PADS = [("PadWell", polar(21.0, 286.0, F1), polar(20.8, 268.0, F2)),       # Through the 2F hole, under 3F.
        ("PadAtrium", polar(4.6, 240.0, F1), polar(10.8, 240.0, F3))]     # Up the atrium, across from the Mega.
PAD_RISES = {"PadWell": 2.2}                 # Lower than usual: the 3F slab is close overhead.
# Teleporter (mapscene.teleporters): 1F shaft bottom (against the east wall, beside the first flight) -> 4F
# south-west deck facing north-east, so the quiet south deck becomes a route toward the rail and west armor.
TELEPORTS = [("TeleShaft", (24.6, F1, 0.0), 0.0, (-8.0, F4, 19.0), 300.0)]
# tools/map_stats.gd analysis box (no gameplay effect): the outer band of room D, r 17.5..25.5 at
# 262..292 degrees, all floors: the light well.
STAT_ZONES = [("NorthD", (-3.6, 9.6, -0.5, 13.5, -25.5, -17.3)),
              ("ColdSouthDeck", (-17.0, 5.0, 11.5, 14.5, 14.5, 25.0))]
# Triangular ledges outside the angled room glass, over the two-storey spaces (clips.py).
PLAYER_CLIPS = [("LedgeN", [(17.6, -6.9), (24.6, -6.9), (24.6, -10.2), (24.3, -10.2), (17.6, -7.4)], F3, F3 + 3.5),
                ("LedgeS", [(17.6, 6.9), (24.6, 6.9), (24.6, 10.2), (24.3, 10.2), (17.6, 7.4)], F2, F2 + 3.5)]
SHORTCUTS = [
    ("S1", (0.0, -8.0), (0.0, -10.5), "1F 大廳火箭跳上 2F 的中庭邊 (4 m)"),
    ("S2", (0.0, 13.0), (0.0, 9.8), "4F 中庭南側缺口往下跳到 3F 拿 Mega (4 m)"),
    ("S3", (0.0, -16.0), (0.0, -22.0), "4F 從光井往下跳到 3F / 2F 錯位平台"),
]

_SHAFT = 15.2 * 7.5                           # Shaft footprint per floor (cut out of 2F-4F).
_ROOMS = A.ring(ROOM_R, R_WALL, 24.0, 336.0)
_WELL = A.ring(WELL_R0, R_WALL, *WELL_A)
AREAS = [
    ("open", A.ring(COLUMN_R, LOBBY_R), "1F 大廳"),
    ("open", A.ring(ATRIUM_R[F4], R_WALL) - _SHAFT - _WELL, "4F 觀景台"),
    ("open", 2 * _WELL, "北側光井 (1F 全部，2F、3F 各半)"),
    ("semi", A.ring(LOBBY_R, ROOM_R - 0.4), "1F 環形走廊"),
    ("semi", A.ring(ATRIUM_R[F2], ROOM_R - 0.4), "2F 環形走廊"),
    ("semi", A.ring(ATRIUM_R[F3], ROOM_R - 0.4), "3F 環形走廊"),
    ("semi", 3 * A.ring(ROOM_R, SHAFT_X, -24.0, 24.0), "1F-3F 樓梯井前廳"),
    ("semi", 3 * (2.6 * 8 + 7.1 * 3.6), "折返樓梯和平台"),
    ("closed", 3 * (_ROOMS - _WELL), "1F-3F 房間 A-D"),
]
AREA_TARGET = (25, 15, 60)
