"""
build_kestrel_arms_v3.py - Kestrel's first-person arms v3 (spec 10, task H2;
docs/specs/hands-and-characters.md sections 5.3, 6.1-6.3).

Skinned gloved arms on the CC0 human base (human_base.py, H1) instead of the
primitive hands of v2:

    Rig (39 bones): Root at the weapon root (grip top), then per side
      upperarm_X > lowerarm_X > (lowerarm_twist_X) > hand_X > 15 finger bones.
    Meshes, one skinned MeshPart per look (all bound to the same rig):
      Arms_Glove   both gloves: technical-fabric back, perforated suede palm,
                   lighter index/thumb touch tips, neoprene cuff band
      Arms_Sleeve  navy stretch sleeves with a diagonal ribbed top panel and
                   seam piping (real geometry), rolled hem over the glove cuff
      Arms_Armor   segmented knuckle guards, left gate-emitter bracer with a
                   swept fin, right forearm splint, gold cuff pull tabs
      Arms_Energy  the emitter's cyan slot (plain, the game drives it as Neon)
    Markers: Root/Front/Top (scale + axes, like every Driftline FBX), Right/Left
      Palm, Wrist, Elbow, Shoulder (rest pose, for the H3 IK set-up).

Rest pose = the hold on the Kestrel AR: right hand GripPistol on the shared
pistol grip, left hand Handguard under the guard at Kestrel's
Marker_LeftHand. Hand poses are written to src/shared/Characters/HandPoses.luau
as bone-local rotations relative to that rest pose (= Bone.Transform).

Run (container: uv venv -p 3.11 && uv pip install bpy numpy pillow;
once: python -I tools/blender/fetch_cc0_base.py):

    python tools/blender/build_kestrel_arms_v3.py              # full build + renders (~10 min)
    python tools/blender/build_kestrel_arms_v3.py --no-bake    # quick: clay materials
    python tools/blender/build_kestrel_arms_v3.py --no-render

Outputs:
    assets/models/KestrelArmsV3.fbx (+ textures in assets/models/textures/)
    assets/models/KestrelArmsV3_report.txt
    assets/renders/hands/kestrel_v3_*.png
    src/shared/Characters/HandPoses.luau (generated, do not edit)
"""

import argparse
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import bpy  # noqa: E402, I001  (bpy before bmesh / mathutils)
import bmesh  # noqa: E402
from mathutils import Euler, Matrix, Quaternion, Vector  # noqa: E402
from mathutils.bvhtree import BVHTree  # noqa: E402
from mathutils.kdtree import KDTree  # noqa: E402

import driftline_pbr as pbr  # noqa: E402
import human_base as hb  # noqa: E402
import human_base_math as hm  # noqa: E402

REPO = os.path.normpath(os.path.join(HERE, "..", ".."))
WEAPON_FBX = os.path.join(REPO, "assets", "models", "Kestrel.fbx")
HAND_POSES_LUAU = os.path.join(REPO, "src", "shared", "Characters", "HandPoses.luau")
NAME = "KestrelArmsV3"

# ---------------------------------------------------------------------------
# Weapon contract (docs/VIEWMODEL_ARMS.md, docs/specs/weapon-models.md 5.2/5.3)
# Weapon design space: studs, X right, Y up, the gun points -Z, root = top of
# the shared pistol grip. Kestrel marker values from tools/blender/build_kestrel.py.
# ---------------------------------------------------------------------------
KESTREL_LEFT_HAND = (-0.02, -0.24, -1.34)  # Marker_LeftHand (support palm target)
GUARD_BOTTOM_Y = -0.17  # Kestrel handguard underside (measured from Kestrel.fbx Guard_Body)
# The game's hip camera in weapon space (GunplayConfig.Viewmodel.HipOffset/HipRotation),
# used to put the visible armour on the side the player actually sees.
HIP_OFFSET = (0.68, -0.66, -1.5)
HIP_ROTATION = (1, 3, -3)
VIEWMODEL_FOV = 70  # spec 5.1 reference FOV (vertical)

# Arm placement (fit_joints targets). Lengths stay anatomical: only the wrist
# point, the forearm / upper-arm directions and the hand frame are authored.
# knuckles = wrist -> middle knuckle direction, palm = palm normal.
FIT = {
    "r": {  # around the shared pistol grip, palm on its right side, index along the frame
        "wrist": (0.13, -0.31, 0.43),
        "knuckles": (-0.06, -0.08, -0.37),
        "palm": (-1.0, 0.0, 0.1),
        "elbow_dir": (0.36, -0.68, 0.98),
        "upper_dir": (0.15, 0.35, 0.92),
    },
    "l": {  # under the 0.35-wide handguard, fingers up its right side, thumb along the left
        "wrist": (-0.17, -0.245, -1.2),
        "knuckles": (0.72, 0.05, -0.69),
        "palm": (0.2, 1.0, 0.0),
        "elbow_dir": (-0.35, -0.45, 0.82),
        "upper_dir": (-0.1, -0.4, 0.9),
    },
}

# ---------------------------------------------------------------------------
# Hand pose library (spec 6.3). Curls in degrees per phalanx toward the palm
# about the calibrated curl axis (HUMAN_BASE.md: local +X here), clamped to
# 75/90/60; spread = degrees about the other local axis on phalanx 1.
# ---------------------------------------------------------------------------
POSES = {
    "GripPistol": {
        "sides": ("r",),
        "use": "every gun's pistol grip, index straight along the frame",
        "curls": {"thumb": (10, 35, 35), "index": (4, 6, 4), "middle": (75, 85, 45), "ring": (75, 85, 45), "pinky": (75, 85, 45)},
        "spread": {"index": -26, "thumb": -10},
    },
    "GripTrigger": {
        "sides": ("r",),
        "use": "index on the trigger (blend from GripPistol by triggerPull)",
        "curls": {"thumb": (10, 35, 35), "index": (8, 38, 22), "middle": (75, 85, 45), "ring": (75, 85, 45), "pinky": (75, 85, 45)},
        "spread": {"index": -14, "thumb": -10},
    },
    "Handguard": {
        "sides": ("l",),
        "use": "support hand under a 0.30-0.40 wide guard, thumb along the left side",
        "curls": {"thumb": (0, 10, 10), "index": (45, 60, 30), "middle": (50, 62, 30), "ring": (52, 62, 30), "pinky": (55, 62, 30)},
        "spread": {"thumb": 15},
    },
    "Narrow": {
        "sides": ("l",),
        "use": "narrow shroud (Wisp), fingers closer",
        "curls": {"thumb": (5, 18, 18), "index": (58, 72, 38), "middle": (62, 75, 40), "ring": (64, 75, 40), "pinky": (66, 75, 40)},
        "spread": {"thumb": 8, "index": 4, "pinky": -4},
    },
    "Vertical": {
        "sides": ("l",),
        "use": "vertical foregrip",
        "curls": {"thumb": (15, 30, 30), "index": (70, 82, 45), "middle": (72, 85, 45), "ring": (74, 85, 45), "pinky": (75, 85, 45)},
        "spread": {"thumb": -5},
    },
    "Pump": {
        "sides": ("l",),
        "use": "pump-action fore-end",
        "curls": {"thumb": (5, 20, 20), "index": (60, 75, 40), "middle": (64, 78, 40), "ring": (66, 78, 40), "pinky": (68, 78, 40)},
        "spread": {"thumb": 10},
    },
    "MagGrab": {
        "sides": ("l",),
        "use": "reloads: open-then-close on the mag (blend with Open)",
        "curls": {"thumb": (10, 25, 25), "index": (40, 55, 25), "middle": (42, 58, 28), "ring": (44, 58, 28), "pinky": (46, 58, 28)},
        "spread": {"thumb": 0},
    },
    "Open": {
        "sides": ("l", "r"),
        "use": "relaxed open hand (ability gesture, slap)",
        "curls": {"thumb": (0, 5, 5), "index": (5, 8, 5), "middle": (6, 9, 6), "ring": (7, 10, 6), "pinky": (8, 10, 6)},
        "spread": {"thumb": 10, "index": -4, "ring": 3, "pinky": 7},
    },
    "Fist": {
        "sides": ("l", "r"),
        "use": "test pose, curl limits",
        "curls": {"thumb": (20, 35, 40), "index": (75, 90, 60), "middle": (75, 90, 60), "ring": (75, 90, 60), "pinky": (75, 90, 60)},
        "spread": {},
    },
}
REST_POSE = {"r": "GripPistol", "l": "Handguard"}

# ---------------------------------------------------------------------------
# Layers (spec 6.2), in studs (0.28 m per stud).
# ---------------------------------------------------------------------------
GLOVE_OFFSET = 0.016  # ~4.5 mm over the skin
CUFF_LENGTH = 0.13  # glove cuff reaches this far up the forearm from the wrist
CUFF_BULGE = 0.008  # neoprene band
SLEEVE_OFFSET = 0.03  # ~8 mm over the skin (snug stretch fabric)
SLEEVE_END = 0.095  # sleeve stops this far behind the wrist: overlaps the cuff by ~1 cm
SLEEVE_HEM = 0.016  # rolled hem depth (gives the sleeve edge thickness)
SLEEVE_ABOVE_ELBOW = 0.22  # sleeve is cut this far above the elbow
RIB_HALF_ANGLE = 55  # ribbed top panel: +-degrees around the visible side
GLOVE_DECIMATE = 0.42  # after one subdivision step (keeps the fingers round)

# Colours (spec 5.3; sRGB hex). Roughness, metallic.
LOOKS = {
    "GloveBack": ("#4E4A45", 0.72, 0.0),
    "GlovePalm": ("#2A2A2C", 0.85, 0.0),
    "GloveTips": ("#5A5E66", 0.60, 0.0),
    "GloveCuff": ("#3A3E45", 0.62, 0.0),
    "Knuckle": ("#3A3E45", 0.48, 0.0),
    "Sleeve": ("#24324F", 0.80, 0.0),
    "SleeveRib": ("#24324F", 0.82, 0.0),
    "Piping": ("#9AA0A8", 0.60, 0.0),
    "Tab": ("#B98A3A", 0.50, 0.0),
    "Bracer": ("#30343A", 0.42, 0.6),
}
ENERGY = "#3FD8FF"
TEXTURE_SIZE = 1024  # spec 5.2: one 1024 set shared by glove, sleeve and armour


def srgb_to_linear(hex_value):
    hex_value = hex_value.lstrip("#")
    out = []
    for i in (0, 2, 4):
        c = int(hex_value[i : i + 2], 16) / 255
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return tuple(out)


def _norm(v):
    length = math.sqrt(sum(x * x for x in v))
    return tuple(x / length for x in v)


