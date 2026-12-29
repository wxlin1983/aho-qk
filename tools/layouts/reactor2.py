"""Layout numbers for the Reactor (reactor2).
Shared by tools/blender/maps/build_reactor2.py and tools/make_maps.py.
Design rules and overview: docs/MAP_PLAN.md.

Coordinates follow tools/mapgen.py (meters, +x east, +y up, +z south). Angles are Godot headings in degrees
from +x toward +z (0 = east, 90 = south).

Concept: a continuous outer annular gallery, exactly six flat radial footbridges to a circular central
island around the reactor column, six recessed octagonal portals in the outer wall (stairs inside them
climb to a ring corridor behind the wall), and a lower maintenance band visible between the bridges.

Around the main space: three control rooms inside the thick outer wall (sectors centred on 0, 120 and 240 degrees, floor
3 m) open onto the ring corridor and have a curved stair down to a gallery door; the red armor sits in the
0-degree room. Cabinets on the gallery give cover; a canopy over the gallery's outer edge is the
half-covered space.
"""
import math
import areas as A
import clips

G, M, U = 0.0, 3.0, 6.0
LOW_Y = -4.0                 # Maintenance band under the bridges (3.5 m headroom, LEVEL_DESIGN).
SIDES = 48

ISLAND_R = 11.0              # Central island at 0 m (bridges are flat, as in the concept).
COLUMN_R = 4.2               # Reactor column (solid, not enterable).
COLLAR_R = (4.2, 7.0)        # Stacked containment collars around the column foot (1.2 m and 2.2 m: cover).
GALLERY = (20.0, 26.0)       # Outer annular gallery at 0 m.
R_WALL = 26.0                # Outer wall inner face; portals cut into it.
WALL_H = 9.0                 # Wall top; dome ribs spring from here.
DOME_TOP = 26.0
BRIDGE_W = 4.0               # Six bridges at 0, 60, ... degrees.
BRIDGE_ANGLES = [0.0, 60.0, 120.0, 180.0, 240.0, 300.0]
# Round 2b: the six bridges are no longer identical, so each sector can be told apart (and the six-fold plan
# stops feeling like one wedge repeated). 120 is the concept-view bridge and stays plain.
BRIDGE_KINDS = {0.0: "plain", 60.0: "broken", 120.0: "plain", 180.0: "plain", 240.0: "covered", 300.0: "arched"}
BROKEN_GAP_R = (14.0, 17.0)  # 3 m gap (a running jump, LEVEL_DESIGN <= 5.5 m); falling lands in the band.
# Arched bridge profile: (r, y) points; slopes 1.2 m over 2 m (31 degrees, walkable < 45.6); the 1.2 m hump
# blocks the low sightline along that bridge.
ARCH_PROFILE = [(12.5, 0.0), (14.5, 1.2), (16.5, 1.2), (18.5, 0.0)]
COVERED_ROOF = (3.6, 4.0)    # Covered bridge roof underside / top (3.6 m clear over the deck, LEVEL_DESIGN 3.5).

# Six portals between the bridges (A1..A6 at 30, 90, ...): stairs 0 -> 3 m climbing outward through the
# wall to a 3 m ring corridor behind it, so every portal has two exits.
PORTAL_ANGLES = [30.0, 90.0, 150.0, 210.0, 270.0, 330.0]
PORTAL_W = 4.0
# Round 2c (Codex review): each portal is named by the equipment mounted over it, not only A1..A6. Visual
# only (above PORTAL_H, flush with the wall), see build_reactor2.portal_landmarks.
PORTAL_NAMES = ["PUMP", "CABLE", "FAN", "VALVE", "POWER", "HOIST"]
PORTAL_H = 4.8
PORTAL_STAIR_R = (26.0, 32.0)
CORRIDOR = (32.0, 36.0)      # Ring corridor at 3 m, ceiling 7.5 m.
CORRIDOR_TOP = 7.5

# Round-2 wall rooms: sector a +- ROOM_HALF, r ROOM_R, floor 3, ceiling 6.6. Curved stair (0 -> 3) on the
# inner band from a + 16 to a + 4, landing a + 16 .. a + ROOM_HALF at 0 with the gallery door at a + ROOM_DOOR; corridor
# door at a - 8.
ROOM_ANGLES = [0.0, 120.0, 240.0]
ROOM_HALF = 21.6             # The landing at the stair foot is 2.5 m deep.
ROOM_DOOR_W = 2.8            # The door ends flush with the end wall of the room.
ROOM_DOOR = ROOM_HALF - math.degrees(math.asin(ROOM_DOOR_W / 2 / R_WALL))
ROOM_R = (26.8, 31.6)
ROOM_TOP = 6.6
ROOM_STAIR_R = (26.8, 29.3)
# Gallery cover against the wall, 2.4 m tall. Three of them used to stand 1 m in front of the control room doors.
CABINET_ANGLES = [5.0, 75.0, 125.0, 195.0, 245.0, 315.0]
CABINET_R = 25.3
CANOPY = (24.5, 26.0, 5.6)                                  # Gallery canopy: r0, r1, underside height.

# Maintenance band: floor at -4 between island and gallery; two stairs back up to the gallery, two pads
# up to the island edge, and a 1.5 m wide inspection ledge around the island skirt, 1.55 m above the band
# floor (jumpable from below, hidden from the bridges: S2).
LOW_STAIRS = [(17.4, 19.95, 75.0, 105.0), (17.4, 19.95, 254.0, 284.0)]   # r0, r1, a0 -> a1 (-4 -> 0).
LEDGE = (11.0, 12.5, -2.45)
# Pads sit between bridges (330 and 150 degrees): at 300 / 120 the climb to the island ran under a bridge deck.
PADS = [("PadLowNE", (14.5 * 0.866, LOW_Y, -14.5 * 0.5), (9.0 * 0.866, G, -9.0 * 0.5)),
        ("PadLowSW", (-14.5 * 0.866, LOW_Y, 14.5 * 0.5), (-9.0 * 0.866, G, 9.0 * 0.5))]

