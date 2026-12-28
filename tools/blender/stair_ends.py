"""Write tests/stair_ends.json: both ends of every stair of every map, for tests/stair_test.gd.

    python3 tools/blender/stair_ends.py          (runs Blender once per map; rerun after changing any stair)

Each stair: name, foot and head as [x, y, z] at the middle of the edge, the outward heading [x, z] at both ends, the
width, and for a curved stair the center [x, z] it turns around.
"""
import json
import math
import os
import runpy
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
EDGE = 0.5              # MapKit.stair_runs samples the edge this far in from both sides.


def describe(name, ends):
    (p0, o0, y0), (p1, o1, y1) = ends
    mid = lambda pts: [sum(p[i] for p in pts) / len(pts) for i in (0, 1)]
    a, b = mid(p0), mid(p1)
    out = {"name": name, "foot": [a[0], y0, a[1]], "head": [b[0], y1, b[1]], "out": [list(o0), list(o1)],
           "width": max(math.dist(p, q) for p in p0 for q in p0) + 2 * EDGE}
    if o0[0] * o1[0] + o0[1] * o1[1] > -0.999:             # Curved: the center lies on both edges' lines.
        r0, r1 = (-o0[1], o0[0]), (-o1[1], o1[0])
        det = r0[0] * -r1[1] + r1[0] * r0[1]
        t = ((b[0] - a[0]) * -r1[1] + r1[0] * (b[1] - a[1])) / det
        out["center"] = [a[0] + r0[0] * t, a[1] + r0[1] * t]
    return out


def dump(map_id):
    """Inside Blender: build one map and print its stairs instead of checking them."""
    sys.path[:0] = [HERE, os.path.join(HERE, "maps"), os.path.join(ROOT, "tools", "layouts")]
    import mapscene

    def report(k, *_args, **_kwargs):
        print("STAIRS " + json.dumps([describe(name, ends) for name, ends in k.stair_runs]))
        return []
    mapscene.stair_exit_problems = report
    sys.argv = ["blender"]
    runpy.run_path(os.path.join(HERE, "maps", f"build_{map_id}.py"), run_name="__main__")


def main():
    sys.path.insert(0, os.path.join(ROOT, "tools"))
    from make_maps import MAPS, PRACTICE
    jobs = {m: subprocess.Popen(["blender", "-b", "--factory-startup", "-P", os.path.abspath(__file__), "--", m],
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace")
            for m in (*MAPS, *PRACTICE)}
    out = {}
    for m, job in jobs.items():
        text = job.communicate()[0]
        lines = [line for line in text.splitlines() if line.startswith("STAIRS ")]
        if len(lines) != 1:
            sys.exit(f"{m}: no stairs reported\n{text[-2000:]}")
        out[m] = [{k: [[round(c, 4) for c in w] if isinstance(w, list) else round(w, 4) for w in v] if isinstance(v, list)
                   else round(v, 4) if isinstance(v, float) else v for k, v in s.items()} for s in json.loads(lines[0][7:])]
    with open(os.path.join(ROOT, "tests", "stair_ends.json"), "w", encoding="utf-8", newline="\n") as f:
        f.write("{\n" + ",\n".join(f'"{m}": [\n' + ",\n".join("  " + json.dumps(s) for s in v) + "\n]" for m, v in out.items())
                + "\n}\n")
    print("WROTE tests/stair_ends.json:", ", ".join(f"{m} {len(v)}" for m, v in out.items()))


if __name__ == "__main__":
    dump(sys.argv[-1]) if "--" in sys.argv else main()
