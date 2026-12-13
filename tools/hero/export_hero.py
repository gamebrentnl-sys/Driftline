"""
export_hero.py - after bake_hero.bake(): write the Roblox FBX (meshes named <Group>_<Look>, markers,
textures embedded, triangulated) and the quality-gate images (renders,
UV layouts) for docs/benchmark/HERO_ASSETS.md.
"""

import os

import bmesh
import bpy
from mathutils import Vector

ROBLOX_NAMES = {
    "Paint_White": "PaintWhite_Baked",
    "Paint_Dark": "PaintDark_Baked",
    "Paint_Accent": "PaintAccent_Baked",
    "Metal": "Metal_Baked",
    "Rubber": "Rubber_Baked",
    "Glow": "White_Glow",
}


def export_fbx(name, joined, out_dir, front=(0, -1, 0)):
    coll = bpy.data.collections.get(name + "Export") or bpy.data.collections.new(name + "Export")
    if coll.name not in bpy.context.scene.collection.children:
        bpy.context.scene.collection.children.link(coll)
    coll.hide_viewport = False
    for o in list(coll.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    exp = []
    for k, src in joined.items():
        o = src.copy()
        o.data = src.data.copy()
        o.name = o.data.name = ROBLOX_NAMES[k]
        if "Tile" in o.data.uv_layers:
            o.data.uv_layers.remove(o.data.uv_layers["Tile"])
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.triangulate(bm, faces=bm.faces, quad_method="FIXED", ngon_method="EAR_CLIP")
        bm.to_mesh(o.data)
        bm.free()
        coll.objects.link(o)
        exp.append(o)

    def marker(mname, pos):
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=0.03)
        bmesh.ops.translate(bm, verts=bm.verts, vec=Vector(pos))
        me = bpy.data.meshes.new(mname)
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new(mname, me)
        coll.objects.link(ob)
        return ob

    exp += [marker("Marker_Root", (0, 0, 0)), marker("Marker_Front", front), marker("Marker_Top", (0, 0, 1))]
    bpy.ops.object.select_all(action="DESELECT")
    for o in exp:
        o.select_set(True)
    bpy.context.view_layer.objects.active = exp[0]
    path = os.path.join(out_dir, f"{name}.fbx")
    bpy.ops.export_scene.fbx(
        filepath=path, use_selection=True, object_types={"MESH"}, axis_forward="-Z", axis_up="Y",
        path_mode="COPY", embed_textures=True, mesh_smooth_type="FACE", add_leaf_bones=False,
        bake_anim=False, use_tspace=True,
    )
    tris = {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in exp if not o.name.startswith("Marker")}
    coll.hide_render = True
    coll.hide_viewport = True
    return path, tris


def gate(joined, out_dir, shots):
    g = os.path.join(out_dir, "gate")
    os.makedirs(g, exist_ok=True)
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = 1920, 1080
    sc.cycles.samples = 128
    sc.cycles.use_denoising = True
    cam = sc.camera
    keep = (cam.location.copy(), cam.rotation_euler.copy(), cam.data.lens)
    for name, (loc, aim, lens) in shots.items():
        cam.location = loc
        cam.rotation_euler = (Vector(aim) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        cam.data.lens = lens
        sc.render.filepath = os.path.join(g, name + ".png")
        bpy.ops.render.render(write_still=True)
    cam.location, cam.rotation_euler, cam.data.lens = keep
    for k, o in joined.items():
        if k == "Glow":
            continue
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        o.data.uv_layers.active = o.data.uv_layers["Atlas"]
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.export_layout(filepath=os.path.join(g, f"uv_{k}.png"), size=(1024, 1024), opacity=0.25, export_all=True)
        bpy.ops.object.mode_set(mode="OBJECT")
    return sorted(os.listdir(g))
