"""Layout numbers for the Mooring Yard (mooring) after docs/MOORING_LOOK.md; see docs/MAP_PLAN.md, map 09.
Shared by tools/blender/maps/build_mooring.py and tools/make_maps.py.

Coordinates follow tools/mapgen.py: meters, +x east, +y up, +z south. Five hulls float in open space; everything
below KILL_Y is death. North: crane platform B, buoy D (Mega) and ballast tower C, a descending chain of 6 m gaps.
Center: barge A with a hold under its deck and a service gallery 4 m down its north side. West: tender E (railgun).

Keep the pad to E away from the head of the west ramp, and the landing of the pad from E 8 m or more from every other
pad, or players get launched twice. The gallery's west end is a dead end, so it stays short and holds the plasma gun.
"""
import areas as A
import clips

# Platforms: (x0, x1, z0, z1, floor).
BARGE = (-20.0, 20.0, 4.0, 26.0, 0.0)
CRANE = (-26.0, -12.0, -24.0, -12.0, 6.0)            # B
TOWER = (12.0, 24.0, -20.0, -8.0, 3.0)               # C
BUOY = (-6.0, 6.0, -25.0, -17.0, 4.0)                # D
TENDER = (-38.0, -30.0, 8.0, 18.0, 3.0)              # E
HOLD = (-14.0, 14.0, 8.0, 22.0, -4.0)                # Under the deck, 3.5 m high.
HOLD_H = 3.5
GALLERY = (-16.0, 20.0, 0.0, 4.0, -4.0)
GALLERY_RAMP = (7.0, 17.0)                           # x at the foot and at deck level; the last 3 m are a landing.
HOLD_DOOR = (-8.5, 3.0)                              # Center x and width, north wall onto the gallery.
# Ramps from the hold through openings in the deck: (x foot, x head, z0, z1). 21.8 degrees, heads at the hold's end walls.
HOLD_RAMPS = [(-4.0, -14.0, 11.0, 14.5), (4.0, 14.0, 18.5, 22.0)]

# Deck cargo: (x, z, w, d, h). The long container and the derrick post beside it stand on the south edge.
CRATES = [(-9.0, 24.8, 8.0, 2.4, 2.6), (12.5, 12.5, 2.4, 5.0, 2.6), (-17.3, 6.2, 3.0, 3.0, 2.6),
          (0.5, 15.0, 3.0, 2.2, 1.3), (6.0, 24.6, 3.0, 2.2, 1.3)]
HOLD_CRATES = [(3.0, 14.0, 2.6, 2.4, 1.4), (-9.5, 15.7, 2.4, 2.4, 2.4)]
DERRICK = (-3.8, 24.8, 2.4, 9.0)                     # x, z, side, height.
MAST = (-24.4, -22.4, 2.4)                           # Foot of the long boom, in B's corner: x, z, side.
BOOM_Y = 20.0                                        # Above the lid, so nobody can stand on it.

LID_Y = 18.8                                         # B (6 m) + a rocket jump of 11.2 m and the head.
BOUNDS = (-48.0, 36.0, -36.0, 36.0)                  # Invisible walls.
KILL_Y = -12.0
HAZARDS = [("Space", "kill", (BOUNDS[0], BOUNDS[1], -40.0, KILL_Y, BOUNDS[2], BOUNDS[3]), None)]

