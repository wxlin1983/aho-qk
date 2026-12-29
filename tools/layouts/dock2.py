"""Layout numbers for the Cargo Dock (dock2).
Shared by tools/blender/maps/build_dock2.py and tools/make_maps.py.
Design rules and overview: docs/MAP_PLAN.md.

Coordinates follow tools/mapgen.py: meters, +x east, +y up, +z south. The hall runs east-west; the south
side is the row of arched pressure-field apertures to space (concept right side when looking east).

The runway is one straight line from end wall to end wall (76 m): 44 m flat plus a ramp at each end up to
the 3 m end platforms, so it stays uninterrupted while the ends still have the concept's raised platforms.

Around the main space: a crew corridor at 3 m behind the north wall (three doors onto the mezzanine) runs into a control
room at 6 m behind each end wall (a stair up from the corridor, a door onto that end's upper deck). A
canopy at 7.6 m covers the mezzanine. One west aperture has no pressure field: falling out is a kill,
maps/hazard.gd kills whoever leaves.

Round 3 (docs/MAP_PLAN.md): a cargo loading well, an 8 m wide kill chasm, separates the runway from the south
bank. Cross it on two jump pads, by walking round over the end platforms, or with an 8 m strafe jump. The Mega
sits on an island in the well, reached by a narrow railless bridge from the south bank or a jump from the runway.
"""
import areas as A
import clips

HALF_X, HALF_Z = 38.0, 18.0
G, M, U = 0.0, 3.0, 6.0
WALL_H = 10.0                # North wall height; the roof shell curves from here over to the south side.
ROOF_Y = 15.0
RUNWAY_Z = (-5.0, 5.0)
RAMP_X = (22.0, 30.0)        # |x| range of each end ramp (0 -> 3 m, 20.6 degrees).
END_X = 30.0                 # End platforms (3 m) from |x| = 30 to the end walls.
END_UPPER = 34.0             # Upper decks (6 m) from |x| = 34: west one on the north half, east on the south.

# North mezzanine at 3 m along the wall; S2 strafe gap from its east end to the east end platform.
MEZZ_Z = (-HALF_Z, -13.0)
MEZZ_X = (-END_X, 22.0)      # Gap to the east end platform: 30 - 22 = 8 m, 52 m run-up along the mezzanine.
MEZZ_STAIRS = [(-8.0, -2.0, "west"), (6.0, 12.0, "east")]     # x0, x1, climbing toward; z = (-13, -10.5).

# South side: bank along the apertures (0.5 m curb), 4.5 m wide, behind the chasm with the Mega island.
WALKWAY_Z = (13.5, HALF_Z)
WALKWAY_Y = 0.5
CHASM = (-22.0, 22.0, 5.5, 13.5)             # x0, x1, z0, z1: between the end ramps, runway edge to south bank.
ISLAND = (-2.5, 2.5, 9.0, 11.5, 1.4)         # x0, x1, z0, z1, top: 3.5 m from the runway edge.
ISLAND_BRIDGE = (0.0, 2.0)                   # x, width: ramp from the south bank (0.5 m) up to the island (1.4 m).
# Cargo monorails from the end doors: x where each bends south onto the well crane, whose bridge stands at the first.
# The rails hang level with the crane's bridge, so a trolley can run from one onto the other.
MONORAIL_X = {-1: -6.0, 1: 8.0}
MONORAIL_Y = (10.5, 10.9)
BAY = 8.0                    # Aperture / rib spacing along x.

