"""Layout numbers for the Foundry rebuild (foundry2), shared by the Blender builder and
tools/make_maps.py so both sides use one source of truth. The owner approved
the plan: ask before changing the routes. Design rules and overview: docs/MAP_PLAN.md.

Around the hall: a maintenance corridor behind the west, south and east walls with
doors into the hall, a casting room off it with a molten channel along its back wall (Q3-style lava:
damage over time, maps/hazard.gd) and a canopy over the south floor's back edge. After a
change, re-export the model (models/maps/foundry2.glb) and rerun tools/make_maps.py foundry2 together, never
one without the other.

Coordinates follow tools/mapgen.py: meters, +x east, +y up, +z south (north = -z), 32u = 1 m.
Elevations follow docs/LEVEL_DESIGN.md: pit -4, ground 0, middle 3, upper 6, crown 9.
"""
import clips

HALF = 30.0                  # Hall half-width: 60 x 60 m.
PIT_Y = -4.0                 # Pit floor around the smelting tower (3.5 m+ clearance under bridges).
G, M, U, CROWN = 0.0, 3.0, 6.0, 9.0
WALL_H = 14.0                # Side walls; barrel-vault ribs spring from here.
VAULT_RISE = 6.0

# Central pit around the tower, plus an east channel that forms the strafe-jump gap between the
# south floor and the east platform (8 m: LEVEL_DESIGN strafe gap 7.5~10 m, 42 m run-up on the south floor).
# The pit reaches 1.5 m farther west than east: the stair there needs a 2.5 m passage beside the tower's skirt.
PIT = (-13.5, 12.0, -12.0, 12.0)            # x0, x1, z0, z1.
CHANNEL = (12.0, 20.0, -12.0, HALF)         # East channel, same pit floor.

# Smelting tower (concept landmark): octagonal, standing in the pit.
TOWER_C = (0.0, 0.0)
TOWER_BASE_R = 7.0           # Heavy plinth with furnace windows, pit floor up to BASE_TOP.
BASE_TOP = 4.0               # Plinth top; furnace windows sit at eye level from the ground floor.
# Iron runner from the tap hole in the tower's south face to the molten channel in the casting room, straight along
# x = 0: a pier over the pit (3.5 m clear below), then cover plates on the floors. x0, x1, z at the tower and the melt.
RUNNER = (-1.0, 1.0, 7.0, 45.0)
TOWER_R = 5.0                # Main shaft radius.
TOWER_TOP = 20.0
CROWN_R = 8.5                # Walkable crown ring at CROWN height (Mega).

# North balcony over the 60 m ground corridor (strafe straight, kept from the current Foundry).
BALCONY_Z = (-HALF, -22.0)
# Bridge from the balcony to the crown, climbing 6 -> 9 m with stairs in its middle.
BRIDGE_W = 3.0
BRIDGE_STAIR_Z = (-17.0, -12.0)              # North end low (6 m), south end high (9 m).

# West: concept's double stair (left of the view). South floor -> west landing (3 m) -> west gallery (6 m).
WEST_STAIR = (-26.0, -20.0, 14.0, 22.0)      # x0, x1, z0 (high end), z1 (low end); 0 -> 3 m.
WEST_LANDING = (-HALF, -18.0, 6.0, 14.0)     # At 3 m.
WEST_STAIR2 = (-HALF, -26.0, -2.0, 6.0)      # 3 -> 6 m, rising north.
WEST_GALLERY = (-HALF, -25.0, -22.0, -2.0)   # At 6 m, joins the north balcony.

# East: platform across the gap (0 m), stairs to the east mid platform (3 m), stairs to the balcony (6 m).
EAST_PLAT = (20.0, HALF, -12.0, HALF)        # Ground level, beyond the channel.
EAST_STAIR = (23.5, 27.5, 8.0, 16.0)         # 0 -> 3 m, rising north; 2.5 m free beside the east wall.
EAST_MID = (20.0, HALF, -14.0, 8.0)          # At 3 m (sits on the east platform).
EAST_STAIR2 = (26.0, HALF, -22.0, -14.0)     # 3 -> 6 m, rising north into the balcony.

# Pit exits: west stairs inside the pit (pit -> ground), rising north.
PIT_STAIR = (-13.5, -10.5, -10.0, 1.0)

# North glazing: quarter-cylinder window from the wall top curving into the roof (concept).
WINDOW_X = 24.0
WINDOW_Y0 = 8.0
WINDOW_R = 7.0
CORNER_Y0 = 11.5             # Underside of the wall blocks beside the glazing: 5.5 m over the balcony's corners.

