"""
prop_baker.py - turns a kit prop built from many primitives into game-ready
meshes with ONE baked PBR texture set.

How it works:
  1. Each primitive is registered with a library material from
     assets/textures (PaintedPanel, RawSteel, FloorPlate, ...) and an
     optional tint (painted / fabric sets are tinted by color, like
     Part.Color tints a MaterialVariant in Roblox).
  2. `bake_body` applies modifiers, merges everything into one mesh with a
     "Tile" UV (box projection, 1 UV unit = studsPerTile studs, so the
     tileable textures keep their real-world scale) and an "Atlas" UV
     (smart-projected, no overlaps).
  3. Cycles bakes base color, roughness, metalness and a tangent-space
     normal map from the tiled materials into the atlas, plus ambient
     occlusion, which is multiplied into the color (contact darkening that
     tiled MaterialVariants can't give).
  4. The final mesh keeps only the Atlas UV and one material with the four
     baked maps, so Studio's 3D Importer makes one SurfaceAppearance.

Emissive, glass and tintable accent parts are NOT baked: they stay separate
meshes named <Group>_Glow / _Glass / _Accent, which the game styles itself
(Neon, Glass, PaintedPanel + color).

Everything is in design coordinates (X right, Y up, Z back, 1 unit = 1 stud).
"""

import json
import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Vector

import driftline_kit as kit

_body = []  # (object, library name, tint or None)


def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def rgb(r, g, b):
    return (srgb_to_linear(r / 255), srgb_to_linear(g / 255), srgb_to_linear(b / 255))


def part(obj, library, tint=None):
    """Register obj for the baked body with a library material."""
    _body.append((obj, library, tint))
    return obj


def _library_material(key, library, tint, textures, studs_per_tile):
    mat = bpy.data.materials.new(key)
    mat.use_nodes = True
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    bsdf = nodes["Principled BSDF"]
    uv = nodes.new("ShaderNodeUVMap")
    uv.uv_map = "Tile"

    def tex(kind, non_color):
        node = nodes.new("ShaderNodeTexImage")
        path = os.path.abspath(os.path.join(textures, library, f"{library}_{kind}.png"))
        node.image = bpy.data.images.load(path, check_existing=True)
        if non_color:
            node.image.colorspace_settings.name = "Non-Color"
        links.new(uv.outputs["UV"], node.inputs["Vector"])
        return node

    color = tex("Color", False)
    if tint is not None:
        mix = nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs["Factor"].default_value = 1.0
        links.new(color.outputs["Color"], mix.inputs["A"])
        mix.inputs["B"].default_value = (*tint, 1)
        links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
    else:
        links.new(color.outputs["Color"], bsdf.inputs["Base Color"])
    rough = tex("Roughness", True)
    links.new(rough.outputs["Color"], bsdf.inputs["Roughness"])
    metal = tex("Metalness", True)
    links.new(metal.outputs["Color"], bsdf.inputs["Metallic"])
    nmap = nodes.new("ShaderNodeNormalMap")
    nmap.uv_map = "Tile"
    links.new(tex("Normal", True).outputs["Color"], nmap.inputs["Color"])
    links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    mat["metal_node"] = metal.name
    return mat


def _box_uv(bm, layer, studs_per_tile_by_index):
    """Per-face box projection in world space; scale per material."""
    for face in bm.faces:
        n = face.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        scale = 1.0 / studs_per_tile_by_index.get(face.material_index, 8)
        for loop in face.loops:
            co = loop.vert.co
            if ax == 0:
                u, v = co.z, co.y
            elif ax == 1:
                u, v = co.x, co.z
            else:
                u, v = co.x, co.y
            loop[layer].uv = (u * scale, v * scale)


