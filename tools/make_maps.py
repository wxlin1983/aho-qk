#!/usr/bin/env python3
"""Generate the scenes of the deathmatch maps and the two practice levels, maps/<id>.tscn (docs/MAP_PIPELINE.md):
python3 tools/make_maps.py [id ...]     (default: all).
python3 tools/make_maps.py --check [id ...]   Layout checks only, nothing written (tests/run_all.sh "layout").
python3 tools/make_maps.py --list             Deathmatch map ids, one per line (tools/map_stats.sh).
python3 tools/make_maps.py --planets [id ...] Planet settings as JSON (tools/bake_planets.sh).
A map that fails m.check() is not written and the script exits 1.

Geometry and collision come from models/maps/<id>.glb, built by tools/blender/maps/build_<id>.py from
tools/layouts/<id>.py; this script adds what the game needs around it (items, spawns, pads, teleporters,
hazards, signs, lights, environment) from the same layout numbers and runs m.check(). MAPS holds only what the
layout files do not: mood, sky and sign placement. Coordinates are meters, +x east, +y up, +z south.
"""
import importlib
import json
import math
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE / "layouts"))
from mapgen import MapGen, face_center, sky_dir  # noqa: E402

GLOW = ["glow_enabled = true", "glow_intensity = 0.6", "glow_bloom = 0.05", "glow_hdr_threshold = 0.9"]
PAD_RISE = 3.5                  # Pad apex above the higher end of the jump.


def polar(r, deg, y):
    a = math.radians(deg)
    return (r * math.cos(a), y, r * math.sin(a))


def facing(p):
    return face_center(p[0], p[2])


_mine = polar(27.6, 150.0, 14.2)
_reactor = polar(25.6, 172.0, 5.0)
_tower = polar(13.5, 160.0, 6.9)