# Round 2: maintenance corridor (floor 0, 4 m high) behind the walls, casting room, canopy.
MAINT_W = (-35.0, -31.0, -30.0, 31.0)
MAINT_S = (-35.0, 35.0, 31.0, 35.0)
MAINT_E = (31.0, 35.0, -30.0, 31.0)
MAINT_DOORS = {"W": [-26.0, -14.0, -4.0, 26.5], "E": [-26.0, 21.0], "S": [-15.0, 3.0]}   # 3 m wide.
# East corridor climbs to the east mid platform (3 m): stairs, landing with a hall door, stairs. The rise also
# breaks the 65 m sightline. z values: north foot, north top, south top, south foot.
MAINT_RISE = (-14.0, -6.0, 0.0, 8.0)
MAINT_RISE_DOOR_Z = -3.0
MAINT_H, MAINT_RISE_H = 4.0, 7.0             # Ceiling heights (the rise keeps 4 m over its landing).
# West and south corridors: staggered 2.6 m cabinets (x0, x1, z0, z1) that overlap by 0.5 m across the corridor,
# so no straight line passes; an alcove in the outer wall keeps every passage >= 2.5 m.
CABINET_H = 2.6
CABINETS = [
    (-35.0, -33.5, -0.3, 1.3), (-34.0, -31.0, 3.8, 5.4),
    (-16.5, -14.9, 33.5, 35.0), (-20.6, -19.0, 31.0, 34.0),
    (11.6, 13.2, 33.5, 35.0), (15.7, 17.3, 31.0, 34.0),
]
# Each alcove starts flush with the face of the cabinet beside it: a stub of wall there stops people.
ALCOVES = [("W", (-36.5, -35.0, 1.3, 7.7)), ("S", (-22.9, -16.5, 35.0, 36.5)), ("S", (13.2, 19.6, 35.0, 36.5))]
CASTING = (-12.0, 12.0, 35.4, 47.0)          # Casting room (6 m high), two doors onto the south corridor.
CASTING_DOORS_X = [-8.0, 8.0]
# Rear service loop joins the existing south-west cabinet alcove to a third casting-room doorway.
CASTING_BYPASS_N = (-21.0, -18.0, 36.5, 39.5)
CASTING_BYPASS_S = (-21.0, -12.0, 39.5, 42.5)
CASTING_SIDE_DOOR = (41.0, 3.0)
MOLTEN = (-1.5, 12.0, 45.0, 47.0)           # East channel still receives the x=0 runner; west end is a dry service apron.
MOULDS = [(-5.0, 41.0, 3.0, 1.6), (5.0, 41.0, 3.0, 1.6)]     # Cover in the casting room (x, z, w, d), 1.2 m high.
GANTRY_X = 11.7              # The crane's legs and runway beams stand against the side walls.
CANOPY = (-30.0, 12.0, 24.0, 30.0, 6.0)      # Over the back of the south floor: x0, x1, z0, z1, underside.
HAZARDS = [("Molten", "lava", (MOLTEN[0], MOLTEN[1], -1.5, -0.3, MOLTEN[2], MOLTEN[3]), None)]

# Items used only to mark positions in previews for now.
MEGA = (0.0, CROWN, 7.0)

