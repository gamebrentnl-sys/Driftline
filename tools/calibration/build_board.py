"""
build_board.py - the material board of the renderer calibration room.

One FBX (assets/models/calibration/CalibrationBoard.fbx) with, per PBR
family from pbr_families.py, a smooth sphere (r 1.2) and a chamfered panel
(3.2 x 3.2 x 0.25) standing behind it. Each family is its own mesh
"<Family>_Baked" with its own material, so Studio's 3D Importer makes one
SurfaceAppearance per family with the four 2048 maps. UVs are scaled to the
family's real tile size, so the texture detail has a true physical scale
(textures repeat: SurfaceAppearance wraps UVs outside 0-1).

Design coordinates (studs, Y up, -Z = towards the viewer). Board origin is
the room floor under the middle family; families sit 4.5 studs apart along
X, sphere centre at y 4.2 (on a 3-stud pedestal built in Luau).

Also renders a Cycles neutral-light review of the board
(build/calibration/board.png) under a grey-studio light rig: one key,
one fill, grey floor; no bloom, standard view transform.

Run:  .venv/bin/python -I tools/calibration/build_board.py [--render]
"""

import argparse
import json
import math
import os
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "blender"))

import driftline_kit as kit  # noqa: E402

MATS = os.path.join(ROOT, "build", "calibration", "materials")
EXPORT = os.path.join(ROOT, "assets", "models", "calibration")
ORDER = ["PaintedSteel", "BrushedSteel", "DarkAnodized", "MattePolymer", "Rubber", "TechFabric", "Concrete"]
SPACING = 4.5
SPHERE_Y = 4.2
RADIUS = 1.2
PANEL = (3.2, 3.2, 0.25)


def family_material(name):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")

    def tex(kind, non_color):
        node = nt.nodes.new("ShaderNodeTexImage")
        node.image = bpy.data.images.load(os.path.join(MATS, f"{name}_{kind}.png"))
        if non_color:
            node.image.colorspace_settings.name = "Non-Color"
        return node

    nt.links.new(tex("Color", False).outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(tex("Roughness", True).outputs["Color"], bsdf.inputs["Roughness"])
    nt.links.new(tex("Metalness", True).outputs["Color"], bsdf.inputs["Metallic"])
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tex("Normal", True).outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def sphere(center, studs_per_tile):
    bm = bmesh.new()
    bm.loops.layers.uv.new("UVMap")
    bmesh.ops.create_uvsphere(bm, u_segments=64, v_segments=32, radius=RADIUS, calc_uvs=True)
    me = bpy.data.meshes.new("s")
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    # Blender's sphere is Z-up; turn it to design Y-up, then scale the UVs to
    # real size: U spans the circumference, V half of it.
    me.transform(Matrix.Rotation(math.radians(-90), 4, "X"))
    me.transform(Matrix.Translation(Vector(center)))
    circ = 2 * math.pi * RADIUS
    for loop in me.uv_layers[0].data:
        loop.uv = (loop.uv[0] * circ / studs_per_tile, loop.uv[1] * circ * 0.5 / studs_per_tile)
    return me


def panel(center, studs_per_tile):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(PANEL), verts=bm.verts)
    bevel_edges = [e for e in bm.edges]
    bmesh.ops.bevel(bm, geom=bevel_edges, offset=0.05, segments=3, profile=0.5, affect="EDGES")
    bmesh.ops.translate(bm, vec=Vector(center), verts=bm.verts)
    uv = bm.loops.layers.uv.new("UVMap")
    for f in bm.faces:
        n = f.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        for loop in f.loops:
            co = loop.vert.co
            if ax == 0:
                u, v = co.z, co.y
            elif ax == 1:
                u, v = co.x, co.z
            else:
                u, v = co.x, co.y
            loop[uv].uv = (u / studs_per_tile, v / studs_per_tile)
    me = bpy.data.meshes.new("p")
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = False
    return me


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    with open(os.path.join(MATS, "families.json")) as f:
        meta = json.load(f)
    objects, stats = [], {}
    for i, name in enumerate(ORDER):
        x = -(i - (len(ORDER) - 1) / 2) * SPACING
        studs = meta[name]["studs"]
        bm = bmesh.new()
        for me in (sphere((x, SPHERE_Y, 0), studs), panel((x, SPHERE_Y, 1.9), studs)):
            bm.from_mesh(me)
            bpy.data.meshes.remove(me)
        me = bpy.data.meshes.new(f"{name}_Baked")
        bm.to_mesh(me)
        bm.free()
        me.materials.append(family_material(name))
        obj = bpy.data.objects.new(f"{name}_Baked", me)
        bpy.context.scene.collection.objects.link(obj)
        objects.append(obj)
        stats[name] = sum(len(p.vertices) - 2 for p in me.polygons)
    markers = [kit.marker("Root", (0, 0, 0)), kit.marker("Front", (0, 0, -1)), kit.marker("Top", (0, 1, 0))]
    kit.to_blender_space(objects + markers)
    os.makedirs(EXPORT, exist_ok=True)
    path = os.path.join(EXPORT, "CalibrationBoard.fbx")
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects + markers:
        o.select_set(True)
    bpy.ops.export_scene.fbx(
        filepath=path,
        use_selection=True,
        object_types={"MESH"},
        axis_forward="-Z",
        axis_up="Y",
        path_mode="COPY",
        embed_textures=True,
        mesh_smooth_type="FACE",
        add_leaf_bones=False,
        bake_anim=False,
    )
    for o in markers:
        bpy.data.objects.remove(o)
    print(f"[board] wrote {path}: {stats} ({os.path.getsize(path) / 1e6:.1f} MB)")
    return objects


def render(objects):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 64
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 1920, 640
    scene.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.08, 0.08, 0.08, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.0
    bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, 0))
    floor = bpy.context.object
    fm = bpy.data.materials.new("floor")
    fm.use_nodes = True
    fm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.18, 0.18, 0.18, 1)
    fm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.8
    floor.data.materials.append(fm)
    # pedestals (grey) like the room
    for i in range(len(ORDER)):
        x = -(i - (len(ORDER) - 1) / 2) * SPACING
        bpy.ops.mesh.primitive_cube_add(size=1, location=(x, 0, 1.5))
        ped = bpy.context.object
        ped.scale = (2.0, 2.0, 3.0)
        ped.data.materials.append(fm)
    key = bpy.data.lights.new("key", "AREA")
    key.energy = 5000
    key.size = 6
    ko = bpy.data.objects.new("key", key)
    ko.location = (-12, 16, 14)
    ko.rotation_euler = Vector((12, -16, -10)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(ko)
    fill = bpy.data.lights.new("fill", "AREA")
    fill.energy = 1200
    fill.size = 10
    fo = bpy.data.objects.new("fill", fill)
    fo.location = (16, 12, 6)
    fo.rotation_euler = Vector((-16, -12, -2)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(fo)
    cam = bpy.data.cameras.new("cam")
    cam.lens = 50
    co = bpy.data.objects.new("cam", cam)
    co.location = (0, 44, 9)
    co.rotation_euler = Vector((0, -44, -5)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(co)
    scene.camera = co
    out = os.path.join(ROOT, "build", "calibration", "board.png")
    scene.render.filepath = out
    bpy.ops.render.render(write_still=True)
    print(f"[board] rendered {out}")


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    p = argparse.ArgumentParser()
    p.add_argument("--render", action="store_true")
    a = p.parse_args(argv)
    objs = build()
    if a.render:
        # back to Z-up for the render: the export transformed mesh data already
        render(objs)