ITEMS = [
    ("health_mega", 0.0, 4.0, -21.0),
    ("armor_body", 8.8, -4.0, 11.6),                # Hold, east end.
    ("armor_combat", -21.5, 6.0, -21.0),
    ("haste", -17.5, 0.0, 24.0),
    ("weapon_rl", 16.8, 0.0, 13.0),
    ("weapon_sg", -4.0, -4.0, 18.0),
    ("weapon_pg", 4.0, -4.0, 2.0),                   # Gallery.
    ("weapon_gl", -15.0, 6.0, -21.5),
    ("weapon_lg", 15.0, 3.0, -17.0),
    ("weapon_rg", -35.0, 3.0, 15.5),
    ("health_large", 21.5, 3.0, -10.0),
    ("health", 0.0, 0.0, 6.0), ("health", 17.5, 0.0, 24.0), ("health", -2.0, 0.0, 19.5), ("health", -14.5, -4.0, 2.0),
    ("health", -12.0, -4.0, 16.8), ("health", -17.5, 6.0, -22.8),
    ("health_small", -9.0, 0.0, 9.0), ("health_small", -6.5, 0.0, 9.0), ("health_small", 8.0, 0.0, 16.0),
    ("health_small", 10.5, 0.0, 17.0),
    ("armor_shard", -2.5, -4.0, 2.0), ("armor_shard", -5.0, -4.0, 2.0), ("armor_shard", 1.0, -4.0, 1.4),
    ("armor_shard", -33.0, 3.0, 16.5), ("armor_shard", 22.5, 3.0, -18.0),
    ("ammo_rl", 16.8, 0.0, 9.8), ("ammo_rl", -20.0, 6.0, -14.0), ("ammo_sg", -1.0, -4.0, 18.0), ("ammo_pg", 6.5, -4.0, 2.0),
    ("ammo_gl", -15.0, 6.0, -18.5), ("ammo_lg", 15.0, 3.0, -14.2), ("ammo_rg", -36.0, 3.0, 11.5), ("ammo_mg", 2.5, 0.0, 19.5),
    ("ammo_lg", 1.0, -4.0, 9.2),
]
SPAWNS = [
    ((-1.0, 0.0, 10.5), (0.0, -21.0)), ((11.5, 0.0, 23.2), (0.0, 10.0)), ((17.0, 0.0, 7.0), (0.0, 12.0)),
    ((-15.9, 0.0, 10.4), (0.0, 15.0)), ((0.0, -4.0, 3.0), (15.0, 2.0)),
    ((-8.8, -4.0, 20.4), (8.0, 14.0)), ((0.8, -4.0, 20.6), (0.0, 8.0)),
    ((-15.4, 6.0, -15.2), (0.0, 12.0)), ((20.5, 3.0, -16.5), (0.0, 10.0)), ((-34.6, 3.0, 11.6), (0.0, 13.0)),
]
PADS = [("PadCrane", (-12.0, 0.0, 6.5), (-19.0, 6.0, -18.0)), ("PadTower", (14.0, 0.0, 6.5), (18.3, 3.0, -13.5)),
        ("PadTender", (-17.0, 0.0, 19.0), (-34.0, 3.0, 13.5)), ("PadBack", (-32.0, 3.0, 10.4), (-9.0, 0.0, 19.6)),
        ("PadDeck", (15.0, 3.0, -10.5), (6.0, 0.0, 9.0))]
TELEPORTS = [("TeleHold", (-25.2, 6.0, -15.0), 180.0, (-11.2, -4.0, 9.5), 0.0)]
# Bots: the two 6 m gaps of the descending chain, taken at a run.
NAVLINKS = [((-12.7, 6.0, -20.0), (-4.8, 4.0, -20.5)), ((5.3, 4.0, -18.5), (13.2, 3.0, -18.0))]
PLAYER_CLIPS = [                                     # clips.py
    clips.prism("BallastN", TOWER[1] + 3.0, TOWER[2] + 3.2, 2.7, TOWER[4] + 8.5, LID_Y, 16),
    clips.prism("BallastS", TOWER[1] + 3.0, TOWER[3] - 3.2, 2.7, TOWER[4] + 6.0, LID_Y, 16),
    clips.box("Cabin", TENDER[0] - 4.0, TENDER[0], TENDER[2] + 0.4, TENDER[3] - 0.4, TENDER[4] + 3.5, LID_Y),
    clips.box("Derrick", -5.0, -2.6, 23.7, 25.9, DERRICK[3], LID_Y),
]
SHORTCUTS = [
    ("S1", (-13.5, -13.0), (-13.5, 5.5), "B strafe 跳回甲板 (16 m，低 6 m，480 ups；短一點落在維修廊)"),
    ("S2", (20.0, -9.0), (18.5, 5.0), "C strafe 跳回甲板 (12 m，低 3 m，約 420 ups)"),
    ("S3", (-31.0, 16.5), (-19.0, 16.5), "E strafe 跳回甲板 (10 m，低 3 m，350 ups)"),
]

_r = lambda b: A.rect(*b[:4])
AREAS = [
    ("open", _r(BARGE) + _r(CRANE) + _r(TOWER) + _r(BUOY) + _r(TENDER) - 2 * 35.0, "五座平台的台面"),
    ("semi", _r(GALLERY), "維修廊"),
    ("closed", _r(HOLD), "貨艙"),
]
AREA_TARGET = (70, 10, 20)
