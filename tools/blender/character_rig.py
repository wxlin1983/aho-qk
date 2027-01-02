"""Skeleton, weapon-ready poses and animations shared by every character; used by build_marines.py.

Blender +Y maps to Godot forward (-Z), +Z is up, +X is character right. The origin is at the feet; height 1.75 m
(56u), eyes 1.56 m. All variants use identical BONES, so they share the actions. WeaponMount is on hand.R at the
forward-facing grip. idle/run/crouch/crouch_walk/air keep a weapon-ready arm pose; the game adds aim pitch and leg
turning.
"""
import math

import bpy
from mathutils import Matrix, Quaternion, Vector

FPS = 30

# Heights of the arm joints with the arms down.
ELBOW, WRIST = 1.11, 0.86

# Name, head, tail, parent, connected; left is -X.
BONES = [
    ("hips", (0, 0, 0.93), (0, 0, 1.03), None, False),
    ("spine", (0, 0, 1.03), (0, 0, 1.18), "hips", True),
    ("chest", (0, 0, 1.18), (0, 0, 1.42), "spine", True),
    ("neck", (0, 0, 1.42), (0, 0, 1.50), "chest", True),
    ("head", (0, 0, 1.50), (0, 0, 1.72), "neck", True),
]
for side, sx in (("L", -1), ("R", 1)):
    BONES += [
        (f"thigh.{side}", (0.115 * sx, 0, 0.93), (0.12 * sx, 0.01, 0.51), "hips", False),
        (f"shin.{side}", (0.12 * sx, 0.01, 0.51), (0.12 * sx, -0.01, 0.10), f"thigh.{side}", True),
        (f"foot.{side}", (0.12 * sx, -0.01, 0.10), (0.12 * sx, 0.15, 0.03), f"shin.{side}", True),
        (f"shoulder.{side}", (0.06 * sx, 0, 1.38), (0.225 * sx, 0, 1.38), "chest", False),
        (f"upper_arm.{side}", (0.225 * sx, 0, 1.38), (0.255 * sx, 0, ELBOW), f"shoulder.{side}", True),
        (f"forearm.{side}", (0.255 * sx, 0, ELBOW), (0.275 * sx, 0, WRIST), f"upper_arm.{side}", True),
        (f"hand.{side}", (0.275 * sx, 0, WRIST), (0.275 * sx, 0, WRIST - 0.08), f"forearm.{side}", True),
    ]

# Weapon-ready targets in chest-bone rest space: right grip, left support.
GRIP_R = Vector((0.14, 0.24, 1.18))
GRIP_L = Vector((0.02, 0.39, 1.19))
# The torso turns the left shoulder toward the target in every pose; head, hands and weapon still face forward.
BLADE = math.radians(-26)


# ---------------------------------------------------------------- Skeleton

def build_rig(vid):
    arm = bpy.data.armatures.new("Rig_" + vid)
    rig = bpy.data.objects.new("Rig_" + vid, arm)
    coll = bpy.data.collections.new("C_" + vid)
    bpy.context.scene.collection.children.link(coll)
    coll.objects.link(rig)
    bpy.context.view_layer.update()
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for name, head, tail, parent, connect in BONES:
        eb = arm.edit_bones.new(name)
        eb.head = head
        eb.tail = tail
        eb.roll = 0.0
        if parent:
            eb.parent = arm.edit_bones[parent]
            eb.use_connect = connect
    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in rig.pose.bones:
        pb.rotation_mode = "QUATERNION"
    arm.display_type = "STICK"
    return rig


# ---------------------------------------------------------------- Posing
# Describe bone directions in armature space, solve FK, then convert to Blender pose bases.

