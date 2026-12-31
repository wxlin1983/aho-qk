"""Powered armor: large shaped plates over one continuous undersuit; the variants for build_marines.py.

suit() builds everything below the neck from a Style; each variant adds its own helmet, shoulders and back.
Angles are degrees from the front toward the character's right, as in hardsurface.Kit.loft.
"""
import math
from dataclasses import dataclass

from mathutils import Matrix, Vector

import character_body as cb
import character_rig as rigs
import hardsurface as hs

BONES = {b[0]: (Vector(b[1]), Vector(b[2])) for b in rigs.BONES}


@dataclass
class Style:
    torso: float = 1.0
    arm: float = 1.0
    leg: float = 1.0
    thick: float = 0.012
    main: str = "plating"   # Neutral armor.
    second: str = "dark"
    skin: bool = True       # Undersuit; False for machines.
    chest: object = None    # Body parts; None uses the shared defaults, see __post_init__.
    core: object = None
    legs: object = None
    arms: object = None
    feet: object = None

    def __post_init__(self):
        self.chest = self.chest or chest_keel
        self.core = self.core or core_plates
        self.legs = self.legs or leg_plates
        self.arms = self.arms or arm_plates
        self.feet = self.feet or boots


def frame(bone):
    """Z runs down the bone, X right, Y forward."""
    head, tail = BONES[bone]
    z = (tail - head).normalized()
    x = Vector((1, 0, 0))
    x = (x - z * x.dot(z)).normalized()
    y = z.cross(x)
    if y.y < 0:
        y = -y
    return Matrix.Translation(head) @ Matrix((x, y, z)).transposed().to_4x4(), (tail - head).length


def limb(k, bone, rings, role, **kw):
    f, n = frame(bone)
    k.loft([(r[0] * n, *r[1:]) for r in rings], role, frame=f, bone=bone, **kw)


def plate(k, bone, rows, role, sx=1, **kw):
    """Plate on a limb; rows use fractions of the bone length. sx = -1 mirrors it to the left side."""
    f, n = frame(bone)
    return k.plate([_side((r[0] * n, *r[1:]), sx) for r in rows], role, frame=f, bone=bone, **kw)


def _side(r, sx):
    t, rx, ry, dx, dy, a0, a1 = r
    return r if sx > 0 else (t, rx, ry, -dx, dy, -a1, -a0)


def pair(k, rows, role, bone, **kw):
    """The same torso or head plate on both sides; returns both surfaces, right first."""
    return [k.plate([_side(r, sx) for r in rows], role, bone=bone, **kw) for sx in (1, -1)]


def mirror(k, grid, role, bone, **kw):
    """The same hand-placed plate on both sides; returns both surfaces, right first."""
    return [k.slab([[(x * sx, y, z) for x, y, z in r] for r in grid], role, bone=bone, **kw) for sx in (1, -1)]


def undersuit(k, st):
    b, l, a = st.torso, st.leg, st.arm
    v = hs.Kit()
    v.loft([(0.84, 0.06, 0.06), (0.875, 0.14, 0.1, 0, -0.006), (0.93, 0.165, 0.115, 0, -0.012), (0.985, 0.152, 0.106, 0, -0.008), (1.05, 0.13 * b, 0.096), (1.11, 0.126 * b, 0.094), (1.18, 0.148 * b, 0.105), (1.27, 0.182 * b, 0.12), (1.35, 0.195 * b, 0.112), (1.4, 0.16 * b, 0.095), (1.435, 0.085, 0.075), (1.47, 0.062, 0.066), (1.55, 0.058, 0.062)], "suit", p=2.3, seg=32)
    for s in "LR":
        limb(v, f"thigh.{s}", [(-0.1, 0.08, 0.09), (0.06, 0.096 * l, 0.108), (0.3, 0.092 * l, 0.102), (0.6, 0.075, 0.083), (0.9, 0.059, 0.065), (1.02, 0.057, 0.063)], "suit", seg=24)
        limb(v, f"shin.{s}", [(-0.06, 0.056, 0.062), (0.1, 0.055, 0.063, 0, -0.006), (0.3, 0.06, 0.072, 0, -0.012), (0.6, 0.05, 0.056, 0, -0.008), (1.0, 0.042, 0.046)], "suit", seg=24)
    cb.body(k, v, "suit", cb.torso_weights, 1900)
    for s in "LR":
        w = hs.Kit()
        limb(w, f"upper_arm.{s}", [(-0.16, 0.04, 0.045), (-0.08, 0.058, 0.064), (0.12, 0.064 * a, 0.07), (0.4, 0.058 * a, 0.064), (0.75, 0.049, 0.053), (1.02, 0.045, 0.049)], "suit", seg=24)
        limb(w, f"forearm.{s}", [(-0.06, 0.044, 0.048), (0.2, 0.05, 0.054), (0.5, 0.045, 0.048), (1.02, 0.034, 0.038)], "suit", seg=24)
        cb.body(k, w, "suit", cb.arm_weights(s), 360)


def hands(k, st, s):
    f, n = frame(f"hand.{s}")
    b = dict(bone=f"hand.{s}")
    inner = 1 if s == "L" else -1
    side = -90 * inner
    k.loft([(-0.014, 0.03, 0.037), (0.02, 0.032, 0.046), (0.07, 0.031, 0.049), (0.098, 0.022, 0.042)], "rubber", p=3, seg=12, frame=f, **b)
    k.plate([(-0.006, 0.034, 0.04, 0, 0, side - 46, side + 46), (0.04, 0.037, 0.048, 0, 0, side - 60, side + 60), (0.078, 0.033, 0.047, 0, 0, side - 50, side + 50)], st.main, p=3, nu=3, thick=0.007, chamfer=0.004, frame=f, **b)
    for i in range(4):
        y = -0.034 + i * 0.0225
        pts = [(-0.02 * inner, y, 0.08), (-0.006 * inner, y, 0.11), (0.022 * inner, y, 0.112), (0.039 * inner, y, 0.088), (0.032 * inner, y, 0.066)]
        k.tube([f @ Vector(q) for q in pts], 0.0118, "rubber", seg=6, **b)
        k.box((0.024, 0.0185, 0.017), f @ Vector((-0.017 * inner, y, 0.096)), st.second, bevel=0.004, **b)
    pts = [(0.008 * inner, 0.038, 0.02), (0.028 * inner, 0.053, 0.046), (0.039 * inner, 0.046, 0.072)]
    k.tube([f @ Vector(q) for q in pts], 0.0135, "rubber", seg=6, **b)


def boots(k, st, s, sx):
    """Blocky armored boot: wedge toe, painted instep, heel spur."""
    X = 0.12 * sx
    b = dict(bone=f"foot.{s}")
    fr = Matrix.Translation((X, 0, 0)) @ Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
    k.loft([(-0.105, 0.042, 0.018, 0, 0.022), (-0.07, 0.056, 0.022, 0, 0.022), (0.03, 0.054, 0.018, 0, 0.018), (0.13, 0.062, 0.019, 0, 0.019), (0.21, 0.044, 0.015, 0, 0.028)], "rubber", p=6, seg=12, frame=fr, **b)
    k.loft([(-0.095, 0.04, 0.05, 0, 0.078), (-0.05, 0.05, 0.066, 0, 0.094), (0.03, 0.049, 0.058, 0, 0.086), (0.1, 0.05, 0.03, 0, 0.056), (0.18, 0.04, 0.014, 0, 0.04)], st.second, p=3.4, seg=12, frame=fr, **b)
    at = lambda rows: [[(X + x, y, z) for x, y, z in r] for r in rows]
    c = (X, 0.05, 0.0)
    k.slab(at([[(-0.062, 0.085, 0.036), (-0.054, 0.085, 0.083), (0, 0.082, 0.112), (0.054, 0.085, 0.083), (0.062, 0.085, 0.036)],
                     [(-0.066, 0.14, 0.034), (-0.056, 0.145, 0.066), (0, 0.15, 0.084), (0.056, 0.145, 0.066), (0.066, 0.14, 0.034)],
                     [(-0.046, 0.202, 0.032), (-0.036, 0.208, 0.048), (0, 0.222, 0.054), (0.036, 0.208, 0.048), (0.046, 0.202, 0.032)]]), st.main, center=c, thick=0.008, **b)
    k.slab(at([[(-0.046, 0.078, 0.102), (0, 0.082, 0.13), (0.046, 0.078, 0.102)], [(-0.056, 0.03, 0.13), (0, 0.042, 0.162), (0.056, 0.03, 0.13)], [(-0.05, 0.008, 0.165), (0, 0.03, 0.198), (0.05, 0.008, 0.165)]]), st.main, center=(X, 0, 0.05), thick=0.01, **b)
    k.slab(at([[(-0.052, -0.05, 0.05), (-0.034, -0.1, 0.05), (0.034, -0.1, 0.05), (0.052, -0.05, 0.05)], [(-0.056, -0.045, 0.1), (-0.03, -0.098, 0.105), (0.03, -0.098, 0.105), (0.056, -0.045, 0.1)], [(-0.044, -0.05, 0.135), (-0.022, -0.082, 0.15), (0.022, -0.082, 0.15), (0.044, -0.05, 0.135)]]), st.main, center=(X, -0.02, 0.08), thick=0.009, **b)


def chest_keel(k, st):
    b, th, ch = st.torso, st.thick, dict(bone="chest")
    # Breastplate: flat planes that meet in a keel, with a lower edge that points down at the middle.
    grid = [[(0.014, 0.146, 1.168), (0.07 * b, 0.136, 1.196), (0.128 * b, 0.098, 1.222), (0.166 * b, 0.04, 1.236)],
            [(0.014, 0.176, 1.238), (0.082 * b, 0.163, 1.25), (0.154 * b, 0.118, 1.262), (0.198 * b, 0.045, 1.27)],
            [(0.014, 0.172, 1.33), (0.09 * b, 0.158, 1.335), (0.162 * b, 0.112, 1.34), (0.196 * b, 0.048, 1.335)],
            [(0.03, 0.122, 1.405), (0.09 * b, 0.108, 1.418), (0.142 * b, 0.075, 1.418), (0.165 * b, 0.035, 1.405)]]
    for f in mirror(k, grid, "team", "chest", thick=th):
        k.trace(f, [(0.0, 0.3), (0.5, 0.36), (0.72, 0.6), (0.72, 1.0)], 0.004, "bore", **ch)
        k.trace(f, [(0.08, 0.19), (0.4, 0.21), (0.66, 0.29)], 0.0075, "glow", lift=0.003, **ch)
        for i in range(3):
            k.trace(f, [(0.2 + 0.05 * i, 0.82 - 0.075 * i), (0.52, 0.82 - 0.075 * i)], 0.0065, "bore", **ch)
    k.box((0.022, 0.03, 0.17), (0, 0.163, 1.275), st.second, bevel=0.005, taper=(1.6, 0.8), rot=(3, 0, 0), **ch)
    # Side ribs and back.
    for f in pair(k, [(1.17, 0.155 * b, 0.11, 0, 0.0, 74, 112), (1.26, 0.186 * b, 0.128, 0, 0.0, 78, 116), (1.33, 0.19 * b, 0.128, 0, 0.0, 82, 116)], st.second, "chest", p=2.6, nu=2, thick=th * 0.7):
        for v in (0.25, 0.5, 0.75):
            k.trace(f, [(0.1, v), (0.9, v)], 0.004, "bore", **ch)
    grid = [[(0.03, -0.112, 1.185), (0.09 * b, -0.108, 1.2), (0.145 * b, -0.072, 1.225)],
            [(0.03, -0.142, 1.28), (0.12 * b, -0.132, 1.29), (0.188 * b, -0.08, 1.3)],
            [(0.03, -0.128, 1.385), (0.12 * b, -0.12, 1.39), (0.178 * b, -0.07, 1.38)],
            [(0.03, -0.09, 1.432), (0.1 * b, -0.082, 1.432), (0.15 * b, -0.05, 1.415)]]
    mirror(k, grid, "team", "chest", thick=th)
    # Trapezius plates close the gap between neck and shoulders.
    mirror(k, [[(0.066, 0.07, 1.418), (0.12 * b, 0.066, 1.415), (0.172 * b, 0.04, 1.405)], [(0.07, 0.0, 1.462), (0.125 * b, 0.0, 1.448), (0.18 * b, 0.0, 1.428)], [(0.066, -0.075, 1.428), (0.12 * b, -0.072, 1.42), (0.172 * b, -0.045, 1.41)]], st.main, "chest", center=(0.06, 0, 1.3), thick=0.009)


