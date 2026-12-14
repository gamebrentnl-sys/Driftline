"""Dress the CC0 Kestrel study against the supplied official character sheets.

Run with Blender on the Study.blend produced by fit.py and tailor.py. The input
images stay outside the repository; this script authors original rigged pieces.
"""

import math
import sys
from pathlib import Path

import bpy
import bmesh
import numpy as np
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/models/character"
MAPS = OUT / "textures"
MAPS.mkdir(parents=True, exist_ok=True)
sys.path.insert(0, str(ROOT / "tools/blender"))
import human_base as hb  # noqa: E402

rig = next(obj for obj in bpy.context.scene.objects if obj.type == "ARMATURE")


def write_map(name, kind, pixels):
    height, width = pixels.shape[:2]
    image = bpy.data.images.new(f"Bible_{name}_{kind}", width=width, height=height, alpha=True)
    if pixels.shape[2] == 3:
        pixels = np.dstack((pixels, np.ones((height, width), dtype=np.float32)))
    image.pixels.foreach_set(pixels.astype(np.float32).ravel())
    image.filepath_raw = str(MAPS / f"{name}_{kind}.png")
    image.file_format = "PNG"
    image.save()
    return image


def surface(name, rgb, roughness, metalness, cloth=False):
    size = 256
    y, x = np.mgrid[:size, :size]
    rng = np.random.default_rng(sum(ord(ch) for ch in name) + 129)
    grain = rng.normal(0, 0.025, (size, size)).astype(np.float32)
    if cloth:
        relief = 0.07 * np.sin(x * 1.34) * np.sin(y * 1.15) + grain
    else:
        relief = grain + 0.017 * np.sin(x * 0.11 + y * 0.08)
    base = np.array(rgb, dtype=np.float32) / 255.0
    albedo = np.clip(base[None, None, :] * (1 + relief[:, :, None]), 0, 1)
    ry, rx = np.gradient(relief)
    normal = np.stack((-rx * 1.7, ry * 1.7, np.ones_like(rx)), axis=2)
    normal /= np.linalg.norm(normal, axis=2, keepdims=True)
    normal = (normal + 1) * 0.5
    color_image = write_map(name, "Color", albedo)
    normal_image = write_map(name, "Normal", normal)
    rough_image = write_map(name, "Roughness", np.repeat(np.clip(roughness + relief * 0.12, 0, 1)[:, :, None], 3, 2))
    metal_image = write_map(name, "Metalness", np.full((size, size, 3), metalness, dtype=np.float32))
    mat = bpy.data.materials.new(f"Bible_{name}")
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    link = mat.node_tree.links.new
    bsdf = nodes.get("Principled BSDF")
    for image, input_name, is_normal in (
        (color_image, "Base Color", False),
        (rough_image, "Roughness", False),
        (metal_image, "Metallic", False),
        (normal_image, "Normal", True),
    ):
        tex = nodes.new("ShaderNodeTexImage")
        tex.image = image
        if image != color_image:
            image.colorspace_settings.name = "Non-Color"
        if is_normal:
            converter = nodes.new("ShaderNodeNormalMap")
            converter.inputs["Strength"].default_value = 0.42
            link(tex.outputs["Color"], converter.inputs["Color"])
            link(converter.outputs["Normal"], bsdf.inputs[input_name])
        else:
            link(tex.outputs["Color"], bsdf.inputs[input_name])
    return mat


fabric = surface("Scarf", (36, 76, 82), 0.82, 0, cloth=True)
hair = surface("Auburn", (112, 45, 28), 0.65, 0, cloth=True)
frame = surface("GoggleFrame", (47, 51, 53), 0.52, 0.12)
lens = surface("GoggleLens", (118, 79, 39), 0.19, 0.42)
hardware = surface("Hardware", (158, 118, 43), 0.36, 0.76)


