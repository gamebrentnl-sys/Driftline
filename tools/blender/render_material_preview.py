"""
render_material_preview.py - review render of the material library: one bevelled
slab per material under a cool key and a warm rim (Cycles). For checking the
texture sets before importing them.

    python tools/blender/render_material_preview.py --textures assets/textures --out build/material_preview.png
"""

import argparse
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402

import build_material_swatches as swatches  # noqa: E402
import driftline_kit as kit  # noqa: E402
import preview  # noqa: E402


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--textures", default="assets/textures")
    parser.add_argument("--out", default="build/material_preview.png")
    args = parser.parse_args(sys.argv[1:])
    with open(os.path.join(args.textures, "materials.json")) as f:
        manifest = json.load(f)

    kit.reset_scene()
    cols = 6
    for i, entry in enumerate(manifest):
        name = entry["name"]
        x = (i % cols) * 3.2 - (cols - 1) * 1.6
        y = -(i // cols) * 3.2 + 1.6
        bpy.ops.mesh.primitive_cube_add(size=2.6, location=(x, 0, y))
        obj = bpy.context.active_object
        obj.name = name
        mod = obj.modifiers.new("b", "BEVEL")
        mod.width, mod.segments = 0.15, 4
        bpy.ops.object.shade_smooth()
        obj.rotation_euler = (math.radians(20), 0, math.radians(30))
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.cube_project(cube_size=2.6 * 8 / entry["studsPerTile"] / 2)
        bpy.ops.object.mode_set(mode="OBJECT")
        obj.data.materials.append(swatches.make_material(name, os.path.join(args.textures, name)))
    scene = bpy.context.scene
    preview._setup(scene)
    scene.cycles.samples = 48
    scene.world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.05, 0.06, 0.09, 1)
    preview._light("Key2", "AREA", Vector((-6, -10, 8)), Vector((0, 0, 0)), 1200, (0.75, 0.85, 1.0), 6)
    preview._light("Rim2", "AREA", Vector((8, 6, 4)), Vector((0, 0, 0)), 600, (1.0, 0.6, 0.3), 4)
    preview._camera(scene, Vector((0, -24, 0)), Vector((0, 0, 0)), 32)
    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    scene.render.filepath = os.path.abspath(args.out)
    bpy.ops.render.render(write_still=True)
    print("Rendered", args.out)


if __name__ == "__main__":
    main()