def core_plates(k, st):
    b, sp, hp = st.torso, dict(bone="spine"), dict(bone="hips")
    # Abdomen: narrow dark segments below the wide chest.
    for i, z in enumerate((1.035, 1.082, 1.129)):
        w, d = 0.05 + 0.006 * i, 0.108 + 0.004 * i
        k.slab([[(-w * 1.5, d * 0.78, z + 0.008), (-w * 0.6, d, z), (w * 0.6, d, z), (w * 1.5, d * 0.78, z + 0.008)], [(-w * 1.6, d * 0.8, z + 0.044), (-w * 0.7, d + 0.006, z + 0.038), (w * 0.7, d + 0.006, z + 0.038), (w * 1.6, d * 0.8, z + 0.044)]], st.second, thick=0.01, chamfer=0.005, **sp)
        pair(k, [(z + 0.006, 0.134 * b, 0.1, 0, 0, 62, 118), (z + 0.04, 0.138 * b, 0.102, 0, 0, 66, 122)], st.main, "spine", p=2.6, nu=2, thick=0.008, chamfer=0.004)
        k.box((0.05, 0.036, 0.034), (0, -0.108 - 0.004 * i, z + 0.02), st.second, bevel=0.009, **sp)
    # Lower back: two overlapping plates beside the spine.
    pair(k, [(1.03, 0.142 * b, 0.106, 0, 0, 128, 166), (1.1, 0.136 * b, 0.104, 0, 0, 126, 166), (1.17, 0.152 * b, 0.112, 0, 0, 132, 166)], st.main, "spine", p=2.6, nu=2, thick=0.01)
    # Hydraulic struts from the hips to the ribs carry the weight of the chest.
    for sx in (1, -1):
        low, high = Vector((sx * 0.128, -0.07, 1.02)), Vector((sx * 0.138 * b, -0.075, 1.2))
        k.tube([low, low.lerp(high, 0.55)], 0.0135, st.second, seg=8, **sp)
        k.tube([low.lerp(high, 0.5), high], 0.0075, "steel", seg=6, **sp)
        k.box((0.04, 0.04, 0.075), (sx * 0.168, 0.028, 0.985), st.second, rot=(0, 0, sx * -14), bevel=0.008, **hp)
    # Belt, front guard, rear plate.
    k.loft([(0.972, 0.16, 0.118, 0, -0.008), (0.984, 0.17, 0.127, 0, -0.008), (1.014, 0.158, 0.118, 0, -0.005), (1.024, 0.148, 0.108, 0, -0.005)], st.second, p=3, seg=16, caps=False, **hp)
    k.slab([[(-0.03, 0.118, 0.975), (0.03, 0.118, 0.975)], [(-0.042, 0.122, 0.998), (0.042, 0.122, 0.998)], [(-0.03, 0.116, 1.024), (0.03, 0.116, 1.024)]], st.main, thick=0.014, **hp)
    k.slab([[(-0.02, 0.085, 0.815), (0, 0.092, 0.81), (0.02, 0.085, 0.815)], [(-0.046, 0.108, 0.88), (0, 0.122, 0.88), (0.046, 0.108, 0.88)], [(-0.074, 0.1, 0.968), (0, 0.12, 0.965), (0.074, 0.1, 0.968)]], st.main, thick=0.011, **hp)
    k.slab([[(-0.05, -0.105, 0.86), (0.05, -0.105, 0.86)], [(-0.085, -0.13, 0.92), (0.085, -0.13, 0.92)], [(-0.09, -0.125, 0.972), (0.09, -0.125, 0.972)]], st.second, thick=0.011, **hp)


def leg_plates(k, st, s, sx):
    l, th, tg, sh = st.leg, st.thick, f"thigh.{s}", f"shin.{s}"
    # Hip plate: a long six-sided shield.
    f = plate(k, tg, [(-0.14, 0.098, 0.1, 0.006, 0, 62, 122), (0.02, 0.114 * l, 0.12, 0.008, 0, 42, 140), (0.2, 0.116 * l, 0.12, 0.006, 0, 48, 132), (0.36, 0.108 * l, 0.11, 0.002, 0, 74, 104)], "team", sx, p=2.8, nu=4, thick=th)
    k.trace(f, [(0.18, 0.2), (0.24, 0.62), (0.76, 0.62), (0.82, 0.2)], 0.004, "bore", bone=tg)
    k.trace(f, [(0.5, 0.18), (0.5, 0.5)], 0.0085, "glow", bone=tg)
    # Thigh: front shell with a raised center panel, dark rear shell.
    f = plate(k, tg, [(0.12, 0.099 * l, 0.111, 0, 0, -62, 40), (0.3, 0.1 * l, 0.113, 0, 0, -72, 62), (0.62, 0.086 * l, 0.097, 0, 0.002, -70, 84), (0.82, 0.072 * l, 0.081, 0, 0.004, -40, 48)], st.main, sx, p=2.8, nu=4, thick=th * 0.85)
    k.trace(f, [(0.25, 0.0), (0.25, 0.7), (0.4, 0.86), (0.62, 0.86), (0.75, 0.7), (0.75, 0.25)], 0.004, "bore", bone=tg)
    plate(k, tg, [(0.3, 0.098 * l, 0.108, 0, 0, 108, 230), (0.74, 0.078 * l, 0.087, 0, 0, 114, 232)], st.second, sx, p=2.8, nu=4, thick=0.008)
    # Seat plate, tucked under the rear belt plate.
    plate(k, tg, [(-0.06, 0.098 * l, 0.112, 0, -0.004, 140, 206), (0.08, 0.104 * l, 0.12, 0, -0.004, 134, 218), (0.24, 0.1 * l, 0.114, 0, -0.002, 146, 208)], st.main, sx, p=2.6, nu=3, thick=0.01)
    # Knee wedge.
    plate(k, sh, [(-0.18, 0.045, 0.064, 0, 0.008, -36, 36), (-0.08, 0.066, 0.092, 0, 0.01, -62, 62), (0.05, 0.066, 0.094, 0, 0.008, -62, 62), (0.15, 0.044, 0.084, 0, 0.002, -30, 30)], st.main, sx, p=2.0, nu=4, thick=th)
    # Greave: two side shells, a painted keel in front, calf housing with a vent.
    for lo, hi in ((24, 100), (-100, -24)):
        plate(k, sh, [(0.1, 0.07 * l, 0.08, 0, 0, lo * 0.9 + 8 * (lo > 0), hi * 0.9 - 6 * (lo < 0)), (0.26, 0.085 * l, 0.094, 0, -0.008, lo, hi), (0.5, 0.079 * l, 0.086, 0, -0.008, lo, hi), (0.86, 0.06, 0.066, 0, -0.004, lo * 1.0, hi * 0.95)], st.main, sx, p=2.7, nu=3, thick=th)
    f = plate(k, sh, [(0.15, 0.055, 0.094, 0, 0, -20, 20), (0.27, 0.08 * l, 0.108, 0, -0.006, -30, 30), (0.52, 0.075 * l, 0.096, 0, -0.006, -28, 28), (0.9, 0.048, 0.072, 0, -0.002, -22, 22)], "team", sx, p=1.9, nu=2, thick=th)
    k.trace(f, [(0.1, 0.52), (0.5, 0.6), (0.9, 0.52)], 0.004, "bore", bone=sh)
    f = plate(k, sh, [(0.1, 0.07 * l, 0.085, 0, -0.012, 122, 238), (0.28, 0.085 * l, 0.108, 0, -0.018, 112, 248), (0.52, 0.076 * l, 0.092, 0, -0.012, 116, 244), (0.8, 0.058, 0.066, 0, -0.006, 128, 232)], st.second, sx, p=2.8, nu=4, thick=th)
    for v in (0.36, 0.44, 0.52):
        k.trace(f, [(0.34, v), (0.66, v)], 0.006, "bore", bone=sh)
    limb(k, sh, [(0.82, 0.056, 0.062), (0.92, 0.06, 0.066), (1.02, 0.058, 0.065)], st.second, p=2.6, seg=14, caps=False)


def arm_plates(k, st, s, sx):
    a, th, ua, fa = st.arm, st.thick, f"upper_arm.{s}", f"forearm.{s}"
    # Biceps plate, elbow, then a boxy forearm housing larger than the arm inside it.
    plate(k, ua, [(0.4, 0.068 * a, 0.075, 0, 0, 34, 146), (0.64, 0.063 * a, 0.069, 0, 0, 34, 146), (0.84, 0.055, 0.06, 0, 0, 62, 118)], st.main, sx, p=2.8, nu=4, thick=th * 0.7)
    plate(k, fa, [(-0.16, 0.036, 0.046, 0, 0, 140, 220), (-0.05, 0.05, 0.062, 0, 0, 118, 242), (0.08, 0.05, 0.06, 0, 0, 130, 230)], st.main, sx, p=2.4, nu=3, thick=0.01)
    limb(k, fa, [(0.1, 0.054 * a, 0.059), (0.22, 0.066 * a, 0.071), (0.5, 0.062 * a, 0.067), (0.8, 0.052 * a, 0.056), (0.97, 0.049, 0.053)], st.second, p=3.4, seg=16)
    f = plate(k, fa, [(0.0, 0.056 * a, 0.066, 0, 0, 62, 122), (0.18, 0.072 * a, 0.078, 0, 0, 16, 166), (0.56, 0.067 * a, 0.072, 0, 0, 22, 158), (0.92, 0.053 * a, 0.057, 0, 0, 50, 130)], st.main, sx, p=3.2, nu=4, thick=th)
    k.trace(f, [(0.2, 0.33), (0.2, 0.72), (0.8, 0.72), (0.8, 0.33)], 0.004, "bore", bone=fa)
    f = plate(k, fa, [(0.2, 0.082 * a, 0.09, 0, 0, 72, 108), (0.32, 0.082 * a, 0.09, 0, 0, 58, 122), (0.6, 0.075 * a, 0.081, 0, 0, 62, 118), (0.72, 0.071 * a, 0.077, 0, 0, 78, 102)], "team", sx, p=3.2, nu=2, thick=th * 0.7)
    k.trace(f, [(0.5, 0.2), (0.5, 0.75)], 0.007, "glow", bone=fa)


def rod(k, bone, a, b, r, role, seg=8):
    """Straight strut in the frame of a limb; a and b are (x, y, fraction of the length)."""
    f, n = frame(bone)
    k.tube([f @ Vector((q[0], q[1], q[2] * n)) for q in (a, b)], r, role, seg=seg, bone=bone)


def bend(a, b, c, steps=7):
    """Points of a hose from a to c, pulled toward b."""
    a, b, c = Vector(a), Vector(b), Vector(c)
    return [a.lerp(b, i / steps).lerp(b.lerp(c, i / steps), i / steps) for i in range(steps + 1)]