# signs: (position, facing degrees, code height). lights: at most three real-time theme lights
# (ART_STYLE.md): (name, position, energy, range[, color]).
# planet: the station is falling, so every map shows a later or earlier moment (docs/MAP_PLAN.md): the later, the larger
# the planet, the worse its storms and the more dark marks from pieces that fell in first.
#   at: azimuth from north over east, and elevation. size: diameter.
#   lightning: number of flashing storms. They only go where the night side is above the horizon; without room for all,
#   the game logs a warning.
#   face: latitude and longitude in the middle of the disc (the red storm is at -21, 20). roll: tilt of the bands,
#   clockwise. storm: 0 calm .. 1 violent. marks: number of impact marks in a row, mark: latitude and longitude of the
#   first one, step: longitude between them, mark_size: 1 = normal.
#   storm_sky: the map is inside the atmosphere. There is no disc: the sky is one picture of clouds around a storm whose
#   eye is at "at", drawn by tools/storm_surface.gdshader (its look is set there). Only at applies.
#   Everything is in degrees. Moving a planet only needs this script; after any other change to it, first run
#   tools/bake_planets.sh <id>. The lit side is not a setting: it follows from sun, and m.check() prints how much is lit.
# open (optional): True for a map under the open sky, whose metal then reflects space instead of lamps.
# players (optional, default 8): lower it for a small map, so that m.check() asks for fewer spawns;
# tests/map_test.gd checks the count against the player numbers in maps/map_list.gd.
MAPS = {
    "foundry2": dict(
        root="Foundry2", sign=("01", "C3", "熔爐", "FOUNDRY"),
        signs=[((-29.7, 9.6, 16.5), 90.0, 3.0), ((29.7, 9.6, 9.0), -90.0, 3.0)],
        theme=(0.78, 0.31, 0.12),
        planet=dict(at=(20, 11), size=40, face=(4, -35), roll=-12, storm=0.2, marks=2, mark=(24, -60), step=15),
        sun=(0.35, -0.9, 0.25), ambient=(0.52, 0.5, 0.49), fog=(0.55, 0.5, 0.47),
        # Furnace glow rising from the pit, and the molten channel in the casting room.
        lights=[("FurnaceSW", (-8.5, -1.5, 8.5), 3.0, 12.0), ("FurnaceNE", (8.5, -1.5, -8.5), 3.0, 12.0),
                ("Casting", (0.0, 1.6, 44.5), 5.0, 16.0)]),
    "mineshaft2": dict(
        root="MineShaft2", sign=("02", "M2", "採掘井", "MINE SHAFT"),
        signs=[(_mine, facing(_mine), 2.2)],
        theme=(0.66, 0.47, 0.23),
        planet=dict(at=(165, 38), size=20, face=(-12, 200), roll=-18, storm=0.0),
        sun=(0.55, -0.55, 0.62), ambient=(0.5, 0.48, 0.45), fog=(0.48, 0.43, 0.36),
        lights=[("SumpS", (0.0, -1.5, 7.5), 2.0, 11.0), ("SumpN", (0.0, -1.5, -7.5), 2.0, 11.0)]),
    "dock2": dict(
        root="Dock2", sign=("03", "D4", "貨運碼頭", "CARGO DOCK"),
        signs=[((-32.0, 10.4, -17.8), 0.0, 1.9), ((32.0, 10.4, -17.8), 0.0, 1.9)],
        theme=(0.62, 0.69, 0.75),
        planet=dict(at=(232, 14), size=64, face=(-12.1, -2), roll=-10.8, storm=0.45,
                    marks=6, mark=(1, -33), step=10, mark_size=0.8, lightning=4),
        sun=(-0.45, -0.45, -0.77), ambient=(0.5, 0.52, 0.55), fog=(0.45, 0.48, 0.52), lights=[]),
    "reactor2": dict(
        root="Reactor2", sign=("04", "R1", "反應爐", "REACTOR"),
        signs=[(_reactor, facing(_reactor), 1.5)],
        theme=(0.23, 0.49, 0.53),
        planet=dict(at=(165, 38), size=24, face=(6, -40), roll=14, storm=0.02),
        sun=(0.4, -0.75, 0.5), ambient=(0.46, 0.5, 0.53), fog=(0.36, 0.44, 0.47),
        lights=[(f"Core{i}", polar(8.0, a, 4.0), 2.2, 13.0) for i, a in enumerate((90.0, 210.0, 330.0))]),
    "hydro2": dict(
        root="Hydro2", sign=("05", "H2", "水耕農場", "HYDROPONICS"),
        signs=[((-27.8, 9.4, 22.0), 90.0, 2.0)],
        theme=(0.6, 0.29, 0.47),
        planet=dict(at=(129, 13), size=34, face=(-23.6, 0), roll=-1.4, storm=0.05),
        sun=(-0.75, -0.42, 0.35), ambient=(0.5, 0.5, 0.47), fog=(0.46, 0.44, 0.42),
        lights=[("GrowT1", (-10.0, 3.6, 19.0), 1.4, 11.0), ("GrowT2", (0.0, 6.6, 3.0), 1.4, 11.0)]),
    "radiator2": dict(
        root="Radiator2", open=True, sign=("06", "E5", "散熱陣列", "RADIATOR ARRAY"),
        signs=[((-20.9, 7.4, 26.0), 90.0, 1.8)],
        theme=(0.35, 0.42, 0.54),
        planet=dict(at=(50, -2), size=124, face=(10, -1.6), roll=10.7, storm=1.0,
                    marks=8, mark=(15, -12.5), step=3.3, mark_size=0.3, lightning=8),
        sun=(0.45, -0.62, 0.64), ambient=(0.44, 0.48, 0.56), fog=(0.3, 0.33, 0.4), fog_density=0.001, lights=[]),
    "tower2": dict(
        root="Tower2", sign=("07", "T1", "指揮塔", "COMMAND TOWER"),
        signs=[(_tower, facing(_tower), 1.0)],
        theme=(0.48, 0.42, 0.6),
        planet=dict(at=(80, 34), size=92, face=(-41.6, 6.3), roll=9.5, storm=0.8, marks=6, mark=(-28.2, -16.8), lightning=6),
        sun=(0.45, -0.55, 0.7), ambient=(0.5, 0.48, 0.53), fog=(0.45, 0.42, 0.5), lights=[]),
    "crusher2": dict(
        root="Crusher2", sign=("08", "Q2", "碎礦場", "ORE CRUSHER"),
        signs=[((19.85, 6.6, -23.4), 270.0, 1.2), ((-19.85, 6.6, -23.4), 90.0, 1.2)],
        theme=(0.78, 0.36, 0.12),
        planet=dict(at=(265, 38), size=28, face=(-30, 120), roll=24, storm=0.04),
        sun=(-0.15, -0.5, 0.85), ambient=(0.52, 0.52, 0.48), fog=(0.5, 0.5, 0.44),
        lights=[("PitW", (-7.0, 1.0, -19.0), 3.0, 8.0), ("PitE", (7.0, 1.0, -19.0), 3.0, 8.0)]),
    "mooring": dict(
        root="Mooring", open=True, sign=("09", "A1", "繫泊場", "MOORING YARD"),
        signs=[((0.0, 5.0, 45.5), 180.0, 4.0)],
        theme=(0.54, 0.42, 0.31),
        planet=dict(at=(348, 7), size=56, face=(-14, 8), roll=-14, storm=0.25, marks=5, mark=(2, -20), step=11),
        sun=(0.447, -0.799, -0.403), ambient=(0.5, 0.47, 0.44), fog=(0.3, 0.26, 0.24), fog_density=0.0005,
        lights=[]),
    "descent": dict(
        root="Descent", open=True, lightmap=False, sign=("12", "Z9", "終墜", "FINAL DESCENT"),     # Gray box: not baked yet.
        signs=[((-27.9, 13.7, 0.0), 90.0, 0.65)],
        theme=(0.6, 0.42, 0.36),
        planet=dict(at=(90, 13), storm_sky=True),
        sun=(-0.35, -0.55, 0.75), ambient=(0.46, 0.49, 0.54), fog=(0.26, 0.14, 0.11), fog_density=0.001, lights=[]),
}