# Round-2 interiors.
CORRIDOR = (-45.0, 45.0, -24.3, -19.0)          # Crew corridor at 3 m, ceiling 7 m.
CORRIDOR_DOORS_X = [-24.0, 0.0, 16.0]           # Through the north wall onto the mezzanine.
# Bulkheads (z side, x) that break the 90 m sightline: "n" leaves 2.5 m open on the south side and vice versa.
CORRIDOR_BAFFLES = [("s", -34.5), ("n", -18.0), ("s", -6.0), ("n", 6.0), ("s", 22.0), ("n", 35.0)]
BAFFLE_W = 2.8                                  # Of the 5.3 m width: opposite baffles overlap by 0.3 m.
CONTROL_W = (-45.0, -39.4, -19.0, 4.0)          # West control room at 6 m (ceiling 10 m).
CONTROL_E = (39.4, 45.0, -19.0, 18.6)           # East control room at 6 m.
CONTROL_PIT_X = 3.0                             # Stair pit along the outer wall: z -19 .. -13, 3 -> 6 m south.
CONTROL_DOORS_Z = {-1: -9.5, 1: 11.0}           # Door through each end wall onto its upper deck.
CANOPY = (-30.0, 22.0, -18.0, -13.0, 7.6)       # Over the mezzanine: x0, x1, z0, z1, underside.
BROKEN_BAY = (-32.0, -24.0)                     # Aperture without a pressure field.
# The chasm runs beside the runway, so LEVEL_DESIGN's 8 m hazard clearance cannot hold: falls are the risk of the fast
# lines. 3 m keeps anything except the Mega island from hanging over the void.
HAZARDS = [("VoidBay", "kill", (-32.0, -24.0, -40.0, -3.0, 18.8, 40.0), (-32.0, -24.0, 0.0, 15.0, 18.0, 18.8)),
           ("Chasm", "kill", (CHASM[0], CHASM[1], -40.0, -3.0, CHASM[2], CHASM[3]), None, 3.0)]

# Crates beside the runway every 12 m (rail sightline breaks): (x, z, w, d, h, yaw).
CRATES = [
    # Low crates stand end to end with the tall ones; 2.5 m or more stays free toward the mezzanine and its stairs.
    (-18.0, -8.0, 3.2, 2.4, 2.4, 0), (-15.2, -8.0, 2.4, 2.4, 1.4, 0), (-6.0, -6.8, 2.6, 2.4, 1.4, 0),
    (6.0, -6.8, 3.2, 2.4, 2.4, 0), (18.0, -8.2, 3.2, 2.4, 2.4, 0), (20.7, -8.2, 2.2, 2.4, 1.4, 0),
    (26.0, -10.0, 3.2, 2.4, 2.4, 0),
    (27.6, 6.6, 3.2, 2.4, 2.4, 0), (-27.6, 6.6, 3.2, 2.4, 2.4, 0), (-26.0, -9.0, 2.4, 2.4, 1.4, 0),
]
CRATE_TOPS = [(-18.0, -8.0), (6.0, -6.8), (18.0, -8.2)]       # Tall crates that carry a small one on top.

