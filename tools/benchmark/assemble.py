"""
assemble.py - builds the whole AAA_VisualBenchmark in Blender from the baked
modules (build/benchmark/modules/*.blend) and the layout
(build/benchmark/layout.json), then renders the photo cameras with Cycles.

These are REVIEW renders of the real exported assets (same meshes, same
baked textures, same placements and light positions as the game), used to
iterate before Studio. They are not proof of the in-engine look: Roblox's
renderer, its light falloff and its post effects differ. The engine check is
the Studio screenshot pass (docs/benchmark/BENCHMARK.md).

Run: .venv/bin/python -I tools/benchmark/assemble.py [--cams Hero Reactor] [--samples 64] [--res 1280x720]
"""

import argparse
import json
import math
import os
import sys

import bpy
from mathutils import Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
BUILD = os.path.join(ROOT, "build", "benchmark")
D = Matrix.Rotation(math.radians(90), 4, "X")  # design (Y up) -> Blender (Z up)
DI = D.inverted()


def design_point(p):
    return (p[0], -p[2], p[1])


def load_module(name):
    path = os.path.join(BUILD, "modules", f"{name}.blend")
    with bpy.data.libraries.load(path, link=False) as (src, dst):
        dst.objects = [n for n in src.objects if not n.startswith(("Marker_", "Floor", "Key", "Rim", "Fill"))]
    objs = [o for o in dst.objects if o is not None and o.type == "MESH" and o.name.split(".")[0] != "Floor"]
    return objs


def glow_strength(mat, value):
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf and bsdf.inputs["Emission Strength"].default_value > 0:
        bsdf.inputs["Emission Strength"].default_value = value


def main():
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    ap = argparse.ArgumentParser()
    ap.add_argument("--cams", nargs="*")
    ap.add_argument("--samples", type=int, default=64)
    ap.add_argument("--res", default="1280x720")
    ap.add_argument("--out", default=os.path.join(BUILD, "shots"))
    ap.add_argument("--light-scale", type=float, default=1.0)
    a = ap.parse_args(argv)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    layout = json.load(open(os.path.join(BUILD, "layout.json")))

    library = {}
    missing = set()
    for pl in layout["placements"]:
        name = pl["module"]
        if name not in library:
            if not os.path.exists(os.path.join(BUILD, "modules", f"{name}.blend")):
                missing.add(name)
                library[name] = []
                continue
            objs = load_module(name)
            for o in objs:
                for m in o.data.materials:
                    if m:
                        glow_strength(m, 6.0)
            library[name] = [o.data for o in objs]
        for mesh in library[name]:
            o = bpy.data.objects.new(f"{name}_{mesh.name}", mesh)
            scene.collection.objects.link(o)
            x, y, z = pl["pos"]
            sx, sy, sz = pl["scale"]
            m = Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(pl["yaw"]), 4, "Y") @ Matrix.Diagonal((sx, sy, sz, 1))
            o.matrix_world = D @ m @ DI
    if missing:
        print("[assemble] modules not built yet:", sorted(missing))

    # lights (rough Cycles equivalents of the Roblox lights)
    k = a.light_scale
    for l in layout["lights"]:
        r, g, b = (c / 255 for c in l["color"])
        if l["kind"] == "Point":
            data = bpy.data.lights.new(l["name"], "POINT")
            data.energy = 40 * l["brightness"] * l["range"] * k
            data.shadow_soft_size = 0.6
        elif l["kind"] == "Spot":
            data = bpy.data.lights.new(l["name"], "SPOT")
            data.energy = 50 * l["brightness"] * l["range"] * k
            data.spot_size = math.radians(l.get("angle") or 60)
            data.spot_blend = 0.6
            data.shadow_soft_size = 0.8
        else:  # Surface: area light the size of a fixture diffuser
            data = bpy.data.lights.new(l["name"], "AREA")
            data.shape = "RECTANGLE"
            data.size, data.size_y = 1.0, 5.6
            data.energy = 45 * l["brightness"] * l["range"] * k
        data.color = (r, g, b)
        data.use_shadow = True
        o = bpy.data.objects.new(l["name"], data)
        o.location = design_point(l["pos"])
        if l["kind"] in ("Spot", "Surface"):
            o.rotation_euler = (0, 0, 0)  # Blender lights point down -Z = design down
        scene.collection.objects.link(o)

    world = bpy.data.worlds.new("Dark")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.012, 0.014, 0.018, 1)
    scene.world = world
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = a.samples
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 6
    w, h = (int(v) for v in a.res.split("x"))
    scene.render.resolution_x, scene.render.resolution_y = w, h
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.view_settings.exposure = 0.0

    cam_data = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    os.makedirs(a.out, exist_ok=True)
    for name, c in layout["cameras"].items():
        if a.cams and name not in a.cams:
            continue
        cam_data.sensor_fit = "VERTICAL"
        cam_data.angle_y = math.radians(c["fov"])
        cam_data.clip_start = 0.1
        cam_data.clip_end = 1000
        from mathutils import Vector

        p = Vector(design_point(c["pos"]))
        t = Vector(design_point(c["look"]))
        cam.location = p
        cam.rotation_euler = (t - p).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(a.out, f"{name}.png")
        bpy.ops.render.render(write_still=True)
        print("[assemble] rendered", scene.render.filepath)


if __name__ == "__main__":
    main()