def back_plates(k, st):
    """Shoulder blades and trapezius, for chests that only differ in front."""
    b, th = st.torso, st.thick
    mirror(k, [[(0.03, -0.112, 1.185), (0.09 * b, -0.108, 1.2), (0.145 * b, -0.072, 1.225)],
               [(0.03, -0.142, 1.28), (0.12 * b, -0.132, 1.29), (0.188 * b, -0.08, 1.3)],
               [(0.03, -0.128, 1.385), (0.12 * b, -0.12, 1.39), (0.178 * b, -0.07, 1.38)],
               [(0.03, -0.09, 1.432), (0.1 * b, -0.082, 1.432), (0.15 * b, -0.05, 1.415)]], "team", "chest", thick=th)
    mirror(k, [[(0.066, 0.07, 1.418), (0.12 * b, 0.066, 1.415), (0.172 * b, 0.04, 1.405)],
               [(0.07, 0.0, 1.462), (0.125 * b, 0.0, 1.448), (0.18 * b, 0.0, 1.428)],
               [(0.066, -0.075, 1.428), (0.12 * b, -0.072, 1.42), (0.172 * b, -0.045, 1.41)]], st.main, "chest", center=(0.06, 0, 1.3), thick=0.009)


def chest_block(k, st):
    """Heavy: one wide slab around a round reactor, over a ribbed bib."""
    b, th, ch = st.torso, st.thick, dict(bone="chest")
    grid = [[(0.004, 0.155, 1.2), (0.09 * b, 0.15, 1.205), (0.16 * b, 0.11, 1.21), (0.185 * b, 0.045, 1.215)],
            [(0.004, 0.195, 1.27), (0.1 * b, 0.188, 1.275), (0.178 * b, 0.135, 1.28), (0.206 * b, 0.045, 1.28)],
            [(0.004, 0.195, 1.36), (0.1 * b, 0.185, 1.365), (0.174 * b, 0.13, 1.37), (0.202 * b, 0.045, 1.365)],
            [(0.004, 0.145, 1.425), (0.09 * b, 0.135, 1.43), (0.15 * b, 0.095, 1.43), (0.172 * b, 0.04, 1.415)]]
    for f in mirror(k, grid, "team", "chest", thick=th):
        k.trace(f, [(0.36, 0.02), (0.36, 0.3), (0.62, 0.42), (0.62, 0.98)], 0.005, "bore", **ch)
    k.lathe([(0.0, 0.066), (0.02, 0.066), (0.028, 0.058), (0.028, 0.044), (0.014, 0.042)], (0, 0.2, 1.315), st.second, axis="y", seg=10, **ch)
    k.cyl(0.042, 0.012, (0, 0.214, 1.315), "glow", axis="y", seg=10, **ch)
    f = k.plate([(1.09, 0.13 * b, 0.112, 0, 0, -52, 52), (1.15, 0.14 * b, 0.13, 0, 0, -58, 58), (1.205, 0.155 * b, 0.146, 0, 0, -56, 56)], st.main, p=2.8, nu=4, thick=0.013, **ch)
    for v in (0.25, 0.5, 0.75):
        k.trace(f, [(0.27, v), (0.73, v)], 0.007, "bore", **ch)
    back_plates(k, st)


def chest_light(k, st):
    """Scout: a short tapered plate; the ribs stay free."""
    ch = dict(bone="chest")
    grid = [[(0.008, 0.132, 1.165), (0.026, 0.13, 1.178), (0.048, 0.122, 1.2)],
            [(0.01, 0.16, 1.262), (0.082, 0.142, 1.275), (0.15, 0.096, 1.295)],
            [(0.01, 0.154, 1.352), (0.088, 0.134, 1.358), (0.168, 0.078, 1.362)],
            [(0.034, 0.108, 1.412), (0.09, 0.098, 1.42), (0.142, 0.068, 1.414)]]
    for f in mirror(k, grid, "team", "chest", thick=st.thick):
        k.trace(f, [(0.16, 0.12), (0.5, 0.36), (0.9, 0.44)], 0.007, "glow", lift=0.003, **ch)
        k.trace(f, [(0.12, 0.62), (0.55, 0.66), (0.72, 0.96)], 0.004, "bore", **ch)
    for i in range(3):
        z = 1.18 + i * 0.045
        pair(k, [(z, (0.146 + 0.012 * i) * st.torso, 0.104 + 0.005 * i, 0, 0, 58 + 6 * i, 116), (z + 0.03, (0.154 + 0.012 * i) * st.torso, 0.108 + 0.005 * i, 0, 0, 64 + 6 * i, 118)], st.second, "chest", p=2.4, nu=2, thick=0.007, chamfer=0.003)
    back_plates(k, st)


def chest_barrel(k, st):
    """Engineer: rounded pressure shell with a harness and a gauge."""
    b, ch = st.torso, dict(bone="chest")
    f = k.plate([(1.15, 0.14 * b, 0.118, 0, 0.004, -76, 76), (1.23, 0.178 * b, 0.155, 0, 0.004, -80, 80), (1.33, 0.186 * b, 0.158, 0, 0.002, -80, 80), (1.42, 0.14 * b, 0.112, 0, 0, -72, 72)], "team", p=2.2, nu=12, smooth=6, thick=0.013, **ch)
    for sx in (1, -1):
        k.trace(f, [(0.5 + 0.2 * sx, 0.0), (0.5 + 0.17 * sx, 0.5), (0.5 + 0.21 * sx, 1.0)], 0.034, st.second, lift=0.005, **ch)
        k.box((0.044, 0.014, 0.03), (sx * 0.083, 0.165, 1.27), "steel", bevel=0.004, rot=(0, 0, sx * -24), **ch)
    k.lathe([(0.0, 0.043), (0.016, 0.043), (0.022, 0.037), (0.016, 0.034)], (0.0, 0.165, 1.3), "steel", axis="y", seg=16, **ch)
    k.cyl(0.034, 0.006, (0, 0.177, 1.3), "bore", axis="y", seg=16, **ch)
    k.box((0.007, 0.006, 0.03), (0.007, 0.182, 1.307), "glow", rot=(0, 32, 0), bevel=0, **ch)
    back_plates(k, st)


def chest_harness(k, st):
    """Pilot: soft suit, straps over the shoulders, a chest pack with two oxygen hoses."""
    b, ch = st.torso, dict(bone="chest")
    for sx in (1, -1):
        k.slab([[(sx * 0.05, 0.106, 1.15), (sx * 0.11, 0.09, 1.16)], [(sx * 0.052, 0.137, 1.27), (sx * 0.122, 0.116, 1.28)], [(sx * 0.062, 0.112, 1.375), (sx * 0.128, 0.096, 1.38)], [(sx * 0.074, 0.06, 1.44), (sx * 0.136, 0.054, 1.43)], [(sx * 0.076, -0.02, 1.458), (sx * 0.138, -0.02, 1.442)], [(sx * 0.066, -0.09, 1.42), (sx * 0.128, -0.082, 1.412)], [(sx * 0.055, -0.128, 1.3), (sx * 0.12, -0.12, 1.3)], [(sx * 0.05, -0.108, 1.16), (sx * 0.105, -0.095, 1.17)]], "team", center=(sx * 0.08, 0, 1.28), thick=0.014, **ch)
        k.plate([_side(r, sx) for r in [(1.17, 0.15 * b, 0.108, 0, 0, 66, 128), (1.28, 0.186 * b, 0.124, 0, 0, 70, 122), (1.35, 0.196 * b, 0.12, 0, 0, 78, 112)]], st.main, p=2.4, nu=3, thick=0.01, **ch)
        k.tube(bend((sx * 0.03, 0.17, 1.285), (sx * 0.07, 0.27, 1.38), (sx * 0.035, 0.12, 1.482)), 0.0135, "rubber", seg=8, **ch)
        k.plate([_side(r, sx) for r in [(1.2, 0.17 * b, 0.13, 0, 0, 44, 64), (1.29, 0.192 * b, 0.142, 0, 0, 42, 68), (1.37, 0.19 * b, 0.13, 0, 0, 44, 74)]], "team", p=2.3, nu=2, thick=0.012, **ch)
    f = k.plate([(1.29, 0.16, 0.132, 0, 0, -20, 20), (1.36, 0.16, 0.128, 0, 0, -26, 26), (1.415, 0.13, 0.105, 0, 0, -30, 30)], st.main, p=2.2, nu=4, thick=0.013, **ch)
    k.trace(f, [(0.5, 0.0), (0.5, 1.0)], 0.005, "bore", **ch)
    k.box((0.13, 0.066, 0.12), (0, 0.15, 1.235), st.main, bevel=0.014, **ch)
    k.box((0.098, 0.012, 0.05), (0, 0.186, 1.258), "team", bevel=0.004, **ch)
    for i, role in enumerate(("glow", "bore", "bore")):
        k.box((0.02, 0.012, 0.014), (-0.03 + 0.03 * i, 0.185, 1.202), role, bevel=0.002, **ch)


def core_frame(k, st):
    """Robot: a bare spine column between chest and pelvis."""
    sp, hp = dict(bone="spine"), dict(bone="hips")
    k.loft([(0.93, 0.05, 0.05), (1.2, 0.05, 0.05)], "gun", seg=10, **sp)
    for i in range(5):
        k.loft([(1.012 + i * 0.036, 0.066, 0.064), (1.034 + i * 0.036, 0.066, 0.064)], st.second, p=2.6, seg=10, **sp)
    for sx in (1, -1):
        for y in (0.055, -0.055):
            low, high = Vector((sx * 0.088, y, 1.0)), Vector((sx * 0.115, y, 1.2))
            k.tube([low, low.lerp(high, 0.6)], 0.016, st.main, seg=8, **sp)
            k.tube([low.lerp(high, 0.5), high], 0.009, "steel", seg=6, **sp)
    k.loft([(0.9, 0.09, 0.07), (0.935, 0.13, 0.095), (0.985, 0.13, 0.095), (1.005, 0.1, 0.075)], st.main, p=4, seg=12, **hp)
    k.box((0.09, 0.06, 0.1), (0, 0.0, 0.885), st.second, bevel=0.012, taper=(0.7, 0.8), **hp)
    k.slab([[(-0.022, 0.09, 0.86), (0.022, 0.09, 0.86)], [(-0.05, 0.103, 0.92), (0.05, 0.103, 0.92)], [(-0.05, 0.1, 0.985), (0.05, 0.1, 0.985)]], "team", thick=0.012, **hp)
    for sx in (1, -1):
        k.cyl(0.046, 0.075, (sx * 0.135, 0, 0.93), "gun", axis="x", seg=12, bevel=0.006, **hp)