def authored(name, points, faces, mat, bone, bevel=0):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(points, [], faces)
    mesh.materials.append(mat)
    mesh.validate(clean_customdata=False)
    mesh.update()
    uv = mesh.uv_layers.new(name="UVMap")
    for polygon in mesh.polygons:
        polygon.use_smooth = True
        for loop_index in polygon.loop_indices:
            point = mesh.vertices[mesh.loops[loop_index].vertex_index].co
            uv.data[loop_index].uv = (point.x * 1.7 + point.y * 0.8, point.z * 1.7 + point.y * 0.5)
    obj = bpy.data.objects.new("Body_" + name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    if bevel:
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        modifier = obj.modifiers.new("Soft manufactured edge", "BEVEL")
        modifier.width = bevel
        modifier.segments = 2
        bpy.ops.object.modifier_apply(modifier=modifier.name)
    obj.vertex_groups.new(name=bone).add(list(range(len(mesh.vertices))), 1, "REPLACE")
    obj.parent = rig
    obj.modifiers.new("R15 skin", "ARMATURE").object = rig
    return obj


def tube(name, path, radius, mat, bone, segments=8):
    points = []
    for index, value in enumerate(path):
        center = Vector(value)
        direction = Vector(path[min(index + 1, len(path) - 1)]) - Vector(path[max(0, index - 1)])
        direction.normalize()
        helper = Vector((0, 0, 1)) if abs(direction.z) < 0.9 else Vector((0, 1, 0))
        side = direction.cross(helper).normalized()
        up = direction.cross(side).normalized()
        for step in range(segments):
            angle = 2 * math.pi * step / segments
            points.append(center + radius * (math.cos(angle) * side + math.sin(angle) * up))
    faces = []
    for ring in range(len(path) - 1):
        for side in range(segments):
            a = ring * segments + side
            b = ring * segments + (side + 1) % segments
            faces.append((a, b, b + segments, a + segments))
    faces.extend((tuple(reversed(range(segments))), tuple(range((len(path) - 1) * segments, len(path) * segments))))
    return authored(name, points, faces, mat, bone)


# The old ponytail extends down the back. Keep the fitted hairline and replace
# the trailing hair with a compact, wound bun and a few independent loose locks.
old_hair = bpy.data.objects["Body_Hair"]
bm = bmesh.new()
bm.from_mesh(old_hair.data)
bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < 2.17], context="VERTS")
bm.to_mesh(old_hair.data)
bm.free()
old_hair.data.update()
hair_mat = bpy.data.materials.get("Hair")
if hair_mat:
    bsdf = hair_mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = 0.69


def recolor_existing(material_name, output_name, transform):
    mat = bpy.data.materials[material_name]
    source = next(node.image for node in mat.node_tree.nodes if node.type == "TEX_IMAGE" and node.image)
    rgba = np.empty(len(source.pixels), dtype=np.float32)
    source.pixels.foreach_get(rgba)
    rgba = rgba.reshape(source.size[1], source.size[0], 4)
    rgba[:, :, :3] = transform(rgba[:, :, :3])
    image = write_map(output_name, "Color", rgba)
    tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = image
    mat.node_tree.links.new(tex.outputs["Color"], mat.node_tree.nodes.get("Principled BSDF").inputs["Base Color"])


recolor_existing("Skin", "SkinWarm", lambda rgb: np.clip(rgb * np.array([0.78, 0.68, 0.61]), 0, 1))
recolor_existing("Hair", "HairAuburn", lambda rgb: np.clip(np.mean(rgb, axis=2)[:, :, None] * np.array([0.89, 0.36, 0.19]), 0, 1))

center = Vector((0, -0.27, 2.47))
points = [center + Vector((0, -0.13, 0))]
for ring, radius in enumerate((0.05, 0.12, 0.17), start=1):
    for i in range(28):
        angle = 2 * math.pi * i / 28
        radial = radius * (1 + 0.07 * math.sin(7 * angle + ring))
        points.append(center + Vector((radial * math.cos(angle), -0.13 + ring * 0.043, radial * math.sin(angle) * 0.8)))
faces = []
for i in range(28):
    faces.append((0, 1 + i, 1 + (i + 1) % 28))
for ring in range(2):
    for i in range(28):
        a = 1 + ring * 28 + i
        b = 1 + ring * 28 + (i + 1) % 28
        faces.append((a, a + 28, b + 28, b))
authored("HairBun", points, faces, hair, "Head")
for strand in range(9):
    phase = 2 * math.pi * strand / 9
    path = []
    for step in range(20):
        t = step / 19
        radius = 0.03 + t * 0.13
        angle = phase + 1.7 * math.pi * t
        path.append((radius * math.cos(angle), -0.40 + t * 0.12, 2.47 + radius * math.sin(angle) * 0.8))
    tube(f"BunLock{strand:02}", path, 0.006, hair, "Head", 6)
