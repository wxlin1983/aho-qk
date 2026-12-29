"""Layout numbers for the Ore Crusher (crusher2).
Shared by tools/blender/maps/build_crusher2.py and tools/make_maps.py.
Design rules and overview: docs/MAP_PLAN.md.

Coordinates follow tools/mapgen.py (meters, +x east, +y up, +z south). The hall shell is mirrored on x = 0
(|x| ranges below), but the routes are not (against a two-team feel in free-for-all): the west
(rust red) base keeps its outside roof pad, the east (steel blue) base keeps its inside stair, and tunnel
exits now return to the northern roofs; the west catwalk is continuous while the east one has a 7.5 m strafe gap; the bases
hold different weapons. The concept camera stands on the south balcony looking north at the crusher.

Concept: lower middle courtyard, two ore conveyor trenches flanking it, side floors, two opposing side bases
(rust red west, steel blue east), twin inspection catwalks from the bases to the service dais with small
gaps at the trench rims, a central stair up to the dais, and the twin-toothed crusher in a trapezoidal hopper
behind it. Each base is a two-storey building with a walkable roof; a tunnel under the south end
joins both trenches and both bases; the crusher throat beside the dais is a kill zone.
"""
import areas as A
import clips

HALF_X, HALF_Z = 32.0, 26.0
G, M, U = 0.0, 3.0, 6.0
TRENCH_Y = -3.0
LID_Y = 19.0                                  # Base roofs 8 m + rocket jump 11.2 m.
WALL_H = 14.0                                 # Side walls; the ribbed roof springs from here.

COURT_X = 8.0                                 # Courtyard |x| < 8 at 0 m.
TRENCH_X = (8.0, 14.0)                        # Ore trenches (|x|) at -3 m.
TRENCH_Z = (-15.5, 20.5)                      # South end slopes down into the tunnel, north end up to 0 m.
TRENCH_STEP_Z = (18.5, 20.5)                  # -3 -> -4.5 inside each trench.
# The conveyor runs along the courtyard wall, so the lane beside it is 3.6 m wide (LEVEL_DESIGN.md; in the middle it
# left two lanes of 1.8 m, one of them a dead end). Exits: the slope at either end, or up the ore crate on the belt.
CONVEYOR_X = (8.0, 10.4)                      # |x|, top -2.2 m.
TRENCH_RAMP_Z = (-15.5, -11.0)                # -3 -> 0 climbing north, as wide as the lane.
CLIMB_BOX = (8.3, 10.1, 7.0, 9.5, -1.6)       # Crate on the belt: |x| range, z range, top; then 1.6 m up to the rim.
SIDE_X = (14.0, 20.0)                         # Side floors at 0 m.
BRIDGES_Z = [(1.0, 4.0), (15.0, 18.0)]        # Grate bridges over the trenches at 0 m.

# Bases (|x| 20..32, z -26..18): 1F at 0, 2F at 4, roof at 8. Rooms are (x0, x1, z0, z1) in |x|.
BASE_X = (20.0, HALF_X)
BASE_Z = (-HALF_Z, 18.0)
BASE_2F = 4.0
BASE_ROOF = 8.0
BASE_ROOMS_1F = {"StairHall": (20.4, 31.6, -25.6, -6.4), "Armory": (20.4, 31.6, -6.0, 8.0),
                 "Locker": (20.4, 31.6, 8.4, 17.6)}
BASE_ROOMS_2F = {"Control": (20.4, 31.6, -25.6, -2.0), "Gallery": (20.4, 31.6, -1.6, 17.6)}
STAIR_1F_2F = (28.4, 31.6, -21.0, -13.5)      # |x|, z: 0 -> 4 climbing north.
STAIR_2F_ROOF = (28.4, 31.6, 8.5, 16.0)       # |x|, z: 4 -> 8 climbing south (hole in the gallery roof).
STAIR_CLEAR = 0.5                             # The holes above are this much wider than the flights: half a body.
ROOF_STAIR_SIDES = (1,)                       # Only the east base has the inside roof stair; west uses PadRoofW.
# Round 2c wing identity (visual only; see build_crusher2.wing_facade): west loading shutter and hoist on the
# 1F facade (between the armory and locker doors), east 2F row of narrow sorting windows.
WEST_SHUTTER_Z = (3.5, 7.5)
WEST_HOIST_Z = (-4.5, -2.5)
EAST_SORT_WINDOWS_Z = [0.5, 3.0, 5.5, 8.0, 10.5, 13.0, 15.5]
STAIRWELL = (27.6, 31.6, 10.9, 17.6)          # |x|, z: locker 0 -> tunnel -4.5 climbing north (going down south).

# Tunnel under the south end (floor -4.5, ceiling -1.0, ground slab -0.6..0 above).
TUNNEL_Y = -4.5
TUNNEL_H = 3.5
TUNNEL = (-31.6, 31.6, 20.5, 24.5)
TUNNEL_JUNCTION = (-5.0, 5.0, 18.0, 20.5)
TUNNEL_LINKS = [(27.6, 31.6, 17.6, 20.5)]     # |x|: from the stairwells to the main tunnel.