def leg_light(k, st, s, sx):
    """Scout: outer thigh strip, slim greave, calf thruster."""
    tg, sh, th = f"thigh.{s}", f"shin.{s}", st.thick
    f = plate(k, tg, [(-0.08, 0.095, 0.1, 0.006, 0, 62, 122), (0.1, 0.104, 0.112, 0.006, 0, 50, 128), (0.45, 0.092, 0.1, 0.002, 0, 58, 122), (0.74, 0.074, 0.082, 0, 0, 76, 104)], "team", sx, p=2.6, nu=4, thick=th)
    k.trace(f, [(0.5, 0.18), (0.5, 0.78)], 0.007, "glow", lift=0.003, bone=tg)
    plate(k, tg, [(0.4, 0.09, 0.1, 0, 0, -44, 30), (0.66, 0.08, 0.09, 0, 0.002, -52, 44), (0.86, 0.067, 0.075, 0, 0.004, -30, 30)], st.main, sx, p=2.6, nu=4, thick=th * 0.8)
    plate(k, sh, [(-0.2, 0.034, 0.058, 0, 0.01, -26, 26), (-0.08, 0.058, 0.084, 0, 0.012, -56, 56), (0.1, 0.05, 0.082, 0, 0.004, -34, 34)], "team", sx, p=1.9, nu=4, thick=th)
    f = plate(k, sh, [(0.14, 0.064, 0.084, 0, 0, -84, 84), (0.34, 0.07, 0.092, 0, -0.006, -94, 94), (0.64, 0.058, 0.074, 0, -0.006, -88, 88), (0.94, 0.05, 0.062, 0, -0.002, -62, 62)], st.main, sx, p=2.0, nu=6, thick=th)
    k.trace(f, [(0.28, 0.1), (0.36, 0.5), (0.3, 0.9)], 0.004, "bore", bone=sh)
    k.trace(f, [(0.72, 0.1), (0.64, 0.5), (0.7, 0.9)], 0.004, "bore", bone=sh)
    f, n = frame(sh)
    x, y, _ = f @ Vector((0, -0.095, 0))
    z = (f @ Vector((0, 0, 0.36 * n))).z
    k.lathe([(-0.1, 0.034), (-0.08, 0.038), (0.03, 0.046), (0.08, 0.038), (0.115, 0.016)], (x, y, z), st.second, axis="z", seg=8, bone=sh)
    k.cyl(0.026, 0.012, (x, y, z - 0.1), "glow", axis="z", seg=8, bone=sh)


def leg_soft(k, st, s, sx):
    """Pilot: thigh pocket, knee pad, tall boot with straps."""
    tg, sh = f"thigh.{s}", f"shin.{s}"
    plate(k, tg, [(-0.1, 0.096, 0.1, 0.004, 0, 58, 124), (0.1, 0.104, 0.112, 0.006, 0, 52, 128), (0.26, 0.1, 0.108, 0.004, 0, 64, 116)], "team", sx, p=2.6, nu=4, thick=st.thick)
    f = plate(k, tg, [(0.36, 0.1, 0.108, 0.006, 0, 52, 128), (0.66, 0.088, 0.096, 0.004, 0, 50, 130)], st.main, sx, p=3.4, nu=3, thick=0.022)
    k.trace(f, [(0.02, 0.32), (0.98, 0.32)], 0.005, "bore", bone=tg)
    for t in (0.42, 0.6):
        limb(k, tg, [(t, 0.094 - 0.03 * (t - 0.42), 0.103 - 0.03 * (t - 0.42)), (t + 0.05, 0.092 - 0.03 * (t - 0.42), 0.101 - 0.03 * (t - 0.42))], "rubber", p=2.1, seg=16, caps=False)
    plate(k, sh, [(-0.16, 0.05, 0.066, 0, 0.006, -40, 40), (-0.04, 0.066, 0.086, 0, 0.008, -62, 62), (0.14, 0.058, 0.08, 0, 0.002, -44, 44)], st.main, sx, p=2.4, nu=4, thick=0.014)
    limb(k, sh, [(0.3, 0.066, 0.08, 0, -0.01), (0.33, 0.074, 0.088, 0, -0.01), (0.6, 0.064, 0.074, 0, -0.008), (1.0, 0.056, 0.062)], st.second, p=2.4, seg=14)
    f = plate(k, sh, [(0.24, 0.066, 0.09, 0, -0.004, -36, 36), (0.36, 0.076, 0.096, 0, -0.006, -52, 52), (0.64, 0.066, 0.08, 0, -0.006, -46, 46), (0.92, 0.056, 0.068, 0, -0.002, -36, 36)], "team", sx, p=2.2, nu=4, thick=0.011)
    for v in (0.4, 0.62):
        k.trace(f, [(0.02, v), (0.98, v)], 0.017, st.second, lift=0.004, bone=sh)


def leg_frame(k, st, s, sx):
    """Robot: bones, pistons and round joints, with shells on the outside only."""
    tg, sh = f"thigh.{s}", f"shin.{s}"
    limb(k, tg, [(0.0, 0.04, 0.045), (0.15, 0.036, 0.04), (0.8, 0.028, 0.032), (1.0, 0.03, 0.034)], "gun", p=3, seg=10)
    limb(k, sh, [(0.0, 0.028, 0.034), (0.2, 0.03, 0.036), (0.8, 0.022, 0.026), (1.05, 0.03, 0.034)], "gun", p=3, seg=10)
    knee = frame(sh)[0].translation
    k.cyl(0.043, 0.088, knee, st.second, axis="x", seg=14, bevel=0.006, bone=sh)
    k.cyl(0.026, 0.1, knee, "steel", axis="x", seg=10, bevel=0.003, bone=sh)
    for x in (0.03, -0.03):
        rod(k, tg, (x, -0.05, 0.18), (x, -0.052, 0.62), 0.016, st.second)
        rod(k, tg, (x, -0.05, 0.55), (x, -0.036, 0.93), 0.008, "steel", 6)
        rod(k, sh, (x, -0.055, 0.14), (x, -0.05, 0.5), 0.014, st.second)
        rod(k, sh, (x, -0.05, 0.45), (x, -0.03, 0.95), 0.007, "steel", 6)
    f = plate(k, tg, [(0.06, 0.07, 0.074, 0, 0, -52, 126), (0.22, 0.082, 0.088, 0, 0, -58, 128), (0.62, 0.066, 0.072, 0, 0, -54, 122), (0.8, 0.054, 0.06, 0, 0, -20, 80)], "team", sx, p=3.0, nu=5, thick=st.thick)
    k.trace(f, [(0.5, 0.1), (0.5, 0.7)], 0.005, "bore", bone=tg)
    f = plate(k, sh, [(0.12, 0.05, 0.062, 0, 0, -70, 70), (0.28, 0.068, 0.08, 0, 0, -84, 84), (0.6, 0.056, 0.066, 0, 0, -80, 80), (0.92, 0.046, 0.054, 0, 0, -56, 56)], st.main, sx, p=2.6, nu=4, thick=st.thick)
    k.trace(f, [(0.5, 0.18), (0.5, 0.6)], 0.008, "glow", lift=0.003, bone=sh)


def arm_light(k, st, s, sx):
    """Scout and pilot: free upper arm, one long bracer."""
    fa, ua = f"forearm.{s}", f"upper_arm.{s}"
    plate(k, ua, [(0.5, 0.06, 0.066, 0, 0, 44, 136), (0.78, 0.054, 0.06, 0, 0, 52, 128)], st.main, sx, p=2.6, nu=3, thick=0.008)
    plate(k, fa, [(-0.12, 0.04, 0.05, 0, 0, 136, 224), (0.04, 0.05, 0.062, 0, 0, 126, 234)], st.main, sx, p=2.4, nu=3, thick=0.01)
    limb(k, fa, [(0.2, 0.054, 0.059), (0.3, 0.058, 0.063), (0.8, 0.047, 0.051), (0.98, 0.046, 0.05)], st.second, p=2.8, seg=14)
    f = plate(k, fa, [(0.02, 0.05, 0.06, 0, 0, 78, 106), (0.2, 0.064, 0.072, 0, 0, 34, 148), (0.6, 0.057, 0.063, 0, 0, 36, 146), (0.95, 0.049, 0.054, 0, 0, 58, 122)], "team", sx, p=2.6, nu=4, thick=st.thick)
    k.trace(f, [(0.5, 0.24), (0.5, 0.72)], 0.007, "glow", lift=0.003, bone=fa)


def arm_frame(k, st, s, sx):
    ua, fa = f"upper_arm.{s}", f"forearm.{s}"
    limb(k, ua, [(-0.1, 0.036, 0.04), (0.2, 0.032, 0.036), (1.0, 0.024, 0.028)], "gun", p=3, seg=10)
    limb(k, fa, [(0.0, 0.026, 0.03), (0.98, 0.022, 0.026)], "gun", p=3, seg=10)
    k.cyl(0.035, 0.076, frame(fa)[0].translation, st.second, axis="x", seg=12, bevel=0.005, bone=fa)
    for x in (0.026, -0.026):
        rod(k, ua, (x, 0.04, 0.2), (x, 0.042, 0.6), 0.013, st.second)
        rod(k, ua, (x, 0.042, 0.55), (x, 0.03, 0.95), 0.007, "steel", 6)
    plate(k, ua, [(0.35, 0.05, 0.056, 0, 0, 30, 170), (0.8, 0.044, 0.05, 0, 0, 40, 160)], st.main, sx, p=3, nu=3, thick=0.01)
    f = plate(k, fa, [(0.12, 0.05, 0.055, 0, 0, 10, 176), (0.3, 0.06, 0.066, 0, 0, 4, 180), (0.75, 0.048, 0.052, 0, 0, 12, 172), (0.96, 0.042, 0.046, 0, 0, 40, 140)], "team", sx, p=3, nu=5, thick=st.thick)
    k.trace(f, [(0.3, 0.2), (0.3, 0.85)], 0.005, "bore", bone=fa)


def leg_heavy(k, st, s, sx):
    """Heavy: square thigh blocks and greaves that flare over the boot."""
    tg, sh, th = f"thigh.{s}", f"shin.{s}", st.thick
    f = plate(k, tg, [(-0.16, 0.112, 0.112, 0.01, 0, 56, 124), (0.02, 0.138, 0.136, 0.012, 0, 40, 142), (0.26, 0.138, 0.134, 0.01, 0, 44, 138), (0.4, 0.126, 0.122, 0.006, 0, 62, 116)], "team", sx, p=3.6, nu=4, thick=th)
    k.trace(f, [(0.18, 0.2), (0.18, 0.72), (0.82, 0.72), (0.82, 0.2)], 0.005, "bore", bone=tg)
    k.trace(f, [(0.4, 0.45), (0.6, 0.45)], 0.013, "glow", lift=0.003, bone=tg)
    f = plate(k, tg, [(0.12, 0.112, 0.124, 0.004, 0, -52, 44), (0.28, 0.118, 0.134, 0.006, 0.002, -58, 74), (0.62, 0.108, 0.124, 0.006, 0.004, -56, 92), (0.8, 0.092, 0.106, 0.004, 0.006, -44, 60)], st.main, sx, p=3.6, nu=5, thick=th)
    k.trace(f, [(0.0, 0.62), (1.0, 0.62)], 0.005, "bore", lift=0.004, bone=tg)
    plate(k, tg, [(-0.06, 0.112, 0.122, 0, -0.004, 138, 208), (0.3, 0.116, 0.124, 0.002, 0, 118, 226), (0.76, 0.094, 0.104, 0, 0, 122, 224)], st.second, sx, p=3.2, nu=4, thick=0.011)
    f = plate(k, sh, [(-0.2, 0.062, 0.084, 0, 0.012, -44, 44), (-0.1, 0.082, 0.112, 0, 0.012, -58, 58), (0.08, 0.082, 0.114, 0, 0.01, -58, 58), (0.17, 0.066, 0.102, 0, 0.004, -46, 46)], "team", sx, p=3.6, nu=4, thick=th)
    k.trace(f, [(0.3, 0.5), (0.7, 0.5)], 0.008, "bore", bone=sh)
    f = plate(k, sh, [(0.12, 0.084, 0.098, 0.004, 0, -92, 96), (0.32, 0.102, 0.116, 0.008, -0.004, -96, 100), (0.72, 0.106, 0.12, 0.01, 0.0, -96, 100), (0.95, 0.108, 0.128, 0.01, 0.006, -92, 96)], st.main, sx, p=3.4, nu=8, thick=th)
    for u in (0.3, 0.7):
        k.trace(f, [(u, 0.0), (u, 1.0)], 0.005, "bore", bone=sh)
    k.trace(f, [(0.42, 0.42), (0.58, 0.42)], 0.012, "glow", lift=0.003, bone=sh)
    f = plate(k, sh, [(0.08, 0.084, 0.1, 0.004, -0.01, 108, 252), (0.32, 0.1, 0.124, 0.006, -0.014, 106, 254), (0.72, 0.1, 0.114, 0.008, -0.008, 106, 254), (0.9, 0.096, 0.104, 0.008, -0.004, 112, 248)], st.second, sx, p=3.2, nu=5, thick=th)
    for v in (0.34, 0.46, 0.58):
        k.trace(f, [(0.34, v), (0.66, v)], 0.008, "bore", bone=sh)


