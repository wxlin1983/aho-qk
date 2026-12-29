"""Layout numbers for the Radiator Array (radiator2).
Shared by tools/blender/maps/build_radiator2.py and tools/make_maps.py.
Design rules and overview: docs/MAP_PLAN.md.

Coordinates follow tools/mapgen.py (meters, +x east, +y up, +z south). Open-air terrace on the asteroid
crust: three parallel lanes run north-south, split by two A-frame radiator fin banks; two transverse
catwalks cross over at 6 m; arched hood modules with return fins line both outer sides. No roof: an
invisible lid keeps rocket jumps in (LEVEL_DESIGN).

Around the main space: two cross tunnels at -4 m (z -18..-14 and 14..18) under all lanes and banks, joined by a duct under
lane B. Lane B has two open trenches (skylights) into the tunnels, each with a stair up; the outer lanes
have stairwells down. The terrace ends each have one gap in the edge wall onto the void (kill,
maps/hazard.gd). The shell is rotationally symmetric (180 degrees), but the
three lanes read differently: lane A stays the open sightline, lane B gets a 3 m pump deck (trench
-4, ground, deck 3, catwalk 6: the vertical lane), lane C's north half is a roofed service shed.

Round 3: rolling ground in the outer lanes. Each has a full-width ridge at its open end (lane A north, lane C
south) and a partial ridge mid-lane between the fin bank and the catwalk stair. Crests are 2.5 m, above eye
height, so the next stretch of lane only shows from the top. The ridges sit on the deck, clear of the tunnels.
"""
import areas as A
import clips

HALF_X, HALF_Z = 24.0, 32.0
G, M, U = 0.0, 3.0, 6.0
LID_Y = 18.0

LANES = [(-21.0, -13.0), (-4.0, 4.0), (13.0, 21.0)]       # A, B, C (x0, x1) at 0 m.
BANKS = [(-13.0, -4.0), (4.0, 13.0)]                      # Fin banks between the lanes: the exposed way across.
BANK_Z = (-24.0, 24.0)                                    # Banks stop short of both end plazas.
BANK_TOP = 4.6                                            # A-frame apex: 43 degree slopes, walkable; under the catwalks.
HOOD_X = 21.0                                             # Hood face (|x|); hoods occupy 21..24.

CATWALKS = [(-7.5, -4.5), (9.0, 12.0)]                    # z ranges at 6 m, spanning lane A to lane C.
CATWALK_GAP_X = (6.0, 11.0)                               # 5 m break in the second catwalk (concept "interruption").
# Stair runs from the outer lanes up to each catwalk end: (x0, x1, z_low, z_high) with a 3 m landing.
CATWALK_STAIRS = [(-21.0, -18.0, 9.0, -4.5), (18.0, 21.0, 9.0, -4.5),
                  # South feet used to start 1.5 m from the corner platforms.
                  (-21.0, -18.0, 24.0, 12.0), (18.0, 21.0, 24.0, 12.0)]

# Round-2 underground (floor -4, ceiling -0.6 under a 0.6 m deck slab).
UNDER_Y, UNDER_H = -4.0, 3.4
TUNNELS = [(-18.0, 18.0, -18.0, -14.0), (-18.0, 18.0, 14.0, 18.0)]
DUCT = (-1.5, 1.5, -12.0, 12.0)
# Lane B trenches open to the sky: (x0, x1, z0, z1) and their stairs (x0, x1, z0, z1, climbing toward).
TRENCHES = [(-4.0, 4.0, -18.0, -12.0), (-4.0, 4.0, 12.0, 18.0)]
# Ground-level bridge along the side of each trench without the stair, so lane B can be walked end to end.
TRENCH_BRIDGES = [(-4.0, -2.0, -18.0, -12.0), (2.0, 4.0, 12.0, 18.0)]
# Half a meter clear of the deck edge at |x| = 4, or whoever hugs that side stops against the tunnel's roof slab. The foot
# is as wide as the trench: TRENCH_FOOT fills the strip up to the tunnel, where the deck beside it ends.
TRENCH_STAIRS = [(1.0, 3.5, -18.0, -12.0, "north"), (-3.5, -1.0, 12.0, 18.0, "south")]
TRENCH_FOOT = 2.0                                  # m from the foot; longer, it sticks out into the tunnel.
# Outer-lane stairwells: (x0, x1, z0, z1, climbing toward); the low end meets a tunnel.
# They sit against the fin banks so the lane stays 2.4 m wide beside them.
STAIRWELLS = [(-15.9, -13.4, -14.0, -8.0, "south"), (13.4, 15.9, -24.0, -18.0, "north"),
              (-15.9, -13.4, 18.0, 24.0, "south"), (13.4, 15.9, 8.0, 14.0, "north")]
