"""
render_interior.py - review renders of a code-built interior (Coil Station).

The Roblox builders run outside Studio on a mock API
(tools/luau-smoke/dump_interior.luau), which prints every part and light.
This script rebuilds those parts in Blender, gives them the library
materials they will have after the material import (docs/ASSET_IMPORT.md,
step B), and renders fixed review cameras with Cycles.

It is a preview, not the Roblox renderer: light falloff, bloom, exposure and
shadows differ. Use it to check layout, composition and material read.

Usage (from the repo root):
  luaurun tools/luau-smoke/dump_interior.luau > /tmp/interior.tsv
  python tools/blender/render_interior.py /tmp/interior.tsv out_dir [--fast]
"""

import json
import math
import os
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
TEXTURES = os.path.join(ROOT, "assets", "textures")
ORIGIN = Vector((-1500, 40, 200))  # InteriorPoi ORIGIN (Roblox world)

# Same mapping as SciFiKit.libraryMaterial + MaterialLibrary tints.
BAND = (196, 58, 48)
TINTED = {"PaintedPanel", "TechFabric"}


def library_name(material, rgb):
    if material in ("SmoothPlastic", "Plastic"):
        return "PaintedPanel"
    if material == "DiamondPlate":
        return "FloorPlate"
    if material == "Fabric":
        return "TechFabric"
    if material in ("Rubber", "Concrete"):
        return material
    if material == "Metal":
        return "PaintedPanel" if rgb == BAND else "RawSteel"
    return None


# Roblox (X right, Y up, Z back) -> Blender (Z up): (x, y, z) -> (x, -z, y)
M = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))


def to_blender(position, rotation):
    """Part CFrame -> matrix taking Roblox part-local points to Blender world."""
    m = (M @ rotation).to_4x4()
    m.translation = M @ position
    return m


def design(x, y, z):
    """Hall-local Roblox coords (relative to ORIGIN) -> Blender."""
    return M @ (ORIGIN + Vector((x, y, z)))


def read(path):
    parts, lights = [], []
    for line in open(path):
        f = line.rstrip("\n").split("\t")
        if f[0] == "PART":
            n = list(map(float, f[2:20]))
            parts.append(
                {
                    "name": f[1],
                    "pos": Vector(n[0:3]),
                    "rot": Matrix((n[3:6], n[6:9], n[9:12])),
                    "size": Vector(n[12:15]),
                    "rgb": tuple(round(c * 255) for c in n[15:18]),
                    "material": f[20],
                    "transparency": float(f[21]),
                    "shape": f[22],
                }
            )
        elif f[0] == "LIGHT":
            n = list(map(float, f[2:10]))
            lights.append({"kind": f[1], "pos": Vector(n[0:3]), "color": n[3:6], "range": n[6], "brightness": n[7]})
    return parts, lights


def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def image(path):
    img = bpy.data.images.load(path, check_existing=True)
    return img


def make_material(key, lib, rgb, material, transparency, studs_per_tile):
    mat = bpy.data.materials.new(key)
    mat.use_nodes = True
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    bsdf = nodes["Principled BSDF"]
    color = [srgb_to_linear(c / 255) for c in rgb] + [1]
    if material == "Neon":
        nodes.remove(bsdf)
        emit = nodes.new("ShaderNodeEmission")
        emit.inputs["Color"].default_value = color
        emit.inputs["Strength"].default_value = 6.0
        links.new(emit.outputs[0], nodes["Material Output"].inputs["Surface"])
        return mat
    if material == "Glass":
        bsdf.inputs["Base Color"].default_value = color
        bsdf.inputs["Transmission Weight"].default_value = 1.0
        bsdf.inputs["Roughness"].default_value = 0.05
        bsdf.inputs["IOR"].default_value = 1.2
        return mat
    if lib and os.path.isdir(os.path.join(TEXTURES, lib)):
        coord = nodes.new("ShaderNodeTexCoord")
        mapping = nodes.new("ShaderNodeMapping")
        mapping.inputs["Scale"].default_value = (1 / studs_per_tile,) * 3
        links.new(coord.outputs["Object"], mapping.inputs["Vector"])

        def tex(kind, non_color):
            node = nodes.new("ShaderNodeTexImage")
            node.image = image(os.path.join(TEXTURES, lib, f"{lib}_{kind}.png"))
            node.projection = "BOX"
            node.projection_blend = 0.2
            if non_color:
                node.image.colorspace_settings.name = "Non-Color"
            links.new(mapping.outputs[0], node.inputs["Vector"])
            return node

        base = tex("Color", False)
        if lib in TINTED:
            mix = nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.blend_type = "MULTIPLY"
            mix.inputs["Factor"].default_value = 1.0
            links.new(base.outputs["Color"], mix.inputs["A"])
            mix.inputs["B"].default_value = color
            links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
        else:
            links.new(base.outputs["Color"], bsdf.inputs["Base Color"])
        links.new(tex("Roughness", True).outputs["Color"], bsdf.inputs["Roughness"])
        links.new(tex("Metalness", True).outputs["Color"], bsdf.inputs["Metallic"])
        nmap = nodes.new("ShaderNodeNormalMap")
        links.new(tex("Normal", True).outputs["Color"], nmap.inputs["Color"])
        links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    else:
        bsdf.inputs["Base Color"].default_value = color
        bsdf.inputs["Roughness"].default_value = 0.5
        bsdf.inputs["Metallic"].default_value = 0.6 if material in ("Metal", "CorrodedMetal") else 0.0
    if transparency > 0:
        bsdf.inputs["Alpha"].default_value = 1 - transparency
    return mat