# Dais, central stair, catwalks.
DAIS = (-COURT_X, COURT_X, -18.0, -11.0)      # At 3 m.
CENTER_STAIR = (-3.5, 3.5, -11.0, -6.0)       # 0 -> 3 climbing north.
CATWALK_Z = (-14.0, -11.0)
CATWALK_X = (COURT_X, 20.0)
# Catwalk gaps per side (s = -1 west, +1 east), |x| ranges. West: none (the continuous run-up). East: a 7.5 m
# strafe gap (LEVEL_DESIGN 7.5-10 m); the run-up is the west catwalk plus the dais, 27 m at 3 m.
CATWALK_GAPS = {-1: None, 1: (9.5, 17.0)}
CATWALK_STEP_X = (18.2, 20.0)                 # Last 1.8 m steps up 3 -> 4 into the base 2F door.

CRUSHER_Z = (-HALF_Z, -18.0)
ROLLERS = [(-4.3, 9.0), (4.3, 9.0)]           # (x, y) of each roller axis (along z).
ROLLER_R = 4.0
PIT_X = (6.0, 8.0)                            # |x|: crusher throat slots behind the dais back edge.
PIT_Z = (-20.0, -18.0)

BALCONY = (-8.0, 8.0, 21.5, HALF_Z)           # South balcony at 3 m (solid; the tunnel runs below it).
BALCONY_STAIRS = [(-8.0, -5.0, 16.5, 21.5), (5.0, 8.0, 16.5, 21.5)]   # 0 -> 3 climbing south.
# Courtyard ore carts (cover, 2.4 m). The south pair stands between the balcony stairs (|x| 5..8), 2.5 m from the balcony.
CARTS = [(-4.5, 1.5), (4.5, 1.5), (-3.5, 17.3), (3.5, 17.3)]

# Hazards: (id, kind, box (x0, x1, y0, y1, z0, z1), seal box: unused since the hazards went live).
HAZARDS = [
    ("PitW", "kill", (-PIT_X[1], -PIT_X[0], -3.0, 2.6, PIT_Z[0], PIT_Z[1]),
     (-PIT_X[1], -PIT_X[0], 2.6, 3.0, PIT_Z[0], PIT_Z[1])),
    ("PitE", "kill", (PIT_X[0], PIT_X[1], -3.0, 2.6, PIT_Z[0], PIT_Z[1]),
     (PIT_X[0], PIT_X[1], 2.6, 3.0, PIT_Z[0], PIT_Z[1])),
]