# ---------------------------------------------------------------- Gameplay entities
# Items: (item_id, x, y, z). Rules from LEVEL_DESIGN.md: Mega/red armor >= 25 m apart on different
# levels, one of each weapon with strong weapons in different zones, spawns within 15 m of a weapon.
ITEMS = [
    ("health_mega", 0.0, CROWN, 7.0),          # Crown, south side: seen from the whole south floor.
    ("armor_body", 16.0, PIT_Y, 26.0),         # Channel floor under the strafe gap: easy down, slow up.
    ("armor_combat", 22.0, G, -26.0),          # Yellow armor at the east end of the corridor.
    ("weapon_rg", -27.0, U, -26.0),            # Balcony west corner: corridor and hall sightlines.
    ("weapon_rl", 25.0, M, 4.0),               # East mid platform, above the east stair.
    ("weapon_lg", -20.0, G, -4.0),             # West strip, mid range across the pit.
    ("weapon_sg", -8.0, G, 40.0),              # Dry rear service loop; still >=8 m from the molten channel.
    ("weapon_pg", 0.0, G, -26.0),              # Corridor centre, on the strafe straight.
    ("weapon_gl", 5.0, PIT_Y, 10.0),           # Pit, south side below the grating.
    ("health_large", 25.0, G, 26.0),           # Reward at the strafe-gap landing.
    ("health", -10.0, G, 44.0),                # Rear escape reward, outside the lava clearance.
    ("health", -20.0, G, 4.0),
    ("health", 27.0, G, 20.0),
    ("health", -8.0, PIT_Y, 10.0),
    ("health", 10.0, U, -26.0),
    ("health_small", -16.0, G, 17.0),          # Bubble line along the gap run-up.
    ("health_small", -8.0, G, 17.0),
    ("health_small", 0.0, G, 17.0),
    ("health_small", 8.0, G, 17.0),
    ("armor_shard", -27.5, U, -6.0),           # Shard line on the west gallery.
    ("armor_shard", -27.5, U, -12.0),
    ("armor_shard", -27.5, U, -18.0),
    # Ammo: one box within 8 m of each weapon; strong weapons get a second box across the map.
    ("ammo_rg", -23.0, U, -27.0), ("ammo_rg", 28.0, M, -12.0),
    ("ammo_rl", 28.0, M, 6.5), ("ammo_rl", -27.0, M, 12.0),
    ("ammo_lg", -23.0, G, -1.0), ("ammo_pg", 4.0, G, -27.0), ("ammo_sg", -6.5, G, 37.0),
    ("ammo_gl", 9.0, PIT_Y, 10.0), ("ammo_mg", 8.0, G, 22.0),
    ("health", -33.0, G, 11.0), ("ammo_rl", 33.0, M, -3.0), ("armor_shard", -27.0, G, 33.0),
    ("armor_shard", 23.0, G, 33.0),
    ("quad", -13.0, 0.0, -14.0),  # North-west floor under the rail balcony: open on every side.
]
# Spawns: ((x, y, z), (look_x, look_z)). Players + 2 = 10; one extra.
SPAWNS = [
    ((-12.0, G, 27.8), (0.0, 0.0)),
    ((0.0, G, 28.0), (0.0, 0.0)),             # Keep the rear shotgun within 15 m after its move.
    ((-22.0, G, -8.0), (0.0, 0.0)),
    ((-14.0, G, -26.0), (0.0, -26.0)),
    ((14.0, G, -26.0), (0.0, -26.0)),
    ((22.0, G, 13.0), (0.0, 13.0)),
    ((26.0, M, 2.0), (0.0, 0.0)),
    ((-24.0, M, 10.0), (0.0, 10.0)),
    ((0.0, U, -27.0), (0.0, 0.0)),
    ((-3.0, PIT_Y, 10.0), (12.0, 10.0)),
    ((24.0, M, -9.0), (0.0, -9.0)),
]
# Jump pads: (name, (x, y, z), landing (x, y, z)).
PADS = [
    ("PadChannel", (16.0, PIT_Y, 6.0), (24.0, M, 2.0)),   # Channel -> east mid platform.
]
# Cross-map service loop: the casting room is a shortcut to the quiet floor below the north-west balcony.
TELEPORTS = [
    ("TeleCasting", (4.0, G, 35.8), 270.0, (-22.0, G, -28.0), 90.0),
    ("TeleBalconyFoot", (-24.0, G, -20.0), 270.0, (-19.5, G, 41.0), 0.0),
]
STAT_ZONES = [
    ("ColdCasting", (-11.0, 11.0, -0.5, 2.5, 36.0, 44.8)),
    ("ColdCastingRear", (-11.0, 11.0, -0.5, 2.5, 39.0, 44.8)),
    ("CastingBypass", (-21.0, -12.0, -0.5, 2.5, 36.5, 42.5)),
    ("ColdBalconyFoot", (-29.0, -19.0, -0.5, 2.5, -29.0, -15.0)),
]
# Skill shortcuts for the plan: (label, from (x, z), to (x, z), note).
PLAYER_CLIPS = [                             # clips.py. The skirt's clip ends under the crown, clear of shortcut S2.
    clips.box("Canopy", CANOPY[0], CANOPY[1], CANOPY[2], CANOPY[3], CANOPY[4] + 0.4, 20.0),
    clips.prism("TowerSkirt", 0.0, 0.0, TOWER_BASE_R, BASE_TOP, CROWN - 0.5),
]
SHORTCUTS = [
    ("S1", (4.0, 21.0), (24.0, 21.0), "strafe 8 m 缺口 (需約 420 ups，南地面 42 m 助跑)"),
    ("S2", (-15.0, 4.0), (-7.0, 6.0), "火箭跳上塔頂 9 m (Mega)"),
]

import areas as A  # noqa: E402

_r = lambda b: A.rect(*b[:4])
_semi = A.rect(-HALF, HALF, *BALCONY_Z) + _r(WEST_GALLERY) + _r(CANOPY)
AREAS = [
    ("closed", _r(CASTING_BYPASS_N) + _r(CASTING_BYPASS_S), "澆鑄室後側維修迴路"),
    ("open", A.rect(-HALF, HALF, -HALF, HALF) - _semi, "大廳、熔爐坑、溝槽、平台"),
    ("semi", _semi, "北陽台下的長廊、西廊台下、南側雨遮下"),
    ("closed", _r(MAINT_W) + _r(MAINT_S) + _r(MAINT_E) + _r(CASTING)
     + sum(_r(a) for _, a in ALCOVES) - sum(_r(c) for c in CABINETS), "維修走道和澆鑄室"),
]
AREA_TARGET = (55, 20, 25)
# Longest straight view in the ground-level corridors (layout_checks): free rectangles, blockers. The east rise
# blocks from where its stairs reach eye height.
SIGHT = ([MAINT_W, MAINT_S, MAINT_E] + [a for _, a in ALCOVES],
         CABINETS + [(MAINT_E[0], MAINT_E[1], MAINT_RISE[0] + 4.0, MAINT_RISE[3] - 4.0)])
SIGHT_MAX = 35.0