ITEMS = [
    ("health_mega", 0.0, G, 8.5),                # Island, south of the column: every bridge sees it.
    ("armor_body", 28.7, M, -4.0),               # Wall room at 0 degrees (stair or corridor door).
    ("weapon_lg", -23.0, G, 0.0),                # Outer gallery (only one LG; LEVEL_DESIGN).
    ("weapon_rl", 23.0 * 0.5, G, -23.0 * 0.866),
    ("weapon_rg", -34.0 * 0.5, M, -34.0 * 0.866),  # Corridor (sightlines through the portals).
    ("weapon_sg", 0.0, LOW_Y, 15.5),             # Maintenance band.
    ("weapon_gl", -15.5, LOW_Y, 0.0),
    ("weapon_pg", 23.0 * 0.5, G, 23.0 * 0.866),
    ("armor_combat", 0.0, M, -34.0),             # Corridor north.
    ("health_large", 15.5, LOW_Y, 0.0),
    ("health", 23.0, G, 0.0), ("health", -23.0 * 0.5, G, 23.0 * 0.866), ("health", -23.0 * 0.5, G, -23.0 * 0.866),
    ("health", -34.0, M, 0.0), ("health", 34.0 * 0.5, M, -34.0 * 0.866),
    ("health_small", 0.0, G, -9.0), ("health_small", 4.5, G, -7.8), ("health_small", -7.8, G, -4.5),
    ("armor_shard", 11.75, LEDGE[2], 0.0), ("armor_shard", -11.75, LEDGE[2], 0.0), ("armor_shard", 0.0, LEDGE[2], -11.75),
    ("ammo_lg", -23.0, G, 4.0), ("ammo_lg", 23.0, G, -4.0), ("ammo_rl", 9.0, G, -21.5), ("ammo_rg", -21.0, M, -27.0),
    ("health", 29.0 * -0.5, M, 29.0 * 0.866), ("ammo_rg", 29.0 * -0.5, M, 29.0 * -0.866),
    ("ammo_sg", 4.0, LOW_Y, 15.5), ("ammo_gl", -15.5, LOW_Y, 4.0), ("ammo_pg", 14.0, G, 18.0), ("ammo_mg", 0.0, G, 22.5),
    ("battlesuit", -9.5, -4.0, -10.5),  # Maintenance level under the bridges: splash falls in from above.
]
SPAWNS = [
    ((23.0 * 0.866, G, 23.0 * 0.5 + 3.0), (0.0, 0.0)), ((-23.0 * 0.866, G, 23.0 * 0.5 - 3.0), (0.0, 0.0)),
    ((0.0, G, -23.0), (0.0, 0.0)), ((0.0, G, 23.0), (0.0, 0.0)),
    ((-23.0 * 0.866, G, -23.0 * 0.5), (0.0, 0.0)), ((23.0 * 0.866, G, -23.0 * 0.5), (0.0, 0.0)),
    ((11.0, LOW_Y, 11.0), (0.0, 0.0)), ((34.0 * -0.94, M, 34.0 * -0.342), (-28.0, -18.6)),
    ((0.0, LOW_Y, -15.5), (0.0, 0.0)), ((34.0 * 0.5, M, 34.0 * 0.866), (9.3, 31.5)),
]
PLAYER_CLIPS = clips.ring("Canopy", CANOPY[0], CANOPY[1] + 0.5, CANOPY[2] + 0.35, 20.0, 32)       # clips.py
SHORTCUTS = [
    ("S1", (-24.0, -6.0), (-17.0, -9.8), "外圈跳上斜對面的橋 (不走橋頭)"),
    ("S3", (14.0 * 0.5, 14.0 * 0.866), (17.0 * 0.5, 17.0 * 0.866), "60° 斷橋中間的 3 m 缺口，助跑跳過；掉下去落到維修帶"),
    ("S2", (11.75, 3.0), (11.75 * 0.5, -11.75 * 0.866 + 3.0), "沿島邊檢修台 (-2.45 m) 在橋下繞行，躲開橋上的視線，再從跳台上島"),
]

_island = A.ring(0, ISLAND_R)
_band = A.ring(ISLAND_R, GALLERY[0])
_under_bridges = len(BRIDGE_ANGLES) * BRIDGE_W * (GALLERY[0] - ISLAND_R)
_canopy = A.ring(CANOPY[0], CANOPY[1])
AREAS = [
    ("open", _island + A.ring(GALLERY[0], CANOPY[0]) + _band - _under_bridges, "中央島、外圈步道、維修帶"),
    ("semi", _under_bridges + _canopy + BRIDGE_W * (GALLERY[0] - ISLAND_R), "橋下的維修帶、外圈雨遮下、有頂的橋"),
    ("closed", A.ring(*CORRIDOR) + len(PORTAL_ANGLES) * PORTAL_W * (PORTAL_STAIR_R[1] - PORTAL_STAIR_R[0]), "環形走廊和門洞樓梯"),
    ("closed", len(ROOM_ANGLES) * A.ring(*ROOM_R, 0, 2 * ROOM_HALF), "牆內控制室"),
]
AREA_TARGET = (50, 10, 40)
