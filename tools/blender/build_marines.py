"""Build the armored soldiers and export them for the game:
blender -b --factory-startup -P tools/blender/build_marines.py -- [assault ...] [--size 2048] [--draft]

Writes models/characters/<id>.glb (skinned body, skeleton, animations, WeaponMount), <id>_gibs.glb (one piece per
bone) and the baked textures in models/characters/textures/. The armor and helmets are in character_armor.py, the
undersuit in character_body.py, the rig, poses and animations in character_rig.py.
"""
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import character_armor  # noqa: E402
import character_rig as rigs  # noqa: E402
import hardsurface as hs  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "models", "characters")
VARIANTS = character_armor.VARIANTS


# ---------------------------------------------------------------- Export

def gltf(path, scene, **kw):
    with bpy.context.temp_override(scene=scene):
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_active_scene=True, export_apply=False,
                                  export_yup=True, export_cameras=False, export_lights=False, export_extras=False,
                                  export_materials="EXPORT", export_image_format="NONE", **kw)


def main_bone(face, deform):
    """Vertex-group index with the most weight on a face."""
    total = {}
    for v in face.verts:
        for b, w in v[deform].items():
            total[b] = total.get(b, 0.0) + w
    return max(total, key=total.get)


def export(vid, size, draft):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.preferences.addon_enable(module="cycles")
    scene = bpy.context.scene
    scene.render.fps = rigs.FPS
    k = hs.Kit()
    VARIANTS[vid](k)
    names = [b[0] for b in rigs.BONES]
    body = k.build("Body", names)
    hs.bake(body, vid, os.path.join(OUT, "textures"), size, draft)
    if "team" in body.data.materials and "glow" in body.data.materials:
        body.data.materials["glow"].name = "team_glow"
    tris = hs.triangles(body)

    rig = rigs.build_rig(vid)
    rig.name = "Rig"
    poser = rigs.Poser(rig)
    rigs.add_weapon_mount(rig, poser)
    mount_world = next(o for o in bpy.data.objects if o.name == "WeaponMount").matrix_world.copy()

    # Gibs: the same mesh and UVs cut by bone, each with its origin at the rest-pose bone head.
    gscene = bpy.data.scenes.new("gibs")
    root = bpy.data.objects.new(vid + "_gibs", None)
    gscene.collection.objects.link(root)
    import bmesh
    for i, bone in enumerate(names):
        bm = bmesh.new()
        bm.from_mesh(body.data)
        d = bm.verts.layers.deform.verify()
        # Cut by face so skin that blends across a joint leaves no gap between two pieces.
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if main_bone(f, d) != i], context="FACES")
        if not bm.verts:
            bm.free()
            continue
        head = rig.data.bones[bone].head_local
        bmesh.ops.translate(bm, verts=bm.verts[:], vec=-head)
        me = bpy.data.meshes.new(f"{vid}_gib_{bone}")
        bm.verts.layers.deform.remove(d)
        bm.to_mesh(me)
        bm.free()
        for m in body.data.materials:
            me.materials.append(m)
        g = bpy.data.objects.new(bone, me)
        g.location = head
        g.parent = root
        gscene.collection.objects.link(g)
    gltf(os.path.join(OUT, vid + "_gibs.glb"), gscene, export_animations=False)
    for o in list(gscene.collection.objects):
        bpy.data.objects.remove(o)
    bpy.data.scenes.remove(gscene)

    for name, fn in rigs.ANIMS:
        rigs.new_action(rig, name)
        fn(poser)
    rig.data.pose_position = "REST"
    bpy.context.view_layer.update()
    bpy.data.objects["WeaponMount"].matrix_world = mount_world
    body.parent = rig
    body.modifiers.new("Armature", "ARMATURE").object = rig
    rig.data.pose_position = "POSE"
    bpy.context.view_layer.update()
    gltf(os.path.join(OUT, vid + ".glb"), scene, export_skins=True, export_animations=True,
         export_animation_mode="ACTIONS", export_force_sampling=True, export_frame_step=1)
    print(f"MARINE {vid}: {tris} triangles, {len(k.parts)} parts")


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    size = int(args[args.index("--size") + 1]) if "--size" in args else 2048
    ids = [a for a in args if a in VARIANTS] or list(VARIANTS)
    for v in ids:
        export(v, size, "--draft" in args)