class Poser:
    def __init__(self, rig):
        self.rig = rig
        self.rest = {b.name: b.matrix_local.copy() for b in rig.data.bones}
        self.parent = {b.name: (b.parent.name if b.parent else None) for b in rig.data.bones}
        self.length = {b.name: b.length for b in rig.data.bones}
        self.order = [b.name for b in rig.data.bones]   # Parents precede children.

    def solve(self, hips_offset=Vector(), hips_rot=Quaternion(), dirs=None, twist=None):
        """dirs maps bone names to armature-space directions; omitted bones preserve
        parent-relative rest directions. twist maps bones to extra local Quaternions, e.g. chest
        lean.
        """
        dirs = dirs or {}
        twist = twist or {}
        posed = {}
        for name in self.order:
            rest = self.rest[name]
            par = self.parent[name]
            if par is None:
                m = Matrix.Translation(hips_offset) @ Matrix.Translation(rest.translation) \
                    @ hips_rot.to_matrix().to_4x4() @ Matrix.Translation(-rest.translation) @ rest
            else:
                m = posed[par] @ self.rest[par].inverted() @ rest     # Follow the parent bone.
            if name in twist:
                t = m.translation.copy()
                m = Matrix.Translation(t) @ twist[name].to_matrix().to_4x4() @ Matrix.Translation(-t) @ m
            if name in dirs:
                cur = (m.to_3x3() @ Vector((0, 1, 0))).normalized()
                q = cur.rotation_difference(dirs[name].normalized())
                t = m.translation.copy()
                m = Matrix.Translation(t) @ q.to_matrix().to_4x4() @ Matrix.Translation(-t) @ m
            posed[name] = m
        return posed

    def tail(self, posed, name):
        return posed[name] @ Vector((0, self.length[name], 0))

    def apply(self, posed, frame):
        for name in self.order:
            pb = self.rig.pose.bones[name]
            rest = self.rest[name]
            par = self.parent[name]
            if par is None:
                basis = rest.inverted() @ posed[name]
            else:
                basis = (self.rest[par].inverted() @ rest).inverted() @ posed[par].inverted() @ posed[name]
            loc, rot, _ = basis.decompose()
            pb.rotation_quaternion = rot
            pb.keyframe_insert("rotation_quaternion", frame=frame)
            if not self.rig.data.bones[name].use_connect:
                pb.location = loc
                pb.keyframe_insert("location", frame=frame)


def ik(s, t, l1, l2, pole):
    """Two-bone IK from s to t; return elbow/knee position."""
    d_vec = t - s
    d = min(max(d_vec.length, abs(l1 - l2) + 1e-4), l1 + l2 - 1e-4)
    u = d_vec.normalized()
    a = (l1 * l1 + d * d - l2 * l2) / (2 * d)
    h = math.sqrt(max(l1 * l1 - a * a, 0.0))
    p = (pole - u * pole.dot(u)).normalized()
    return s + u * a + p * h


def pose(P, hips=Vector(), hips_rot=Quaternion(), lean=0.0, feet=None, breath=0.0):
    """Build a pose from hip translation, chest lean in degrees, and ankle targets in armature
    space; arms stay weapon-ready.
    """
    x, z = Vector((1, 0, 0)), Vector((0, 0, 1))
    square = {"spine": Quaternion(x, math.radians(-lean * 0.5)), "chest": Quaternion(x, math.radians(-lean * 0.5 - breath))}
    twist = {bone: q @ Quaternion(z, BLADE * 0.5) for bone, q in square.items()}
    twist["head"] = Quaternion(x, math.radians(lean * 0.7)) @ Quaternion(z, -BLADE)
    base = P.solve(hips, hips_rot, twist=twist)
    dirs = {}
    # Solve legs toward ankle targets with knees pointing forward.
    for side in ("L", "R"):
        hip = base[f"thigh.{side}"].translation
        ankle = feet[side]
        knee = ik(hip, ankle, P.length[f"thigh.{side}"], P.length[f"shin.{side}"],
                  Vector((0, 1, 0.1)))
        dirs[f"thigh.{side}"] = knee - hip
        dirs[f"shin.{side}"] = ankle - knee
        dirs[f"foot.{side}"] = Vector((0, 1, -0.45))
    # Rotate hand targets with the chest so the weapon follows the lean.
    chest_now = P.solve(hips, hips_rot, twist=square)["chest"] @ P.rest["chest"].inverted()
    for side, grip, pole in (("R", GRIP_R, Vector((0.9, -0.3, -0.8))), ("L", GRIP_L, Vector((-0.9, 0.0, -0.8)))):
        posed_tmp = P.solve(hips, hips_rot, twist=twist, dirs={})
        sh = posed_tmp[f"upper_arm.{side}"].translation
        target = chest_now @ grip
        elbow = ik(sh, target, P.length[f"upper_arm.{side}"], P.length[f"forearm.{side}"], chest_now.to_3x3() @ pole)
        dirs[f"upper_arm.{side}"] = elbow - sh
        dirs[f"forearm.{side}"] = target - elbow
        dirs[f"hand.{side}"] = Vector((0, 1, -0.15 if side == "R" else 0.1))   # Level, however far the chest leans.
    return P.solve(hips, hips_rot, dirs=dirs, twist=twist)


