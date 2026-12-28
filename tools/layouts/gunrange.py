"""Layout numbers for the weapon range. Shared by tools/blender/maps/build_gunrange.py, tools/make_maps.py and
(through the scene) maps/gunrange.gd. Plan: docs/PRACTICE_LEVELS.md.

Coordinates follow tools/mapgen.py: meters, +x east, +y up, +z south. The shooter stands behind the counter (z = 0)
and looks north; distances are measured from the counter.
"""
T = 0.4
HALL = (-22, 22, -64, 12, 12.0)               # x0, x1, z0, z1, ceiling height.
SPLASH = (22.4, 46, -26, 6, 10.0)
HEIGHTS = (-46, -22.4, -40, 6, 12.0)
DOOR_E = (-9.0, 6.0, 4.0)                     # Center (z), width, height.
DOOR_W = (2.5, 4.0, 4.0)

COUNTER = (-20, 20, -0.5, 0.5, 1.0)           # Open at both ends.
LINES = [5, 10, 20, 30, 45, 60]

# Targets for maps/gunrange.gd: (x, y, z, kind, a, b, speed ups). "move" runs between a and b along x,
# "hop" also jumps, "jump" jumps in place, "lift" rides from height a to b.
TARGETS = [(-18, 0, -5, "still"), (-13, 0, -10, "still"), (-8, 0, -20, "still"), (-15, 0, -30, "still"),
           (-9, 0, -45, "still"), (-17, 0, -60, "still"),
           (7, 0, -15, "move", 1, 13, 320), (9, 0, -28, "hop", 1, 17, 320), (11, 0, -45, "move", 3, 19, 416),
           (17, 0, -21, "jump"), (20, 0, -35, "jump"),
           (-42, 0, -14, "still"), (-34, 0, -20, "still"), (-28, 0, -28, "still"),
           (-40, 6, -36, "still"), (-30, 9, -36, "still"), (-36, 0, -29, "lift", 0.6, 8.0, 100)]
CLUSTERS = [(30, -20), (39, -14), (42.5, -1)]          # Five targets each: open floor, behind cover, in a corner.
CLUSTER = [(0, 0), (-1.3, -1.0), (1.3, -1.0), (-1.1, 1.2), (1.1, 1.2)]
TARGETS += [(cx + dx, 0, cz + dz, "still") for cx, cz in CLUSTERS for dx, dz in CLUSTER]
LOW_WALL = (36, 42, -10.6, -10.0, 1.2)

BALCONY = (-46, -22.4, -4, 6, 6.0)
BALCONY_STAIR = (-26, -23, -13, -4)           # Climbs south.
STANDS = [(-40, -36, 6.0), (-30, -36, 9.0)]   # Tall columns for targets above the floor: x, z, height.
LIFT = (-36, -29, 8.0)

BOARD_Z, BOARD_Y = -14.0, (6.3, 9.7)
RESET = (-3.0, 1.0, 0.0)                      # Reset button on the counter.

RACK = [("sg", -12), ("mg", -8), ("gl", -4), ("rl", 0), ("lg", 4), ("rg", 8), ("pg", 12)]
POWERUPS = [("quad", 6), ("haste", 9), ("regen", 12), ("battlesuit", 15), ("invis", 18)]
ITEMS = [("weapon_" + w, float(x), 0.0, 10.2) for w, x in RACK] + [(p, float(x), 0.0, 5.0) for p, x in POWERUPS] + \
        [("health_mega", -18.0, 0.0, 6.0), ("armor_body", -14.5, 0.0, 6.0)]
SPAWNS = [((0.0, 0.05, 4.0), (0.0, -20.0))]