def bake_body(name, textures, resolution=1024, ao_strength=0.65, samples_ao=48):
    """Merge, unwrap and bake every registered body part. Returns the object
    (named <name>_Baked) in design coordinates."""
    specs = {s["name"]: s["studsPerTile"] for s in json.load(open(os.path.join(textures, "materials.json")))}
    depsgraph = bpy.context.evaluated_depsgraph_get()
    bm = bmesh.new()
    materials, index, tiles = [], {}, {}
    for obj, library, tint in _body:
        key = f"{library}|{tint}"
        if key not in index:
            index[key] = len(materials)
            tiles[index[key]] = specs.get(library, 8)
            materials.append(_library_material(f"L_{library}_{len(materials)}", library, tint, textures, specs.get(library, 8)))
        evaluated = obj.evaluated_get(depsgraph)
        mesh = bpy.data.meshes.new_from_object(evaluated)
        mesh.transform(obj.matrix_world)
        if not all(p.use_smooth for p in mesh.polygons):
            kit._sharp_split(mesh)
        for poly in mesh.polygons:
            poly.material_index = index[key]
        bm.from_mesh(mesh)
        bpy.data.meshes.remove(mesh)
    for obj, _, _ in _body:
        for mod in obj.modifiers:
            if mod.type == "BOOLEAN" and mod.object and mod.object.name in bpy.data.objects:
                bpy.data.objects.remove(mod.object)
        bpy.data.objects.remove(obj)
    _body.clear()

    bmesh.ops.triangulate(bm, faces=bm.faces, quad_method="BEAUTY", ngon_method="BEAUTY")
    tile_layer = bm.loops.layers.uv.new("Tile")
    bm.loops.layers.uv.new("Atlas")
    _box_uv(bm, tile_layer, tiles)
    mesh = bpy.data.meshes.new(name + "_Baked")
    bm.to_mesh(mesh)
    bm.free()
    # Source meshes can bring their own UV layers (e.g. "UVMap"); keep only
    # ours, so Roblox (first UV channel) and the bake both read Atlas/Tile.
    for layer in [u for u in mesh.uv_layers if u.name not in ("Tile", "Atlas")]:
        mesh.uv_layers.remove(layer)
    for mat in materials:
        mesh.materials.append(mat)
    obj = bpy.data.objects.new(name + "_Baked", mesh)
    bpy.context.scene.collection.objects.link(obj)

    # Atlas unwrap (in design space; the rotation to Blender space later
    # doesn't change UVs).
    mesh.uv_layers.active = mesh.uv_layers["Atlas"]
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(55), island_margin=0.004, area_weight=0.0)
    bpy.ops.uv.pack_islands(margin=0.004)
    bpy.ops.object.mode_set(mode="OBJECT")

    # Bake targets.
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.render.bake.margin = 6
    images = {}
    for kind, non_color in (("Color", False), ("Roughness", True), ("Metalness", True), ("Normal", True), ("AO", True)):
        img = bpy.data.images.new(f"{name}_{kind}", resolution, resolution, alpha=False, float_buffer=False)
        if non_color:
            img.colorspace_settings.name = "Non-Color"
        images[kind] = img

    def set_target(img):
        for mat in materials:
            nodes = mat.node_tree.nodes
            node = nodes.get("BakeTarget") or nodes.new("ShaderNodeTexImage")
            node.name = "BakeTarget"
            node.image = img
            nodes.active = node

    def bake(kind, bake_type, **kwargs):
        set_target(images[kind])
        bpy.ops.object.bake(type=bake_type, uv_layer="Atlas", **kwargs)

    scene.cycles.samples = 1
    bake("Roughness", "ROUGHNESS")
    bake("Normal", "NORMAL", normal_space="TANGENT")

    # Base color and metalness: route each into emission and bake EMIT.
    # (Cycles' DIFFUSE color pass is base color x (1 - metallic), so metal
    # parts would bake black.)
    def emit_bake(kind, source_of):
        saved = []
        for mat in materials:
            nodes, links = mat.node_tree.nodes, mat.node_tree.links
            bsdf = nodes["Principled BSDF"]
            link = links.new(source_of(mat), bsdf.inputs["Emission Color"])
            bsdf.inputs["Emission Strength"].default_value = 1.0
            saved.append((mat, link))
        bake(kind, "EMIT")
        for mat, link in saved:
            mat.node_tree.links.remove(link)
            mat.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = 0.0

    emit_bake("Color", lambda mat: mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].links[0].from_socket)
    emit_bake("Metalness", lambda mat: mat.node_tree.nodes[mat["metal_node"]].outputs["Color"])
    scene.cycles.samples = samples_ao
    bake("AO", "AO")

    # Color *= mix(1, AO, strength)
    color = np.array(images["Color"].pixels[:]).reshape(-1, 4)
    ao = np.array(images["AO"].pixels[:]).reshape(-1, 4)[:, :1]
    color[:, :3] *= 1.0 - ao_strength * (1.0 - ao)
    images["Color"].pixels[:] = color.ravel()

    # Final material with the baked maps on the Atlas UV.
    final = bpy.data.materials.new(name + "_Baked")
    final.use_nodes = True
    nodes, links = final.node_tree.nodes, final.node_tree.links
    bsdf = nodes["Principled BSDF"]

    def use(kind, socket):
        node = nodes.new("ShaderNodeTexImage")
        node.image = images[kind]
        links.new(node.outputs["Color"], socket)
        return node

    use("Color", bsdf.inputs["Base Color"])
    use("Roughness", bsdf.inputs["Roughness"])
    use("Metalness", bsdf.inputs["Metallic"])
    nmap = nodes.new("ShaderNodeNormalMap")
    use("Normal", nmap.inputs["Color"])
    links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    mesh.materials.clear()
    mesh.materials.append(final)
    for poly in mesh.polygons:
        poly.material_index = 0
    mesh.uv_layers.remove(mesh.uv_layers["Tile"])
    mesh.uv_layers.active = mesh.uv_layers["Atlas"]
    mesh.uv_layers["Atlas"].active_render = True
    return obj, images


def save_images(images, out_dir, name):
    os.makedirs(out_dir, exist_ok=True)
    for kind, img in images.items():
        if kind == "AO":
            continue
        path = os.path.abspath(os.path.join(out_dir, f"{name}_{kind}.png"))
        img.filepath_raw = path
        img.file_format = "PNG"
        img.save()


def export(path, objects):
    """FBX with embedded textures (the importer uploads them and creates a
    SurfaceAppearance on the baked mesh)."""
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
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


def footprint(objects):
    lo = Vector((1e9, 1e9, 1e9))
    hi = -lo
    for obj in objects:
        for v in obj.data.vertices:
            co = obj.matrix_world @ v.co
            lo = Vector(map(min, lo, co))
            hi = Vector(map(max, hi, co))
    return lo, hi