def stand_feet(spread=0.12, fwd_l=0.03, fwd_r=-0.03):
    return {"L": Vector((-spread, fwd_l, 0.1)), "R": Vector((spread, fwd_r, 0.1))}


# ---------------------------------------------------------------- Animations

def new_action(rig, name):
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    rig.animation_data_create()
    rig.animation_data.action = act
    return act


def anim_idle(P):
    n = 60
    for f in range(0, n + 1, 5):
        k = math.sin(2 * math.pi * f / n)
        P.apply(pose(P, hips=Vector((0, 0, -0.05 + 0.008 * k)), lean=6, feet=stand_feet(0.18, 0.13, -0.11),
                     breath=1.5 * k), f)
    return n


def anim_run(P):
    n = 18
    for f in range(n + 1):
        ph = 2 * math.pi * f / n
        feet = {}
        for side, sx, off in (("L", -1, 0.0), ("R", 1, math.pi)):
            a = ph + off
            y = 0.38 * math.sin(a)                                   # Forward/backward swing.
            lift = max(0.0, math.cos(a)) * 0.2                       # Lift the foot while swinging forward.
            feet[side] = Vector((0.11 * sx, y, 0.1 + lift))
        bob = -0.08 + 0.03 * abs(math.cos(ph))
        sway = Quaternion(Vector((0, 0, 1)), math.radians(6 * math.sin(ph)))
        P.apply(pose(P, hips=Vector((0, 0, bob)), hips_rot=sway, lean=12, feet=feet), f)
    return n


def anim_crouch(P):
    n = 60
    for f in range(0, n + 1, 10):
        k = math.sin(2 * math.pi * f / n)
        P.apply(pose(P, hips=Vector((0, -0.08, -0.4 + 0.006 * k)), lean=22, breath=k,
                     feet={"L": Vector((-0.13, 0.12, 0.1)), "R": Vector((0.13, -0.12, 0.1))}), f)
    return n


def anim_crouch_walk(P):
    n = 24
    for f in range(n + 1):
        ph = 2 * math.pi * f / n
        feet = {}
        for side, sx, off in (("L", -1, 0.0), ("R", 1, math.pi)):
            a = ph + off
            feet[side] = Vector((0.13 * sx, 0.25 * math.sin(a), 0.1 + max(0.0, math.cos(a)) * 0.1))
        P.apply(pose(P, hips=Vector((0, -0.08, -0.4 + 0.015 * abs(math.cos(ph)))), lean=22, feet=feet), f)
    return n


def anim_air(P):
    for f in (0, 10):
        P.apply(pose(P, hips=Vector((0, 0, 0.02)), lean=8,
                     feet={"L": Vector((-0.1, 0.18, 0.4)), "R": Vector((0.1, -0.12, 0.3))}), f)
    return 10


ANIMS = [("idle", anim_idle), ("run", anim_run), ("crouch", anim_crouch),
         ("crouch_walk", anim_crouch_walk), ("air", anim_air)]


def add_weapon_mount(rig, P):
    """WeaponMount aligns with the right-hand grip and +Y in the weapon-ready pose; store its
    rest-pose transform.
    """
    hold = pose(P, feet=stand_feet())
    hand = "hand.R"
    want = Matrix.Translation(GRIP_R)                                 # Weapon-ready grip position without rotation.
    rest_world = rig.matrix_world @ P.rest[hand] @ hold[hand].inverted() @ want   # Restore the rest pose.
    e = bpy.data.objects.new("WeaponMount", None)
    e.empty_display_type = "SINGLE_ARROW"
    e.empty_display_size = 0.15
    rig.users_collection[0].objects.link(e)
    e.parent = rig
    e.parent_type = "BONE"
    e.parent_bone = hand
    bpy.context.view_layer.update()
    e.matrix_world = rest_world
