"""
weapon_preview.py - review renders for weapon viewmodels (Cycles, CPU).

Shots (written next to the FBX, <name>_<shot>.png):
    fp        first person, exactly like the game's hip pose
              (GunplayConfig.Viewmodel.HipOffset/HipRotation, 80 degree FOV)
    ads       first person aiming down sights (aim point on screen center)
    side      left side, orthographic-like long lens
    right     right side
    front     muzzle view
    rear      from behind the stock
    3q        three-quarter
    detail    close-up of the receiver markings and fasteners
Each shot is rendered with the Driftline "cool" rig (blue key, warm rim) and
the side shot also with a neutral grey studio rig (side_neutral) to check
materials without coloured light.
"""

import math
import os

import bpy
from mathutils import Matrix, Vector

import preview

D2B = Matrix.Rotation(math.radians(90), 4, "X")

HIP_OFFSET = (0.68, -0.66, -1.5)  # keep in sync with GunplayConfig.Viewmodel
HIP_ROTATION = (1, 3, -3)
ADS_DISTANCE = 1.35
FOV = 80


def _roblox_angles(rx, ry, rz):
    return (
        Matrix.Rotation(math.radians(rx), 4, "X")
        @ Matrix.Rotation(math.radians(ry), 4, "Y")
        @ Matrix.Rotation(math.radians(rz), 4, "Z")
    )


def _clear_rig():
    for obj in list(bpy.data.objects):
        if obj.type in {"LIGHT", "CAMERA"}:
            bpy.data.objects.remove(obj)


def _neutral_rig(scene):
    _clear_rig()
    world = scene.world
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.18, 0.18, 0.18, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.6
    d = preview._design
    preview._light("Key", "AREA", d(-2.5, 3.0, 1.5), d(0, 0, -0.6), 220, (1, 1, 1), 3)
    preview._light("Fill", "AREA", d(2.5, 1.0, 1.0), d(0, 0, -0.6), 80, (1, 1, 1), 3)
    preview._light("Top", "AREA", d(0, 4, -0.5), d(0, 0, -0.6), 120, (1, 1, 1), 4)


def _camera_matrix(scene, design_matrix, fov_deg):
    data = bpy.data.cameras.new("Cam")
    data.sensor_fit = "VERTICAL"
    data.angle_y = math.radians(fov_deg)
    data.clip_start = 0.02
    cam = bpy.data.objects.new("Cam", data)
    scene.collection.objects.link(cam)
    cam.matrix_world = D2B @ design_matrix
    scene.camera = cam


def _tint_arms(color=(0.11, 0.12, 0.16)):
    """Preview only: the baked arm maps are neutral grey and get the hero color
    in game (SurfaceAppearance.Color). Multiply a typical glove color in."""
    for mat in bpy.data.materials:
        if not mat.name.endswith("_Arms") or not mat.use_nodes:
            continue
        nt = mat.node_tree
        bsdf = nt.nodes.get("Principled BSDF")
        links = bsdf.inputs["Base Color"].links if bsdf else []
        if not links:
            continue
        src = links[0].from_socket
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs[0].default_value = 1.0
        nt.links.new(src, mix.inputs[6])
        mix.inputs[7].default_value = (*color, 1.0)
        nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])


def render(base_path, hidden, aim=(0, 0.355, 0), samples=64, shots=None):
    scene = bpy.context.scene
    _tint_arms()
    for obj in hidden:
        obj.hide_render = True
    preview._setup(scene)
    scene.cycles.samples = samples
    d = preview._design
    hip = Matrix.Translation(HIP_OFFSET) @ _roblox_angles(*HIP_ROTATION)
    ads = Matrix.Translation((0, 0, -ADS_DISTANCE)) @ Matrix.Translation(-Vector(aim))
    look = {
        "side": (d(-4.2, 0.1, -0.55), d(0, 0.0, -0.55), 32),
        "right": (d(4.2, 0.1, -0.55), d(0, 0.0, -0.55), 32),
        "front": (d(0.6, 0.4, -5.5), d(0, 0.0, -0.6), 30),
        "rear": (d(-0.5, 0.6, 4.5), d(0, 0.0, -0.4), 30),
        "3q": (d(-2.6, 1.4, -3.2), d(0, -0.1, -0.6), 45),
        "detail": (d(-1.3, 0.35, -0.9), d(0, 0.0, -0.55), 50),
    }
    wanted = shots or ["fp", "ads", "side", "right", "front", "rear", "3q", "detail", "side_neutral"]
    written = []
    for shot in wanted:
        if shot == "side_neutral":
            _neutral_rig(scene)
            location, target, lens = look["side"]
        else:
            location, target, lens = look.get(shot, (None, None, None))
        for obj in list(bpy.data.objects):
            if obj.type == "CAMERA":
                bpy.data.objects.remove(obj)
        if shot == "fp":
            _camera_matrix(scene, hip.inverted(), FOV)
        elif shot == "ads":
            _camera_matrix(scene, ads.inverted(), FOV / 1.25)
        else:
            preview._camera(scene, location, target, lens)
        path = os.path.abspath(f"{base_path}_{shot}.png")
        scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        written.append(path)
        print("Rendered", path)
    return written
