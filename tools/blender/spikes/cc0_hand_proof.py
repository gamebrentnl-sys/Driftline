"""
cc0_hand_proof.py - feasibility spike for docs/specs/hands-and-characters.md.

Proves that a CC0 anatomical base mesh with a game-engine rig (MakeHuman/MPFB
data, CC0 1.0) can be loaded, skinned and posed headless with bpy 5, without the
MPFB add-on. Keeps only the right forearm + hand, curls the fingers about each
bone's local -X axis and renders three Cycles views.

Data: a clone of https://github.com/makehumancommunity/mpfb2 at commit
0bf1118c5918b60c6f86c7ad7f05fa3cf1012613 (assets are CC0, see LICENSE.ASSETS.md).

    git clone --depth 1 https://github.com/makehumancommunity/mpfb2 /tmp/ext/mpfb2
    python -I tools/blender/spikes/cc0_hand_proof.py -- /tmp/ext/mpfb2/src/mpfb/data /tmp/out

Result (2026-12-13): 3,878 triangles for forearm + hand before subdivision,
53-bone rig with 3 bones per finger, weights deform cleanly at moderate curls.
Output: docs/renders/hands/spike_cc0_base_hand.png. This is a spike, not
production code: the real builder is tools/blender/human_base.py (task H1).
"""

import json
import math
import sys

import bpy  # noqa: I001  (bpy must load before bmesh/mathutils)
import bmesh
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
DATA = (args[0] if args else "/tmp/ext/mpfb2/src/mpfb/data").rstrip("/") + "/"
OUT = args[1] if len(args) > 1 else "/tmp/proof"

bpy.ops.wm.read_factory_settings(use_empty=True)

# base.obj: decimetres, Y up. Blender: metres, Z up, -Y forward.
verts, faces, group = [], [], None
for line in open(DATA + "3dobjs/base.obj"):
    if line.startswith("v "):
        x, y, z = map(float, line.split()[1:4])
        verts.append((x * 0.1, -z * 0.1, y * 0.1))
    elif line.startswith("g "):
        group = line.split()[1]
    elif line.startswith("f ") and group == "body":
        faces.append([int(t.split("/")[0]) - 1 for t in line.split()[1:]])
mesh = bpy.data.meshes.new("Body")
mesh.from_pydata(verts, [], faces)
mesh.update()
body = bpy.data.objects.new("Body", mesh)
bpy.context.scene.collection.objects.link(body)

rig = json.load(open(DATA + "rigs/standard/rig.game_engine.json"))
arm = bpy.data.armatures.new("Rig")
rig_obj = bpy.data.objects.new("Rig", arm)
bpy.context.scene.collection.objects.link(rig_obj)
bpy.context.view_layer.objects.active = rig_obj
bpy.ops.object.mode_set(mode="EDIT")
for name, b in rig.items():
    eb = arm.edit_bones.new(name)
    eb.head = Vector(b["head"]["default_position"])
    eb.tail = Vector(b["tail"]["default_position"])
    if (eb.tail - eb.head).length < 1e-4:
        eb.tail = eb.head + Vector((0, 0, 0.02))
    eb.roll = b.get("roll", 0)
for name, b in rig.items():
    if b.get("parent"):
        arm.edit_bones[name].parent = arm.edit_bones[b["parent"]]
bpy.ops.object.mode_set(mode="OBJECT")

weights = json.load(open(DATA + "rigs/standard/weights.game_engine.json"))["weights"]
for bone, pairs in weights.items():
    vg = body.vertex_groups.new(name=bone)
    for index, w in pairs:
        vg.add([index], w, "REPLACE")
body.modifiers.new("Arm", "ARMATURE").object = rig_obj
body.parent = rig_obj

FINGERS = ["index", "middle", "ring", "pinky", "thumb"]
keep = {"lowerarm_r", "hand_r"} | {f"{f}_0{i}_r" for f in FINGERS for i in (1, 2, 3)}
groups = {vg.name: vg.index for vg in body.vertex_groups}
keep_ids = {groups[k] for k in keep}
upper = groups["upperarm_r"]
bm = bmesh.new()
bm.from_mesh(mesh)
deform = bm.verts.layers.deform.verify()
kill = []
for v in bm.verts:
    d = v[deform]
    kept = sum(w for g, w in d.items() if g in keep_ids)
    if kept < 0.02 and not (d.get(upper, 0) > 0.3 and v.co.z < 0.40):
        kill.append(v)
bmesh.ops.delete(bm, geom=kill, context="VERTS")
bm.to_mesh(mesh)
bm.free()
body.modifiers.new("Sub", "SUBSURF").levels = 1
for p in mesh.polygons:
    p.use_smooth = True

# Grip-like curl: rotate about local -X (the axis that bends toward the palm on this rig).
bpy.context.view_layer.objects.active = rig_obj
bpy.ops.object.mode_set(mode="POSE")
pose = rig_obj.pose.bones
curl = {"index": (35, 55, 35), "middle": (55, 65, 40), "ring": (60, 70, 40), "pinky": (65, 70, 40), "thumb": (10, 20, 25)}
for finger, angles in curl.items():
    for i, a in zip((1, 2, 3), angles):
        pb = pose[f"{finger}_0{i}_r"]
        pb.rotation_mode = "XYZ"
        pb.rotation_euler = (-math.radians(a), 0, 0)
bpy.ops.object.mode_set(mode="OBJECT")

scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.samples = 24
scene.render.resolution_x, scene.render.resolution_y = 640, 480
world = bpy.data.worlds.new("W")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.18, 0.2, 0.24, 1)
hand = rig_obj.matrix_world @ pose["hand_r"].head
light = bpy.data.objects.new("Key", bpy.data.lights.new("Key", "AREA"))
light.data.energy, light.data.size = 60, 1
light.location = hand + Vector((-0.5, -0.6, 0.8))
scene.collection.objects.link(light)
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
scene.collection.objects.link(cam)
scene.camera = cam
for name, offset in [("a", (-0.3, -0.3, 0.08)), ("b", (0.05, -0.4, -0.02)), ("c", (-0.4, 0.15, 0.05))]:
    cam.location = hand + Vector(offset)
    cam.rotation_euler = (hand + Vector((0, -0.03, -0.04)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = f"{OUT}/hand_{name}.png"
    bpy.ops.render.render(write_still=True)
print("triangles", sum(len(p.vertices) - 2 for p in mesh.polygons))