def leg_work(k, st, s, sx):
    """Engineer: bolted thigh guard, round knee cap, thick rubber boot shaft."""
    tg, sh = f"thigh.{s}", f"shin.{s}"
    k.sharp, keep = 30, k.sharp
    plate(k, tg, [(-0.1, 0.1, 0.104, 0.006, 0, 58, 122), (0.02, 0.114, 0.118, 0.008, 0, 44, 136), (0.24, 0.114, 0.118, 0.006, 0, 46, 134), (0.32, 0.106, 0.112, 0.004, 0, 62, 118)], "team", sx, p=2.4, nu=6, smooth=6, thick=0.014)
    f = plate(k, tg, [(0.14, 0.102, 0.114, 0, 0, -46, 34), (0.26, 0.106, 0.12, 0.002, 0.002, -56, 62), (0.66, 0.092, 0.106, 0.002, 0.004, -54, 66), (0.82, 0.08, 0.092, 0, 0.004, -40, 40)], st.main, sx, p=2.4, nu=6, thick=0.014)
    k.trace(f, [(0.0, 0.5), (1.0, 0.5)], 0.022, "rubber", lift=0.004, bone=tg)
    for u, v in ((0.24, 0.24), (0.76, 0.24), (0.24, 0.78), (0.76, 0.78)):
        q, n = f(u, v)
        k.tube([q - n * 0.003, q + n * 0.004], 0.0085, "steel", seg=6, bone=tg)
    plate(k, sh, [(-0.19, 0.052, 0.08, 0, 0.012, -58, 58), (-0.12, 0.066, 0.094, 0, 0.012, -66, 66), (0.02, 0.074, 0.104, 0, 0.01, -72, 72), (0.13, 0.05, 0.086, 0, 0.004, -50, 50)], "steel", sx, p=2.0, nu=8, smooth=6, thick=0.014)
    limb(k, sh, [(0.18, 0.074, 0.088, 0, -0.008), (0.2, 0.086, 0.1, 0, -0.008), (0.27, 0.086, 0.1, 0, -0.008), (0.29, 0.078, 0.092, 0, -0.008), (0.7, 0.072, 0.082, 0, -0.006), (1.0, 0.066, 0.076)], "rubber", p=2.2, seg=18)
    f = plate(k, sh, [(0.34, 0.082, 0.098, 0, -0.004, -44, 44), (0.44, 0.084, 0.1, 0, -0.004, -58, 58), (0.72, 0.078, 0.09, 0, -0.004, -54, 54), (0.88, 0.07, 0.082, 0, -0.002, -42, 42)], "team", sx, p=2.2, nu=6, thick=0.012)
    k.trace(f, [(0.36, 0.5), (0.64, 0.5)], 0.01, "glow", lift=0.003, bone=sh)
    k.sharp = keep


def feet_heavy(k, st, s, sx):
    n = len(k.parts)
    boots(k, st, s, sx)
    grow(k, n, (1.24, 1.08, 1.06), (0.12 * sx, 0.0, 0.0))


def feet_work(k, st, s, sx):
    """Engineer: deep lugged sole and a round steel toe cap."""
    X, b = 0.12 * sx, dict(bone=f"foot.{s}")
    fr = Matrix.Translation((X, 0, 0)) @ Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
    k.loft([(-0.115, 0.05, 0.02, 0, 0.022), (-0.08, 0.066, 0.022, 0, 0.022), (0.05, 0.064, 0.022, 0, 0.022), (0.15, 0.072, 0.022, 0, 0.022), (0.215, 0.05, 0.018, 0, 0.026)], "bore", p=6, seg=14, frame=fr, **b)
    for y in (-0.07, -0.02, 0.05, 0.1, 0.15):
        k.box((0.152, 0.024, 0.026), (X, y, 0.014), "rubber", bevel=0.004, **b)
    k.loft([(-0.105, 0.046, 0.055, 0, 0.09), (-0.05, 0.06, 0.074, 0, 0.108), (0.03, 0.06, 0.068, 0, 0.102), (0.1, 0.062, 0.045, 0, 0.082), (0.16, 0.058, 0.034, 0, 0.068)], "rubber", p=2.6, seg=16, frame=fr, **b)
    k.loft([(0.1, 0.067, 0.05, 0, 0.082), (0.115, 0.07, 0.052, 0, 0.082), (0.165, 0.068, 0.046, 0, 0.076), (0.205, 0.05, 0.032, 0, 0.064), (0.224, 0.02, 0.014, 0, 0.056)], "steel", p=2.4, seg=18, frame=fr, **b)
    k.box((0.128, 0.05, 0.03), (X, 0.045, 0.152), "team", rot=(-32, 0, 0), bevel=0.008, **b)
    k.box((0.1, 0.03, 0.07), (X, -0.1, 0.1), st.main, bevel=0.01, **b)


def feet_frame(k, st, s, sx):
    """Robot: ankle joint, two broad toes and a heel spur."""
    X, b = 0.12 * sx, dict(bone=f"foot.{s}")
    k.cyl(0.034, 0.1, (X, 0, 0.1), "gun", axis="x", seg=14, bevel=0.005, **b)
    k.cyl(0.02, 0.112, (X, 0, 0.1), "steel", axis="x", seg=10, bevel=0.003, **b)
    k.box((0.07, 0.11, 0.05), (X, 0.01, 0.062), st.second, bevel=0.01, **b)
    for t in (1, -1):
        x = X + t * 0.033
        out = t * 0.014
        k.slab([[(x - 0.024, 0.03, 0.07), (x - 0.02, 0.03, 0.094), (x + 0.02, 0.03, 0.094), (x + 0.024, 0.03, 0.07)],
                [(x - 0.028 + out * 0.5, 0.115, 0.034), (x - 0.02 + out * 0.5, 0.11, 0.07), (x + 0.02 + out * 0.5, 0.11, 0.07), (x + 0.028 + out * 0.5, 0.115, 0.034)],
                [(x - 0.02 + out, 0.2, 0.024), (x - 0.014 + out, 0.195, 0.04), (x + 0.014 + out, 0.195, 0.04), (x + 0.02 + out, 0.2, 0.024)]], "team" if t * sx > 0 else st.main, center=(x, 0.1, 0.0), thick=0.01, **b)
        k.box((0.05, 0.17, 0.022), (x + out * 0.6, 0.118, 0.013), "rubber", rot=(0, 0, -t * 4), bevel=0.005, **b)
        k.tube([(x, 0.0, 0.12), (x, 0.075, 0.09)], 0.008, "steel", seg=6, **b)
    k.box((0.052, 0.09, 0.026), (X, -0.075, 0.018), "rubber", bevel=0.006, **b)
    k.box((0.044, 0.085, 0.04), (X, -0.06, 0.05), st.main, rot=(22, 0, 0), bevel=0.008, **b)


def suit(k, st):
    """Everything below the neck except the shoulders and the back."""
    k.sharp = 24
    if st.skin:
        undersuit(k, st)
    st.chest(k, st)
    st.core(k, st)
    for s, sx in (("R", 1), ("L", -1)):
        st.legs(k, st, s, sx)
        st.feet(k, st, s, sx)
        st.arms(k, st, s, sx)
        hands(k, st, s)


def arm(sx):
    return "upper_arm.R" if sx > 0 else "upper_arm.L"


def gorget(k, st, r=0.108, z=1.42, h=0.07, gap=24):
    k.plate([(z, r + 0.03, r + 0.014, 0, -0.006, gap, 360 - gap), (z + h * 0.5, r + 0.016, r + 0.006, 0, -0.008, gap - 4, 364 - gap), (z + h, r, r, 0, -0.012, gap + 14, 346 - gap)], st.second, bone="chest", p=2.4, nu=12, thick=0.011)


def grow(k, start, scale, pivot):
    """Scale the parts added since index start about a point."""
    m = Matrix.Translation(pivot) @ Matrix.Diagonal((*scale, 1)) @ Matrix.Translation(-Vector(pivot))
    k.parts[start:] = [([m @ v for v in verts], f, role, bone) for verts, f, role, bone in k.parts[start:]]


def scale_head(k, start, s, pivot=1.5):
    """Scale a helmet about the base of the skull."""
    grow(k, start, (s, s, s), (0, 0, pivot))


def crest(k, path, role, thick=0.011, bevel=0.72):
    """Plate from the brow over the skull to the nape; path rows are (y, z, half width)."""
    c = Vector((0, 0, 1.6))
    grid = []
    for y, z, w in path:
        q = Vector((0, y, z))
        low = c + (q - c) * 0.94
        grid.append([(-w, low.y, low.z), (-w * bevel, y, z), (w * bevel, y, z), (w, low.y, low.z)])
    return k.slab(grid, role, center=c, thick=thick, bone="head")


# ---------------------------------------------------------------- Assault: athletic all-rounder

def assault_chest(k, st):
    """Sweep the chest shells around the rib cage, keeping the neckline clear of the collar."""
    def curve(points, steps):
        # Interpolate through the rim and crown without flattening the side return.
        pts = [Vector(p) for p in points]
        result = []
        for i in range(len(pts) - 1):
            a, b = pts[i:i + 2]
            m = (b - pts[max(0, i - 1)]) * .5
            n = (pts[min(i + 2, len(pts) - 1)] - a) * .5
            for j in range(steps):
                t = j / steps
                result.append(a.lerp(b, t*t*(3 - 2*t)) + t*(1-t)*((1-t)*m - t*n))
        return result + [pts[-1]]

    rows = [
        [(.003, .148, 1.273), (.045, .151, 1.239), (.106, .143, 1.255), (.16, .099, 1.283), (.181, .036, 1.291)],
        [(.003, .16, 1.301), (.052, .169, 1.285), (.118, .155, 1.298), (.177, .099, 1.317), (.196, .036, 1.319)],
        [(.003, .151, 1.347), (.06, .159, 1.354), (.123, .141, 1.364), (.165, .093, 1.364), (.187, .034, 1.35)],
        [(.003, .114, 1.387), (.055, .114, 1.42), (.102, .097, 1.439), (.145, .067, 1.421), (.167, .025, 1.392)]
    ]
    columns = [curve(col, 3) for col in zip(*rows)]
    shell = [curve(row, 3) for row in zip(*columns)]
    panels = mirror(k, shell, "team", "chest", center=(0, 0, 1.30), thick=.011, chamfer=.003)
    for panel in panels:
        k.trace(panel, [(.018, .036), (.96, .036)], .009, st.second, bone="chest", steps=18)
        k.trace(panel, [(.012, .035), (.012, .96)], .004, st.second, bone="chest", steps=12)

    k.plate([(1.089, .137, .122, 0, 0, -20, 20), (1.125, .147, .14, 0, 0, -37, 37),
             (1.193, .165, .134, 0, 0, -69, 69), (1.247, .188, .132, 0, 0, -82, 82),
             (1.289, .19, .14, 0, 0, -78, 78)], st.main, nu=14, smooth=8, thick=.009, bone="chest")
    mirror(k, [[(.064, .077, 1.405), (.118, .071, 1.418), (.191, .049, 1.405)],
               [(.073, 0, 1.447), (.124, 0, 1.44), (.205, 0, 1.426)],
               [(.064, -.079, 1.416), (.119, -.074, 1.416), (.19, -.052, 1.407)]],
           st.main, "chest", center=(0, 0, 1.28), thick=.009)
    # Flush twin exhaust channels converge toward the waist.
    k.plate([(1.086, .146, .109, 0, 0, 169, 191), (1.22, .18, .127, 0, 0, 110, 250),
             (1.31, .202, .138, 0, 0, 94, 266), (1.376, .192, .127, 0, 0, 98, 262),
             (1.424, .148, .099, 0, 0, 126, 234)], "team", bone="chest", nu=12)
    back = k.plate([(1.08, .15, .119, 0, 0, 176, 184), (1.196, .18, .144, 0, 0, 166, 194),
                    (1.34, .204, .153, 0, 0, 145, 215), (1.393, .187, .137, 0, 0, 143, 217),
                    (1.434, .14, .101, 0, 0, 152, 208)], st.main, bone="chest", nu=8)
    for u in (.255, .745):
        k.trace(back, [(u, .26), (u, .63)], .012, "bore", lift=.003, bone="chest")
        k.trace(back, [(u, .70), (u, .79)], .01, "glow", lift=.003, bone="chest")