TRENCH = (-4.0, 4.0, 12.0, 18.0, UNDER_Y)          # Kept for older references (south trench).
END_GAPS = [(4.0, 10.0, -1), (-10.0, -4.0, 1)]     # (x0, x1, end: -1 north / +1 south) open onto the void.
RIDGE_H = 2.5
# (x0, x1, z_foot0, z_foot1, flat): convex prisms, slope = RIDGE_H over (length - flat) / 2 (Q3 walkable limit 45.6).
RIDGES = [
    (-21.0, -13.0, -28.3, -14.3, 2.0),       # Lane A north end: 6 m slopes (22.6 deg); clear of the stairwell.
    (13.0, 21.0, 14.3, 28.3, 2.0),           # Lane C south end (180 degree copy).
    (-18.0, -13.0, -3.0, 7.5, 2.0),          # Lane A mid-lane, against the catwalk stair (x -18): 30.5 deg.
    (13.0, 18.0, -3.0, 7.5, 2.0),            # Lane C mid-lane (mirror: the stairs are mirrored too).
]
COVER = [                                                                   # (x, z, w, d, h) crates.
         # Clear of the lane-end ridges, which reach about x = ±10.6.
         # 2 m clear of the end walls. At ±29.5 the gap was 1.3 m.
         (-5.0, -28.6, 2.4, 2.4, 1.4), (5.0, 28.6, 2.4, 2.4, 1.4)]
HAZARDS = [
    ("VoidN", "kill", (4.0, 10.0, -40.0, -1.0, -46.0, -33.0), None),
    ("VoidS", "kill", (-10.0, -4.0, -40.0, -1.0, 33.0, 46.0), None),
]

# Corner platforms at 3 m (concept foreground: elevated corner with a stair down).
# Round 2b lane identity.
# Lane B pump deck at 3 m, leaving a 3 m ground passage on its east side; a stair up from the north and a 1.4 m
# crate step on the south (1.4 + 1.6 m, both jumpable).
PUMP_DECK = (-4.0, 1.0, -0.5, 6.5)
# West edge on the flat lane. At x=-4 the stair's vertical face sat on the fin slope and passage_check
# measured 1.2 m (the slope closes the other side). The slope face at body height is about x=-4.3.
PUMP_STAIR = (-2.15, 1.0, -4.5, -0.5, "south")
# Far enough from the west fin slope that the slot beside it is at least 2 m.
PUMP_STEP = (-0.2, 7.7, 2.4, 2.4, 1.4)                   # (x, z, w, d, h) crate.
PUMP_HOUSING = (-2.0, 4.6, 2.4, 2.0, 1.6)                # Cover on the deck.
# Lane C service shed: roof at 4 m over the north half, solid wall on the fin-bank side, open to the north
# plaza (the stairwell comes up inside it), a 4 m door to the south.
# West wall sits on the fin-bank ridge. The old wall at x = 13 left a 1.2 m slot along the slope.
SHED = (8.8, 21.0, -24.0, -12.0)
SHED_H = 4.0
SHED_SOUTH_DOOR = (17.0, 4.0)

CORNERS = [(-24.0, -13.0, 27.0, 32.0), (13.0, 24.0, -32.0, -27.0)]