def pad_apex(pos, land, rise=PAD_RISE):
    """Top of the flight from a pad to its landing point."""
    top = max(pos[1], land[1]) + rise
    up, down = (top - pos[1]) ** 0.5, (top - land[1]) ** 0.5
    f = up / (up + down)        # Share of the flight time (constant gravity) spent rising.
    return (pos[0] + (land[0] - pos[0]) * f, top, pos[2] + (land[2] - pos[2]) * f)


def build(map_id, write=True):
    """Check one deathmatch map and write its scene; False when the layout check failed."""
    c = MAPS[map_id]
    L = importlib.import_module(map_id)
    m = MapGen(c["root"])
    m.model = f"res://models/maps/{map_id}.glb"
    if c.get("lightmap", True):  # tools/bake_lightmap.sh; rebake after moving geometry or lights.
        m.lightmap = f"res://maps/lightmaps/{map_id}.lmbake"
    m.theme_color = c["theme"]
    m.planet = c["planet"]
    m.storm = m.planet.get("storm_sky", False)
    m.planet_map = f"res://maps/planets/{map_id}.webp"
    m.sun_dir = c["sun"]
    m.ambient, m.fog_color = c["ambient"], c["fog"]
    m.indoors = not c.get("open", False)
    m.ambient_energy = 0.95     # Only for what the lightmap does not cover (signs, stripes).
    m.fog_density = c.get("fog_density", 0.0018)
    m.env_extra = GLOW
    for iid, x, y, z in L.ITEMS:
        m.item(iid, x, y, z)
    for pos, look in L.SPAWNS:
        m.spawn(pos, look)
    for name, pos, land in L.PADS:
        m.pad(name, pos, pad_apex(pos, land, getattr(L, "PAD_RISES", {}).get(name, PAD_RISE)))
    for name, gate, enter, exit_pos, heading in getattr(L, "TELEPORTS", []):
        m.teleporter(name, gate, enter, exit_pos, heading)
    for a, b in getattr(L, "NAVLINKS", []):
        m.navlink(a, b)
    for hid, kind, box, _, *clear in getattr(L, "HAZARDS", []):     # Optional 5th field: clearance (m).
        m.hazard(hid, kind, box, *clear)
    for clip in getattr(L, "PLAYER_CLIPS", []):
        m.player_clip(*clip)
    for zid, box in getattr(L, "STAT_ZONES", []):
        m.stat_zone(zid, box)
    for i, (pos, face, height) in enumerate(c["signs"]):
        m.zone_sign(f"Sign{i + 1}", *c["sign"], pos, face, height)
    for light in c["lights"]:
        m.theme_light(*light)
    print(f"{map_id} layout check:")
    if m.check(c.get("players", 8)):
        print(f"LAYOUT_FAIL {map_id}: not written; fix the WARNING lines above (docs/LEVEL_DESIGN.md)")
        return False
    if write:
        m.write(HERE.parent / "maps" / f"{map_id}.tscn")
    return True


