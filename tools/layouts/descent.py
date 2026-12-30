"""Layout numbers for Final Descent (descent); design: docs/MAP_R4_PLAN.md, map 12.
Shared by tools/blender/maps/build_descent.py and tools/make_maps.py.

Coordinates follow tools/mapgen.py: meters, +x east (bow), +y up, +z south (starboard). The last ore carrier falls bow first:
the deck falls from 9 m at the bridge to 0 m at the bow. Port side: three cabins joined by ramps, the covered way back up.
Starboard: two torn platforms with a 10.5 m gap between them. Everything below KILL_Y is death.

The strong weapons lie low and the view is high, so nobody can hold everything from one place.
"""
import areas as A
import clips

# Deck surface along x: (x, y). 10.6 degrees on the long slopes, 20.6 on the last one.
PROFILE = [(-28.0, 9.0), (-20.0, 9.0), (-4.0, 6.0), (4.0, 6.0), (20.0, 3.0), (26.0, 3.0), (34.0, 0.0)]
DECK_Z = (-8.0, 8.0)
BOW = (34.0, 42.0, -16.0, 16.0, 0.0)
PORT_SLOPE_Z = (-16.0, -8.0)                         # Beside the last deck slope, from the low cabin to the bow.
KEEL_Y = -4.0

# Interiors: (x0, x1, z0, z1, floor, height). Walls are 0.4 m and stand outside.
BRIDGE = (-37.6, -28.4, -10.0, 10.0, 9.0, 5.0)
VESTIBULE = (-37.6, -28.4, -14.0, -10.4, 9.0, 3.6)
CABINS = {"A": (-27.6, -19.4, -20.0, -8.4, 9.0, 3.6), "B": (-8.6, 6.6, -20.0, -8.4, 6.0, 4.0),
          "C": (14.4, 25.6, -20.0, -8.4, 3.0, 3.5)}
CORRIDORS = [(-19.0, -9.0, 9.0, 6.0, 12.6), (7.0, 14.0, 6.0, 3.0, 10.0)]          # x0, x1, floor at x0 and x1, ceiling.
CORRIDOR_Z = (-16.5, -12.5)

UPPER = (-22.0, -1.5, 12.0, 22.0, 6.0)               # Starboard platforms.
LOWER = (9.0, 26.0, 12.0, 22.0, 3.0)
UPPER_RAMP = (-22.0, -18.0, 8.0, 14.0)               # From the 9 m deck down onto UPPER, 26.6 degrees.
UPPER_BRIDGE = (-5.5, -1.5)                          # x; flat at 6 m.
LOWER_BRIDGE = (21.0, 25.0)
LOWER_RAMP = (26.0, 34.0, 12.0, 16.0)                # LOWER to the bow.

GANTRY = (7.0, 32.0, -12.1, -8.0, 7.0)               # On the low cabin's roof, sticking out over the port slope.
GANTRY_RAMP = (0.0, 4.0, -8.0, -5.5)                 # From the 6 m deck; then a landing along the gantry's west end.
GANTRY_LANDING = (4.0, 10.5, -8.0, -5.5)

# Broken ribs across the deck: (x, z0, z1). They overlap in the middle, so no line runs from the bridge to the Mega, and
# leave a slalom 7.5 m wide. The first stands to port, so the starboard door of the bridge looks far down the deck.
RIBS = [(-12.0, -8.0, 0.5), (13.0, -0.5, 8.0), (29.0, -8.0, 0.5)]
RIB_T, RIB_H = 1.2, 2.5
CRATES = [(0.5, 5.6, 2.4, 2.4, 6.0, 1.4), (-14.5, 19.8, 3.0, 2.4, 6.0, 2.4), (17.0, 14.0, 2.4, 2.4, 3.0, 2.4),
          (37.0, -8.0, 2.4, 3.0, 0.0, 2.4), (37.0, 6.5, 2.4, 3.0, 0.0, 2.4),          # x, z, w, d, floor, h
          (3.0, -11.5, 2.4, 2.4, 6.0, 1.4)]

LID_Y = 22.0                                         # 9 m + a rocket jump of 11.2 m and the head.
BOUNDS = (-40.0, 44.0, -23.8, 23.8)                 # Inside the hull plating, which has no collision.
KILL_Y = -12.0
HAZARDS = [("Clouds", "kill", (BOUNDS[0], BOUNDS[1], -40.0, KILL_Y, BOUNDS[2], BOUNDS[3]), None)]

