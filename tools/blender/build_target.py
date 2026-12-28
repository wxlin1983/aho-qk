"""Practice target for the weapon range: an armored steel dummy on a track foot, the size of a player (1.0 x 1.75 m).
    blender -b --factory-startup -P tools/blender/build_target.py      -> models/props/target.glb
The model faces +z in Godot (toward the shooter).
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import mapkit  # noqa: E402
import mapscene  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "models", "props", "target.glb")

mapkit.reset_scene()
k = mapkit.Kit("target")
k.mat("shell", "#8E3B2A", metallic=0.3, roughness=0.55)          # Painted plates: rust red, unlike any player color.
k.mat("frame", "#2F3337", metallic=0.5, roughness=0.5)
k.mat("mark", "#D8D2C0", roughness=0.8)
k.mat("eye", "#FFD9A0", emission=1.5)


def box(mat, x0, x1, y0, y1, z0, z1, bevel=0.03):
    k.vbox("Target", mat, x0, x1, y0, y1, z0, z1, bevel)


k.prism("Target", "frame", 0, 0, 0.0, 0.1, 0.36, sides=12, bevel=0.02)
k.prism("Target", "frame", 0, 0, 0.1, 0.8, 0.07, sides=8, bevel=0)
for s in (-1, 1):
    box("frame", *sorted((s * 0.08, s * 0.26)), 0.12, 0.78, -0.09, 0.09)             # Legs, thigh and shin plates.
    box("shell", *sorted((s * 0.06, s * 0.28)), 0.46, 0.76, -0.12, 0.14)
    box("shell", *sorted((s * 0.07, s * 0.27)), 0.14, 0.4, -0.11, 0.13)
    box("shell", *sorted((s * 0.33, s * 0.5)), 1.16, 1.42, -0.16, 0.16, 0.05)          # Shoulders, arms.
    box("frame", *sorted((s * 0.35, s * 0.47)), 0.78, 1.18, -0.08, 0.08)
box("frame", -0.26, 0.26, 0.76, 0.94, -0.13, 0.13)
box("shell", -0.33, 0.33, 0.92, 1.4, -0.17, 0.2, 0.07)
box("frame", -0.2, 0.2, 0.98, 1.34, -0.27, -0.15, 0.03)
box("frame", -0.09, 0.09, 1.38, 1.48, -0.08, 0.08)
box("shell", -0.15, 0.15, 1.45, 1.75, -0.16, 0.16, 0.05)
box("eye", -0.11, 0.11, 1.58, 1.64, 0.155, 0.17, 0)
for r in (0.05, 0.12):                                                               # Rings on the chest plate.
    n = 20
    import math
    for i in range(n):
        a = math.tau * i / n
        k.vbox_c("Target", "mark", (math.cos(a) * r, 1.17 + math.sin(a) * r, 0.203), (0.022, 0.022, 0.008), 0)
print("TARGET", k.finish())
os.makedirs(os.path.dirname(OUT), exist_ok=True)
mapscene.export_glb(k, os.path.abspath(OUT))
