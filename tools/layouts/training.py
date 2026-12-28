"""Layout numbers for the training level: a hub with one wing per movement skill, and a tube for endless strafe runs.
Shared by tools/blender/maps/build_training.py, tools/make_maps.py and (through the scene) maps/training.gd.
Plan: docs/PRACTICE_LEVELS.md.

Coordinates follow tools/mapgen.py: meters, +x east, +y up, +z south. Heights and gaps come from the measured
limits in docs/LEVEL_DESIGN.md section 1. Every wing can be left on foot: no kill zones, falls lead to a way back.
Interiors of neighboring rooms are 0.4 m apart: one shared wall, built by the taller room.
"""
T = 0.4                                       # Wall thickness.
HUB = (-12, 12, -12, 12, 10.0)                # x0, x1, z0, z1, ceiling height.
STRAFE = (-13, 13, -66, -12.4, 9.0)
ROCKET = (12.4, 40, -12, 12, 24.0)
BASIC = (-40, -12.4, -12, 12, 9.0)
PADS_ROOM = (-12, 12, 12.4, 42, 16.0)

DOOR_N = (0.0, 9.0, 5.0)                      # Center, width, height: wide enough to start a strafe run in the hub.
DOOR_E = (0.0, 6.0, 4.0)
DOOR_W = (0.0, 6.0, 4.0)
DOOR_S = (0.0, 6.0, 4.0)

# Strafe wing: a shared 30 m run-up, then four gaps side by side over a 3 m pit. (x0, x1, gap, speed in ups)
TAKEOFF_Z = -42.0
# A run-speed jump from the very last centimeter clears 7.9 m, so the strafe lanes start at 8.5 m. The speeds leave
# room for jumping half a meter early; the least that works is about 350, 410 and 500 ups.
GAPS = [(-10, -5, 5.0, 320), (-5, 0, 8.5, 400), (0, 5, 10.5, 470), (5, 10, 12.5, 560)]
PIT_Y = -3.0
PIT_Z = -54.5                                 # North end of the pit: the widest gap.
PIT_STAIR = (10, 13, -52, -44)                # Climbs south to the run-up; the west walkway leads back from the landings.

# Rocket wing: a standing shot reaches 4.8 m, jump plus shot 11.2 m. (x0, x1, z0, z1, height)
TOWERS = [(17, 22, -10.5, -5.5, 4.0), (30, 35, -10.5, -5.5, 6.0), (33, 38, 5.5, 10.5, 8.0), (19, 24, 5.5, 10.5, 10.0)]

# Basics wing.
STAIR = (-38, -30, -11, -8)
STAIR_TOP = (-30, -26, -11, -8)
RAMP = (-26, -17, -11, -8)
STAIR_H = 3.0
LEDGES = [(-37, -34, -5, -2, 1.0), (-32.5, -29.5, -5, -2, 1.6), (-24, -21, -5, -2, 1.0), (-19.5, -16.5, -5, -2, 2.7)]
TUNNEL = (-37, -27, 1.5, 4.0, 1.4)            # Crouch height 1.25 m, standing 1.75 m.
SLALOM = [(-36 + 5 * i, 8.6 + (1.7 if i % 2 else -1.7)) for i in range(5)]

# Jump pads: (name, pad, landing), landing plates (x, z, half size, height).
PADS = [("PadBig", (-6.0, 0.0, 17.0), (-6.0, 4.0, 27.0)), ("PadSmall", (6.0, 0.0, 17.0), (6.0, 7.0, 28.0))]
PLATES = [(-6.0, 27.0, 3.0, 4.0), (6.0, 28.0, 1.5, 7.0)]

# Endless tube: identical 40 m bays; maps/training.gd moves the runner back by LAP and keeps counting.
TUBE_X = 300.0
TUBE_HALF = 14.0
TUBE_H = 10.0
TUBE_START = 20.0                             # South end wall.
BAY = 40.0
BAYS = 9
LAP = 120.0
TELEPORTS = [("Tube", (0.0, 0.0, 40.6), 90.0, (TUBE_X, 0.0, 10.0), 270.0),
             ("Back", (TUBE_X, 0.0, 18.6), 90.0, (6.0, 0.0, 4.0), 270.0)]

SPAWNS = [((0.0, 0.05, 8.0), (0.0, -20.0))]
ITEMS = []
