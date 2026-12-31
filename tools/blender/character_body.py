"""Continuous bodies for characters: a smooth undersuit that bends at the joints, unlike the rigid armor on top.

body() fuses lofted volumes into one skin with a voxel remesh, smooths it and reduces it to a triangle budget. The
weight functions blend between neighboring bones around each joint of character_rig.BONES; hard parts keep one bone.
"""
import bmesh
import bpy
from mathutils import Vector

import character_rig as rigs


def smooth(lo, hi, v):
    t = min(max((v - lo) / (hi - lo), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def chain(z, joints):
    """Weights along a vertical chain: joints = [(z, half width, bone above, bone below), ...] from top to bottom."""
    out = {joints[0][2]: 1.0}
    for joint, half, above, below in joints:
        k = 1.0 - smooth(joint - half, joint + half, z)
        if k <= 0.0:
            break
        w = out.pop(above)
        if k < 1.0:
            out[above] = w * (1.0 - k)
        out[below] = w * k
    return out


def torso_weights(v):
    """Neck to ankles. The pelvis splits into the two thighs, softly across the middle."""
    spine = chain(v.z, [(1.43, 0.03, "neck", "chest"), (1.18, 0.06, "chest", "spine"), (1.03, 0.05, "spine", "hips")])
    if v.z > 1.0:
        return spine
    s = "L" if v.x < 0 else "R"
    leg = chain(v.z, [(0.895, 0.075, "hips", f"thigh.{s}"), (0.51, 0.05, f"thigh.{s}", f"shin.{s}"), (0.1, 0.03, f"shin.{s}", f"foot.{s}")])
    inner = smooth(0.0, 0.035, abs(v.x))              # The crotch stays with the hips.
    if v.z > 0.8 and inner < 1.0:
        leg = {b: w * inner for b, w in leg.items()}
        leg["hips"] = leg.get("hips", 0.0) + 1.0 - inner
    return {b: w for b, w in leg.items() if w > 1e-4}


def arm_weights(s):
    def fn(v):
        return chain(v.z, [(1.4, 0.03, f"shoulder.{s}", f"upper_arm.{s}"), (rigs.ELBOW, 0.04, f"upper_arm.{s}", f"forearm.{s}"),
                           (rigs.WRIST, 0.02, f"forearm.{s}", f"hand.{s}")])
    return fn


def body(k, volumes, role, bone, triangles, voxel=0.0075, relax=6):
    """Fuse the parts of the Kit volumes into one skin and add it to k."""
    ob = volumes.build("volumes")
    for name, kind, settings in (("Fuse", "REMESH", dict(mode="VOXEL", voxel_size=voxel)),
                                 ("Relax", "SMOOTH", dict(iterations=relax, factor=0.5))):
        m = ob.modifiers.new(name, kind)
        for key, value in settings.items():
            setattr(m, key, value)
    dense = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    count = sum(len(p.vertices) - 2 for p in dense.polygons)
    ob.modifiers.new("Reduce", "DECIMATE").ratio = min(1.0, triangles / count)
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bm = bmesh.new()
    bm.from_mesh(me)
    k.add([Vector(v.co) for v in bm.verts], [[v.index for v in f.verts] for f in bm.faces], role, bone=bone)
    bm.free()
    bpy.data.objects.remove(ob)
    for mesh in (dense, me):
        bpy.data.meshes.remove(mesh)