def _roblox_angles(rx, ry, rz):
    return Matrix.Rotation(math.radians(rx), 4, "X") @ Matrix.Rotation(math.radians(ry), 4, "Y") @ Matrix.Rotation(math.radians(rz), 4, "Z")


def hip_camera():
    """Camera matrix in weapon design space (the game's hip pose)."""
    return (Matrix.Translation(HIP_OFFSET) @ _roblox_angles(*HIP_ROTATION)).inverted()


def finger_euler(h, side, finger, i, curl, spread):
    """Same maths as human_base.curl_fingers, as a quaternion (bone-local)."""
    a = max(-30.0, min(curl, hb.CURL_LIMITS[i]))
    axis, sign = h.curl_axes.get(f"{finger}_{side}", (0, 1))
    e = [0.0, 0.0, 0.0]
    e[axis] = sign * math.radians(a)
    if i == 0 and spread:
        e[2 - axis] += math.radians(spread)
    return Euler(e, "XYZ").to_quaternion()


def pose_quats(h, side, pose):
    spec = POSES[pose]
    out = {}
    for finger in hm.FINGERS:
        curls = spec["curls"][finger]
        for i in range(3):
            out[f"{finger}_0{i + 1}_{side}"] = finger_euler(h, side, finger, i, curls[i], spec["spread"].get(finger, 0.0))
    return out


def apply_quats(rig, quats):
    hb._activate(rig, "POSE")
    for bone, q in quats.items():
        pb = rig.pose.bones[bone]
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = q
    bpy.ops.object.mode_set(mode="OBJECT")


# ---------------------------------------------------------------------------
# 1. Rig: CC0 base -> both forearms + hands in weapon space -> 39 bones
# ---------------------------------------------------------------------------


def _region_groups(h):
    """Vertex groups that mark the glove panels, measured on the open load pose
    (before any curl): rg_palm (palm side of hand and fingers), rg_tip (index
    and thumb touch tips). They ride along every later step and are removed
    before export."""
    obj = h.mesh
    w = hb._read_weights(obj)
    palm = obj.vertex_groups.new(name="rg_palm")
    tip = obj.vertex_groups.new(name="rg_tip")
    hb._activate(obj)
    for side in hm.SIDES:
        _, normal, _ = hb.hand_frame(h, side)
        n = hb._v(tuple(normal))
        hand_bones = {f"hand_{side}"} | {f"{f}_0{i}_{side}" for f in hm.FINGERS for i in (1, 2, 3)}
        for v in obj.data.vertices:
            groups = w.get(v.index, {})
            hw = sum(x for b, x in groups.items() if b in hand_bones)
            if hw < 0.3:
                continue
            d = v.normal.dot(n)
            palm.add([v.index], max(0.0, min(1.0, (d + 0.05) / 0.35)), "REPLACE")
            t = groups.get(f"index_03_{side}", 0.0) + groups.get(f"thumb_03_{side}", 0.0)
            if t > 0:
                tip.add([v.index], min(1.0, t), "REPLACE")
    # Smooth the panel masks so the seams run clean instead of zig-zagging.
    nbrs = {v.index: [] for v in obj.data.vertices}
    for e in obj.data.edges:
        a, b = e.vertices
        nbrs[a].append(b)
        nbrs[b].append(a)
    for g in (palm, tip):
        val = _region_weight(obj, g.name)
        for _ in range(4):
            val = {i: 0.5 * val.get(i, 0.0) + 0.5 * sum(val.get(j, 0.0) for j in nb) / len(nb) for i, nb in nbrs.items() if nb}
        for i, x in val.items():
            if x > 1e-3:
                g.add([i], x, "REPLACE")


def build_rig():
    """Returns (human, rest_quats, deltas): the skinned arms in the rest pose
    with the pruned 39-bone rig, and per pose/bone the rotation relative to it."""
    hb._reset()
    h = hb.load_base()
    for side in hm.SIDES:
        hb.add_twist_bone(h, side)
    hb.cut_region(h, hb.arm_bones("r") + hb.arm_bones("l"), 0.02)
    _region_groups(h)

    heads = hb.joint_heads(h)
    targets, frames = {}, {}
    for side in hm.SIDES:
        f = FIT[side]
        fore = hm.length(hm.sub(heads[f"hand_{side}"], heads[f"lowerarm_{side}"]))
        upper = hm.length(hm.sub(heads[f"lowerarm_{side}"], heads[f"upperarm_{side}"]))
        elbow = hm.add(f["wrist"], hm.mul(_norm(f["elbow_dir"]), fore))
        shoulder = hm.add(elbow, hm.mul(_norm(f["upper_dir"]), upper))
        targets.update({f"upperarm_{side}": shoulder, f"lowerarm_{side}": elbow, f"hand_{side}": f["wrist"]})
        frames[f"hand_{side}"] = (f["knuckles"], f["palm"], hb.palm_local(h, side))
    hb.fit_joints(h, targets, frames)

    # Pose deltas relative to the rest pose (rest basis R, pose basis X ->
    # new basis R^-1 X, because the rest bake rotates each bone's frame by R).
    rest = {}
    for side in hm.SIDES:
        rest.update(pose_quats(h, side, REST_POSE[side]))
    deltas = {}
    for pose, spec in POSES.items():
        deltas[pose] = {}
        for side in spec["sides"]:
            for bone, q in pose_quats(h, side, pose).items():
                deltas[pose][bone] = rest[bone].inverted() @ q
    apply_quats(h.rig, rest)
    hb.bake_pose(h)
    prune_rig(h)
    return h, deltas


def prune_rig(h):
    """Keep Root + per side upperarm, lowerarm, lowerarm_twist, hand and the 15
    finger bones (spec 6.1). Weights of removed bones go to the same side's
    upper arm (only the elbow blend zone carries any)."""
    keep = set()
    for side in hm.SIDES:
        keep |= {f"upperarm_{side}", f"lowerarm_{side}", f"lowerarm_twist_{side}", f"hand_{side}"}
        keep |= {f"{f}_0{i}_{side}" for f in hm.FINGERS for i in (1, 2, 3)}
    weights = hb._read_weights(h.mesh)
    regions = {}
    merged = {}
    for v, groups in weights.items():
        new = {}
        for bone, wt in groups.items():
            if bone.startswith("rg_"):
                regions.setdefault(v, {})[bone] = wt
                continue
            if bone not in keep:
                bone = "upperarm_l" if bone.endswith("_l") else "upperarm_r" if bone.endswith("_r") else None
                if bone is None:
                    continue
            new[bone] = new.get(bone, 0.0) + wt
        merged[v] = new
    merged = hm.limit_weights(merged, 4)
    for v, groups in regions.items():
        merged.setdefault(v, {}).update(groups)
    hb._write_weights(h.mesh, merged)

    rig = h.rig
    hb._activate(rig, "EDIT")
    arm = rig.data
    for eb in list(arm.edit_bones):
        if eb.name not in keep:
            arm.edit_bones.remove(eb)
    root = arm.edit_bones.new("Root")
    root.head = Vector((0, 0, 0))
    root.tail = Vector((0, 0.2, 0))  # Blender +Y = design -Z: identity rest frame
    root.roll = 0.0
    for side in hm.SIDES:
        up = arm.edit_bones[f"upperarm_{side}"]
        up.use_connect = False
        up.parent = root
    bpy.ops.object.mode_set(mode="OBJECT")
    for name in list(rig.data.bones.keys()):
        if name not in keep and name != "Root":
            raise RuntimeError(f"unexpected bone {name}")


# ---------------------------------------------------------------------------
# 2. Layers
# ---------------------------------------------------------------------------


class ArmFrame:
    """Per side: forearm axis (elbow -> wrist) and the side the camera sees."""

    def __init__(self, h, side):
        heads = hb.joint_heads(h)
        self.side = side
        self.wrist = hb._v(heads[f"hand_{side}"])
        self.elbow = hb._v(heads[f"lowerarm_{side}"])
        self.length = (self.wrist - self.elbow).length
        self.axis = (self.wrist - self.elbow).normalized()
        cam = hb._v(tuple(hip_camera().to_translation()))
        mid = self.elbow.lerp(self.wrist, 0.6)
        self.visible = self.perp(cam - mid)

    def s(self, co):
        """Signed distance along the forearm from the wrist (negative toward the elbow)."""
        return (co - self.wrist).dot(self.axis)

    def perp(self, v):
        v = v - self.axis * v.dot(self.axis)
        return v.normalized()

    def angle_to(self, co, direction):
        """Angle (degrees) around the forearm axis between co and a direction."""
        p = self.perp(co - self.elbow)
        return math.degrees(math.acos(max(-1.0, min(1.0, p.dot(direction)))))

    def around(self, deg):
        """The visible direction rotated about the axis (positive = toward +X side of view)."""
        return (Matrix.Rotation(math.radians(deg), 3, self.axis) @ self.visible).normalized()


def _group_index(obj, name):
    g = obj.vertex_groups.get(name)
    return g.index if g else -1


def _hand_weight(obj, side):
    names = {f"hand_{side}"} | {f"{f}_0{i}_{side}" for f in hm.FINGERS for i in (1, 2, 3)}
    idx = {obj.vertex_groups[n].index for n in names if n in obj.vertex_groups}
    return {v.index: sum(g.weight for g in v.groups if g.group in idx) for v in obj.data.vertices}


def _side_of(obj):
    """Per vertex 'l' or 'r' from the weights."""
    left = {g.index for g in obj.vertex_groups if g.name.endswith("_l")}
    out = {}
    for v in obj.data.vertices:
        wl = sum(g.weight for g in v.groups if g.group in left)
        out[v.index] = "l" if wl > 0.5 else "r"
    return out


def _duplicate(obj, name):
    new = obj.copy()
    new.data = obj.data.copy()
    new.name = new.data.name = name
    bpy.context.scene.collection.objects.link(new)
    for m in list(new.modifiers):
        new.modifiers.remove(m)
    return new


def _keep_vertices(obj, keep):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    kill = [v for v in bm.verts if not keep(v.index)]
    bmesh.ops.delete(bm, geom=kill, context="VERTS")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def _inflate(obj, offset_of):
    """Push every vertex along its smooth normal by offset_of(vertex)."""
    mesh = obj.data
    normals = [v.normal.copy() for v in mesh.vertices]
    for v, n in zip(mesh.vertices, normals):
        v.co += n * offset_of(v)
    mesh.update()


def _materials(obj, names):
    obj.data.materials.clear()
    for n in names:
        mat = bpy.data.materials.get(n) or bpy.data.materials.new(n)
        obj.data.materials.append(mat)
    return {n: i for i, n in enumerate(names)}


