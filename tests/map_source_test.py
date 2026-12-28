"""Check generated route clearances without importing Blender or exporting map assets."""
import ast
import importlib
import math
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools/layouts"))


class Geometry:
    def __init__(self):
        self.calls = []

    def __getattr__(self, name):
        def record(*args, **kwargs):
            self.calls.append((name, args, kwargs))
        return record


def record_builder(map_id, function):
    path = ROOT / f"tools/blender/maps/build_{map_id}.py"
    tree = ast.parse(path.read_text())
    tree.body = [node for node in tree.body if isinstance(node, ast.FunctionDef) and node.name in [function, "corridor_floor"]]
    layout = importlib.import_module(map_id)
    geometry = Geometry()

    class SceneHelpers:
        def __getattr__(self, name):
            if name == "_spans":
                return lambda *args: ([], [])

            def record(*args, **kwargs):
                geometry.calls.append(("scene_" + name, args[1:], kwargs))
            return record

    env = {"L": layout, "HX": getattr(layout, "HALF_X", 0), "HZ": getattr(layout, "HALF_Z", 0),
           "H": getattr(layout, "HALF", 0), "math": math, "mapscene": SceneHelpers()}
    exec(compile(tree, str(path), "exec"), env)
    env[function](geometry)
    return layout, geometry.calls


layout, calls = record_builder("hydro2", "stairs")
stringers = [args for name, args, _ in calls if name == "ramp" and args[0] == "Parapet"]
assert len(stringers) == 2 * len(layout.STAIRS)
for stair, pair in zip(layout.STAIRS, zip(stringers[::2], stringers[1::2])):
    x0, x1, z0, z1, _, _, direction = stair
    for args in pair:
        a, b, width = args[2:5]
        axis = 0 if direction in ("north", "south") else 2
        lo, hi = (x0, x1) if axis == 0 else (z0, z1)
        assert lo - 1e-6 <= a[axis] - width / 2 <= a[axis] + width / 2 <= hi + 1e-6, stair
        assert abs(a[axis] - b[axis]) < 1e-6
    inner_width = abs(pair[1][2][axis] - pair[0][2][axis]) - pair[0][4]
    assert inner_width >= 2.5, (stair, inner_width)
print("PASS hydro2: no stringer overhang beside stairs; at least 2.5 m remains between stringers")

layout, calls = record_builder("dock2", "ends")
aprons = [args for name, args, kw in calls if name == "block" and args[0] == "PlatBankApron" and kw.get("collide", True)]
stairs = [args for name, args, _ in calls if name == "stairs_c" and args[0] == "EndStair"]
assert len(aprons) == len(stairs) == 2
for apron, stair in zip(aprons, stairs):
    _, _, x0, x1, y0, y1, z0, z1 = apron
    _, _, start, heading, width, length, *_ = stair
    end_x = start[0] + math.cos(math.radians(heading)) * length
    assert x0 <= min(start[0], end_x) + 1e-6 and x1 >= max(start[0], end_x) - 1e-6
    assert z0 <= start[1] + width / 2 + 1e-6 and z1 >= layout.WALKWAY_Z[0] - 1e-6
    assert y0 < layout.G and y1 == layout.WALKWAY_Y
    assert 0 < y1 - layout.G <= 18 / 32, "Apron must remain a normal Q3 step"
print("PASS dock2: both stair flanks join the bank with a visible step-height apron")

layout, calls = record_builder("foundry2", "interiors")
rooms = {args[0]: (args, kw) for name, args, kw in calls if name == "scene_room"}
assert rooms["Casting"][1]["doors"]["w"] == [layout.CASTING_SIDE_DOOR]
alcoves = [(args, kw) for name, args, kw in calls if name == "scene_room" and args[0].startswith("Alcove") and "s" in kw.get("doors", {})]
assert len(alcoves) == 1
assert alcoves[0][1]["doors"]["s"] == [(-19.5, 3.0)]
for name, bounds in [("CastingBypassN", layout.CASTING_BYPASS_N), ("CastingBypassS", layout.CASTING_BYPASS_S)]:
    args, kw = rooms[name]
    # The south leg's shell stops inside the casting room's west wall, which closes that end.
    end = bounds[1] - (0.6 if name == "CastingBypassS" else 0.0)
    assert args[1:5] == (bounds[0], end, bounds[2], bounds[3]) and args[6] >= 3.5
    assert min(bounds[1] - bounds[0], bounds[3] - bounds[2]) >= 3.0
    assert any(method == "col_box" and a[0] == "FloorMaintTop" and
               (a[1], a[2], a[5], a[6]) == bounds for method, a, _ in calls), name
assert "e" not in rooms["CastingBypassS"][1]["walls"], "A second wall would overlap the casting-room doorway"
assert layout.CASTING_BYPASS_N[3] == layout.CASTING_BYPASS_S[2]
print("PASS foundry2: two walkable ends, continuous floor, 3 m width and aligned rear doorway")
assert layout.MOLTEN[0] < layout.RUNNER[0] < layout.RUNNER[1] < layout.MOLTEN[1]
assert layout.RUNNER[3] == layout.MOLTEN[2], "Iron runner must still feed the molten channel"
assert any(method == "col_box" and a[0] == "FloorCastingTop" and
           (a[1], a[2], a[5], a[6]) == (layout.CASTING[0], layout.MOLTEN[0], *layout.MOLTEN[2:])
           for method, a, _ in calls), "Dry apron must have matching floor collision"
print("PASS foundry2: shortened molten channel receives the runner and west apron has floor collision")
print("ALL PASS: source clearances only; exported models still require runtime validation")