ITEMS = [
    ("health_mega", 0.0, G, 13.5),             # Courtyard: open from both bases and the dais.
    ("armor_body", 0.0, M, -11.8),             # Front of the service dais (8.6 m from the crusher throats).
    ("weapon_rg", 0.0, M, 24.5),               # South balcony.
    # West (rust red) base: rocket launcher; combat armor on the northern roof loop.
    ("weapon_rl", -26.0, G, 1.0), ("ammo_rl", -23.0, BASE_2F, -8.0), ("ammo_rl", -23.0, G, 5.5),
    ("armor_combat", -26.0, BASE_ROOF, -22.0),
    ("weapon_gl", -17.0, G, -20.0), ("ammo_gl", -16.0, G, -14.0),
    # East (steel blue) base: lightning gun and plasma; the roof (inside stair) has only health.
    ("weapon_lg", 26.0, G, 1.0), ("ammo_lg", 23.0, BASE_2F, -8.0), ("ammo_lg", 23.0, G, 5.5),
    ("health_large", 26.0, BASE_ROOF, -10.0),
    ("weapon_pg", 17.0, G, -20.0), ("ammo_pg", 16.0, G, -14.0),
    ("weapon_sg", 13.1, TRENCH_Y, 0.0), ("ammo_sg", 13.1, TRENCH_Y, -7.0),
    ("health_large", 17.5, M, -12.5),          # East catwalk landing: the prize for the strafe gap.
    ("health", -14.2, M, -12.5), ("health", -17.0, G, 10.0), ("health", 25.0, BASE_2F, -20.0),
    ("health", 17.5, G, 13.0),                 # East side floor, on the way out of the courtyard fight.
    ("health_small", -4.0, G, 6.0), ("health_small", 4.0, G, 6.0), ("health_small", 0.0, G, 0.0),
    ("armor_shard", -13.1, TRENCH_Y, 0.0), ("armor_shard", -13.1, TRENCH_Y, 10.0),
    ("armor_shard", 13.1, TRENCH_Y, 10.0), ("armor_shard", -2.0, TUNNEL_Y, 22.5), ("armor_shard", 2.0, TUNNEL_Y, 22.5),
    ("ammo_rg", -6.0, M, 24.5), ("ammo_rg", 6.0, M, 24.5),
    ("quad", -16.0, 0.0, 18.7),  # South-west courtyard, across from the crusher dais.
]
# None in the trenches, against the one-per-level rule: every way out of them leads into the courtyard fight, and 15% of
# the bots that spawned there died within 3 s.
SPAWNS = [
    ((-25.0, BASE_2F, -18.0), (0.0, 0.0)), ((26.0, BASE_2F, -14.0), (0.0, 0.0)), ((-25.0, BASE_2F, 10.0), (0.0, 0.0)),
    ((25.0, BASE_2F, 12.0), (0.0, 0.0)), ((-17.0, G, 0.0), (0.0, 0.0)), ((16.0, G, 6.0), (0.0, 0.0)),
    ((-26.0, G, -10.0), (-24.0, -6.0)), ((17.0, G, -23.0), (17.0, 0.0)), ((-16.5, M, -12.5), (0.0, 0.0)),
    ((26.0, G, -4.0), (24.5, 8.0)),
]
# West side floor -> west base roof (8 m), through the 4 m gap in the roof parapet (z 4..8).
PADS = [("PadRoofW", (-17.0, G, 6.0), (-23.5, BASE_ROOF, 6.0))]
# Tunnel exits land on the far northern roof, turning the quiet roof into an upper return route.
# Players can still use the west pad or east stair; roof gates provide an additional cross-base loop.
# The tunnel is 3.5 m high, so its gates stay below the ceiling.
TELEPORTS = [
    ("TeleTunnelW", (-31.2, TUNNEL_Y, 22.5), 180.0, (24.0, BASE_ROOF, -14.0), 90.0),
    ("TeleTunnelE", (31.2, TUNNEL_Y, 22.5), 0.0, (-23.0, BASE_ROOF, -14.0), 270.0),
    # Northern roof crossing closes the loop between the pad-access armor roof and the stair-access health roof.
    ("TeleRoofE", (27.0, BASE_ROOF, -20.0), 270.0, (-23.0, BASE_ROOF, -20.0), 180.0),
    ("TeleRoofW", (-27.0, BASE_ROOF, -16.0), 270.0, (25.0, BASE_ROOF, -16.0), 90.0),
]
TELEPORT_H = {"TeleTunnelW": 2.9, "TeleTunnelE": 2.9}
STAT_ZONES = [
    ("ColdRoofEast", (20.5, 31.5, 7.5, 10.5, -25.5, 2.5)),
    ("ColdRoofWest", (-31.5, -20.5, 7.5, 10.5, -25.5, -6.0)),
    ("ColdGalleryWest", (-30.75, -21.25, 3.5, 6.5, 7.25, 16.75)),
]
# Bots: from the trench lane onto the crate on the conveyor (1.4 m) and on to the courtyard rim (1.6 m).
_bzc = (CLIMB_BOX[2] + CLIMB_BOX[3]) / 2
NAVLINKS = [link for s in (-1, 1) for link in (
    ((s * 11.2, TRENCH_Y, _bzc), (s * 9.4, CLIMB_BOX[4], _bzc)),
    ((s * 8.9, CLIMB_BOX[4], _bzc), (s * 7.2, G, _bzc)),
)]
PLAYER_CLIPS = [clips.box("Crusher", -15.0, 15.0, CRUSHER_Z[0], CRUSHER_Z[1] - 0.2, 16.5, LID_Y)]     # clips.py
SHORTCUTS = [
    ("S1", (9.5, -12.5), (17.0, -12.5), "東 catwalk 的 7.5 m 缺口：從西 catwalk 經高台助跑 27 m 再 strafe jump"),
    ("S2", (-11.0, 6.0), (-14.5, 6.0), "溝槽底火箭跳上側地面 (3 m)；東側鏡像"),
]

_r = lambda b: A.rect(*b)
AREAS = [
    ("open", A.rect(-8, 8, -6, 21.5), "中庭"),
    ("open", 2 * A.rect(8, 14, -15.5, 20.5), "兩條溝槽"),
    ("open", 2 * A.rect(14, 20, -26, 26), "兩側地面"),
    ("open", A.rect(-15, 15, -18, -15.5) + 2 * A.rect(20, 32, 18, 26), "碎礦機前和南側空地"),
    ("semi", _r(DAIS) + 2 * A.rect(8, 20, -14, -11), "高台和 catwalk"),
    ("semi", A.rect(-8, 8, 21.5, 26), "南陽台"),
    ("semi", 2 * A.rect(20, 32, -1.6, 18), "基地屋頂"),
    ("closed", 2 * sum(_r(b) for b in BASE_ROOMS_1F.values()), "基地 1F"),
    ("closed", 2 * sum(_r(b) for b in BASE_ROOMS_2F.values()), "基地 2F"),
    ("closed", _r(TUNNEL) + _r(TUNNEL_JUNCTION) + 2 * _r(TUNNEL_LINKS[0]), "地下隧道"),
]
AREA_TARGET = (35, 15, 50)
