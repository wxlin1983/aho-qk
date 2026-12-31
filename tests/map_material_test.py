"""Long structural parts must not carry plate seams, which look like tiles on a beam (docs/ART_STYLE.md).

Reads the exported models and the rules in tools/map_import.gd; no engine or Blender needed. Covers STEEL_MAPS.
"""
import json
import math
from array import array
from pathlib import Path
import re
import struct
import sys

ROOT = Path(__file__).resolve().parents[1]
RULES = (ROOT / "tools/map_import.gd").read_text(encoding="utf-8")
SEAMS = {"bulkhead", "deckplate", "wallplate", "panel", "plate"}
# Long and thin, yet a surface to walk on or the edge of a slab: seams belong there.
SURFACES = {"deck", "floor", "plat", "plat_side", "room_wall", "room_ceil"}


def rule(name):
    body = re.search(rf"const {name} := ([\[{{].*?[\]}}])\n", RULES, re.S).group(1)
    return json.loads(re.sub(r"\s+", " ", body))


def components(points, triangles):
    """Vertices of each connected piece; points at the same millimeter are one."""
    parent, ids = {}, [tuple(round(c, 3) for c in p) for p in points]

    def find(a):
        while parent.setdefault(a, a) != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a
    for i in range(0, len(triangles), 3):
        a = find(ids[triangles[i]])
        for j in (i + 1, i + 2):
            parent[find(ids[triangles[j]])] = a
    pieces = {}
    for p in set(ids):
        pieces.setdefault(find(p), []).append(p)
    return pieces.values()


def is_beam(piece):
    """At least 3 m long, up to 2.6 m thick from corner to corner and 3.5 times as long as thick, in any direction."""
    a = max(piece, key=lambda p: math.dist(p, piece[0]))
    b = max(piece, key=lambda p: math.dist(p, a))
    length = math.dist(a, b)
    if length < 3:
        return False
    d = [(q - p) / length for p, q in zip(a, b)]
    mid = [sum(c) / len(piece) for c in zip(*piece)]

    def off_axis(p):
        v = [x - m for x, m in zip(p, mid)]
        along = sum(x * y for x, y in zip(v, d))
        return math.sqrt(max(sum(x * x for x in v) - along * along, 0))
    thick = 2 * max(map(off_axis, piece))
    return 0.2 <= thick <= 2.6 and length >= 3.5 * thick


def seamed_beams(map_id):
    sets, groups = rule("PLATE_SETS"), rule("PLATE_GROUPS")
    girders, girder_materials = rule("GIRDER_GROUPS") + rule("BEAM_GROUPS"), rule("GIRDER_MATERIALS")
    data = (ROOT / f"models/maps/{map_id}.glb").read_bytes()
    size = struct.unpack_from("<I", data, 12)[0]
    doc, start = json.loads(data[20:20 + size]), 28 + size

    def read(index, code, width):
        acc = doc["accessors"][index]
        at = start + doc["bufferViews"][acc["bufferView"]].get("byteOffset", 0) + acc.get("byteOffset", 0)
        values = array(code)
        values.frombytes(data[at:at + acc["count"] * width * values.itemsize])
        return values
    found = {}
    for node in doc["nodes"]:
        if "mesh" not in node or "colonly" in node["name"]:
            continue
        for prim in doc["meshes"][node["mesh"]]["primitives"]:
            material = doc["materials"][prim["material"]]["name"]
            group = node["name"].removesuffix("_" + material)
            if material in SURFACES or material in girder_materials or group in girders:
                continue
            if groups.get(group, sets.get(material)) not in SEAMS:
                continue
            flat = read(prim["attributes"]["POSITION"], "f", 3)
            code = {5123: "H", 5125: "I"}[doc["accessors"][prim["indices"]]["componentType"]]
            points = list(zip(flat[::3], flat[1::3], flat[2::3]))
            count = sum(map(is_beam, components(points, read(prim["indices"], code, 1))))
            if count:
                found[f"{group}/{material}"] = count
    return found


failed = False
for map_id in rule("STEEL_MAPS"):
    bad = seamed_beams(map_id)
    failed |= bool(bad)
    print(f"{'FAIL' if bad else 'PASS'} {map_id}: long parts with plate seams: {bad or 'none'}")
if failed:
    print("Add the groups to GIRDER_GROUPS, or to PLATE_GROUPS as \"hull\", in tools/map_import.gd.")
    print("FAILURES")
    sys.exit(1)
print("ALL PASS")