def assault_core(k, st):
    """Keep the waist flexible between the torso and thigh shells."""
    k.plate([(.936, .169, .129, 0, 0, -32, 32), (.99, .155, .124, 0, 0, -76, 76),
             (1.047, .14, .118, 0, 0, -62, 62), (1.13, .144, .106, 0, 0, -38, 38)],
            st.second, bone="spine", nu=8, thick=.007)


def assault_legs(k, st, s, sx):
    """Long lateral team panels and a single shin guard frame the exposed flex zones."""
    thigh, shin = f"thigh.{s}", f"shin.{s}"
    # Curl the upper edge toward the hip and sweep the lower edge away from the kneecap.
    plate(k, thigh, [(-.151, .052, .08, -.008, 0, 48, 118), (-.08, .088, .101, -.003, 0, 30, 140),
                     (.035, .101, .114, 0, 0, 18, 148), (.21, .103, .114, 0, 0, 16, 141),
                     (.39, .098, .108, 0, 0, 24, 131), (.59, .09, .098, 0, 0, 38, 117),
                     (.735, .079, .09, 0, 0, 54, 99), (.79, .072, .082, 0, 0, 66, 83)],
          st.main, sx, nu=10, smooth=13, thick=.007, chamfer=.003)
    # A narrow team panel follows the same arc as the shell.
    plate(k, thigh, [(.155, .11, .12, 0, 0, 91, 102), (.29, .11, .119, 0, 0, 68, 113),
                     (.46, .102, .111, 0, 0, 55, 110), (.625, .094, .103, 0, 0, 57, 100),
                     (.735, .085, .096, 0, 0, 70, 83)],
          "team", sx, nu=5, smooth=9, thick=.006, chamfer=.002)
    plate(k, shin, [(-.14, .061, .075, 0, .004, -33, 33), (-.025, .065, .083, 0, .006, -68, 68),
                    (.12, .058, .074, 0, 0, -39, 39)], st.second, sx, nu=6, thick=.008)
    plate(k, shin, [(.078, .064, .08, 0, 0, -44, 44), (.16, .073, .091, 0, -.005, -93, 93),
                    (.32, .077, .09, 0, -.008, -111, 111), (.62, .061, .072, 0, -.004, -106, 106),
                    (.85, .054, .066, 0, 0, -96, 96), (.95, .052, .06, 0, 0, -54, 54)],
          st.main, sx, nu=10, smooth=8, thick=.009, p=2.15)
    plate(k, shin, [(.16, .069, .078, 0, -.012, 109, 251), (.31, .074, .091, 0, -.014, 106, 254),
                    (.61, .059, .067, 0, -.012, 118, 242), (.85, .049, .057, 0, -.006, 150, 210)],
          st.second, sx, nu=7, thick=.008)


def assault_arms(k, st, s, sx):
    """Low-profile caps on the arm bones follow the aiming pose."""
    upper, fore = arm(sx), f"forearm.{s}"
    limb(k, upper, [(-.25, .034, .038), (-.17, .066, .074), (-.04, .079, .082),
                    (.12, .076, .078), (.26, .063, .069)], st.second, p=2.1, seg=14)
    cap = plate(k, upper, [(-.295, .026, .038, -.024, 0, -43, 223), (-.238, .063, .072, -.012, 0, -28, 208),
                           (-.102, .086, .094, -.004, 0, -14, 194), (.068, .09, .098, 0, 0, 3, 177),
                           (.203, .084, .089, 0, 0, 32, 148), (.266, .079, .078, 0, 0, 67, 113)],
                "team", sx, p=2.02, nu=11, smooth=10, thick=.009)
    k.trace(cap, [(.02, .56), (.2, .76), (.5, .94), (.8, .76), (.98, .56)],
            .011, st.main, lift=.0025, bone=upper)
    plate(k, fore, [(.08, .051, .057, 0, 0, 59, 127), (.22, .059, .063, 0, 0, 8, 164),
                    (.45, .056, .06, 0, 0, -34, 173), (.79, .047, .05, 0, 0, -37, 180),
                    (.96, .042, .045, 0, 0, -16, 161)], st.main, sx, nu=9, smooth=7, thick=.008)


def assault(k):
    st = Style(second="graphite", chest=assault_chest, core=assault_core, legs=assault_legs, arms=assault_arms)
    suit(k, st)
    gorget(k, st, r=.073, z=1.409, h=.066, gap=12)
    # One uninterrupted dark band between a swept brow and an angular chin.
    b = dict(bone="head")
    k.loft([(1.48, .058, .067), (1.53, .082, .094), (1.59, .093, .11),
            (1.655, .096, .11, 0, -.004), (1.705, .078, .089, 0, -.009),
            (1.73, .049, .056, 0, -.012)], "bore", p=2.3, seg=20, **b)
    k.plate([(1.562, .099, .13, 0, .001, -28, 28), (1.58, .102, .132, 0, .002, -58, 58),
             (1.616, .103, .132, 0, 0, -77, 77), (1.659, .104, .125, 0, 0, -73, 73)],
            "coated", p=2.28, nu=14, smooth=6, thick=.006, chamfer=.002, **b)
    k.loft([(1.649, .105, .13), (1.664, .106, .133), (1.701, .097, .112, 0, -.005),
            (1.731, .074, .087, 0, -.009), (1.746, .044, .054, 0, -.011),
            (1.75, .022, .029, 0, -.012)], st.main, p=2.48, seg=18, **b)
    k.plate([(1.481, .06, .105, 0, 0, -21, 21), (1.511, .079, .125, 0, 0, -41, 41),
             (1.556, .097, .134, 0, 0, -56, 56), (1.573, .099, .13, 0, 0, -46, 46)],
            st.main, nu=6, p=2.12, thick=.01, chamfer=.004, **b)
    pair(k, [(1.5, .079, .098, 0, -.004, 41, 132), (1.54, .097, .116, 0, -.004, 37, 156),
             (1.586, .104, .123, 0, -.004, 58, 166), (1.623, .106, .121, 0, -.005, 76, 176),
             (1.653, .105, .119, 0, -.006, 74, 178)], st.main, "head", nu=6, p=2.35, thick=.008)
    k.plate([(1.505, .086, .104, 0, -.004, 144, 216), (1.56, .097, .117, 0, -.004, 143, 217),
             (1.611, .102, .125, 0, -.004, 155, 205), (1.652, .104, .124, 0, -.004, 166, 194)],
            st.second, nu=6, thick=.008, **b)
    crest(k, [(.131, 1.656, .033), (.115, 1.70, .037), (.072, 1.742, .036),
              (-.01, 1.754, .032), (-.088, 1.733, .031), (-.124, 1.67, .023)], st.main, thick=.006)
    # Contour the suit and plates together while retaining the shared joint pivots.
    for verts, _, _, bone in k.parts:
        # Exclude hands and forearms from the hip profile even where they overlap in front view.
        torso_or_leg = bone in (cb.torso_weights, "spine", "chest", "thigh.L", "thigh.R", "shin.L", "shin.R")
        for v in verts:
            z = v.z
            if bone == "head":
                chin = max(0, min(1, (1.59 - z) / .1))
                v.x *= .82 - .11 * chin
                v.y = .85 * v.y + .012 + .1 * (z - 1.6)
                v.z = 1.715 + (z - 1.735) * .82 - .09 * v.y
            elif z > 1.16 and abs(v.x) > .165:
                t = min(1, (z - 1.16) / .2) * min(1, (abs(v.x) - .165) / .145)
                v.x -= math.copysign(.047 * t, v.x)
                v.z -= .029 * t
            elif z > .72 and torso_or_leg:
                waist = math.exp(-((z - 1.08) / .115) ** 2)
                v.x *= 1 - .095 * waist
                v.y *= 1 - .045 * waist
                v.z += .038 * math.exp(-((z - .92) / .13) ** 2)
            if .5 < z < 1.04 and torso_or_leg:
                # Taper the outer shell and suit together, leaving the inner leg and knee pivot intact.
                taper = math.exp(-((z - .798) / .198) ** 4)
                outer = max(0, abs(v.x) - .115)
                v.x -= math.copysign(.215 * outer * taper, v.x)
                v.y *= 1 - .085 * taper
                v.x *= 1 - .07 * math.exp(-((z - .59) / .14) ** 2)
            elif z <= .5:
                calf = math.exp(-((z - .35) / .103) ** 2)
                width = .76 + .16 * calf + .18 * max(0, 1 - z / .12)
                v.x = math.copysign(.12 + (abs(v.x) - .12) * width, v.x)
                v.y *= .88 + .14 * calf



# ---------------------------------------------------------------- Heavy: massive shoulders, sunken helmet