for sign in (-1, 1):
    tube(f"LooseLock{sign}", [(sign * 0.20, 0.31, 2.53), (sign * 0.29, 0.34, 2.43), (sign * 0.36, 0.28, 2.34), (sign * 0.38, 0.20, 2.30)], 0.008, hair, "Head")


# Wrinkled, rolled scarf sits over the flight jacket, with a folded end on the
# left. It remains a separate skinned cloth surface rather than painted color.
points = []
count = 40
for ring, (height, rx, ry) in enumerate(((1.41, 0.33, 0.28), (1.51, 0.39, 0.32), (1.61, 0.37, 0.30), (1.69, 0.32, 0.26))):
    for i in range(count):
        angle = 2 * math.pi * i / count
        fold = 0.033 * math.sin(5 * angle + ring * 1.2) + 0.013 * math.sin(12 * angle - ring)
        points.append((rx * math.cos(angle), 0.05 + ry * math.sin(angle) + 0.017 * math.sin(6 * angle), height + fold))
faces = []
for ring in range(3):
    for i in range(count):
        a = ring * count + i
        b = ring * count + (i + 1) % count
        faces.append((a, b, b + count, a + count))
scarf = authored("ScarfWrap", points, faces, fabric, "UpperTorso")
tail = [(-0.30, 0.17, 1.59), (-0.36, 0.16, 1.53), (-0.41, 0.13, 1.45), (-0.43, 0.10, 1.37), (-0.40, 0.08, 1.32)]
points = []
for index, p in enumerate(tail):
    for side in (-1, 1):
        points.append((p[0], p[1] + side * (0.017 + index * 0.004), p[2] + side * (0.105 - index * 0.011)))
authored("ScarfTail", points, [(i, i + 1, i + 3, i + 2) for i in range(0, len(points) - 2, 2)], fabric, "UpperTorso")


# Two convex lens housings, metal rims, central bridge and a flexible headband.
for sign, label in ((-1, "L"), (1, "R")):
    cx = sign * 0.142
    cy = 0.37
    cz = 2.405
    ring_points = []
    for y_offset, rx, rz in ((0.0, 0.132, 0.076), (0.027, 0.119, 0.064), (0.039, 0.106, 0.053)):
        for i in range(32):
            angle = 2 * math.pi * i / 32
            ring_points.append((cx + rx * math.cos(angle), cy + y_offset - 0.022 * math.cos(angle), cz + rz * math.sin(angle)))
    faces = []
    for ring in range(2):
        for i in range(32):
            a = ring * 32 + i
            b = ring * 32 + (i + 1) % 32
            faces.append((a, b, b + 32, a + 32))
    authored("GoggleRim" + label, ring_points, faces, frame, "Head", 0.004)
    lens_points = [(cx, cy + 0.062, cz)] + ring_points[64:96]
    authored("GoggleLens" + label, lens_points, [(0, 1 + i, 1 + (i + 1) % 32) for i in range(32)], lens, "Head")
    tube("GoggleTemple" + label, [(sign * 0.263, 0.34, 2.42), (sign * 0.36, 0.13, 2.43), (sign * 0.33, -0.10, 2.46)], 0.017, frame, "Head")
tube("GoggleBridge", [(-0.019, 0.408, 2.415), (0, 0.423, 2.43), (0.019, 0.408, 2.415)], 0.013, hardware, "Head")
tube("GoggleStrap", [(-0.33, -0.08, 2.46), (-0.24, -0.30, 2.51), (0, -0.38, 2.54), (0.24, -0.30, 2.51), (0.33, -0.08, 2.46)], 0.026, frame, "Head")

bpy.ops.file.pack_all()
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(OUT / "KestrelArtBible.blend"), compress=True)

parts = [obj for obj in bpy.context.scene.objects if obj.type == "MESH" and obj.name.startswith("Body_")]
fbx = OUT / "KestrelArtBible.fbx"
print(hb.export_skinned_fbx(str(fbx), parts, rig, report_path=str(OUT / "weights.txt")))
problems = hb.check_fbx_roundtrip(str(fbx), rig.data.bones.keys())
assert not problems, problems
print(f"Exported {len(parts)} rigged pieces; R15 roundtrip OK")