ITEMS = [
    ("health_mega", 0.0, U, -6.0),              # Middle of the first catwalk: all three lanes see it.
    ("weapon_pg", 14.5, U, 10.5),               # Second catwalk, east of the gap.
    ("weapon_rg", -17.0, G, -30.0),             # North end of lane A.
    ("armor_body", 17.0, G, 30.0),              # South end of lane C (other side lane).
    ("weapon_rl", 2.0, G, 24.0),                # South plaza.
    ("weapon_lg", 16.0, G, -26.0),              # North plaza, lane C end.
    ("weapon_sg", -16.0, G, 26.0),              # South plaza, lane A end.
    ("weapon_gl", 2.0, UNDER_Y, 16.0),          # South trench bottom (skylight).
    ("armor_combat", -19.0, M, 29.5),           # South-west corner platform.
    ("health_large", 19.0, M, -29.5),           # North-east corner platform.
    ("health", 0.0, UNDER_Y, -16.0), ("health", -15.5, RIDGE_H, 2.25), ("health", 16.0, UNDER_Y, 16.0), ("health", 0.0, G, -25.0),
    ("health", 4.0, G, 26.0),
    ("health_small", -2.0, G, -23.0), ("health_small", 2.0, G, -21.0), ("health_small", 0.0, G, -10.0),
    ("health_small", -0.5, M, 1.0),
    ("armor_shard", -15.0, U, -6.0), ("armor_shard", 15.0, U, -6.0), ("armor_shard", -15.0, U, 10.5),
    ("ammo_rg", -15.0, G, -30.0), ("ammo_rg", 16.0, M, -29.0), ("ammo_pg", 17.0, U, 10.5),
    # West of the south plaza crate, and 8 m clear of VoidS. (4, 28) sat inside that crate.
    ("ammo_rl", 2.0, G, 27.0),
    ("ammo_lg", 11.5, G, -25.0), ("ammo_sg", -11.5, G, 25.0), ("ammo_gl", 8.0, UNDER_Y, 16.0),
    ("ammo_mg", 0.0, M, 5.0), ("ammo_rl", -19.5, M, 2.25),
    ("quad", -16.6, 0.0, -4.3),  # Lane A: the longest open sight line on the map.
]
SPAWNS = [
    ((-17.0, RIDGE_H, -21.3), (-17.0, 0.0)), ((0.0, G, 10.0), (2.0, 20.0)), ((17.0, G, -15.0), (17.0, 0.0)),
    ((-17.0, G, 15.0), (-17.0, 0.0)), ((0.0, G, 22.0), (0.0, 0.0)), ((15.5, RIDGE_H, 2.25), (17.0, 0.0)),
    # Plaza crates (x=±5) cover the old spots: (-5, -29) was inside the north crate,
    # and (4, 30) left 0.2 m in front of the south one (the 0.9 m spawn box overlaps).
    ((-5.0, G, -30.9), (0.0, 0.0)), ((4.0, G, 30.9), (0.0, 0.0)), ((-20.0, M, 30.0), (0.0, 0.0)),
    ((20.0, M, -30.0), (0.0, 0.0)),
]
PADS = []
PLAYER_CLIPS = [clips.box("HoodW", -HALF_X, -HOOD_X, -HALF_Z, HALF_Z, 11.0, LID_Y),        # clips.py
                clips.box("HoodE", HOOD_X, HALF_X, -HALF_Z, HALF_Z, 11.0, LID_Y)]
SHORTCUTS = [
    ("S1", (4.0, 10.5), (13.0, 10.5), "第二座天橋 5 m 缺口跳過去 (掉下去落到東巷)"),
    ("S2", (-2.0, -6.0), (-17.0, -6.0), "從天橋往下跳到側邊巷道 (6 m，不扣血)"),
]

_r = lambda b: A.rect(*b[:4])
_walk = A.rect(-HALF_X, HALF_X, -HALF_Z, HALF_Z) - 2 * A.rect(HOOD_X, HALF_X, -HALF_Z, HALF_Z)
_under_cat = sum(A.rect(-HOOD_X, HOOD_X, z0, z1) for z0, z1 in CATWALKS)
_shed = _r(SHED)
AREAS = [
    ("open", _walk - _under_cat - _shed, "巷道、散熱片、廣場、角落平台、抽水平台"),
    ("semi", _under_cat, "天橋底下"),
    ("closed", _shed, "東巷北段維修棚"),
    ("closed", sum(_r(t) for t in TUNNELS) + _r(DUCT) + sum(_r(w) for w in STAIRWELLS), "地下管道和樓梯井"),
]
AREA_TARGET = (70, 10, 20)
