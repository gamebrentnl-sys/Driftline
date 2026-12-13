"""
build_material_swatches.py - packs the PBR texture sets from
tools/textures/generate_materials.py into ONE FBX of small cubes ("swatches"),
one per material, each with its four maps wired into a Principled BSDF.

Why: Studio's 3D Importer uploads every texture it finds and creates a
SurfaceAppearance per mesh, so one import uploads all 48 maps. The command-bar
script tools/studio/CreateMaterialVariants.lua then turns each swatch's
SurfaceAppearance into a MaterialVariant in MaterialService.

Run (after generating textures):
    python tools/blender/build_material_swatches.py --textures assets/textures --out assets/models
"""

import argparse
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402

import driftline_kit as kit  # noqa: E402


def make_material(name, folder):
    mat = bpy.data.materials.new("M_" + name)
    mat.use_nodes = True
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    bsdf = nodes.get("Principled BSDF")

    def tex(suffix, non_color):
        node = nodes.new("ShaderNodeTexImage")
        path = os.path.abspath(os.path.join(folder, f"{name}_{suffix}.png"))
        node.image = bpy.data.images.load(path)
        if non_color:
            node.image.colorspace_settings.name = "Non-Color"
        return node

    links.new(tex("Color", False).outputs["Color"], bsdf.inputs["Base Color"])
    links.new(tex("Roughness", True).outputs["Color"], bsdf.inputs["Roughness"])
    links.new(tex("Metalness", True).outputs["Color"], bsdf.inputs["Metallic"])
    normal_map = nodes.new("ShaderNodeNormalMap")
    links.new(tex("Normal", True).outputs["Color"], normal_map.inputs["Color"])
    links.new(normal_map.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def main():
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    parser = argparse.ArgumentParser()
    parser.add_argument("--textures", default="assets/textures")
    parser.add_argument("--out", default="assets/models")
    args = parser.parse_args(argv)

    with open(os.path.join(args.textures, "materials.json")) as f:
        manifest = json.load(f)

    kit.reset_scene()
    objects = []
    for i, entry in enumerate(manifest):
        name = entry["name"]
        cube = kit.box("Swatch_" + name, (i * 6.0, 0, 0), (4, 4, 4))
        cube.data.materials.append(make_material(name, os.path.join(args.textures, name)))
        objects.append(cube)
    kit.to_blender_space(objects)
    kit.smart_uv(objects)

    os.makedirs(args.out, exist_ok=True)
    path = os.path.join(args.out, "MaterialSwatches.fbx")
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
    )
    print("Wrote", path, "with", len(objects), "swatches")


if __name__ == "__main__":
    main()