def heavy(k):
    st = Style(torso=1.16, arm=1.24, leg=1.16, thick=0.016, second="graphite", chest=chest_block, legs=leg_heavy, feet=feet_heavy)
    suit(k, st)
    gorget(k, st, r=0.13, z=1.41, h=0.115, gap=46)
    for sx in (1, -1):
        s = arm(sx)
        f = plate(k, s, [(-0.56, 0.085, 0.09, -0.006, 0, 8, 172), (-0.44, 0.15, 0.14, 0.004, 0, -4, 184), (-0.08, 0.172, 0.158, 0.014, 0, -2, 182), (0.2, 0.17, 0.152, 0.014, 0, 18, 162), (0.36, 0.156, 0.136, 0.01, 0, 44, 136)], "team", sx, p=3.6, nu=5, thick=0.02, chamfer=0.01)
        k.trace(f, [(0.0, 0.3), (0.22, 0.3), (0.22, 0.98)], 0.005, "bore", bone=s)
        k.trace(f, [(1.0, 0.3), (0.78, 0.3), (0.78, 0.98)], 0.005, "bore", bone=s)
        k.trace(f, [(0.32, 0.62), (0.68, 0.62)], 0.014, "glow", bone=s)
        g = plate(k, s, [(-0.5, 0.15, 0.125, 0.0, 0, 52, 128), (-0.4, 0.176, 0.15, 0.006, 0, 54, 126), (-0.12, 0.193, 0.165, 0.014, 0, 60, 120)], st.second, sx, p=3.6, nu=3, thick=0.014)
        for v in (0.55, 0.68, 0.81):
            k.trace(g, [(0.25, v), (0.75, v)], 0.006, "bore", bone=s)
        plate(k, s, [(0.18, 0.138, 0.132, 0.006, 0, 8, 172), (0.44, 0.13, 0.124, 0.004, 0, 22, 158), (0.64, 0.108, 0.104, 0, 0, 52, 128)], st.main, sx, p=3.4, nu=4, thick=0.014)
        k.lathe([(-0.1, 0.036), (0.05, 0.038), (0.06, 0.046), (0.1, 0.046), (0.1, 0.031), (0.02, 0.03)], (sx * 0.125, -0.205, 1.43), st.second, axis="z", seg=8, rot=(18, sx * 12, 0), bone="chest")
    pack = k.slab([[(-0.1, -0.15, 1.13), (-0.05, -0.18, 1.12), (0.05, -0.18, 1.12), (0.1, -0.15, 1.13)], [(-0.155, -0.18, 1.22), (-0.075, -0.24, 1.21), (0.075, -0.24, 1.21), (0.155, -0.18, 1.22)], [(-0.15, -0.18, 1.35), (-0.07, -0.24, 1.35), (0.07, -0.24, 1.35), (0.15, -0.18, 1.35)], [(-0.09, -0.13, 1.45), (-0.05, -0.16, 1.46), (0.05, -0.16, 1.46), (0.09, -0.13, 1.45)]], st.main, center=(0, 0, 1.28), thick=0.022, chamfer=0.01, bone="chest")
    k.trace(pack, [(0.36, 0.3), (0.36, 0.7), (0.64, 0.7), (0.64, 0.3), (0.36, 0.3)], 0.005, "bore", bone="chest")
    for u in (0.44, 0.5, 0.56):
        k.trace(pack, [(u, 0.38), (u, 0.62)], 0.012, "glow", bone="chest")
    n = len(k.parts)
    b = dict(bone="head")
    k.loft([(1.47, 0.07, 0.08, 0, -0.01), (1.51, 0.1, 0.112), (1.58, 0.112, 0.124), (1.65, 0.112, 0.122, 0, -0.002), (1.7, 0.092, 0.102, 0, -0.008), (1.72, 0.055, 0.062, 0, -0.012)], "bore", p=2.8, seg=16, **b)
    # A heavy brow overhangs a wide slit; the jaw is a grilled block.
    f = k.plate([(1.612, 0.122, 0.15, 0, 0.004, -26, 26), (1.65, 0.122, 0.146, 0, 0.002, -44, 44), (1.7, 0.1, 0.116, 0, -0.004, -52, 52)], "team", p=2.8, nu=4, thick=0.014, **b)
    k.trace(f, [(0.3, 0.3), (0.3, 1.0)], 0.0045, "bore", **b)
    k.trace(f, [(0.7, 0.3), (0.7, 1.0)], 0.0045, "bore", **b)
    crest(k, [(0.118, 1.7, 0.072), (0.05, 1.738, 0.078), (-0.05, 1.735, 0.076), (-0.118, 1.67, 0.072), (-0.13, 1.58, 0.066)], "team", thick=0.012)
    pair(k, [(1.625, 0.123, 0.14, 0, 0, 48, 158), (1.665, 0.12, 0.134, 0, 0, 56, 156), (1.712, 0.094, 0.104, 0, -0.008, 62, 148)], st.main, "head", p=3.2, nu=4, thick=0.012)
    pair(k, [(1.475, 0.09, 0.11, 0, 0, 62, 156), (1.53, 0.118, 0.134, 0, 0, 62, 158), (1.612, 0.122, 0.138, 0, 0, 66, 158)], st.main, "head", p=3.2, nu=3, thick=0.012)
    k.plate([(1.562, 0.116, 0.134, 0, 0.003, -60, 60), (1.618, 0.116, 0.134, 0, 0.003, -66, 66)], "coated", p=2.8, nu=8, thick=0.005, chamfer=0.002, **b)
    f = k.plate([(1.455, 0.075, 0.118, 0, 0.004, -40, 40), (1.5, 0.108, 0.15, 0, 0.006, -50, 50), (1.565, 0.12, 0.146, 0, 0.004, -56, 56)], st.main, p=2.8, nu=4, thick=0.014, **b)
    for i in range(4):
        k.trace(f, [(0.36, 0.34 + i * 0.13), (0.64, 0.34 + i * 0.13)], 0.0065, "bore", **b)
    for sx in (1, -1):
        k.cyl(0.02, 0.034, (sx * 0.085, 0.128, 1.505), st.second, axis="y", seg=10, rot=(-10, 0, sx * -32), bevel=0.004, **b)
    scale_head(k, n, 0.95, 1.48)


# ---------------------------------------------------------------- Scout: lean, narrow visor, calf thrusters

def scout(k):
    st = Style(torso=0.9, arm=0.9, leg=0.92, thick=0.01, second="graphite", chest=chest_light, legs=leg_light, arms=arm_light)
    suit(k, st)
    gorget(k, st, r=0.098, h=0.055, gap=34)
    for sx in (1, -1):
        f = plate(k, arm(sx), [(-0.42, 0.05, 0.06, 0, 0, 24, 156), (-0.3, 0.084, 0.086, 0.002, 0, 8, 172), (-0.02, 0.098, 0.096, 0.004, 0, 20, 160), (0.36, 0.086, 0.08, 0.002, 0, 76, 104)], "team", sx, p=2.4, nu=4, thick=0.012)
        k.trace(f, [(0.2, 0.36), (0.5, 0.82), (0.8, 0.36)], 0.005, "bore", bone=arm(sx))
        plate(k, arm(sx), [(0.1, 0.082, 0.082, 0, 0, 24, 156), (0.42, 0.074, 0.074, 0, 0, 60, 120)], st.main, sx, p=2.4, nu=4, thick=0.009)
    f = k.slab([[(-0.02, -0.13, 1.16), (0.02, -0.13, 1.16)], [(-0.05, -0.17, 1.26), (0.05, -0.17, 1.26)], [(-0.042, -0.165, 1.37), (0.042, -0.165, 1.37)], [(-0.02, -0.11, 1.44), (0.02, -0.11, 1.44)]], st.main, thick=0.014, bone="chest")
    k.trace(f, [(0.5, 0.2), (0.5, 0.75)], 0.009, "glow", lift=0.003, bone="chest")
    n = len(k.parts)
    b = dict(bone="head")
    k.loft([(1.485, 0.05, 0.065, 0, -0.01), (1.525, 0.074, 0.095), (1.59, 0.086, 0.115), (1.65, 0.087, 0.118, 0, -0.008), (1.7, 0.07, 0.102, 0, -0.018), (1.728, 0.038, 0.06, 0, -0.03)], "bore", p=2.2, seg=16, **b)
    # Narrow visor band under a long swept shell.
    k.plate([(1.585, 0.09, 0.136, 0, 0.004, -46, 46), (1.615, 0.095, 0.142, 0, 0.003, -78, 78), (1.65, 0.095, 0.136, 0, 0.001, -84, 84)], "coated", p=1.85, nu=10, smooth=4, thick=0.006, chamfer=0.003, **b)
    f = crest(k, [(0.15, 1.655, 0.045), (0.122, 1.708, 0.052), (0.04, 1.748, 0.054), (-0.07, 1.74, 0.05), (-0.15, 1.695, 0.04), (-0.178, 1.64, 0.026)], "team", thick=0.012, bevel=0.6)
    k.trace(f, [(0.5, 0.05), (0.5, 0.9)], 0.007, "glow", lift=0.003, **b)
    pair(k, [(1.655, 0.098, 0.138, 0, 0.0, 22, 146), (1.695, 0.088, 0.122, 0, -0.006, 26, 150), (1.728, 0.064, 0.094, 0, -0.016, 34, 146)], st.main, "head", p=2.2, nu=5, thick=0.01)
    pair(k, [(1.49, 0.066, 0.094, 0, 0, 58, 148), (1.545, 0.088, 0.116, 0, 0, 62, 150), (1.6, 0.096, 0.122, 0, 0, 84, 152), (1.645, 0.096, 0.126, 0, -0.002, 88, 152)], st.main, "head", p=2.4, nu=3, thick=0.01)
    f = k.plate([(1.478, 0.044, 0.11, 0, 0.004, -40, 40), (1.525, 0.076, 0.142, 0, 0.004, -54, 54), (1.578, 0.09, 0.138, 0, 0.004, -48, 48)], st.main, p=1.8, nu=4, thick=0.01, **b)
    for u in (0.3, 0.7):
        k.trace(f, [(u, 0.35), (u, 0.7)], 0.008, "bore", **b)
    for sx in (1, -1):
        k.slab([[(sx * 0.104, 0.03, 1.6), (sx * 0.104, 0.02, 1.64)], [(sx * 0.11, -0.05, 1.6), (sx * 0.11, -0.05, 1.655)], [(sx * 0.108, -0.14, 1.645), (sx * 0.108, -0.14, 1.675)]], "team", center=(0, 0, 1.63), thick=0.012, **b)
    scale_head(k, n, 0.93)


# ---------------------------------------------------------------- Engineer: diving helmet, tool pack, work gloves

