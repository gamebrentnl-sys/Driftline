"""
preview.py - quick Cycles preview renders (first-person view + side view) with
Driftline's cool-blue key and warm-orange rim lighting. Used by the build
scripts with --render. Markers are hidden in the renders.
"""

import math
import os

import bpy
from mathutils import Vector


def _design(x, y, z):
    # design (X right, Y up, Z back) -> Blender (Z up)
    return Vector((x, -z, y))


def _light(name, kind, location, target, energy, color, size=1.0):
    data = bpy.data.lights.new(name, kind)
    data.energy = energy
    data.color = color
    if kind == "AREA":
        data.size = size
    obj = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(obj)
    obj.location = location
    obj.rotation_euler = (Vector(target) - Vector(location)).to_track_quat("-Z", "Y").to_euler()
    return obj


def _setup(scene):
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 64
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Punchy"
    world = bpy.data.worlds.new("World")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.03, 0.05, 0.12, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.0
    scene.world = world
    _light("Key", "AREA", _design(-2.5, 3.0, 1.5), _design(0, 0, -0.6), 260, (0.55, 0.7, 1.0), 2.5)
    _light("Rim", "AREA", _design(2.5, 1.0, -3.0), _design(0, 0, -0.6), 220, (1.0, 0.5, 0.18), 1.5)
    _light("Fill", "AREA", _design(-1.0, -2.5, 0.5), _design(0, 0, -0.6), 40, (0.4, 0.5, 1.0), 3)


def _camera(scene, location, target, lens):
    data = bpy.data.cameras.new("Cam")
    if lens < 0:
        # Negative "lens" = vertical field of view in degrees, like Roblox.
        data.sensor_fit = "VERTICAL"
        data.angle_y = math.radians(-lens)
    else:
        data.lens = lens
    data.clip_start = 0.05
    cam = bpy.data.objects.new("Cam", data)
    scene.collection.objects.link(cam)
    cam.location = location
    cam.rotation_euler = (Vector(target) - Vector(location)).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    return cam


def render(path, hidden):
    scene = bpy.context.scene
    for obj in hidden:
        obj.hide_render = True
    _setup(scene)
    base, ext = os.path.splitext(path)
    shots = {
        "": (_design(-0.75, 0.75, 1.9), _design(-0.75, 0.75, -3.0), -80),
        "_side": (_design(-4.2, 0.6, -0.4), _design(0, -0.1, -0.45), 50),
        "_3q": (_design(-2.6, 1.4, -3.2), _design(0, -0.1, -0.6), 45),
    }
    for suffix, (location, target, lens) in shots.items():
        _camera(scene, location, target, lens)
        scene.render.filepath = os.path.abspath(base + suffix + ext)
        bpy.ops.render.render(write_still=True)
        print("Rendered", scene.render.filepath)