# Practice levels (docs/PRACTICE_LEVELS.md): one offline player, a root script with the exercises, and the layout numbers
# it needs. texts: (name, text, position, facing degrees, height).
def training_signs(L):
    out = [("Hub", "新兵訓練區", (0.0, 9.35, -11.78), 0.0, 0.5)]
    for (a, b, gap, ups), i in zip(L.GAPS, range(4)):
        x = (a + b) / 2
        out += [(f"Gap{i}", f"{gap:g} m", (x, 3.5, L.STRAFE[2] + 0.2), 0.0, 1.15), (f"GapUps{i}", f"{ups} ups", (x, 2.4, L.STRAFE[2] + 0.2), 0.0, 0.75)]
    for i, (x0, x1, z0, z1, h) in enumerate(L.TOWERS):
        n = z1 < 0
        out.append((f"Tower{i}", f"{h:g} m", ((x0 + x1) / 2, 2.2, z1 + 0.03 if n else z0 - 0.03), 0.0 if n else 180.0, 1.3))
    for i, (x0, x1, z0, z1, h) in enumerate(L.LEDGES):
        out.append((f"Ledge{i}", f"{h:g} m", ((x0 + x1) / 2, h * 0.5, z1 + 0.03), 0.0, 0.45))
    x0, x1, z0, z1, h = L.TUNNEL
    out += [("Tunnel", "蹲下通過", (x1 + 0.03, h + 0.55, (z0 + z1) / 2), 90.0, 0.4), ("Slalom", "空中繞柱", (-39.9, 3.4, 8.6), 90.0, 0.8)]
    for i, (x, z, half, h) in enumerate(L.PLATES):
        out.append((f"Plate{i}", f"{h:g} m", (x, 2.6, z - 0.5), 180.0, 0.7))
    # Over the doors, seen from the hub.
    out += [("DoorE", "2 火箭跳", (11.9, 5.4, 0.0), -90.0, 0.8), ("DoorW", "3 基本動作", (-11.7, 5.4, 0.0), 90.0, 0.8),
            ("DoorS", "4 跳台 · 5 無限直道", (0.0, 5.4, 11.9), 180.0, 0.7),
            ("Gate", "無限直道", (0.0, 4.5, 39.9), 180.0, 0.8), ("Back", "回大廳", (L.TUBE_X, 4.5, 17.9), 180.0, 0.8)]
    return out


def gunrange_signs(L):
    out = [("Hall", "武器靶場", (0.0, 3.9, 11.8), 180.0, 0.9)]
    for m in L.LINES:
        out += [(f"LineW{m}", f"{m} m", (-21.4, 0.75, -m + 0.5), 0.0, 0.5), (f"LineE{m}", f"{m} m", (21.4, 0.75, -m + 0.5), 0.0, 0.5)]
    out += [("DoorE", "濺射練習", (21.9, 5.4, L.DOOR_E[0]), -90.0, 0.8), ("DoorW", "高低差", (-21.9, 5.4, L.DOOR_W[0]), 90.0, 0.8)]
    return out