def engineer(k):
    st = Style(torso=1.08, arm=1.14, second="graphite", chest=chest_barrel, legs=leg_work, feet=feet_work)
    suit(k, st)
    ch = dict(bone="chest")
    k.lathe([(-0.02, 0.118), (0.0, 0.13), (0.024, 0.13), (0.034, 0.12), (0.034, 0.1)], (0, -0.004, 1.45), "steel", axis="z", seg=20, **ch)
    for i in range(8):
        a = math.radians(22.5 + i * 45)
        k.cyl(0.009, 0.012, (math.sin(a) * 0.118, math.cos(a) * 0.118 - 0.004, 1.486), st.second, axis="z", seg=6, **ch)
    for sx in (1, -1):
        s = arm(sx)
        side = "R" if sx > 0 else "L"
        k.plate([_side(r, sx) for r in [(1.27, 0.092, 0.094, 0.232 * sx * sx, 0, 24, 156), (1.33, 0.104, 0.108, 0.232, 0, 6, 174), (1.4, 0.09, 0.098, 0.228, 0, 0, 180), (1.445, 0.045, 0.055, 0.222, 0, 0, 180)]], "team", p=2.1, nu=8, smooth=6, thick=0.014, bone=s)
        limb(k, f"forearm.{side}", [(0.56, 0.076, 0.082), (0.6, 0.082, 0.088), (0.72, 0.078, 0.084), (0.76, 0.07, 0.076)], "rubber", p=2.4, seg=16)
        # Belt pouches and a wrench on the pack.
        k.box((0.05, 0.036, 0.07), (sx * 0.105, 0.112, 0.965), "gear", bevel=0.01, rot=(0, 0, sx * -30), bone="hips")
        k.cyl(0.044, 0.25, (sx * 0.1, -0.21, 1.3), st.main, axis="z", seg=12, bevel=0.014, **ch)
        k.cyl(0.047, 0.022, (sx * 0.1, -0.21, 1.36), "steel", axis="z", seg=12, **ch)
        k.cyl(0.047, 0.022, (sx * 0.1, -0.21, 1.24), "steel", axis="z", seg=12, **ch)
    f = k.slab([[(-0.08, -0.17, 1.16), (0.08, -0.17, 1.16)], [(-0.085, -0.235, 1.19), (0.085, -0.235, 1.19)], [(-0.085, -0.235, 1.4), (0.085, -0.235, 1.4)], [(-0.08, -0.15, 1.44), (0.08, -0.15, 1.44)]], "team", center=(0, -0.1, 1.3), thick=0.024, chamfer=0.01, **ch)
    k.trace(f, [(0.36, 0.44), (0.64, 0.44)], 0.012, "glow", lift=0.003, **ch)
    k.box((0.022, 0.014, 0.21), (0.0, -0.272, 1.33), "steel", rot=(0, 24, 0), bevel=0.004, **ch)
    k.cyl(0.026, 0.016, (0.043, -0.272, 1.43), "steel", axis="y", seg=8, bevel=0.003, **ch)
    for sx in (1, -1):
        k.tube(bend((sx * 0.1, -0.21, 1.41), (sx * 0.14, -0.24, 1.58), (sx * 0.095, -0.08, 1.53)), 0.013, "rubber", seg=8, **ch)
    b = dict(bone="head")
    k.loft([(1.475, 0.095, 0.1), (1.5, 0.112, 0.118), (1.54, 0.123, 0.13), (1.59, 0.127, 0.134), (1.64, 0.121, 0.128), (1.69, 0.097, 0.103), (1.725, 0.058, 0.062), (1.738, 0.02, 0.022)], "team", p=2.0, seg=24, **b)
    # Round front port and two side ports.
    k.lathe([(-0.045, 0.092), (0.0, 0.092), (0.014, 0.086), (0.014, 0.074), (-0.004, 0.072)], (0, 0.135, 1.594), "steel", axis="y", seg=20, **b)
    k.lathe([(-0.02, 0.074), (0.002, 0.072), (0.014, 0.054), (0.02, 0.028), (0.022, 0.003)], (0, 0.132, 1.594), "coated", axis="y", seg=20, **b)
    for i in range(6):
        a = math.radians(30 + i * 60)
        k.cyl(0.0075, 0.01, (math.sin(a) * 0.081, 0.151, 1.594 + math.cos(a) * 0.081), st.second, axis="y", seg=6, **b)
    for sx in (1, -1):
        k.cyl(0.044, 0.026, (sx * 0.125, 0.0, 1.594), "steel", axis="x", seg=16, bevel=0.004, **b)
        k.cyl(0.032, 0.03, (sx * 0.126, 0.0, 1.594), "coated", axis="x", seg=16, **b)
    k.cyl(0.026, 0.05, (0.085, 0.085, 1.712), st.second, axis="y", seg=10, bevel=0.004, **b)
    k.cyl(0.02, 0.01, (0.085, 0.111, 1.712), "glow", axis="y", seg=10, **b)


# ---------------------------------------------------------------- Pilot: bubble helmet, oxygen pack, stub wings

def pilot(k):
    st = Style(torso=0.97, arm=0.96, leg=0.96, second="graphite", chest=chest_harness, legs=leg_soft, arms=arm_light)
    suit(k, st)
    ch = dict(bone="chest")
    k.lathe([(-0.03, 0.09), (0.0, 0.108), (0.028, 0.108), (0.036, 0.098), (0.036, 0.085)], (0, -0.004, 1.452), st.main, axis="z", seg=18, **ch)
    for sx in (1, -1):
        f = plate(k, arm(sx), [(-0.36, 0.066, 0.072, 0, 0, 14, 166), (-0.22, 0.088, 0.09, 0.002, 0, 8, 172), (0.12, 0.092, 0.09, 0.004, 0, 20, 160), (0.26, 0.086, 0.084, 0.002, 0, 40, 140)], "team", sx, p=2.4, nu=5, thick=0.013)
        k.trace(f, [(0.05, 0.62), (0.95, 0.62)], 0.014, st.main, lift=0.003, bone=arm(sx))
        # Folded jet wing beside each engine.
        fin(k, [Vector(q) for q in ((sx * 0.09, -0.2, 1.42), (sx * 0.3, -0.25, 1.5), (sx * 0.33, -0.25, 1.4), (sx * 0.09, -0.2, 1.24))], 0.026, "team", "chest")
        k.lathe([(-0.13, 0.034), (-0.11, 0.046), (0.06, 0.052), (0.12, 0.044), (0.13, 0.034), (0.09, 0.03)], (sx * 0.062, -0.205, 1.3), st.main, axis="z", seg=12, **ch)
        k.cyl(0.032, 0.012, (sx * 0.062, -0.205, 1.172), "glow", axis="z", seg=12, **ch)
    k.box((0.1, 0.07, 0.2), (0, -0.155, 1.31), st.second, bevel=0.014, **ch)
    n = len(k.parts)
    b = dict(bone="head")
    k.loft([(1.485, 0.075, 0.08), (1.53, 0.1, 0.108), (1.6, 0.112, 0.122), (1.67, 0.1, 0.11), (1.72, 0.06, 0.068)], "bore", p=2.1, seg=16, **b)
    # One bubble of glass from ear to ear, held by a painted shell.
    k.plate([(1.492, 0.086, 0.106, 0, 0.004, -80, 80), (1.55, 0.116, 0.142, 0, 0.004, -90, 90), (1.62, 0.12, 0.148, 0, 0.002, -92, 92), (1.69, 0.098, 0.12, 0, 0, -88, 88), (1.725, 0.066, 0.082, 0, 0, -86, 86)], "coated", p=2.0, nu=16, smooth=8, thick=0.006, chamfer=0.003, **b)
    k.plate([(1.49, 0.094, 0.104, 0, 0, 88, 272), (1.55, 0.122, 0.134, 0, 0, 84, 276), (1.62, 0.127, 0.14, 0, 0, 80, 280), (1.69, 0.106, 0.118, 0, 0, 74, 286), (1.73, 0.068, 0.08, 0, 0, 66, 294)], "team", p=2.1, nu=12, smooth=6, thick=0.012, **b)
    f = crest(k, [(0.122, 1.694, 0.055), (0.085, 1.728, 0.066), (0.04, 1.744, 0.07), (-0.03, 1.744, 0.07), (-0.085, 1.722, 0.064), (-0.125, 1.67, 0.05)], "team", thick=0.012, bevel=0.6)
    k.trace(f, [(0.5, 0.0), (0.5, 1.0)], 0.018, st.main, lift=0.004, **b)
    for sx in (1, -1):
        k.cyl(0.036, 0.026, (sx * 0.13, -0.004, 1.592), st.second, axis="x", seg=12, bevel=0.005, **b)
        k.cyl(0.018, 0.03, (sx * 0.132, -0.004, 1.592), "glow", axis="x", seg=10, **b)
    k.box((0.085, 0.04, 0.034), (0, 0.112, 1.492), st.main, bevel=0.01, **b)
    scale_head(k, n, 0.98)


# ---------------------------------------------------------------- Robot: bare frame, one lens

def robot(k):
    st = Style(torso=0.96, thick=0.012, second="graphite", skin=False, core=core_frame, legs=leg_frame, arms=arm_frame, feet=feet_frame)
    suit(k, st)
    ch = dict(bone="chest")
    k.loft([(1.17, 0.08, 0.07), (1.23, 0.13, 0.095), (1.36, 0.15, 0.1), (1.42, 0.1, 0.075), (1.45, 0.05, 0.05)], st.second, p=3, seg=16, **ch)
    for sx in (1, -1):
        s = arm(sx)
        x, y, z = frame(s)[0].translation
        k.cyl(0.05, 0.09, (x - sx * 0.02, y, z), "gun", axis="x", seg=14, bevel=0.006, bone=s)
        f = plate(k, s, [(-0.3, 0.06, 0.07, 0.004, 0, 20, 160), (-0.22, 0.085, 0.088, 0.006, 0, 4, 176), (0.1, 0.09, 0.09, 0.008, 0, 8, 172), (0.26, 0.082, 0.08, 0.006, 0, 40, 140)], "team", sx, p=4.0, nu=4, thick=0.014)
        k.trace(f, [(0.2, 0.2), (0.2, 0.8), (0.8, 0.8), (0.8, 0.2)], 0.0045, "bore", bone=s)
        k.tube([(sx * 0.045, -0.03, 1.42), (sx * 0.055, -0.045, 1.48), (sx * 0.04, -0.03, 1.54)], 0.009, "rubber", seg=6, **ch)
    f = k.slab([[(-0.07, -0.14, 1.17), (0.07, -0.14, 1.17)], [(-0.09, -0.185, 1.21), (0.09, -0.185, 1.21)], [(-0.09, -0.185, 1.36), (0.09, -0.185, 1.36)], [(-0.06, -0.13, 1.42), (0.06, -0.13, 1.42)]], st.main, center=(0, 0, 1.3), thick=0.018, **ch)
    for v in (0.4, 0.5, 0.6):
        k.trace(f, [(0.2, v), (0.8, v)], 0.008, "bore", **ch)
    k.loft([(1.43, 0.034, 0.034), (1.56, 0.03, 0.03)], "gun", seg=10, bone="neck" if "neck" in BONES else "head")
    b = dict(bone="head")
    # Sensor head: a long low housing behind one large lens.
    k.loft([(1.53, 0.062, 0.085, 0, 0.0), (1.555, 0.082, 0.11), (1.66, 0.086, 0.115), (1.7, 0.066, 0.09, 0, -0.006)], st.second, p=3.6, seg=16, **b)
    f = k.slab([[(-0.075, 0.115, 1.668), (0.075, 0.115, 1.668)], [(-0.07, 0.07, 1.722), (0.07, 0.07, 1.722)], [(-0.066, -0.07, 1.722), (0.066, -0.07, 1.722)], [(-0.07, -0.118, 1.66), (0.07, -0.118, 1.66)]], "team", center=(0, 0, 1.6), thick=0.014, **b)
    k.trace(f, [(0.5, 0.05), (0.5, 0.95)], 0.006, "bore", **b)
    k.lathe([(-0.05, 0.062), (0.03, 0.062), (0.044, 0.056), (0.044, 0.045), (0.02, 0.043)], (0, 0.115, 1.612), st.main, axis="y", seg=18, **b)
    k.lathe([(0.0, 0.045), (0.022, 0.042), (0.03, 0.03), (0.034, 0.018)], (0, 0.115, 1.612), "coated", axis="y", seg=18, **b)
    k.cyl(0.019, 0.012, (0, 0.146, 1.612), "glow", axis="y", seg=14, **b)
    for sx in (1, -1):
        k.box((0.022, 0.12, 0.075), (sx * 0.095, -0.015, 1.612), st.main, bevel=0.008, **b)
        k.cyl(0.013, 0.02, (sx * 0.066, 0.115, 1.662), "bore", axis="y", seg=8, **b)
    k.tube([(-0.1, -0.05, 1.65), (-0.102, -0.07, 1.75)], 0.004, "gun", seg=6, **b)


def fin(k, points, width, role, bone):
    """Flat blade through a quad of points, thinned toward its edge."""
    n = (points[1] - points[0]).cross(points[-1] - points[0]).normalized() * width / 2
    c = sum(points, Vector()) / len(points)
    m = len(points)
    face = [c + (q - c) * 0.72 for q in points]
    verts = list(points) + [q + n for q in face] + [q - n for q in face]
    faces = [tuple(range(m, 2 * m)), tuple(range(3 * m - 1, 2 * m - 1, -1))]
    for i in range(m):
        j = (i + 1) % m
        faces += [(i, j, m + j, m + i), (j, i, 2 * m + i, 2 * m + j)]
    k.add(verts, faces, role, bone=bone)


VARIANTS = {"assault": assault, "heavy": heavy, "scout": scout, "engineer": engineer, "pilot": pilot, "robot": robot}