def _subdivide_decimate(obj, levels=1, ratio=None):
    hb._activate(obj)
    sub = obj.modifiers.new("Sub", "SUBSURF")
    sub.levels = sub.render_levels = levels
    sub.uv_smooth = "NONE"
    bpy.ops.object.modifier_apply(modifier=sub.name)
    if ratio:
        dec = obj.modifiers.new("Dec", "DECIMATE")
        dec.decimate_type = "COLLAPSE"
        dec.ratio = ratio
        dec.use_symmetry = False
        bpy.ops.object.modifier_apply(modifier=dec.name)
    for p in obj.data.polygons:
        p.use_smooth = True


def _bind(obj, rig):
    obj.parent = rig
    obj.matrix_parent_inverse = rig.matrix_world.inverted()
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = rig


def _region_weight(obj, name):
    gi = _group_index(obj, name)
    out = {}
    if gi < 0:
        return out
    for v in obj.data.vertices:
        for g in v.groups:
            if g.group == gi:
                out[v.index] = g.weight
    return out


def make_glove(h, frames):
    skin = h.mesh
    glove = _duplicate(skin, "Arms_Glove")
    sides = _side_of(glove)
    hw = {s: _hand_weight(glove, s) for s in hm.SIDES}

    def in_glove(i):
        side = sides[i]
        co = glove.data.vertices[i].co
        return frames[side].s(co) > -CUFF_LENGTH or hw[side][i] > 0.5

    _keep_vertices(glove, in_glove)
    sides = _side_of(glove)
    _snap_ends(glove, frames, sides, [(lambda s, f: s < -0.04, lambda f: -CUFF_LENGTH)])

    def offset(v):
        s = frames[sides[v.index]].s(v.co)
        bulge = CUFF_BULGE if -CUFF_LENGTH + 0.01 < s < -0.012 else 0.0
        return GLOVE_OFFSET + bulge

    _inflate(glove, offset)

    # Panel masks as a smooth colour attribute (R palm, G touch tips, B cuff):
    # subdivision interpolates it, so the seams follow curves, not mesh edges.
    _materials(glove, ["Glove"])
    palm = _region_weight(glove, "rg_palm")
    tip = _region_weight(glove, "rg_tip")
    hw = {s: _hand_weight(glove, s) for s in hm.SIDES}
    attr = glove.data.color_attributes.new("panel", "FLOAT_COLOR", "POINT")
    for v in glove.data.vertices:
        side = sides[v.index]
        s = frames[side].s(v.co)
        cuff = 1.0 if (s < -0.02 and hw[side][v.index] < 0.6) else 0.0
        attr.data[v.index].color = (palm.get(v.index, 0.0), tip.get(v.index, 0.0), cuff, 1.0)
    _subdivide_decimate(glove, 1, GLOVE_DECIMATE)
    return glove


