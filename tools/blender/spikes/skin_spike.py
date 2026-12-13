"""
skin_spike.py - builds the two H0 test assets for docs/specs/hands-and-characters.md.

    python -I tools/blender/spikes/skin_spike.py assets/models/spikes

Writes SkinTestArms.fbx (3-bone bent tube: Root > A > B) and SkinTestBody.fbx
(box body skinned to the 16 R15 joint names, rest positions = ReferenceRig.luau).
Coordinates are built in Roblox space (X right, Y up, -Z forward, 1 unit = 1 stud)
and mapped to Blender (x, -z, y); export uses -Z forward / Y up like driftline_kit.
"""

import math
import os
import sys

import bpy  # noqa: I001
import bmesh
from mathutils import Vector

OUT = sys.argv[-1] if len(sys.argv) > 1 and not sys.argv[-1].endswith(".py") else "assets/models/spikes"
os.makedirs(OUT, exist_ok=True)


def b(v):
    return Vector((v[0], -v[2], v[1]))


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_armature(name, bones):
    """bones: list of (name, parent, head, tail) in Roblox space."""
    arm = bpy.data.armatures.new(name)
    obj = bpy.data.objects.new(name, arm)
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    made = {}
    for bn, parent, head, tail in bones:
        eb = arm.edit_bones.new(bn)
        eb.head, eb.tail = b(head), b(tail)
        if parent:
            eb.parent = made[parent]
        made[bn] = eb
    bpy.ops.object.mode_set(mode="OBJECT")
    return obj


def box_mesh(name, center, size, segs=(1, 1, 1)):
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for _ in range(3):
        pass
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.scale = (size[0], size[2], size[1])
    obj.location = b(center)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return obj


def join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    objs[0].name = name
    return objs[0]


def skin(mesh, arm, weights_fn):
    for bone in arm.data.bones:
        mesh.vertex_groups.new(name=bone.name)
    for v in mesh.data.vertices:
        for gname, w in weights_fn(v.co).items():
            mesh.vertex_groups[gname].add([v.index], w, "REPLACE")
    mesh.parent = arm
    mod = mesh.modifiers.new("Armature", "ARMATURE")
    mod.object = arm


def export(path, objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.ops.export_scene.fbx(
        filepath=path,
        use_selection=True,
        object_types={"MESH", "ARMATURE"},
        apply_unit_scale=True,
        apply_scale_options="FBX_SCALE_ALL",
        axis_forward="-Z",
        axis_up="Y",
        mesh_smooth_type="FACE",
        add_leaf_bones=False,
        bake_anim=False,
        path_mode="STRIP",
    )


# ---- (a) bent tube arm: Root (0,0,0)->(0,0,-1.5) > A -> (0,0,-3) > B -> (0,0,-4.5) ----
def build_arms():
    reset()
    bones = [
        ("Root", None, (0, 0, 0), (0, 0, -1.5)),
        ("A", "Root", (0, 0, -1.5), (0, 0, -3)),
        ("B", "A", (0, 0, -3), (0, 0, -4.5)),
    ]
    arm = make_armature("SkinTestArms_Rig", bones)
    obj = box_mesh("SkinTestArms", (0, 0, -2.25), (0.5, 0.5, 4.5))
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=8, use_grid_fill=True)
    bm.to_mesh(obj.data)
    bm.free()

    def w(co):
        z = -co.y  # roblox z (forward negative)
        d = -z  # distance along arm 0..4.5
        a = max(0.0, min(1.0, (d - 1.0) / 1.0))  # blend Root->A near 1.5
        c = max(0.0, min(1.0, (d - 2.5) / 1.0))  # blend A->B near 3
        r = (1 - a) if d < 2.0 else 0.0
        bw = c
        aw = 1.0 - r - bw
        return {k: v for k, v in {"Root": r, "A": max(aw, 0.0), "B": bw}.items() if v > 0}

    skin(obj, arm, w)
    export(os.path.join(OUT, "SkinTestArms.fbx"), [arm, obj])


# ---- (b) body ----
R15 = {
    "LowerTorso": ((0, -0.4, 0), (2, 0.4, 1)),
    "UpperTorso": ((0, 0.6, 0), (2, 1.6, 1)),
    "Head": ((0, 2.0, 0), (1.2, 1.2, 1.2)),
    "RightUpperArm": ((1.5, 0.815, 0), (1, 1.17, 1)),
    "RightLowerArm": ((1.5, -0.295, 0), (1, 1.05, 1)),
    "RightHand": ((1.5, -0.97, 0), (1, 0.3, 1)),
    "LeftUpperArm": ((-1.5, 0.815, 0), (1, 1.17, 1)),
    "LeftLowerArm": ((-1.5, -0.295, 0), (1, 1.05, 1)),
    "LeftHand": ((-1.5, -0.97, 0), (1, 0.3, 1)),
    "RightUpperLeg": ((0.5, -1.21, 0), (1, 1.22, 1)),
    "RightLowerLeg": ((0.5, -2.415, 0), (1, 1.19, 1)),
    "RightFoot": ((0.5, -3.16, 0), (1, 0.3, 1)),
    "LeftUpperLeg": ((-0.5, -1.21, 0), (1, 1.22, 1)),
    "LeftLowerLeg": ((-0.5, -2.415, 0), (1, 1.19, 1)),
    "LeftFoot": ((-0.5, -3.16, 0), (1, 0.3, 1)),
}
PARENT = {
    "LowerTorso": "HumanoidRootPart",
    "UpperTorso": "LowerTorso",
    "Head": "UpperTorso",
    "RightUpperArm": "UpperTorso", "RightLowerArm": "RightUpperArm", "RightHand": "RightLowerArm",
    "LeftUpperArm": "UpperTorso", "LeftLowerArm": "LeftUpperArm", "LeftHand": "LeftLowerArm",
    "RightUpperLeg": "LowerTorso", "RightLowerLeg": "RightUpperLeg", "RightFoot": "RightLowerLeg",
    "LeftUpperLeg": "LowerTorso", "LeftLowerLeg": "LeftUpperLeg", "LeftFoot": "LeftLowerLeg",
}


def build_body():
    reset()
    bones = [("HumanoidRootPart", None, (0, 0, 0), (0, 0.2, 0))]
    for n, (c, s) in R15.items():
        bones.append((n, PARENT[n], c, (c[0], c[1] - s[1] * 0.4, c[2])))
    arm = make_armature("SkinTestBody_Rig", bones)
    parts = []
    for n, (c, s) in R15.items():
        o = box_mesh(n + "_m", c, (s[0] * 0.94, s[1] * 0.98, s[2] * 0.94))
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=0.06, segments=2, affect="EDGES")
        bm.to_mesh(o.data)
        bm.free()
        g = o.vertex_groups.new(name=n)
        g.add(list(range(len(o.data.vertices))), 1.0, "REPLACE")
        parts.append(o)
    body = join(parts, "SkinTestBody")
    # rename groups survive join; create missing bones groups
    for bone in arm.data.bones:
        if bone.name not in body.vertex_groups:
            body.vertex_groups.new(name=bone.name)
    body.parent = arm
    mod = body.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    export(os.path.join(OUT, "SkinTestBody.fbx"), [arm, body])
    print("verts", len(body.data.vertices), "groups", len(body.vertex_groups))


build_arms()
build_body()