ITEMS = [
    ("health_mega", 38.5, 0.0, 0.0),
    ("armor_body", -34.5, 9.0, 4.0),                 # Bridge.
    ("quad", 0.0, 6.0, 0.0),
    ("armor_combat", 20.0, 3.0, -17.0), ("armor_combat", -5.0, 6.0, 20.0),
    ("weapon_lg", -24.0, 9.0, -3.0), ("weapon_rl", 37.0, 0.0, -12.0), ("weapon_rg", 20.0, 3.0, 19.0),
    ("weapon_sg", -24.0, 9.0, -13.0), ("weapon_pg", 3.0, 6.0, -17.0), ("weapon_gl", -12.0, 6.0, 15.5),
    ("health_large", 30.0, 7.0, -10.0), ("health_large", 12.0, 3.0, 14.5),
    ("health", -33.0, 9.0, -5.0), ("health", -14.0, 7.875, 4.0), ("health", 12.0, 4.5, -3.5), ("health", 24.0, 3.0, -11.0),
    ("health", -20.0, 6.0, 17.0), ("health", 23.0, 3.0, -2.0), ("health", -6.0, 6.0, -10.5),
    ("health_small", 34.8, 0.0, -13.0), ("health_small", 34.8, 0.0, -10.5),
    ("health_small", 24.0, 3.0, 5.0), ("health_small", 21.5, 3.0, 5.0),
    ("armor_shard", 14.0, 7.0, -10.0), ("armor_shard", 18.0, 7.0, -10.0), ("armor_shard", 22.0, 7.0, -10.0),
    ("ammo_lg", -22.0, 9.0, 0.0), ("ammo_rl", 40.0, 0.0, -9.0), ("ammo_rg", 24.0, 3.0, 19.0), ("ammo_sg", -21.0, 9.0, -13.0),
    ("ammo_pg", 3.0, 6.0, -14.3), ("ammo_gl", -9.0, 6.0, 15.5), ("ammo_mg", 39.0, 0.0, 12.0),
]
SPAWNS = [
    ((-25.5, 9.0, -18.3), (-24.0, 0.0)), ((-22.5, 9.0, 5.5), (0.0, 0.0)), ((-6.8, 6.0, -13.0), (0.0, -8.0)),
    ((-1.0, 6.0, -19.0), (-1.0, 0.0)), ((16.5, 3.0, -18.5), (22.0, -8.0)), ((24.0, 3.0, -14.0), (34.0, -12.0)),
    ((-19.0, 6.0, 20.5), (-12.0, 13.0)), ((-7.5, 6.0, 12.9), (-4.0, 0.0)), ((16.0, 3.0, 20.7), (23.0, 12.0)),
    ((24.8, 3.0, 13.5), (23.0, 0.0)),
]
# PadLower stays out of the landing zone of S1, or whoever makes that jump is thrown straight back.
PADS = [("PadBow", (38.0, 0.0, 13.5), (15.0, 3.0, 17.3)), ("PadLower", (10.8, 3.0, 20.7), (-9.0, 6.0, 18.2))]
_box = lambda n, b, y: clips.box(n, *b, y, LID_Y)
PLAYER_CLIPS = [                                     # Roofs.
    _box("RoofBridge", (-38.0, -28.0, -10.4, 10.4), 14.4), _box("RoofVestibule", (-38.0, -28.0, -14.4, -10.4), 13.0),
    _box("RoofA", (-28.0, -9.0, -20.4, -8.0), 13.0), _box("RoofB", (-9.0, 7.0, -20.4, -8.0), 10.4),
    _box("RoofC", (7.0, 26.0, -20.4, -12.1), 10.4),
]
SHORTCUTS = [
    ("S1", (-2.5, 17.0), (10.0, 17.0), "右舷上平台 strafe 跳到下平台 (10.5 m，低 3 m)"),
    ("S2", (35.0, -10.0), (31.0, -10.0), "船首火箭跳上檢修廊 (7 m)"),
]

_r = lambda b: A.rect(*b[:4])
_deck = A.rect(PROFILE[0][0], PROFILE[-1][0], *DECK_Z)
AREAS = [
    ("open", _deck + _r(BOW) + A.rect(26.0, 34.0, *PORT_SLOPE_Z), "中央甲板、船首"),
    ("open", _r(UPPER) + _r(LOWER) + _r(LOWER_RAMP) + 3 * 16.0, "右舷平台、橋、坡道"),
    ("semi", _r(GANTRY), "檢修廊"),
    ("closed", _r(BRIDGE) + _r(VESTIBULE) + sum(_r(c) for c in CABINS.values()), "艦橋、艙房"),
    ("closed", sum(A.rect(c[0], c[1], *CORRIDOR_Z) for c in CORRIDORS), "艙房之間的坡道"),
]
AREA_TARGET = (65, 5, 30)
