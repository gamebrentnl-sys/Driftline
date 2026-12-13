"""
character_preview.py - turnaround review renders (front, side, back, three-quarter)
for a full-body character in design coordinates, origin at the HumanoidRootPart.
Used by build_kestrel_character.py --render. Markers are hidden in the renders.
"""

import math
import os

import bpy
from mathutils import Vector

import preview


def _design(x, y, z):
    return Vector((x, -z, y))


def render(path, hidden, samples=40):
    scene = bpy.context.scene
    for obj in hidden:
        obj.hide_render = True
    preview._setup(scene)
    scene.cycles.samples = samples
    scene.render.resolution_x = 900
    scene.render.resolution_y = 1200
    # Floor so contact reads.
    bpy.ops.mesh.primitive_plane_add(size=30, location=_design(0, -3.32, 0))
    floor = bpy.context.active_object
    mat = bpy.data.materials.new("Floor")
    mat.use_nodes = True
    mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.05, 0.055, 0.065, 1)
    mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.6
    floor.data.materials.append(mat)
    # Brighter key for full body.
    for light in [o for o in scene.objects if o.type == "LIGHT"]:
        bpy.data.objects.remove(light)
    preview._light("Key", "AREA", _design(-5, 5, -6), _design(0, 0, 0), 2200, (0.85, 0.9, 1.0), 4)
    preview._light("Rim", "AREA", _design(6, 3, 6), _design(0, 0, 0), 1600, (1.0, 0.62, 0.3), 3)
    preview._light("Fill", "AREA", _design(4, 0, -6), _design(0, 0, 0), 500, (0.4, 0.55, 1.0), 5)
    target = _design(0, -0.55, 0)
    dist = 11.5
    shots = {
        "_front": 0,
        "_3q": 35,
        "_side": 90,
        "_back": 180,
    }
    base, ext = os.path.splitext(path)
    for suffix, deg in shots.items():
        a = math.radians(deg)
        loc = _design(math.sin(a) * dist, 0.6, -math.cos(a) * dist)
        preview._camera(scene, loc, target, 50)
        scene.render.filepath = os.path.abspath(base + suffix + ext)
        bpy.ops.render.render(write_still=True)
        print("Rendered", scene.render.filepath)
    # Helmet close-up.
    preview._camera(scene, _design(1.6, 2.4, -3.2), _design(0, 1.9, 0), 50)
    scene.render.filepath = os.path.abspath(base + "_head" + ext)
    bpy.ops.render.render(write_still=True)