ITEMS = [
    ("health_mega", 0.0, ISLAND[4], 10.25),      # Island in the chasm: open, seen from everywhere.
    ("armor_body", 36.0, U, 12.0),               # East upper deck (south).
    ("weapon_rg", -36.0, U, -12.0),              # West upper deck (north): the runway sightline.
    ("armor_combat", -10.0, M, -15.5),           # North mezzanine.
    ("weapon_rl", -10.0, G, -9.0),
    ("weapon_lg", 16.0, WALKWAY_Y, 16.3),
    ("weapon_sg", 2.0, M, -15.5),
    ("weapon_pg", 33.0, M, -10.0),
    ("weapon_gl", -33.0, M, 10.0),
    ("health_large", -33.0, M, -2.0),
    ("health", 33.0, M, 2.0), ("health", -16.0, WALKWAY_Y, 16.3), ("health", 10.0, G, -9.0),
    ("health", -7.0, WALKWAY_Y, 16.3), ("health", 20.0, M, -15.5),
    ("health_small", -12.0, G, 0.0), ("health_small", -4.0, G, 0.0), ("health_small", 4.0, G, 0.0),
    ("health_small", 12.0, G, 0.0),
    ("armor_shard", 24.0, WALKWAY_Y, 16.3), ("armor_shard", 28.0, WALKWAY_Y, 16.3), ("armor_shard", 32.0, M, 16.3),
    ("ammo_rg", -33.0, M, -14.0), ("ammo_rg", 26.0, WALKWAY_Y, 16.3), ("ammo_rl", -13.0, G, -12.0),
    ("ammo_rl", 21.0, WALKWAY_Y, 16.3), ("ammo_lg", 12.0, WALKWAY_Y, 16.3), ("ammo_sg", 6.0, M, -15.5),
    ("ammo_pg", 35.0, M, -6.0), ("ammo_gl", -35.0, M, 6.0), ("ammo_mg", 0.0, G, -11.0),
    ("health", -42.2, U, -4.0), ("ammo_rl", 42.2, U, 2.0), ("armor_shard", -10.0, M, -21.0),
    ("armor_shard", 10.0, M, -21.0), ("health", 30.0, M, -21.0),
    ("haste", 15.7, 0.0, -2.4),  # Middle of the runway: in both rail lines, and the run-up it is made for.
]
# None in the middle of the runway: three quarters of the map can see it. The crew corridor and the crates hide a
# fresh player.
SPAWNS = [
    ((-32.0, M, 2.0), (0.0, 0.0)), ((32.0, M, -2.0), (0.0, 0.0)), ((-26.0, G, -12.0), (-12.0, -11.5)),
    ((22.0, G, -11.5), (0.0, 0.0)), ((12.5, M, -21.8), (17.0, -20.3)), ((24.6, G, 7.0), (0.0, 0.0)),
    ((42.0, U, -4.0), (42.2, 14.0)), ((-30.0, M, -21.0), (-23.0, -20.5)), ((-12.0, M, -23.0), (0.0, -20.5)),
    ((2.0, G, -9.0), (0.0, 0.0)),
]
# Jump pads on the runway edge, landing on the south bank: the stable, exposed crossing.
PADS = [("PadChasmW", (-14.0, G, 4.0), (-12.5, WALKWAY_Y, 15.8)),
        ("PadChasmE", (10.0, G, 4.0), (8.0, WALKWAY_Y, 15.8))]   # Clear of the LG at (16, 16.3).
# Teleporters (mapscene.teleporters): (name, gate (x, y, z), enter heading, exit (x, y, z), exit heading).
# The two control rooms are 85 m apart; each gate sends you to the far room, facing out of its deck door.
TELEPORTS = [
    ("TeleW", (-42.2, U, 2.6), 90.0, (43.4, U, 11.0), 180.0),     # West room (south end) -> east room door.
    ("TeleE", (42.2, U, 17.6), 90.0, (-43.4, U, -9.5), 0.0),      # East room (south end) -> west room door.
]
# tools/map_stats.gd analysis box (no gameplay effect): the Mega island.
STAT_ZONES = [("Mega", (ISLAND[0], ISLAND[1], ISLAND[4] - 0.5, ISLAND[4] + 2.5, ISLAND[2], ISLAND[3]))]
PLAYER_CLIPS = [clips.box("Canopy", CANOPY[0], CANOPY[1], CANOPY[2], CANOPY[3], CANOPY[4] + 0.4, ROOF_Y)]   # clips.py
SHORTCUTS = [
    ("S1", (-36.0, 0.0), (36.0, 0.0), "76 m 加速道 (兩端斜坡上 3 m 端台) strafe 衝刺"),
    ("S2", (16.0, -15.5), (31.0, -15.5), "北夾層東端 strafe 跳過 8 m 到東端台"),
    ("S3", (-8.0, 4.5), (-8.0, 14.5), "strafe 跳過 8 m 深谷 (跳短即死)"),
    ("S4", (0.0, 4.8), (0.0, 9.5), "從跑道邊跳上 Mega 島 (3.5 m，高 1.4 m，失手即死)"),
]

_r = lambda b: A.rect(*b[:4])
_semi = _r(CANOPY) + A.rect(-END_X, END_X, *WALKWAY_Z)
AREAS = [
    ("open", A.rect(-HALF_X, HALF_X, -HALF_Z, HALF_Z) - _semi - _r(CHASM), "大廳、跑道、端台"),
    ("semi", _semi, "夾層雨遮下、南側斜殼下步道"),
    ("closed", _r(CORRIDOR) + _r(CONTROL_W) + _r(CONTROL_E), "船員走道和兩間控制室"),
]
AREA_TARGET = (65, 15, 20)