def _rolled_hem(obj, frames, sides, at_wrist=True):
    """Extrude the sleeve's wrist edge inward so the opening shows a thickness."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    edges = []
    for e in bm.edges:
        if not e.is_boundary:
            continue
        side = sides[e.verts[0].index]
        s = frames[side].s(e.verts[0].co)
        if (s > -SLEEVE_END - 0.06) == at_wrist:
            edges.append(e)
    res = bmesh.ops.extrude_edge_only(bm, edges=edges)
    new_verts = [g for g in res["geom"] if isinstance(g, bmesh.types.BMVert)]
    new_set = set(new_verts)
    deform = bm.verts.layers.deform.active
    for v in new_verts:
        src = next((e.other_vert(v) for e in v.link_edges if e.other_vert(v) not in new_set), None)
        if src is None:
            continue
        if deform is not None:
            v[deform].clear()
            for k, wt in src[deform].items():
                v[deform][k] = wt
        f = min(frames.values(), key=lambda fr: (src.co - fr.wrist).length)
        v.co = src.co - f.perp(src.co - f.elbow) * SLEEVE_HEM - f.axis * 0.008
    bm.normal_update()
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


SLEEVE_MATERIALS = ["Sleeve", "SleeveRib", "Piping"]


def _snap_ends(obj, frames, sides, ends):
    """Move boundary vertices along the forearm axis onto clean cut rings:
    ends = [(predicate(s), target_s(frame))]. Gives round openings instead of
    the zig-zag left by cutting along mesh edges."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    for v in bm.verts:
        if not v.is_boundary:
            continue
        f = frames[sides[v.index]]
        s = f.s(v.co)
        for test, target in ends:
            if test(s, f):
                v.co += f.axis * (target(f) - s)
                break
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def _cap_elbow_end(obj, frames, sides):
    """Close the sleeve above the elbow so no open tube shows when the IK
    brings the upper arm into view."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    edges = [e for e in bm.edges if e.is_boundary and frames[sides[e.verts[0].index]].s(e.verts[0].co) < -frames[sides[e.verts[0].index]].length]
    res = bmesh.ops.holes_fill(bm, edges=edges, sides=0)
    if res["faces"]:
        bmesh.ops.poke(bm, faces=res["faces"])
    bm.normal_update()
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def make_sleeve(h, frames):
    skin = h.mesh
    sleeve = _duplicate(skin, "Arms_Sleeve")
    sides = _side_of(sleeve)
    hw = {s: _hand_weight(sleeve, s) for s in hm.SIDES}

    def in_sleeve(i):
        side = sides[i]
        f = frames[side]
        s = f.s(sleeve.data.vertices[i].co)
        return -(f.length + SLEEVE_ABOVE_ELBOW) < s < -SLEEVE_END and hw[side][i] < 0.3

    _keep_vertices(sleeve, in_sleeve)
    sides = _side_of(sleeve)
    _snap_ends(
        sleeve,
        frames,
        sides,
        [
            (lambda s, f: s > -SLEEVE_END - 0.12, lambda f: -SLEEVE_END),
            (lambda s, f: s < -f.length, lambda f: -(f.length + SLEEVE_ABOVE_ELBOW)),
        ],
    )
    sides = _side_of(sleeve)

    def sleeve_offset(v):
        s = frames[sides[v.index]].s(v.co)
        near = max(0.0, min(1.0, (s + SLEEVE_END + 0.12) / 0.12))  # 0 far, 1 at the hem
        return SLEEVE_OFFSET - 0.006 * near

    _inflate(sleeve, sleeve_offset)
    sides = _side_of(sleeve)
    _rolled_hem(sleeve, frames, sides)
    _cap_elbow_end(sleeve, frames, _side_of(sleeve))
    sides = _side_of(sleeve)
    slots = _materials(sleeve, SLEEVE_MATERIALS)
    for p in sleeve.data.polygons:
        side = sides[p.vertices[0]]
        f = frames[side]
        c = sleeve.matrix_world.inverted() @ p.center
        if f.angle_to(c, f.visible) < RIB_HALF_ANGLE and f.s(c) < -SLEEVE_END - 0.03:
            p.material_index = slots["SleeveRib"]
        else:
            p.material_index = slots["Sleeve"]
    _subdivide_decimate(sleeve, 1, 0.5)
    return sleeve


# ---------------------------------------------------------------------------
# Hard-surface pieces (Arms_Armor, Arms_Energy) and piping
# ---------------------------------------------------------------------------


def _surface_point(bvh, origin, direction, fallback):
    hit = bvh.ray_cast(origin, direction, 2.0)
    if hit[0] is None:
        return origin + direction * fallback, direction
    return hit[0], hit[1]


def _bvh(obj):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.transform(obj.matrix_world)
    tree = BVHTree.FromBMesh(bm)
    bm.free()
    return tree


def _box(bm, center, x, y, z, size, bevel=0.0):
    """A box with axes x/y/z (unit vectors) and size (sx, sy, sz) into bm."""
    m = Matrix((x, y, z)).transposed()
    ret = bmesh.ops.create_cube(bm, size=1.0)
    verts = ret["verts"]
    for v in verts:
        local = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
        v.co = center + m @ local
    if bevel > 0:
        edges = list({e for v in verts for e in v.link_edges})
        bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=2, profile=0.5, affect="EDGES", clamp_overlap=True)
    return verts


def _new_object(name, bm, materials):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    for n in materials:
        obj.data.materials.append(bpy.data.materials.get(n) or bpy.data.materials.new(n))
    for p in mesh.polygons:
        p.material_index = 0
    return obj


def _shell(bvh, frame, s0, s1, centre_dir, half_angle, lift, thickness, rows=12, cols=10, taper=0.35, chamfer=0.25):
    """A hard-surface shell that follows the sleeve: rows along the forearm
    (s0 -> s1, signed distance from the wrist), columns around it inside
    +-half_angle of centre_dir; the angular width tapers toward both ends and
    the outer skin is chamfered down at the ends. Returns (bm, outer_grid)."""
    bm = bmesh.new()
    outer, inner = [], []
    for i in range(rows):
        u = i / (rows - 1)
        s = s0 + (s1 - s0) * u
        end = abs(2 * u - 1)
        half = half_angle * (1 - taper * end**3)
        thick = thickness * (1 - chamfer * end**4)
        row_o, row_i = [], []
        for j in range(cols):
            a = -half + 2 * half * j / (cols - 1)
            d = (Matrix.Rotation(math.radians(a), 3, frame.axis) @ centre_dir).normalized()
            c = frame.wrist + frame.axis * s
            p, _ = _surface_point(bvh, c + d * 0.6, -d, 0.12)
            edge = abs(2 * j / (cols - 1) - 1)
            row_i.append(bm.verts.new(p + d * lift))
            row_o.append(bm.verts.new(p + d * (lift + thick * (1 - 0.35 * edge**6))))
        outer.append(row_o)
        inner.append(row_i)
    for i in range(rows - 1):
        for j in range(cols - 1):
            bm.faces.new((outer[i][j], outer[i][j + 1], outer[i + 1][j + 1], outer[i + 1][j]))
            bm.faces.new((inner[i][j], inner[i + 1][j], inner[i + 1][j + 1], inner[i][j + 1]))
    # Rim walls around the border.
    ring = [(0, j) for j in range(cols)] + [(i, cols - 1) for i in range(1, rows)]
    ring += [(rows - 1, j) for j in range(cols - 2, -1, -1)] + [(i, 0) for i in range(rows - 2, 0, -1)]
    for k in range(len(ring)):
        a, b = ring[k], ring[(k + 1) % len(ring)]
        bm.faces.new((outer[a[0]][a[1]], inner[a[0]][a[1]], inner[b[0]][b[1]], outer[b[0]][b[1]]))
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    return bm, outer


def _sharpen(obj, angle=35):
    for p in obj.data.polygons:
        p.use_smooth = True
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    for e in bm.edges:
        if len(e.link_faces) == 2 and e.calc_face_angle(0) > math.radians(angle):
            e.smooth = False
    bm.to_mesh(obj.data)
    bm.free()


def _rigid(obj, bone, rig):
    for g in list(obj.vertex_groups):
        obj.vertex_groups.remove(g)
    g = obj.vertex_groups.new(name=bone)
    g.add([v.index for v in obj.data.vertices], 1.0, "REPLACE")
    _bind(obj, rig)


def _copy_weights(obj, source, rig, only=None):
    """Nearest-surface weight transfer from the skin (3 nearest vertices,
    inverse distance), optionally restricted to the bones in `only`."""
    kd = KDTree(len(source.data.vertices))
    for v in source.data.vertices:
        kd.insert(source.matrix_world @ v.co, v.index)
    kd.balance()
    sw = hb._read_weights(source)
    per = {}
    for v in obj.data.vertices:
        acc = {}
        total = 0.0
        for _, idx, dist in kd.find_n(obj.matrix_world @ v.co, 3):
            wgt = 1.0 / max(dist, 1e-4)
            total += wgt
            for b, x in sw.get(idx, {}).items():
                if b.startswith("rg_") or (only and b not in only):
                    continue
                acc[b] = acc.get(b, 0.0) + x * wgt
        per[v.index] = {b: x / total for b, x in acc.items()}
    hb._write_weights(obj, hm.limit_weights(per, 4))
    _bind(obj, rig)


ARMOR_MATERIALS = ["Knuckle", "Tab", "Bracer"]


def _fin(bm, frame, outer_line, heights, thickness=0.016, lean=0.55):
    """Swept fin on a line of shell points: heights per point (studs); the top
    edge trails back toward the elbow by lean x height."""
    verts = []
    for p, (normal, height) in zip(outer_line, heights):
        base = p - normal * 0.004
        top = p + normal * height - frame.axis * (height * lean)
        side = frame.axis.cross(normal).normalized() * (thickness / 2)
        t = side * (1 - 0.6 * min(1.0, height / max(heights[k][1] for k in range(len(heights)))))
        verts.append([bm.verts.new(base - side), bm.verts.new(top - t), bm.verts.new(top + t), bm.verts.new(base + side)])
    for a, b in zip(verts, verts[1:]):
        for k in range(4):
            bm.faces.new((a[k], b[k], b[(k + 1) % 4], a[(k + 1) % 4]))
    bm.faces.new(list(reversed(verts[0])))
    bm.faces.new(verts[-1])
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))


def make_armor(h, frames, glove, sleeve, hand_parts=None):
    """Knuckle guards (4 segments per hand), cuff pull tabs, left gate-emitter
    bracer with a swept fin and cyan slot, right splint. Returns (armor, energy).
    hand_parts(h, frames, glove_bvh, side) -> [(bm, bone, material)] replaces the
    per-hand knuckle boxes (tools/hero/glove_hero.py)."""
    rig = h.rig
    heads = hb.joint_heads(h)
    gbvh = _bvh(glove)
    sbvh = _bvh(sleeve)
    parts = []  # (bm, bone or None = copy skin weights, material)

    for side in hm.SIDES:
        fingers, palm, _ = hb.hand_frame(h, side)
        back = -hb._v(tuple(palm))
        knuckles = [hb._v(heads[f"{f}_01_{side}"]) for f in ("index", "middle", "ring", "pinky")]
        line = (knuckles[3] - knuckles[0]).normalized()
        fdir = hb._v(tuple(fingers)).normalized()
        if hand_parts is not None:
            parts += hand_parts(h, frames, gbvh, side)
            knuckles = []
        for i, k in enumerate(knuckles):
            nb = [knuckles[j] for j in (i - 1, i + 1) if 0 <= j < 4]
            spacing = sum((k - n).length for n in nb) / len(nb)
            origin = k - fdir * 0.075
            p, n = _surface_point(gbvh, origin + back * 0.3, -back, 0.05)
            z = n.normalized() if n.dot(back) > 0.3 else back
            x = (line - z * line.dot(z)).normalized()
            y = z.cross(x)
            bm = bmesh.new()
            _box(bm, p + z * 0.0085, x, y, z, (spacing * 0.84, 0.044, 0.012), bevel=0.004)
            parts.append((bm, f"hand_{side}", "Knuckle"))
        # Gold pull tab on the exposed cuff band, on the back of the wrist.
        f = frames[side]
        centre = f.wrist + f.axis * (-0.05)
        p, n = _surface_point(gbvh, centre + back * 0.3, -back, 0.06)
        z = n.normalized()
        y = (f.axis - z * f.axis.dot(z)).normalized()
        x = y.cross(z)
        bm = bmesh.new()
        _box(bm, p + z * 0.006 - y * 0.012, x, y, z, (0.032, 0.068, 0.008), bevel=0.003)
        parts.append((bm, None, "Tab"))

    # Left gate-emitter bracer on the side the camera sees.
    fl = frames["l"]
    s0, s1 = -0.6, -0.25
    bm, outer = _shell(sbvh, fl, s0, s1, fl.visible, 58, 0.006, 0.03)
    parts.append((bm, "lowerarm_twist_l", "Bracer"))
    # Swept fin along the bracer's outer edge (the side away from the gun, -X).
    cols = len(outer[0])
    edge_col = 1 if (outer[0][1].co.x < outer[0][-2].co.x) else cols - 2
    line, heights = [], []
    rows = len(outer)
    for i in range(1, rows - 1):
        p = outer[i][edge_col].co.copy()
        normal = fl.perp(p - fl.elbow)
        u = (i - 1) / (rows - 3)  # 0 at s0 (elbow side) .. 1 at the wrist side
        height = 0.065 * math.sin(math.pi * min(1.0, u * 1.15)) ** 0.8 if u < 0.87 else 0.0
        line.append(p)
        heights.append((normal, max(height, 0.002)))
    fin = bmesh.new()
    _fin(fin, fl, line, heights)
    parts.append((fin, "lowerarm_twist_l", "Tab"))

    # Cyan slot: a strip along the bracer's centre line, just proud of it.
    energy = bmesh.new()
    mid = cols // 2
    strip = []
    for i in range(2, rows - 2):
        a, b = outer[i][mid - 1].co, outer[i][mid].co
        centre = (a + b) / 2
        normal = fl.perp(centre - fl.elbow)
        across = (b - a).normalized() * 0.011
        top = centre + normal * 0.0025
        strip.append((energy.verts.new(top - across), energy.verts.new(top + across)))
    for a, b in zip(strip, strip[1:]):
        energy.faces.new((a[0], b[0], b[1], a[1]))
    ext = bmesh.ops.extrude_face_region(energy, geom=list(energy.faces))
    for g in ext["geom"]:
        if isinstance(g, bmesh.types.BMVert):
            g.co += fl.perp(g.co - fl.elbow) * 0.0035
    bmesh.ops.recalc_face_normals(energy, faces=list(energy.faces))

    # Right forearm: a slim aerodynamic splint toward the outer (+X) side.
    fr = frames["r"]
    splint_dir = fr.perp(fr.visible + Vector((1.1, 0, 0)))
    bm, _ = _shell(sbvh, fr, -0.56, -0.24, splint_dir, 17, 0.005, 0.016, rows=10, cols=5, taper=0.7, chamfer=0.5)
    parts.append((bm, "lowerarm_twist_r", "Bracer"))

    objs = []
    for bm, bone, mat in parts:
        obj = _new_object("ArmorPart", bm, ARMOR_MATERIALS)
        idx = ARMOR_MATERIALS.index(mat)
        for poly in obj.data.polygons:
            poly.material_index = idx
        _sharpen(obj)
        if bone:
            _rigid(obj, bone, rig)
        else:
            _copy_weights(obj, h.mesh, rig)
        objs.append(obj)
    armor = _join(objs, "Arms_Armor")
    en = _new_object("Arms_Energy", energy, ["Energy"])
    _sharpen(en)
    _rigid(en, "lowerarm_twist_l", rig)
    return armor, en


def _join(objs, name):
    """Join objects that already share one material list (same order)."""
    hb._activate(objs[0])
    for o in objs:
        o.select_set(True)
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = obj.data.name = name
    return obj


def make_piping(h, frames, sleeve):
    """Seam piping along the edge of the ribbed panel (real geometry, part of
    Arms_Sleeve)."""
    sbvh = _bvh(sleeve)
    bm = bmesh.new()
    for side in hm.SIDES:
        f = frames[side]
        for edge in (RIB_HALF_ANGLE, -RIB_HALF_ANGLE):
            d = f.around(edge)
            rings = []
            n_steps = 14
            s_start, s_end = -(f.length + SLEEVE_ABOVE_ELBOW) + 0.05, -SLEEVE_END - 0.035
            for i in range(n_steps + 1):
                s = s_start + (s_end - s_start) * i / n_steps
                c = f.wrist + f.axis * s
                p, n = _surface_point(sbvh, c + d * 0.5, -d, 0.1)
                centre = p + d * 0.004
                u = d
                w = f.axis.cross(u).normalized()
                ring = []
                for k in range(6):
                    a = 2 * math.pi * k / 6
                    ring.append(bm.verts.new(centre + (u * math.cos(a) + w * math.sin(a)) * 0.0075))
                rings.append(ring)
            for a, b in zip(rings, rings[1:]):
                for k in range(6):
                    bm.faces.new((a[k], a[(k + 1) % 6], b[(k + 1) % 6], b[k]))
    pipe = _new_object("Piping", bm, SLEEVE_MATERIALS)
    for p in pipe.data.polygons:
        p.use_smooth = True
        p.material_index = SLEEVE_MATERIALS.index("Piping")
    return pipe


# ---------------------------------------------------------------------------
# 3. Materials and bake
# ---------------------------------------------------------------------------


def _look_channels(g, coord, name):
    """Sockets (color, roughness, metallic, height) of one panel look."""
    hex_color, rough, metal = LOOKS[name]
    base = srgb_to_linear(hex_color)
    broad = g.noise(6.0, 3.0, 0.5, coord)
    grain = g.noise(140.0, 4.0, 0.55, coord)
    height = g.math("MULTIPLY", grain, 0.08)
    shade = g.math("ADD", 0.94, g.math("MULTIPLY", broad, 0.12))
    if name in ("GloveBack", "Sleeve", "GloveCuff"):
        scale = {"GloveBack": 90.0, "Sleeve": 70.0, "GloveCuff": 60.0}[name]
        w1 = g.node("ShaderNodeTexWave", wave_type="BANDS", bands_direction="X", Scale=scale, Distortion=0.6)
        w2 = g.node("ShaderNodeTexWave", wave_type="BANDS", bands_direction="Z", Scale=scale, Distortion=0.6)
        g.links.new(coord, w1.inputs["Vector"])
        g.links.new(coord, w2.inputs["Vector"])
        weave = g.math("MULTIPLY", w1.outputs["Fac"], w2.outputs["Fac"])
        height = g.math("ADD", height, g.math("MULTIPLY", weave, 0.5))
        shade = g.math("MULTIPLY", shade, g.math("ADD", 0.93, g.math("MULTIPLY", weave, 0.1)))
    elif name == "GlovePalm":
        vor = g.node("ShaderNodeTexVoronoi", feature="F1", Scale=48.0)
        g.links.new(coord, vor.inputs["Vector"])
        holes = g.math("LESS_THAN", vor.outputs["Distance"], 0.16)
        nap = g.noise(260.0, 6.0, 0.7, coord)
        height = g.math("SUBTRACT", g.math("MULTIPLY", nap, 0.25), g.math("MULTIPLY", holes, 0.6))
        shade = g.math("MULTIPLY", shade, g.math("SUBTRACT", 1.0, g.math("MULTIPLY", holes, 0.45)))
    elif name == "SleeveRib":
        rib = g.node("ShaderNodeTexWave", wave_type="BANDS", bands_direction="DIAGONAL", Scale=26.0, Distortion=0.0)
        rib.wave_profile = "SAW"
        g.links.new(coord, rib.inputs["Vector"])
        height = g.math("ADD", height, g.math("MULTIPLY", rib.outputs["Fac"], 0.9))
        shade = g.math("MULTIPLY", shade, g.math("ADD", 0.86, g.math("MULTIPLY", rib.outputs["Fac"], 0.16)))
    elif name == "GloveTips":
        dots = g.noise(420.0, 2.0, 0.5, coord)
        height = g.math("ADD", height, g.math("MULTIPLY", dots, 0.2))
    tint = g.node("ShaderNodeMix", data_type="RGBA", blend_type="MULTIPLY")
    g.set(tint, 0, 1.0)
    tint.inputs[6].default_value = (*base, 1.0)
    g.links.new(shade, tint.inputs[7])
    rough_sock = g.math("ADD", rough - 0.05, g.math("MULTIPLY", g.noise(9.0, 5.0, 0.6, coord), 0.1))
    metal_sock = g.math("ADD", metal, 0.0)
    return tint.outputs[2], rough_sock, metal_sock, height


def _finish_material(g, mat, color, rough_sock, metal_sock, height, hard=False, base_for_wear=None):
    """Cavity grime, optional edge wear, bump, BSDF; registers bake sockets."""
    coord = g.node("ShaderNodeTexCoord").outputs["Object"]
    ao = g.node("ShaderNodeAmbientOcclusion", samples=12, only_local=True, Distance=0.035)
    cavity = g.math("SUBTRACT", 1.0, ao.outputs["AO"])
    dark = g.node("ShaderNodeMix", data_type="RGBA", blend_type="MULTIPLY")
    g.set(dark, 0, 1.0)
    g.links.new(color, dark.inputs[6])
    dark.inputs[7].default_value = (0.35, 0.35, 0.35, 1.0)
    color = g.mix_color(g.math("MULTIPLY", cavity, 0.55, clamp=True), color, dark.outputs[2])
    rough_sock = g.math("ADD", rough_sock, g.math("MULTIPLY", cavity, 0.12), clamp=True)
    if hard:
        geo = g.node("ShaderNodeNewGeometry")
        bev = g.node("ShaderNodeBevel", samples=8, Radius=0.006)
        dot = g.node("ShaderNodeVectorMath", operation="DOT_PRODUCT")
        g.links.new(bev.outputs["Normal"], dot.inputs[0])
        g.links.new(geo.outputs["Normal"], dot.inputs[1])
        edge = g.math("MULTIPLY", g.math("SUBTRACT", 1.0, dot.outputs["Value"]), 10.0, clamp=True)
        wear = g.math("GREATER_THAN", g.math("MULTIPLY", edge, g.noise(30.0, 6.0, 0.7, coord)), 0.42)
        lift = g.node("ShaderNodeMix", data_type="RGBA", blend_type="SCREEN")
        g.set(lift, 0, 0.35)
        g.links.new(color, lift.inputs[6])
        lift.inputs[7].default_value = (0.5, 0.5, 0.5, 1.0)
        color = g.mix_color(wear, color, lift.outputs[2])
        rough_sock = g.mix_float(wear, rough_sock, 0.3)
    bump = g.node("ShaderNodeBump", Strength=0.45, Distance=0.002)
    g.links.new(height, bump.inputs["Height"])
    bsdf = g.node("ShaderNodeBsdfPrincipled")
    g.links.new(color, bsdf.inputs["Base Color"])
    g.links.new(rough_sock, bsdf.inputs["Roughness"])
    g.links.new(metal_sock, bsdf.inputs["Metallic"])
    g.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    out = g.node("ShaderNodeOutputMaterial")
    g.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    emit = g.node("ShaderNodeEmission")
    emit.name = "BAKE_EMIT"
    emit.inputs["Strength"].default_value = 1.0
    pbr._channel_sockets[mat.name] = {"Color": color, "Roughness": rough_sock, "Metalness": metal_sock}
    return mat


def _new_graph(name):
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    mat.use_nodes = True
    g = pbr._G(mat)
    for n in list(g.nodes):
        g.nodes.remove(n)
    return mat, g


def _source_material(name):
    """Procedural bake source for one panel look (patterns in object space, studs)."""
    mat, g = _new_graph(name)
    coord = g.node("ShaderNodeTexCoord").outputs["Object"]
    color, rough, metal, height = _look_channels(g, coord, name)
    return _finish_material(g, mat, color, rough, metal, height, hard=name in ("Bracer", "Tab"))


def _glove_material():
    """One glove material: back fabric, perforated suede palm, touch tips and
    neoprene cuff blended by the 'panel' colour attribute (R palm, G tips,
    B cuff), plus a stitched seam where palm meets back."""
    mat, g = _new_graph("Glove")
    coord = g.node("ShaderNodeTexCoord").outputs["Object"]
    attr = g.node("ShaderNodeAttribute", attribute_name="panel")
    sep = g.node("ShaderNodeSeparateColor")
    g.links.new(attr.outputs["Color"], sep.inputs[0])
    palm_raw, tip_raw, cuff_raw = sep.outputs[0], sep.outputs[1], sep.outputs[2]

    def step(x, lo, hi):
        n = g.node("ShaderNodeMapRange", interpolation_type="SMOOTHSTEP")
        g.links.new(x, n.inputs["Value"])
        n.inputs["From Min"].default_value = lo
        n.inputs["From Max"].default_value = hi
        return n.outputs["Result"]

    palm = step(palm_raw, 0.42, 0.58)
    tip = step(tip_raw, 0.4, 0.6)
    cuff = step(cuff_raw, 0.45, 0.55)
    looks = {n: _look_channels(g, coord, n) for n in ("GloveBack", "GlovePalm", "GloveTips", "GloveCuff")}

    def blend(idx, mixer):
        a = looks["GloveBack"][idx]
        for name, fac in (("GlovePalm", palm), ("GloveTips", tip), ("GloveCuff", cuff)):
            a = mixer(fac, a, looks[name][idx])
        return a

    color = blend(0, g.mix_color)
    rough = blend(1, g.mix_float)
    metal = blend(2, g.mix_float)
    height = blend(3, g.mix_float)
    # Seam: a thin stitched groove where the palm mask crosses 0.5.
    dist = g.math("ABSOLUTE", g.math("SUBTRACT", palm_raw, 0.5))
    seam = g.math("SUBTRACT", 1.0, step(dist, 0.015, 0.05))
    seam = g.math("MULTIPLY", seam, g.math("SUBTRACT", 1.0, cuff))
    stitch = g.node("ShaderNodeTexWave", wave_type="RINGS", Scale=180.0, Distortion=0.0)
    g.links.new(coord, stitch.inputs["Vector"])
    height = g.math("SUBTRACT", height, g.math("MULTIPLY", seam, g.math("ADD", 0.35, g.math("MULTIPLY", stitch.outputs["Fac"], 0.25))))
    seam_col = g.node("ShaderNodeMix", data_type="RGBA", blend_type="MULTIPLY")
    g.set(seam_col, 0, 1.0)
    g.links.new(color, seam_col.inputs[6])
    seam_col.inputs[7].default_value = (0.55, 0.55, 0.55, 1.0)
    color = g.mix_color(g.math("MULTIPLY", seam, 0.8), color, seam_col.outputs[2])
    return _finish_material(g, mat, color, rough, metal, height)


def energy_material():
    mat = bpy.data.materials.get("Energy") or bpy.data.materials.new("Energy")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    c = srgb_to_linear(ENERGY)
    bsdf.inputs["Base Color"].default_value = (*c, 1)
    bsdf.inputs["Emission Color"].default_value = (*c, 1)
    bsdf.inputs["Emission Strength"].default_value = 6.0
    return mat


def clay_materials():
    """--no-bake: plain colours per panel (fast previews; the glove shows its
    back colour only)."""
    looks = dict(LOOKS)
    looks["Glove"] = LOOKS["GloveBack"]
    for name, (hex_color, rough, metal) in looks.items():
        mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Base Color"].default_value = (*srgb_to_linear(hex_color), 1)
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
    energy_material()


UV_WEIGHT = {"Arms_Glove": 1.55, "Arms_Sleeve": 0.9, "Arms_Armor": 1.0, "Piping": 0.35}


def weighted_atlas(objects, margin=0.005):
    """One shared atlas, but with texel density weighted per mesh: the gloves
    are what the player looks at, the piping tubes need almost nothing."""
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=margin, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    for obj in objects:
        uv = obj.data.uv_layers.active.data
        base = UV_WEIGHT.get(obj.name, 1.0)
        piping = SLEEVE_MATERIALS.index("Piping") if obj.name == "Arms_Sleeve" else -1
        for p in obj.data.polygons:
            k = UV_WEIGHT["Piping"] if p.material_index == piping else base
            for li in p.loop_indices:
                uv[li].uv = uv[li].uv * k
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, margin=margin, scale=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.select_all(action="DESELECT")


def bake(objects, out_dir, size=TEXTURE_SIZE, samples=16):
    """Bake every panel material of `objects` into one shared texture set
    (Color/Normal/Roughness/Metalness, like driftline_pbr.bake_set but with
    several material slots per mesh). Returns the final material."""
    for name in LOOKS:
        if not name.startswith("Glove"):
            _source_material(name)
    _glove_material()
    weighted_atlas(objects)
    pbr._setup_cycles(samples)
    images = {ch: pbr._image(f"{NAME}_{ch}", size, ch != "Color") for ch in ("Color", "Normal", "Roughness", "Metalness")}
    mats = {m.name: m for o in objects for m in o.data.materials if m}
    targets = {}
    for mat in mats.values():
        node = mat.node_tree.nodes.new("ShaderNodeTexImage")
        node.name = "BAKE_TARGET"
        targets[mat.name] = node
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    for channel, img in images.items():
        for mat in mats.values():
            nt = mat.node_tree
            target = targets[mat.name]
            target.image = img
            nt.nodes.active = target
            out = next(n for n in nt.nodes if n.bl_idname == "ShaderNodeOutputMaterial")
            bsdf = next(n for n in nt.nodes if n.bl_idname == "ShaderNodeBsdfPrincipled")
            emit = nt.nodes["BAKE_EMIT"]
            if channel == "Normal":
                nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
            else:
                for link in list(emit.inputs["Color"].links):
                    nt.links.remove(link)
                nt.links.new(pbr._channel_sockets[mat.name][channel], emit.inputs["Color"])
                nt.links.new(emit.outputs["Emission"], out.inputs["Surface"])
        if channel == "Normal":
            bpy.ops.object.bake(type="NORMAL", normal_space="TANGENT")
        else:
            bpy.ops.object.bake(type="EMIT")
        path = os.path.join(out_dir, img.name + ".png")
        img.filepath_raw = os.path.abspath(path)
        img.file_format = "PNG"
        img.save()
        print("  baked", path, flush=True)

    final = bpy.data.materials.new(NAME)
    final.use_nodes = True
    nt = final.node_tree
    bsdf = nt.nodes.get("Principled BSDF")

    def tex(channel, non_color):
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = bpy.data.images.load(os.path.abspath(os.path.join(out_dir, f"{NAME}_{channel}.png")))
        if non_color:
            n.image.colorspace_settings.name = "Non-Color"
        return n

    nt.links.new(tex("Color", False).outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(tex("Metalness", True).outputs["Color"], bsdf.inputs["Metallic"])
    nt.links.new(tex("Roughness", True).outputs["Color"], bsdf.inputs["Roughness"])
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tex("Normal", True).outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    for obj in objects:
        obj.data.materials.clear()
        obj.data.materials.append(final)
    for img in images.values():
        bpy.data.images.remove(img)
    return final


# ---------------------------------------------------------------------------
# 4. Markers, export, report, HandPoses.luau
# ---------------------------------------------------------------------------


def _marker(name, design_point):
    bpy.ops.mesh.primitive_cube_add(size=0.03, location=hb._v(design_point))
    obj = bpy.context.object
    obj.name = obj.data.name = "Marker_" + name
    return obj


def palm_centre(h, side):
    """Palm centre on the skin surface (rest pose, design studs)."""
    heads = hb.joint_heads(h)
    wrist = Vector(heads[f"hand_{side}"])
    knuckle = Vector(heads[f"middle_01_{side}"])
    _, palm, _ = hb.hand_frame(h, side)
    inside = wrist.lerp(knuckle, 0.55)
    bvh = _bvh(h.mesh)
    origin = hb._v(tuple(inside))
    hit, _ = _surface_point(bvh, origin, hb._v(tuple(palm)), 0.04)
    return hb._design(hit)


def markers(h):
    heads = hb.joint_heads(h)
    objs = [_marker("Root", (0, 0, 0)), _marker("Front", (0, 0, -1)), _marker("Top", (0, 1, 0))]
    for side, label in (("r", "Right"), ("l", "Left")):
        objs.append(_marker(f"{label}Palm", palm_centre(h, side)))
        objs.append(_marker(f"{label}Wrist", heads[f"hand_{side}"]))
        objs.append(_marker(f"{label}Elbow", heads[f"lowerarm_{side}"]))
        objs.append(_marker(f"{label}Shoulder", heads[f"upperarm_{side}"]))
    return objs


def _strip_regions(objs):
    for obj in objs:
        for g in list(obj.vertex_groups):
            if g.name.startswith("rg_"):
                obj.vertex_groups.remove(g)


def write_hand_poses(h, deltas, path=HAND_POSES_LUAU):
    lines = [
        "--[[",
        "\tHandPoses (GENERATED by tools/blender/build_kestrel_arms_v3.py, do not edit by hand)",
        "",
        "\tFinger poses for the skinned first-person arms (spec 10, section 6.3). Each pose maps",
        "\tbone names to a rotation quaternion { x, y, z, w } in the bone's local frame, relative",
        "\tto the bind (rest) pose of the arms FBX: use it as Bone.Transform",
        "\t(CFrame.new(0, 0, 0, x, y, z, w)). The rest pose is the Kestrel AR hold:",
        "\tright hand GripPistol, left hand Handguard, so those two poses are identity.",
        "",
        "\tCurl axis of every finger bone: local +X (HUMAN_BASE.md deviation 1); curls are",
        "\tclamped to 75/90/60 degrees per phalanx. Pose degrees are listed in the build script.",
        "\tUnverified in Studio until H3: the bone-local frames are assumed to survive the FBX",
        "\timport unchanged (primary bone axis Y, secondary X); the Fist pose is the quick check.",
        "]]",
        "",
        "export type Quat = { number }",
        "export type Pose = {",
        "\tsides: { string },",
        "\tuse: string,",
        "\tbones: { [string]: Quat },",
        "}",
        "",
        "local HandPoses = {}",
        "",
        "-- Pose baked into the bind pose, per side.",
        f'HandPoses.Rest = {{ r = "{REST_POSE["r"]}", l = "{REST_POSE["l"]}" }}',
        "",
        "HandPoses.Poses = {",
    ]
    for pose, spec in POSES.items():
        lines.append(f"\t{pose} = {{")
        lines.append("\t\tsides = { " + ", ".join(f'"{s}"' for s in spec["sides"]) + " },")
        lines.append(f'\t\tuse = "{spec["use"]}",')
        lines.append("\t\tbones = {")
        for bone in sorted(deltas[pose]):
            q = deltas[pose][bone].normalized()
            if q.w < 0:
                q = -q
            vals = [q.x, q.y, q.z, q.w]
            txt = ", ".join(_num(v) for v in vals)
            lines.append(f"\t\t\t{bone} = {{ {txt} }},")
        lines.append("\t\t},")
        lines.append("\t},")
    lines += [
        "} :: { [string]: Pose }",
        "",
        "-- Finger bone names of one side, in chain order.",
        "function HandPoses.fingerBones(side: string): { string }",
        "\tlocal out = {}",
        '\tfor _, finger in { "thumb", "index", "middle", "ring", "pinky" } do',
        "\t\tfor i = 1, 3 do",
        '\t\t\ttable.insert(out, string.format("%s_%02d_%s", finger, i, side))',
        "\t\tend",
        "\tend",
        "\treturn out",
        "end",
        "",
        "return HandPoses",
        "",
    ]
    with open(path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))


def _num(v):
    if abs(v) < 5e-7:
        return "0"
    s = f"{v:.6f}".rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


# ---------------------------------------------------------------------------
# 5. Review renders
# ---------------------------------------------------------------------------


def hide_markers():
    for o in bpy.data.objects:
        if o.name.startswith("Marker_"):
            o.hide_render = True


def import_weapon():
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=WEAPON_FBX, axis_forward="-Z", axis_up="Y")
    gun = [o for o in bpy.data.objects if o not in before]
    for o in gun:
        if o.type != "MESH":
            continue
        if o.name.startswith(("LeftArm", "RightArm", "Marker")):
            o.hide_render = True
            o.hide_viewport = True
    return [o for o in gun if o.type == "MESH" and not o.hide_render]


def _render_setup(width, height, samples):
    scene = bpy.context.scene
    hb.setup_render(width, height, samples)
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.13, 0.14, 0.16, 1)
    scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0.6
    for o in list(bpy.data.objects):
        if o.type == "LIGHT":
            bpy.data.objects.remove(o)
    return scene


def _daylight_rig(target):
    # Neutral daylight-ish rig: warm key from upper left front, cool fill, rim.
    hb._light("Key", hb._v((-2.5, 3.5, -1.5)), target, 320, 3.0)
    hb._light("Fill", hb._v((2.5, 0.8, 1.0)), target, 90, 3.0)
    hb._light("Rim", hb._v((0.5, 1.5, 3.5)), target, 140, 2.0)
    for o in bpy.data.objects:
        if o.type == "LIGHT":
            if o.name.startswith("Key"):
                o.data.color = (1.0, 0.95, 0.88)
            elif o.name.startswith("Fill"):
                o.data.color = (0.85, 0.9, 1.0)


def _camera_from_matrix(design_matrix, fov_v):
    scene = bpy.context.scene
    for o in list(bpy.data.objects):
        if o.type == "CAMERA":
            bpy.data.objects.remove(o)
    data = bpy.data.cameras.new("Cam")
    data.sensor_fit = "VERTICAL"
    data.angle_y = math.radians(fov_v)
    data.clip_start = 0.02
    cam = bpy.data.objects.new("Cam", data)
    scene.collection.objects.link(cam)
    cam.matrix_world = Matrix.Rotation(math.radians(90), 4, "X") @ design_matrix
    scene.camera = cam


def _shot(path, eye, target, lens=50, fov_v=None):
    for o in list(bpy.data.objects):
        if o.type == "CAMERA":
            bpy.data.objects.remove(o)
    bpy.context.scene.camera = None
    hb.render_shot(path, hb._v(eye), hb._v(target), lens=lens, fov_v=fov_v)


def render_review(h, arms, gun, out_dir, samples=48, poses=True):
    os.makedirs(out_dir, exist_ok=True)
    written = []
    scene = _render_setup(1600, 900, samples)
    _daylight_rig(hb._v((0, -0.3, -0.6)))

    def p(name):
        path = os.path.join(out_dir, f"kestrel_v3_{name}.png")
        written.append(path)
        return path

    # Soft fill from behind the player (in game the sky and bounce light do this).
    cam_pos = hip_camera().to_translation()
    hb._light("CamFill", hb._v(tuple(cam_pos + Vector((0.3, 0.6, 0.8)))), hb._v((0.0, -0.3, -0.6)), 60, 2.5)
    # 1. Hip view at the reference 70 degree vertical FOV, 16:9 (spec 5.1).
    _camera_from_matrix(hip_camera(), VIEWMODEL_FOV)
    scene.render.filepath = p("hip70")
    bpy.ops.render.render(write_still=True)
    # 2. Same at the game's current world FOV 80 without compensation (before H3).
    _camera_from_matrix(hip_camera(), 80)
    scene.render.filepath = p("hip80_uncompensated")
    bpy.ops.render.render(write_still=True)
    scene.render.resolution_x, scene.render.resolution_y = 1200, 900
    shots = {
        "3q": ((-1.6, 0.9, 0.9), (0.0, -0.3, -0.5), 32),
        "right": ((2.6, 0.0, -0.4), (0.0, -0.35, -0.45), 32),
        "left": ((-2.6, 0.0, -0.4), (0.0, -0.35, -0.45), 32),
        "under": ((0.4, -2.4, -0.5), (0.0, -0.3, -0.55), 32),
        "grip_close": ((1.05, 0.05, 0.75), (0.08, -0.36, 0.22), 45),
        "support_close": ((-0.8, 0.3, -0.5), (-0.02, -0.26, -1.25), 45),
        "emitter_close": ((-1.2, 0.5, 0.0), (-0.45, -0.55, -0.6), 45),
    }
    for name, (eye, tgt, lens) in shots.items():
        _shot(p(name), eye, tgt, lens)
    if poses:
        written += render_poses(h, arms, gun, out_dir)
    return written


def render_poses(h, arms, gun, out_dir):
    """One close-up per pose on its hand (gun hidden), then a contact sheet."""
    scene = bpy.context.scene
    scene.render.resolution_x, scene.render.resolution_y = 600, 600
    scene.cycles.samples = 24
    for o in gun:
        o.hide_render = True
    heads = hb.joint_heads(h)
    paths = []
    for pose, spec in POSES.items():
        hb.clear_pose(h)
        quats = {}
        for side in spec["sides"]:
            for bone, q in _deltas_cache[pose].items():
                if bone.endswith("_" + side):
                    quats[bone] = q
        apply_quats(h.rig, quats)
        side = spec["sides"][0] if len(spec["sides"]) == 1 else "r"
        wrist = Vector(heads[f"hand_{side}"])
        knuckle = Vector(heads[f"middle_01_{side}"])
        centre = tuple(wrist.lerp(knuckle, 0.8))
        _, palm, _ = hb.hand_frame(h, side)
        eye = hm.add(hm.add(centre, hm.mul(tuple(palm), 0.55)), (-0.35 if side == "r" else 0.0, 0.35, 0.35))
        path = os.path.join(out_dir, f"kestrel_v3_pose_{pose}.png")
        _shot(path, eye, centre, lens=50)
        paths.append(path)
    hb.clear_pose(h)
    for o in gun:
        o.hide_render = False
    sheet = os.path.join(out_dir, "kestrel_v3_poses_sheet.png")
    try:
        from PIL import Image, ImageDraw

        cols = 3
        rows = (len(paths) + cols - 1) // cols
        im = Image.new("RGB", (600 * cols, 600 * rows), (20, 20, 22))
        draw = ImageDraw.Draw(im)
        for i, (pose, path) in enumerate(zip(POSES, paths)):
            tile = Image.open(path).convert("RGB")
            x, y = (i % cols) * 600, (i // cols) * 600
            im.paste(tile, (x, y))
            draw.text((x + 12, y + 10), pose, fill=(235, 235, 235))
        im.save(sheet)
        paths.append(sheet)
    except ImportError:
        pass
    return paths


_deltas_cache = {}


def mask_render(arms, gun, path, camera=None, res=(1600, 900)):
    """Category mask for the colour checks: glove red, gun green, other arm
    blue, energy yellow (emission, Standard view)."""
    scene = bpy.context.scene
    saved = {o.name: list(o.data.materials) for o in [*arms, *gun]}
    old_view = scene.view_settings.view_transform
    old_samples = scene.cycles.samples
    old_denoise = scene.cycles.use_denoising

    def em(name, rgb):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        nt = m.node_tree
        for n in list(nt.nodes):
            nt.nodes.remove(n)
        e = nt.nodes.new("ShaderNodeEmission")
        e.inputs["Color"].default_value = (*rgb, 1)
        o = nt.nodes.new("ShaderNodeOutputMaterial")
        nt.links.new(e.outputs[0], o.inputs[0])
        return m

    cats = {"glove": em("M_glove", (1, 0, 0)), "gun": em("M_gun", (0, 1, 0)), "arm": em("M_arm", (0, 0, 1)), "energy": em("M_en", (1, 1, 0))}
    for o in gun:
        o.data.materials.clear()
        o.data.materials.append(cats["gun"])
    for o in arms:
        o.data.materials.clear()
        key = "glove" if o.name == "Arms_Glove" else "energy" if o.name == "Arms_Energy" else "arm"
        o.data.materials.append(cats[key])
    if camera is not None:
        _camera_from_matrix(camera, VIEWMODEL_FOV)
    old_res = (scene.render.resolution_x, scene.render.resolution_y)
    scene.render.resolution_x, scene.render.resolution_y = res
    scene.view_settings.view_transform = "Standard"
    scene.cycles.samples = 1
    scene.cycles.use_denoising = False
    scene.render.filter_size = 0.01
    world_strength = scene.world.node_tree.nodes["Background"].inputs[1].default_value
    scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0.0
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    scene.world.node_tree.nodes["Background"].inputs[1].default_value = world_strength
    scene.render.filter_size = 1.5
    scene.render.resolution_x, scene.render.resolution_y = old_res
    scene.view_settings.view_transform = old_view
    scene.cycles.samples = old_samples
    scene.cycles.use_denoising = old_denoise
    for o in [*arms, *gun]:
        o.data.materials.clear()
        for m in saved[o.name]:
            o.data.materials.append(m)


def albedo_render(objs, path, camera, res=(1600, 900)):
    """Render base colour only (each material's Base Color source fed into an
    Emission shader, Standard view): the value checks of spec 5.3 compare
    albedo, independent of the review lighting."""
    scene = bpy.context.scene
    saved = {o.name: list(o.data.materials) for o in objs}
    cache = {}

    def emissive(mat):
        if mat is None:
            return None
        if mat.name in cache:
            return cache[mat.name]
        m = mat.copy()
        nt = m.node_tree
        bsdf = next((n for n in nt.nodes if n.bl_idname == "ShaderNodeBsdfPrincipled"), None)
        out = next((n for n in nt.nodes if n.bl_idname == "ShaderNodeOutputMaterial"), None)
        e = nt.nodes.new("ShaderNodeEmission")
        if bsdf is not None and bsdf.inputs["Base Color"].links:
            nt.links.new(bsdf.inputs["Base Color"].links[0].from_socket, e.inputs["Color"])
        elif bsdf is not None:
            e.inputs["Color"].default_value = bsdf.inputs["Base Color"].default_value
        if out is None:
            out = nt.nodes.new("ShaderNodeOutputMaterial")
        nt.links.new(e.outputs[0], out.inputs["Surface"])
        cache[mat.name] = m
        return m

    for o in objs:
        mats = [emissive(m) for m in saved[o.name]]
        o.data.materials.clear()
        for m in mats:
            o.data.materials.append(m)
    _camera_from_matrix(camera, VIEWMODEL_FOV)
    old = (scene.render.resolution_x, scene.render.resolution_y, scene.view_settings.view_transform, scene.cycles.samples)
    strength = scene.world.node_tree.nodes["Background"].inputs[1].default_value
    scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0.0
    scene.render.resolution_x, scene.render.resolution_y = res
    scene.view_settings.view_transform = "Standard"
    scene.cycles.samples = 4
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    scene.world.node_tree.nodes["Background"].inputs[1].default_value = strength
    scene.render.resolution_x, scene.render.resolution_y, scene.view_settings.view_transform, scene.cycles.samples = old
    for o in objs:
        o.data.materials.clear()
        for m in saved[o.name]:
            o.data.materials.append(m)


SPEC_TARGETS = {  # spec 5.3: panel -> (target L*, tolerance)
    "glove back": (31, 4),
    "palm": (17, 4),
    "touch tips": (39, 5),
    "cuff": (26, 5),
    "knuckle": (26, 5),
    "sleeve": (21, 4),
    "sleeve rib": (21, 5),
    "piping": (66, 8),
    "tab": (61, 8),
    "bracer": (21, 5),
}


def face_labels(glove, sleeve, armor):
    """Per object, per face: which spec 5.3 panel it belongs to (before the
    bake replaces the panel materials)."""
    out = {}
    attr = glove.data.color_attributes.get("panel")
    lab = []
    for p in glove.data.polygons:
        c = [sum(attr.data[v].color[k] for v in p.vertices) / len(p.vertices) for k in range(3)]
        lab.append("cuff" if c[2] > 0.7 else "touch tips" if c[1] > 0.7 else "palm" if c[0] > 0.7 else "glove back" if max(c) < 0.3 else None)
    out[glove.name] = lab
    names = {"Sleeve": "sleeve", "SleeveRib": "sleeve rib", "Piping": "piping", "Knuckle": "knuckle", "Tab": "tab", "Bracer": "bracer"}
    for obj in (sleeve, armor):
        mats = [m.name.split(".")[0] if m else "" for m in obj.data.materials]
        out[obj.name] = [names.get(mats[p.material_index]) if p.material_index < len(mats) else None for p in obj.data.polygons]
    return out


def texture_stats(labels, objects, color_png):
    """Median L* and mean C* of the baked base colour per panel (UV raster)."""
    import numpy as np
    from PIL import Image, ImageDraw

    sys.path.insert(0, os.path.join(REPO, "tools", "art"))
    import screenshot_metrics as sm

    tex = Image.open(color_png).convert("RGB")
    size = tex.size[0]
    lab = sm.srgb_to_lab(np.asarray(tex, dtype=np.float64).reshape(-1, 3))
    panels = sorted({x for v in labels.values() for x in v if x})
    mask = Image.new("L", tex.size, 0)
    draw = ImageDraw.Draw(mask)
    ids = {name: i + 1 for i, name in enumerate(panels)}
    for obj in objects:
        uv = obj.data.uv_layers.active.data
        for p, label in zip(obj.data.polygons, labels.get(obj.name, [])):
            if not label:
                continue
            pts = [(uv[li].uv.x * size, (1 - uv[li].uv.y) * size) for li in p.loop_indices]
            draw.polygon(pts, fill=ids[label])
    m = np.asarray(mask).reshape(-1)
    lines = ["Baked base colour per panel (spec 5.3 targets, median L*, mean C*):"]
    for name in panels:
        sel = m == ids[name]
        if not sel.any():
            continue
        L = float(np.median(lab[sel, 0]))
        C = float(np.hypot(lab[sel, 1], lab[sel, 2]).mean())
        target, tol = SPEC_TARGETS.get(name, (None, None))
        verdict = "" if target is None else (" PASS" if abs(L - target) <= tol else " CHECK")
        lines.append(f"  {name:<11} L* {L:5.1f} (target {target}), C* {C:4.1f}{verdict}")
    return lines


def colour_checks(image_path, albedo_path, mask_path):
    """Spec 5.3 checks on the hip view. Albedo: arm chroma, glove vs gun
    lightness, bright and pure-black arm pixels. Lit render: the same numbers
    for reference plus screenshot_metrics. Returns report lines."""
    import numpy as np
    from PIL import Image

    sys.path.insert(0, os.path.join(REPO, "tools", "art"))
    import screenshot_metrics as sm

    def lab_of(path):
        img = np.asarray(Image.open(path).convert("RGB"), dtype=np.float64)
        lab = sm.srgb_to_lab(img.reshape(-1, 3))
        return lab[:, 0], np.hypot(lab[:, 1], lab[:, 2])

    m = np.asarray(Image.open(mask_path).convert("RGB"), dtype=np.float64).reshape(-1, 3)
    glove = (m[:, 0] > 128) & (m[:, 1] < 100)
    gun = (m[:, 1] > 128) & (m[:, 0] < 100)
    other = (m[:, 2] > 128) & (m[:, 0] < 100)
    energy = (m[:, 0] > 128) & (m[:, 1] > 128)
    arm = glove | other
    total = m.shape[0]
    lines = ["Colour checks, hip view at 70 degrees (spec 5.3):"]
    if not arm.any():
        return lines + ["  no arm pixels found"]
    cover = float((arm | gun | energy).sum() / total * 100)
    lines.append(f"  arms {arm.sum() / total * 100:.1f} % of the frame, gun + arms {cover:.1f} % (target 16-22)")
    for label, path in (("albedo", albedo_path), ("lit", image_path)):
        L, C = lab_of(path)
        chroma = float(C[arm].mean())
        gl, gn = float(np.median(L[glove])), float(np.median(L[gun]))
        bright = float((L[arm] > 70).mean() * 100)
        black = float((L[arm] < 5).mean() * 100)
        verdict = lambda ok: "PASS" if ok else "FAIL"  # noqa: E731
        lines.append(
            f"  [{label}] arm chroma {chroma:.1f} (<= 12 {verdict(chroma <= 12)}), glove L* {gl:.1f} vs gun L* {gn:.1f}: "
            f"dL* {gl - gn:+.1f} (>= 7 {verdict(gl - gn >= 7)}), arm px > L*70 {bright:.2f} %, arm px < L*5 {black:.2f} % (<= 1 {verdict(black <= 1)})"
        )
    lines.append(f"  energy {energy.sum() / max(1, arm.sum()) * 100:.2f} % of the arm area (<= 2)")
    metrics = sm.measure(image_path, "weapon")
    lines.append("  screenshot_metrics --region=weapon (lit): " + ", ".join(f"{k} {v}" for k, v in metrics.items() if k not in ("file", "region")))
    return lines


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------


def build(out_dir, do_bake=True, do_render=True, render_dir=None, samples=48):
    h, deltas = build_rig()
    _deltas_cache.clear()
    _deltas_cache.update(deltas)
    frames = {s: ArmFrame(h, s) for s in hm.SIDES}
    glove = make_glove(h, frames)
    sleeve = make_sleeve(h, frames)
    piping = make_piping(h, frames, sleeve)
    _copy_weights(piping, h.mesh, h.rig)
    for obj in (glove, sleeve):
        _bind(obj, h.rig)
    armor, energy = make_armor(h, frames, glove, sleeve)
    # Piping joins the sleeve (one MeshPart per look).
    sleeve = _join([sleeve, piping], "Arms_Sleeve")
    _bind_once(sleeve, h.rig)
    arms = [glove, sleeve, armor, energy]
    _strip_regions([h.mesh, *arms])
    h.mesh.hide_render = True
    h.mesh.hide_viewport = True

    tex_dir = os.path.join(out_dir, "textures")
    os.makedirs(tex_dir, exist_ok=True)
    stats_lines = []
    if do_bake:
        labels = face_labels(glove, sleeve, armor)
        bake([glove, sleeve, armor], tex_dir)
        try:
            stats_lines = texture_stats(labels, [glove, sleeve, armor], os.path.join(tex_dir, f"{NAME}_Color.png"))
        except ImportError as err:
            stats_lines = [f"Texture stats skipped ({err})"]
    else:
        clay_materials()
    energy.data.materials.clear()
    energy.data.materials.append(energy_material())

    mk = markers(h)
    fbx = os.path.join(out_dir, f"{NAME}.fbx")
    report_lines = [f"{NAME} (tools/blender/build_kestrel_arms_v3.py, spec 10 task H2)"]
    report_lines.append(hb.export_skinned_fbx(fbx, arms, h.rig, markers=mk))
    problems = [x for x in hb.check_fbx_roundtrip(fbx, [b.name for b in h.rig.data.bones]) if "Marker_" not in x]
    report_lines.append("FBX round trip: " + ("OK" if not problems else "; ".join(problems)))
    total = sum(hb.triangle_count(o) for o in arms)
    report_lines.append(f"  total triangles {total} (budget 10-16k, each mesh <= 20k)")
    heads = hb.joint_heads(h)
    report_lines.append("Rest joints (design studs, weapon space):")
    for b in ("upperarm_r", "lowerarm_r", "lowerarm_twist_r", "hand_r", "upperarm_l", "lowerarm_l", "lowerarm_twist_l", "hand_l"):
        report_lines.append(f"  {b:<18} {hb._fmt(heads[b])}")
    for o in mk:
        report_lines.append(f"  {o.name:<22} {hb._fmt(hb._design(o.location))}")
    cam = tuple(hip_camera().to_translation())
    report_lines.append(f"  hip camera (current HipOffset) at {hb._fmt(cam)}")
    for side, label in (("r", "Right"), ("l", "Left")):
        shoulder = Vector(heads[f"upperarm_{side}"])
        report_lines.append(f"  {label} shoulder in camera space {hb._fmt(tuple(_to_camera(shoulder)))}")
    report_lines.append("Hand poses (HandPoses.luau): " + ", ".join(f"{p} [{'/'.join(s['sides'])}]" for p, s in POSES.items()))
    write_hand_poses(h, deltas)
    report_lines += stats_lines

    if do_render:
        rdir = render_dir or os.path.join(REPO, "assets", "renders", "hands")
        gun = import_weapon()
        hide_markers()
        render_review(h, arms, gun, rdir, samples=samples)
        offset, _, _, lines = propose_framing(arms, gun)
        report_lines += lines
        proposed = (Matrix.Translation(offset) @ _roblox_angles(*HIP_ROTATION)).inverted()
        scene = bpy.context.scene
        scene.render.resolution_x, scene.render.resolution_y = 1600, 900
        scene.cycles.samples = samples
        _camera_from_matrix(proposed, VIEWMODEL_FOV)
        shot = os.path.join(rdir, "kestrel_v3_hip70_proposed.png")
        scene.render.filepath = shot
        bpy.ops.render.render(write_still=True)
        mask = "/tmp/kestrel_v3_mask.png"
        mask_render(arms, gun, mask, camera=proposed, res=(1600, 900))
        albedo = os.path.join(rdir, "kestrel_v3_hip70_albedo.png")
        albedo_render([*arms, *gun], albedo, proposed)
        try:
            report_lines += colour_checks(shot, albedo, mask)
        except ImportError as err:
            report_lines.append(f"Colour checks skipped ({err})")
    text = "\n".join(report_lines) + "\n"
    with open(os.path.join(out_dir, f"{NAME}_report.txt"), "w", encoding="utf-8") as f:
        f.write(text)
    print(text)
    return text


KESTREL_MUZZLE = (0.0, 0.04, -2.24)
FRAMING_TARGET = {"muzzle": (0.60, 0.55), "coverage": (16.0, 22.0), "support": ((0.60, 0.72), (0.70, 0.85))}


def _project(cam_matrix, design_point, fov_v=VIEWMODEL_FOV, aspect=16 / 9):
    """Screen position (0..1 from the top-left) of a weapon-space point."""
    q = cam_matrix.inverted() @ Vector(design_point)
    tv = math.tan(math.radians(fov_v) / 2)
    th = tv * aspect
    return 0.5 + 0.5 * q.x / (-q.z * th), 0.5 - 0.5 * q.y / (-q.z * tv)


def _coverage(arms, gun, cam):
    import numpy as np
    from PIL import Image

    path = "/tmp/kestrel_v3_cov.png"
    mask_render(arms, gun, path, camera=cam, res=(384, 216))
    m = np.asarray(Image.open(path).convert("RGB"))
    return float((m.max(axis=2) > 100).mean() * 100)


def propose_framing(arms, gun):
    """Proposal for H3 (spec 5.1 is H3's to tune): keep HipRotation, choose
    HipOffset so the muzzle lands at 60 % x / 55 % y of a 16:9 frame at the
    70 degree reference FOV and gun + arms cover 16-22 %. Returns
    (offset, coverage, support_screen, lines)."""
    rot = _roblox_angles(*HIP_ROTATION)
    tv = math.tan(math.radians(VIEWMODEL_FOV) / 2)
    th = tv * 16 / 9
    mu, mv = FRAMING_TARGET["muzzle"]
    m = rot @ Vector(KESTREL_MUZZLE)
    best = None
    lines = ["Framing proposal for H3 (HipRotation unchanged, 70 degree reference FOV):"]
    for oz in (-0.9, -1.0, -1.1, -1.2, -1.3, -1.45):
        qz = m.z + oz
        ox = (2 * mu - 1) * th * -qz - m.x
        oy = -(2 * mv - 1) * tv * -qz - m.y
        offset = (ox, oy, oz)
        cam = (Matrix.Translation(offset) @ rot).inverted()
        cov = _coverage(arms, gun, cam)
        sup = _project(cam, KESTREL_LEFT_HAND)
        lines.append(f"  HipOffset ({ox:.3f}, {oy:.3f}, {oz:.3f}): coverage {cov:.1f} %, support hand at x {sup[0] * 100:.0f} % y {sup[1] * 100:.0f} %")
        score = abs(cov - 19.0)
        if best is None or score < best[0]:
            best = (score, offset, cov, sup)
    _, offset, cov, sup = best
    lines.append(f"  -> proposed HipOffset ({offset[0]:.3f}, {offset[1]:.3f}, {offset[2]:.3f}) (current {HIP_OFFSET})")
    return offset, cov, sup, lines


def _to_camera(design_point):
    m = hip_camera().inverted()
    return m @ Vector(design_point)


def _bind_once(obj, rig):
    for m in list(obj.modifiers):
        if m.type == "ARMATURE":
            obj.modifiers.remove(m)
    _bind(obj, rig)


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    parser = argparse.ArgumentParser(description="Kestrel first-person arms v3 (spec 10, H2)")
    parser.add_argument("--out", default=os.path.join(REPO, "assets", "models"))
    parser.add_argument("--renders", default=None, help="render folder (default assets/renders/hands)")
    parser.add_argument("--no-bake", action="store_true", help="clay colours instead of the PBR bake")
    parser.add_argument("--no-render", action="store_true")
    parser.add_argument("--samples", type=int, default=48)
    args = parser.parse_args(argv)
    build(args.out, do_bake=not args.no_bake, do_render=not args.no_render, render_dir=args.renders, samples=args.samples)