def add_shape(bm, part, matrix, mat_index):
    shape = part["shape"]
    sx, sy, sz = part["size"]
    if shape == "Cylinder":
        geom = bmesh.ops.create_cone(bm, cap_ends=True, segments=20, radius1=1, radius2=1, depth=2)
        local = Matrix.Diagonal((sx / 2, sy / 2, sz / 2, 1)) @ Matrix.Rotation(math.pi / 2, 4, "Y")
    elif shape == "Ball":
        geom = bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=10, radius=1)
        local = Matrix.Diagonal((sx / 2, sy / 2, sz / 2, 1))
    elif shape == "Wedge":
        verts = [
            bm.verts.new(v)
            for v in [(-1, -1, -1), (-1, -1, 1), (-1, 1, 1), (1, -1, -1), (1, -1, 1), (1, 1, 1)]
        ]
        faces = [(0, 1, 2), (3, 5, 4), (0, 3, 4, 1), (1, 4, 5, 2), (0, 2, 5, 3)]
        new_faces = [bm.faces.new([verts[i] for i in f]) for f in faces]
        geom = {"verts": verts, "faces": new_faces}
        local = Matrix.Diagonal((sx / 2, sy / 2, sz / 2, 1))
    else:
        geom = bmesh.ops.create_cube(bm, size=2)
        local = Matrix.Diagonal((sx / 2, sy / 2, sz / 2, 1))
    verts = geom["verts"]
    bmesh.ops.transform(bm, matrix=matrix @ local, verts=verts)
    faces = {f for v in verts for f in v.link_faces}
    for f in faces:
        f.material_index = mat_index


def build(parts):
    specs = {s["name"]: s["studsPerTile"] for s in json.load(open(os.path.join(TEXTURES, "materials.json")))}
    bm = bmesh.new()
    materials, index = [], {}
    for p in parts:
        lib = library_name(p["material"], p["rgb"])
        tint = p["rgb"] if (lib is None or lib in TINTED) else None
        key = f"{lib or p['material']}|{tint}|{p['transparency']:.2f}"
        if key not in index:
            index[key] = len(materials)
            materials.append(
                make_material(key, lib, p["rgb"], p["material"], p["transparency"], specs.get(lib, 8))
            )
        add_shape(bm, p, to_blender(p["pos"], p["rot"]), index[key])
    mesh = bpy.data.meshes.new("Interior")
    bm.to_mesh(mesh)
    bm.free()
    for mat in materials:
        mesh.materials.append(mat)
    for poly in mesh.polygons:
        poly.use_smooth = False
    obj = bpy.data.objects.new("Interior", mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def add_lights(lights):
    for i, l in enumerate(lights):
        data = bpy.data.lights.new(f"L{i}", "POINT")
        # Roblox brightness/range -> watts; tuned by eye against Studio-like exposure.
        data.energy = l["brightness"] * l["range"] ** 2 * 2.2
        data.color = l["color"]
        data.shadow_soft_size = 0.4
        obj = bpy.data.objects.new(f"L{i}", data)
        obj.location = M @ l["pos"]
        bpy.context.scene.collection.objects.link(obj)


CAMERAS = {
    # name: (position, target) in hall-local Roblox coords, vertical FOV 70 (Roblox default)
    "01_corridor": ((0, 5.6, -78), (0, 7, -20)),
    "02_hall_entry": ((-3, 5.6, -44), (2, 9, 10)),
    "03_reactor": ((11, 5, -31), (0, 9, -16)),
    "04_catwalk": ((27, 15.6, 30), (-6, 6, -24)),
    "05_control_room": ((-50, 5.6, 10), (-10, 8, -14)),
}


def render(out_dir, fast):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24 if fast else 96
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 4
    scene.render.resolution_x = 960 if fast else 1600
    scene.render.resolution_y = 540 if fast else 900
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    world = bpy.data.worlds.new("World")
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.35, 0.45, 0.65, 1)
    bg.inputs["Strength"].default_value = 0.35
    scene.world = world
    os.makedirs(out_dir, exist_ok=True)
    for name, (pos, target) in CAMERAS.items():
        data = bpy.data.cameras.new(name)
        data.sensor_fit = "VERTICAL"
        data.angle_y = math.radians(70)
        data.clip_start = 0.1
        cam = bpy.data.objects.new(name, data)
        scene.collection.objects.link(cam)
        cam.location = design(*pos)
        cam.rotation_euler = (design(*target) - design(*pos)).to_track_quat("-Z", "Y").to_euler()
        scene.camera = cam
        scene.render.filepath = os.path.join(os.path.abspath(out_dir), name + ".png")
        bpy.ops.render.render(write_still=True)
        print("Rendered", scene.render.filepath, flush=True)


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    tsv, out_dir = args[0], args[1]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    parts, lights = read(tsv)
    build(parts)
    add_lights(lights)
    render(out_dir, "--fast" in sys.argv)


if __name__ == "__main__":
    main()