PRACTICE = {
    "training": dict(root="Training", signs=training_signs, ambient=(0.5, 0.52, 0.54), fog=(0.42, 0.45, 0.48), theme=(0.6, 0.66, 0.72),
                     keys=("TAKEOFF_Z", "GAPS", "STRAFE", "TOWERS", "STAIR_TOP", "STAIR_H", "LEDGES", "TUNNEL", "SLALOM", "PLATES",
                           "TUBE_X", "TUBE_HALF", "TUBE_START", "BAY", "BAYS", "LAP")),
    "gunrange": dict(root="GunRange", signs=gunrange_signs, ambient=(0.52, 0.5, 0.47), fog=(0.46, 0.44, 0.4), theme=(0.7, 0.6, 0.45),
                     keys=("TARGETS", "BOARD_Z", "BOARD_Y", "RESET")),
}


def build_practice(map_id):
    c = PRACTICE[map_id]
    L = importlib.import_module(map_id)
    m = MapGen(c["root"])
    m.model = f"res://models/maps/{map_id}.glb"
    m.lightmap = f"res://maps/lightmaps/{map_id}.lmbake"
    m.script = f"res://maps/{map_id}.gd"
    m.layout = {k: getattr(L, k) for k in c["keys"]}
    m.ambient, m.fog_color, m.theme_color = c["ambient"], c["fog"], c["theme"]
    m.ambient_energy = 0.95
    m.fog_density = 0.001
    m.env_extra = GLOW
    m.player = L.SPAWNS[0][0]
    for iid, x, y, z in L.ITEMS:
        m.item(iid, x, y, z)
    for pos, look in L.SPAWNS:
        m.spawn(pos, look)
    for name, pos, land in getattr(L, "PADS", []):
        m.pad(name, pos, pad_apex(pos, land, getattr(L, "PAD_RISES", {}).get(name, PAD_RISE)))
    for name, gate, enter, exit_pos, heading in getattr(L, "TELEPORTS", []):
        m.teleporter(name, gate, enter, exit_pos, heading)
    for name, text, pos, face, height in c["signs"](L):
        m.sign(name, text, pos, face, height, color=(1.0, 0.93, 0.8))
    m.write(HERE.parent / "maps" / f"{map_id}.tscn")


def planet_surface(planet, sun):
    """Picture size and parameters of tools/planet_surface.gdshader (radians) or tools/storm_surface.gdshader."""
    r = math.radians
    if planet.get("storm_sky"):
        az, el = planet["at"]
        dist, d = 10.5, sky_dir(az, el + 18)      # The glow deep in the tilted eye shows below the middle of its rim.
        return dict(pixels=4096, storm_sky=True, surface=dict(star_dir=[-v for v in sun], eye_pos=[dist * v for v in d]))
    return dict(pixels=1024 if planet["size"] <= 70 else 2048, surface=dict(
        planet_radius=r(planet["size"] / 2), face=[r(a) for a in planet["face"]], roll=r(planet["roll"]),
        storm=planet["storm"], marks=planet.get("marks", 0), mark=[r(a) for a in planet.get("mark", (0, 0))],
        mark_fit=(r(planet.get("step", 13.5)), planet.get("mark_size", 1.0))))


def main():
    if "--list" in sys.argv:
        print(*MAPS, sep="\n")
        return
    if "--planets" in sys.argv:
        ids = [a for a in sys.argv[1:] if a != "--planets"] or [*MAPS]
        print(json.dumps({i: planet_surface(MAPS[i]["planet"], MAPS[i]["sun"]) for i in ids}, indent=1))
        return
    check_only = "--check" in sys.argv     # Practice levels have no layout check.
    failed = []
    for map_id in [a for a in sys.argv[1:] if a != "--check"] or ([*MAPS] if check_only else [*MAPS, *PRACTICE]):
        if map_id in PRACTICE:
            if not check_only:
                build_practice(map_id)
        elif not build(map_id, not check_only):
            failed.append(map_id)
    if failed:
        print(f"FAILED: layout check {' '.join(failed)}")
        sys.exit(1)
    if check_only:
        print("ALL PASS")


if __name__ == "__main__":
    main()
