"""
human_base.py - CC0 human base pipeline for Driftline hands and bodies
(docs/specs/hands-and-characters.md, task H1; guide: docs/characters/HUMAN_BASE.md).

Builds a skinned human from MakeHuman/MPFB2 data (CC0 1.0) with plain bpy, no
add-on: base mesh + macro shape targets, the 53-bone game-engine rig (3 bones
per finger) with its weights, then re-poses, cuts, re-binds to R15 joint names
and exports skinned FBX for Roblox.

    # once: python -I tools/blender/fetch_cc0_base.py
    python tools/blender/human_base.py --review docs/renders/hands     # renders + report

Library use (H2 arms, C1 bodies):

    import human_base as hb
    h = hb.load_base({"muscle": 0.7})          # Human(mesh, rig, data)
    hb.repose(h, "r15_rest")                    # or "fp_grip", or {bone: design point}
    hb.cut_region(h, hb.arm_bones("r"), 0.02)   # keep the right forearm + hand
    hb.curl_fingers(h, "r", hb.FIST)
    hb.rebind_to_r15(h)                         # bodies: joints named like R15 parts
    hb.limit_weights(h, 4)
    hb.export_skinned_fbx("assets/models/X.fbx", [h.mesh], h.rig)

Space: Driftline design coordinates (studs, X right, Y up, figure faces -Z)
rotated into Blender's Z-up scene by DESIGN_TO_BLENDER, like driftline_kit.
Import order matters: bpy before bmesh/mathutils.
"""

import argparse
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import bpy  # noqa: E402, I001  (bpy must load before bmesh and mathutils)
import bmesh  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import human_base_math as hm  # noqa: E402

REPO = os.path.normpath(os.path.join(HERE, "..", ".."))
DATA_DIR = os.path.join(HERE, ".cache", "mpfb2", "src", "mpfb", "data")
REFERENCE_RIG = os.path.join(REPO, "src", "shared", "Characters", "ReferenceRig.luau")

# Spec 10 section 6.3: curl limits per phalanx (degrees) so the base weights
# don't pinch. Curls are about each finger bone's local -X (spike, section 3.4).
CURL_LIMITS = (75.0, 90.0, 60.0)
FIST = {"thumb": (20, 35, 40), "index": (75, 90, 60), "middle": (75, 90, 60), "ring": (75, 90, 60), "pinky": (75, 90, 60)}
# Around a 0.17-stud pistol grip (wrap first; H2 refines per pose in HandPoses).
GRIP = {"thumb": (15, 25, 30), "index": (20, 25, 15), "middle": (62, 72, 40), "ring": (66, 74, 42), "pinky": (70, 74, 42)}
OPEN = {"thumb": (0, 5, 5), "index": (5, 8, 5), "middle": (6, 9, 6), "ring": (7, 10, 6), "pinky": (8, 10, 6)}

# First-person rest grip (right hand), weapon design space, from
# docs/VIEWMODEL_ARMS.md: wrist behind the grip, forearm toward the elbow point.
# The forearm keeps its anatomical length; only its direction comes from the
# convention's elbow point.
FP_RIGHT = {
    # Wrist sits right of and behind the grip so the palm (not the bone axis)
    # meets the grip's right side; VIEWMODEL_ARMS.md's (0.05, -0.28, 0.24) was
    # authored for the primitive hands (deviation noted in HUMAN_BASE.md).
    "wrist": (0.14, -0.27, 0.27),
    "elbow_toward": (0.5, -0.95, 1.25),
    "knuckles": (-0.14, -0.06, -0.99),  # wrist -> knuckles: forward, a little left
    "palm": (-1.0, -0.05, -0.12),  # palm faces the grip (-X)
    "upperarm_dir": (0.15, 0.35, 0.92),  # elbow -> shoulder: back and up
}


class Human:
    """A loaded base: `mesh` (skinned object), `rig` (armature object), `data`
    (pure data from human_base_math.load_data, joints in design studs)."""

    def __init__(self, mesh, rig, data):
        self.mesh = mesh
        self.rig = rig
        self.data = data
        self.curl_axes = {}  # "<finger>_<side>" -> (axis index 0=X / 2=Z, sign); see calibrate_curls

    @property
    def studs_per_metre(self):
        return self.data["studs_per_metre"]


# --------------------------------------------------------------------------
# Small helpers
# --------------------------------------------------------------------------


def _v(design_point):
    return Vector(hm.design_to_blender(design_point))


def _design(blender_vec):
    return hm.blender_to_design(tuple(blender_vec))


def _activate(obj, mode="OBJECT"):
    if bpy.context.object and bpy.context.object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    if mode != "OBJECT":
        bpy.ops.object.mode_set(mode=mode)


def arm_bones(side, upper=False):
    """Bone names of one forearm + hand (+ upper arm)."""
    names = [f"lowerarm_{side}", f"hand_{side}"] + [f"{f}_0{i}_{side}" for f in hm.FINGERS for i in (1, 2, 3)]
    names.append(f"lowerarm_twist_{side}")  # ignored when the twist bone does not exist
    if upper:
        names.append(f"upperarm_{side}")
    return names


def triangle_count(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


# --------------------------------------------------------------------------
# Loading
# --------------------------------------------------------------------------


def load_base(targets=None, data_dir=DATA_DIR, studs_per_metre=1 / hm.METRES_PER_STUD, name="Human"):
    """Build the skinned CC0 human. `targets` overrides macro values
    (gender, age, muscle, weight, proportions, height, race...)."""
    if not os.path.isfile(os.path.join(data_dir, "3dobjs", "base.obj")):
        raise FileNotFoundError(f"No MPFB data at {data_dir}: run python -I tools/blender/fetch_cc0_base.py")
    data = hm.load_data(data_dir, targets, studs_per_metre)
    k = studs_per_metre
    verts = [hm.design_to_blender(hm.obj_to_design(v, k)) for v in data["verts_obj"]]
    mesh = bpy.data.meshes.new(name + "_Skin")
    mesh.from_pydata(verts, [], data["body_faces"])
    mesh.update()
    uv = mesh.uv_layers.new(name="UVMap")
    coords = data["uv_coords"]
    loop = 0
    for face_uvs in data["body_uv_faces"]:
        for idx in face_uvs:
            uv.data[loop].uv = coords[idx] if idx >= 0 else (0.0, 0.0)
            loop += 1
    for p in mesh.polygons:
        p.use_smooth = True
    obj = bpy.data.objects.new(name + "_Skin", mesh)
    bpy.context.scene.collection.objects.link(obj)

    rig = build_rig(data, name)
    for bone in data["rig"]:
        obj.vertex_groups.new(name=bone)
    for v, groups in data["weights"].items():
        for bone, w in groups.items():
            obj.vertex_groups[bone].add([v], w, "REPLACE")
    _remove_loose(obj)
    obj.parent = rig
    obj.modifiers.new("Armature", "ARMATURE").object = rig
    h = Human(obj, rig, data)
    calibrate_curls(h)
    return h


def _remove_loose(obj):
    """base.obj also holds helper and joint-cube vertices; drop the ones no body
    face uses (vertex groups follow the remaining vertices)."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def build_rig(data, name="Human"):
    """Armature from the CC0 game-engine rig at the shaped joint positions.
    Bones are created in MPFB space with MPFB's roll, then transformed into the
    design/Blender scene so every bone keeps its authored local axes (finger
    curl = local -X)."""
    s = data["studs_per_metre"]
    arm = bpy.data.armatures.new(name + "_Rig")
    rig = bpy.data.objects.new(name + "_Rig", arm)
    bpy.context.scene.collection.objects.link(rig)
    _activate(rig, "EDIT")

    def to_mpfb(p):  # inverse of hm.mpfb_to_design
        return Vector((-p[0] / s, p[2] / s, p[1] / s))

    for bone, spec in data["rig"].items():
        head, tail = data["joints"][bone]
        eb = arm.edit_bones.new(bone)
        eb.head = to_mpfb(head)
        eb.tail = to_mpfb(tail)
        if (eb.tail - eb.head).length < 1e-4:
            eb.tail = eb.head + Vector((0, 0, 0.02))
        eb.roll = spec.get("roll", 0.0)
    for bone, spec in data["rig"].items():
        if spec.get("parent"):
            arm.edit_bones[bone].parent = arm.edit_bones[spec["parent"]]
    # MPFB (x, y, z) m -> design (-x, z, y) * s -> Blender (-x, -y, z) * s
    arm.transform(Matrix.Diagonal((-s, -s, s, 1.0)))
    bpy.ops.object.mode_set(mode="OBJECT")
    return rig


def add_twist_bone(h, side, at=0.6, share=0.5):
    """Add lowerarm_twist_<side> (child of lowerarm at `at` of its length) and
    move up to `share` of the forearm's weight to it, ramping toward the wrist
    (spec 10 section 6.1)."""
    rig, arm = h.rig, h.rig.data
    _activate(rig, "EDIT")
    lower = arm.edit_bones[f"lowerarm_{side}"]
    twist = arm.edit_bones.new(f"lowerarm_twist_{side}")
    twist.head = lower.head.lerp(lower.tail, at)
    twist.tail = lower.tail.copy()
    twist.roll = lower.roll
    twist.parent = lower
    h0, h1 = lower.head.copy(), lower.tail.copy()
    bpy.ops.object.mode_set(mode="OBJECT")
    obj = h.mesh
    gi = obj.vertex_groups[f"lowerarm_{side}"].index
    axis = h1 - h0
    along, per_vertex = {}, {}
    for v in obj.data.vertices:
        for g in v.groups:
            if g.group == gi and g.weight > 0:
                along[v.index] = (v.co - h0).dot(axis) / axis.length_squared
                per_vertex[v.index] = {f"lowerarm_{side}": g.weight}
    split = hm.twist_split(per_vertex, along, f"lowerarm_{side}", f"lowerarm_twist_{side}", share)
    tg = obj.vertex_groups.get(f"lowerarm_twist_{side}") or obj.vertex_groups.new(name=f"lowerarm_twist_{side}")
    lg = obj.vertex_groups[f"lowerarm_{side}"]
    for v, groups in split.items():
        lg.add([v], groups[f"lowerarm_{side}"], "REPLACE")
        if groups.get(f"lowerarm_twist_{side}", 0) > 0:
            tg.add([v], groups[f"lowerarm_twist_{side}"], "REPLACE")


# --------------------------------------------------------------------------
# Hand frames and finger curl calibration
# --------------------------------------------------------------------------


def hand_frame(h, side):
    """(fingers, palm, thumb_side) unit vectors in design space from the rest
    joints: fingers = wrist -> middle knuckle, thumb_side = toward the thumb
    knuckle, palm normal = thumb x fingers (right hand) or fingers x thumb (left)."""
    heads = joint_heads(h)
    f = Vector(hm.sub(heads[f"middle_01_{side}"], heads[f"hand_{side}"])).normalized()
    t = Vector(hm.sub(heads[f"thumb_01_{side}"], heads[f"middle_01_{side}"]))
    t = (t - f * t.dot(f)).normalized()
    palm = t.cross(f) if side == "r" else f.cross(t)
    return f, palm.normalized(), t


def palm_local(h, side):
    """The palm normal expressed in the hand bone's local frame (rest)."""
    _, palm, _ = hand_frame(h, side)
    m = h.rig.data.bones[f"hand_{side}"].matrix_local.to_3x3()
    return m.inverted() @ _v(tuple(palm))


def calibrate_curls(h):
    """Find, per finger, the local axis (X or Z) and sign that closes the finger
    toward the palm (thumb: toward the palm and across it). Measured on the
    rest pose, so it holds whatever rolls the rig carries. Fills h.curl_axes."""
    rig = h.rig
    for side in hm.SIDES:
        _, palm, t = hand_frame(h, side)
        for finger in hm.FINGERS:
            want = _v(tuple(palm - t * 0.7)) if finger == "thumb" else _v(tuple(palm))
            want.normalize()
            best = None
            for axis in (0, 2):
                for sign in (1, -1):
                    clear_pose(h)
                    _activate(rig, "POSE")
                    tip0 = (rig.matrix_world @ rig.pose.bones[f"{finger}_03_{side}"].tail).copy()
                    for i in (1, 2, 3):
                        pb = rig.pose.bones[f"{finger}_0{i}_{side}"]
                        pb.rotation_mode = "XYZ"
                        e = [0.0, 0.0, 0.0]
                        e[axis] = sign * math.radians(25)
                        pb.rotation_euler = e
                    bpy.context.view_layer.update()
                    tip1 = rig.matrix_world @ rig.pose.bones[f"{finger}_03_{side}"].tail
                    score = (tip1 - tip0).normalized().dot(want)
                    if best is None or score > best[0]:
                        best = (score, axis, sign)
            h.curl_axes[f"{finger}_{side}"] = (best[1], best[2])
    clear_pose(h)


# --------------------------------------------------------------------------
# Posing
# --------------------------------------------------------------------------


def joint_heads(h):
    """Current rest bone heads in design studs."""
    return {b.name: _design(b.head_local) for b in h.rig.data.bones}


def fit_joints(h, targets, frames=None):
    """Move bone heads to `targets` ({bone: design point}) and make that the new
    rest pose, deforming the mesh with its own weights. Bones whose main child
    is targeted aim at it and stretch along their length; other bones follow
    their parent rigidly (no scale, so hands and fingers keep their shape).
    `frames` optionally fixes orientations: {bone: (y_dir, side_dir, side_local)}:
    the bone's head -> tail axis goes to y_dir (design) and the bone-local vector
    side_local goes to side_dir (design, projected), e.g. the palm normal.
    Returns {bone: stretch factor} for bones that changed length."""
    frames = frames or {}
    rig, arm = h.rig, h.rig.data
    T = {b: _v(p) for b, p in targets.items()}
    F = {b: (_v(y).normalized(), _v(sd).normalized(), Vector(sl)) for b, (y, sd, sl) in frames.items()}

    _activate(rig, "EDIT")
    saved_inherit = {}
    for eb in arm.edit_bones:
        saved_inherit[eb.name] = eb.inherit_scale
        eb.inherit_scale = "NONE"
    bpy.ops.object.mode_set(mode="OBJECT")

    order = []

    def walk(bone):
        order.append(bone)
        for c in bone.children:
            walk(c)

    for b in arm.bones:
        if b.parent is None:
            walk(b)

    maps, rots, stretch, desired = {}, {}, {}, {}
    for b in order:
        h0, t0 = b.head_local.copy(), b.tail_local.copy()
        m0 = b.matrix_local.to_3x3()
        y0 = (t0 - h0).normalized()
        if b.parent:
            pmap, prot = maps[b.parent.name], rots[b.parent.name]
        else:
            pmap, prot = (lambda p: p.copy()), Matrix.Identity(3)
        head = T[b.name].copy() if b.name in T else pmap(h0)
        main = next((c for c in b.children if (c.head_local - t0).length < 1e-3 * max(1.0, (t0 - h0).length)), None)
        aimed = main is not None and main.name in T
        if b.name in F:
            yd, sd, sl = F[b.name]
            yl = Vector((0.0, 1.0, 0.0))
            sl = (sl - yl * sl.dot(yl)).normalized()
            sd = (sd - yd * sd.dot(yd)).normalized()
            a = Matrix((yl, sl, yl.cross(sl))).transposed()
            bm_ = Matrix((yd, sd, yd.cross(sd))).transposed()
            rot = bm_ @ a.transposed() @ m0.inverted()
            tail = T[main.name] if aimed else head + yd * (t0 - h0).length
        elif aimed:
            tail = T[main.name]
            yc = prot @ y0
            rot = yc.rotation_difference((tail - head).normalized()).to_matrix() @ prot
        else:
            rot = prot.copy()
            tail = head + rot @ (t0 - h0)
        s = (tail - head).length / max((t0 - h0).length, 1e-9)
        if abs(s - 1) > 1e-4:
            stretch[b.name] = s

        def make_map(head=head, rot=rot, m0=m0, h0=h0, s=s):
            m0i = m0.inverted()

            def f(p):
                local = m0i @ (p - h0)
                local.y *= s
                return head + rot @ m0 @ local

            return f

        maps[b.name], rots[b.name] = make_map(), rot
        desired[b.name] = Matrix.Translation(head) @ (rot @ m0).to_4x4() @ Matrix.Diagonal((1.0, s, 1.0, 1.0))

    _activate(rig, "POSE")
    for b in order:
        pb = rig.pose.bones[b.name]
        pb.rotation_mode = "QUATERNION"
        pb.matrix = desired[b.name]
        bpy.context.view_layer.update()
    bpy.ops.object.mode_set(mode="OBJECT")
    _apply_pose_as_rest(h)

    _activate(rig, "EDIT")
    for eb in arm.edit_bones:
        eb.inherit_scale = saved_inherit[eb.name]
    bpy.ops.object.mode_set(mode="OBJECT")
    return stretch


def _apply_pose_as_rest(h):
    """Bake the current pose into the mesh and make it the rest pose."""
    obj, rig = h.mesh, h.rig
    mod = next(m for m in obj.modifiers if m.type == "ARMATURE")
    _activate(obj)
    bpy.ops.object.modifier_apply(modifier=mod.name)
    _activate(rig, "POSE")
    bpy.ops.pose.select_all(action="SELECT")
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    new = obj.modifiers.new("Armature", "ARMATURE")
    new.object = rig
    # Keep it first in the stack (subdivision etc. go after skinning).
    while obj.modifiers.find(new.name) > 0:
        _activate(obj)
        bpy.ops.object.modifier_move_up(modifier=new.name)


def r15_rest_targets(h, mode="natural"):
    """Targets for the R15 rest pose. mode 'block': bone heads exactly on the
    reference block rig joints (spec 7.1 as written; distorts the anatomy, see
    HUMAN_BASE.md). mode 'natural': arms/legs straight down with the base's own
    proportions, sole on the reference floor."""
    parts = hm.read_reference_rig(REFERENCE_RIG)
    if mode == "block":
        return hm.block_fit_targets(parts)
    joints = {b: (p, p) for b, p in joint_heads(h).items()}
    sole = min(_design(h.mesh.matrix_world @ v.co)[1] for v in h.mesh.data.vertices)
    floor = parts["RightFoot"][0][1] - parts["RightFoot"][1][1] / 2
    return hm.natural_fit_targets(joints, sole, floor)


def fp_grip_targets(h, side="r"):
    """Targets and frames that put one forearm + hand in the first-person rest
    grip (weapon design space, docs/VIEWMODEL_ARMS.md). Right side only today;
    H2 adds the left support hand from the weapon markers."""
    if side != "r":
        raise NotImplementedError("H1 provides the right-hand grip; H2 adds the left from Marker_LeftHand")
    heads = joint_heads(h)
    fore = hm.length(hm.sub(heads["hand_r"], heads["lowerarm_r"]))
    upper = hm.length(hm.sub(heads["lowerarm_r"], heads["upperarm_r"]))
    wrist = FP_RIGHT["wrist"]
    d = hm.sub(FP_RIGHT["elbow_toward"], wrist)
    elbow = hm.add(wrist, hm.mul(d, fore / hm.length(d)))
    u = FP_RIGHT["upperarm_dir"]
    shoulder = hm.add(elbow, hm.mul(u, upper / hm.length(u)))
    targets = {"upperarm_r": shoulder, "lowerarm_r": elbow, "hand_r": wrist}
    frames = {"hand_r": (FP_RIGHT["knuckles"], FP_RIGHT["palm"], palm_local(h, "r"))}
    return targets, frames


def repose(h, pose, mode="natural"):
    """Re-pose to 'r15_rest' (mode natural|block), 'fp_grip' (right forearm and
    hand into weapon space) or an explicit {bone: design point} dict.
    Returns the stretch report from fit_joints."""
    if pose == "r15_rest":
        return fit_joints(h, r15_rest_targets(h, mode))
    if pose == "fp_grip":
        targets, frames = fp_grip_targets(h)
        return fit_joints(h, targets, frames)
    return fit_joints(h, pose)


def curl_fingers(h, side, curls, spread=None):
    """Pose finger bones: curls {finger: (deg1, deg2, deg3)} toward the palm
    about the calibrated axis (calibrate_curls), clamped to CURL_LIMITS.
    Optional spread {finger: deg} about the other local axis.
    This is a pose, not a new rest; use bake_pose() to keep it."""
    _activate(h.rig, "POSE")
    for finger, angles in curls.items():
        for i, a in enumerate(angles):
            pb = h.rig.pose.bones[f"{finger}_0{i + 1}_{side}"]
            pb.rotation_mode = "XYZ"
            a = max(-30.0, min(a, CURL_LIMITS[i]))
            axis, sign = h.curl_axes.get(f"{finger}_{side}", (0, -1))
            e = [0.0, 0.0, 0.0]
            e[axis] = sign * math.radians(a)
            if spread and i == 0:
                e[2 - axis] += math.radians(spread.get(finger, 0.0))
            pb.rotation_euler = e
    bpy.ops.object.mode_set(mode="OBJECT")


def clear_pose(h):
    _activate(h.rig, "POSE")
    for pb in h.rig.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    bpy.ops.object.mode_set(mode="OBJECT")


def bake_pose(h):
    """Make the current pose the rest pose (mesh follows)."""
    _apply_pose_as_rest(h)


# --------------------------------------------------------------------------
# Cutting, re-binding, weights
# --------------------------------------------------------------------------


def cut_region(h, bones, keep_threshold=0.02):
    """Delete every vertex whose summed weight on `bones` is below
    keep_threshold (the spike's rule). Returns the remaining triangle count."""
    obj = h.mesh
    keep = {obj.vertex_groups[b].index for b in bones if b in obj.vertex_groups}
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    deform = bm.verts.layers.deform.verify()
    kill = [v for v in bm.verts if sum(w for g, w in v[deform].items() if g in keep) < keep_threshold]
    bmesh.ops.delete(bm, geom=kill, context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()
    return triangle_count(obj)


def _read_weights(obj):
    names = {g.index: g.name for g in obj.vertex_groups}
    return {v.index: {names[g.group]: g.weight for g in v.groups if g.weight > 0} for v in obj.data.vertices}


def _write_weights(obj, per_vertex):
    for g in list(obj.vertex_groups):
        obj.vertex_groups.remove(g)
    names = sorted({n for groups in per_vertex.values() for n in groups})
    vgs = {n: obj.vertex_groups.new(name=n) for n in names}
    for v, groups in per_vertex.items():
        for n, w in groups.items():
            vgs[n].add([v], w, "REPLACE")


def limit_weights(h_or_obj, max_influences=4):
    """Roblox: at most 4 influences per vertex, normalised (spec 6.2)."""
    obj = h_or_obj.mesh if isinstance(h_or_obj, Human) else h_or_obj
    _write_weights(obj, hm.limit_weights(_read_weights(obj), max_influences))


def weight_report(obj):
    most, worst, empty = hm.weight_stats(_read_weights(obj), len(obj.data.vertices))
    return {"max_influences": most, "worst_sum_error": worst, "unweighted": empty}


def rebind_to_r15(h, joints=None, name="R15"):
    """Replace the CC0 rig with joints named exactly like the R15 parts
    (HumanoidRootPart root without influences, then LowerTorso, UpperTorso,
    Head, arms, legs) and sum the weights into them (spec 7.1 mapping, top 4,
    normalised). Call after repose(h, 'r15_rest'). Joint positions default to
    the current CC0 bone heads (the fitted R15 joints). Bones point +Y (design
    up) with zero roll, so every joint's rest rotation is identity."""
    heads = joint_heads(h)
    if joints is None:
        joints = hm.r15_joints_from_fit({b: heads[b] for b in hm.R15_JOINT_OF_BONE})
    parts = hm.read_reference_rig(REFERENCE_RIG)
    weights = hm.limit_weights(hm.map_weights(_read_weights(h.mesh), hm.CC0_TO_R15), 4)

    arm = bpy.data.armatures.new(name)
    rig = bpy.data.objects.new(name, arm)
    bpy.context.scene.collection.objects.link(rig)
    _activate(rig, "EDIT")
    for joint in hm.R15_PARENT:
        eb = arm.edit_bones.new(joint)
        eb.head = _v(joints[joint])
        size = parts[joint][1][1] if joint in parts else 0.5
        eb.tail = eb.head + Vector((0, 0, max(0.1, min(size * 0.5, 0.6))))
        eb.roll = 0.0
    for joint, parent in hm.R15_PARENT.items():
        if parent:
            arm.edit_bones[joint].parent = arm.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")

    old = h.rig
    h.mesh.parent = rig
    for m in h.mesh.modifiers:
        if m.type == "ARMATURE":
            m.object = rig
    _write_weights(h.mesh, weights)
    bpy.data.objects.remove(old)
    h.rig = rig
    return joints


# --------------------------------------------------------------------------
# Export
# --------------------------------------------------------------------------


def export_skinned_fbx(path, meshes, rig, markers=(), report_path=None):
    """Skinned FBX per spec 10 section 6.2: <= 4 normalised influences, no leaf
    bones, Y primary bone axis, embedded textures, design axes (-Z forward,
    Y up). Returns the report text (also written to report_path)."""
    for obj in meshes:
        limit_weights(obj, 4)
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in [rig, *meshes, *markers]:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.fbx(
        filepath=path,
        use_selection=True,
        object_types={"ARMATURE", "MESH", "EMPTY"},
        apply_unit_scale=True,
        apply_scale_options="FBX_SCALE_ALL",
        axis_forward="-Z",
        axis_up="Y",
        mesh_smooth_type="FACE",
        use_mesh_modifiers=False,
        use_armature_deform_only=True,
        add_leaf_bones=False,
        primary_bone_axis="Y",
        secondary_bone_axis="X",
        armature_nodetype="NULL",
        bake_anim=False,
        path_mode="COPY",
        embed_textures=True,
    )
    lines = [f"FBX {os.path.basename(path)}", f"  bones: {len(rig.data.bones)} ({', '.join(b.name for b in rig.data.bones)})"]
    for obj in meshes:
        w = weight_report(obj)
        tris = triangle_count(obj)
        flag = "" if tris <= 20000 else "  OVER 20k LIMIT"
        lines.append(
            f"  {obj.name}: {tris} tris{flag}, max influences {w['max_influences']}, "
            f"worst weight sum error {w['worst_sum_error']:.1e}, unweighted vertices {w['unweighted']}"
        )
    text = "\n".join(lines)
    if report_path:
        with open(report_path, "w", encoding="utf-8") as f:
            f.write(text + "\n")
    return text


def check_fbx_roundtrip(path, expect_bones):
    """Re-import an exported FBX into a scratch scene and confirm bones,
    vertex groups and the up axis survived. Returns a list of problems."""
    scene = bpy.data.scenes.new("FbxCheck")
    old = bpy.context.window.scene if bpy.context.window else None
    if bpy.context.window:
        bpy.context.window.scene = scene
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=path, axis_forward="-Z", axis_up="Y")
    new = [o for o in bpy.data.objects if o not in before]
    problems = []
    arms = [o for o in new if o.type == "ARMATURE"]
    meshes = [o for o in new if o.type == "MESH"]
    if len(arms) != 1:
        problems.append(f"expected 1 armature, got {len(arms)}")
    else:
        got = {b.name for b in arms[0].data.bones}
        missing = set(expect_bones) - got
        if missing:
            problems.append(f"missing bones {sorted(missing)}")
    for m in meshes:
        if not m.vertex_groups:
            problems.append(f"{m.name} has no vertex groups")
        zs = [(m.matrix_world @ v.co).z for v in m.data.vertices]
        if zs and max(zs) - min(zs) <= 0:
            problems.append(f"{m.name} is flat after import")
    for o in new:
        bpy.data.objects.remove(o)
    if old:
        bpy.context.window.scene = old
    bpy.data.scenes.remove(scene)
    return problems


# --------------------------------------------------------------------------
# Review renders
# --------------------------------------------------------------------------


def _clay(name, rgb, rough=0.6, metal=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    return mat


def setup_render(width=900, height=900, samples=48):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    try:
        scene.cycles.use_denoising = True
        scene.cycles.denoiser = "OPENIMAGEDENOISE"
    except (AttributeError, TypeError):
        scene.cycles.use_denoising = False
    scene.render.resolution_x, scene.render.resolution_y = width, height
    scene.render.film_transparent = False
    try:
        scene.view_settings.view_transform = "AgX"
    except TypeError:
        scene.view_settings.view_transform = "Standard"
    if scene.world is None:
        scene.world = bpy.data.worlds.new("World")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.16, 0.17, 0.19, 1)
    scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0.35
    return scene


def _light(name, location, target, energy, size):
    light = bpy.data.objects.new(name, bpy.data.lights.new(name, "AREA"))
    light.data.energy, light.data.size = energy, size
    light.location = location
    light.rotation_euler = (Vector(target) - Vector(location)).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.collection.objects.link(light)
    return light


def render_shot(path, eye, target, lens=50.0, ortho_scale=None, fov_v=None):
    scene = bpy.context.scene
    cam = scene.camera
    if cam is None:
        cam = bpy.data.objects.new("ReviewCam", bpy.data.cameras.new("ReviewCam"))
        scene.collection.objects.link(cam)
        scene.camera = cam
    cam.location = Vector(eye)
    cam.rotation_euler = (Vector(target) - Vector(eye)).to_track_quat("-Z", "Y").to_euler()
    if ortho_scale:
        cam.data.type = "ORTHO"
        cam.data.ortho_scale = ortho_scale
    else:
        cam.data.type = "PERSP"
        cam.data.lens = lens
        cam.data.sensor_fit = "AUTO"
        if fov_v:
            cam.data.sensor_fit = "VERTICAL"
            cam.data.angle_y = math.radians(fov_v)
    cam.data.clip_start = 0.01
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def _reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


# --------------------------------------------------------------------------
# Review: renders + joint report (H1 deliverable)
# --------------------------------------------------------------------------


def _fmt(p):
    return "(" + ", ".join(f"{x:+.3f}" for x in p) + ")"


def _body_review(out, mode, lines):
    _reset()
    h = load_base()
    stretch = repose(h, "r15_rest", mode)
    heads = joint_heads(h)
    parts = hm.read_reference_rig(REFERENCE_RIG)
    ref = hm.r15_joints(parts)
    fitted = hm.r15_joints_from_fit({b: heads[b] for b in hm.R15_JOINT_OF_BONE})
    lines.append(f"\n## R15 rest, fit mode '{mode}'")
    lines.append("joint              fitted (design studs)        reference block joint        error")
    worst = 0.0
    for j in hm.R15_PARENT:
        e = hm.length(hm.sub(fitted[j], ref[j]))
        worst = max(worst, e) if j != "HumanoidRootPart" else worst
        lines.append(f"{j:<18} {_fmt(fitted[j]):<28} {_fmt(ref[j]):<28} {e:.3f}")
    lines.append(f"max joint error vs ReferenceRig joints: {worst:.3f} studs")
    big = {b: s for b, s in sorted(stretch.items()) if abs(s - 1) > 0.05}
    lines.append("bones stretched more than 5 %: " + (", ".join(f"{b} x{s:.2f}" for b, s in big.items()) or "none"))
    verts = [_design(h.mesh.matrix_world @ v.co) for v in h.mesh.data.vertices]
    xs = [p[0] for p in verts if p[1] > 1.0]
    lines.append(
        f"height {max(p[1] for p in verts) - min(p[1] for p in verts):.2f} studs, sole y {min(p[1] for p in verts):+.2f}, "
        f"shoulder-level width {max(xs) - min(xs):.2f} studs, triangles {triangle_count(h.mesh)}"
    )

    joints = rebind_to_r15(h)
    w = weight_report(h.mesh)
    lines.append(f"R15 rebind: max influences {w['max_influences']}, worst sum error {w['worst_sum_error']:.1e}, unweighted {w['unweighted']}")
    fbx = os.path.join("/tmp", f"human_base_r15_{mode}.fbx")
    lines.append(export_skinned_fbx(fbx, [h.mesh], h.rig))
    problems = check_fbx_roundtrip(fbx, hm.R15_PARENT)
    lines.append("FBX round trip: " + ("OK" if not problems else "; ".join(problems)))
    if mode == "natural":
        lines.append("Natural-proportion R15 joints (proposal for the standard body, design studs):")
        for j in hm.R15_PARENT:
            lines.append(f"  {j:<18} {_fmt(joints[j])}")

    # Renders: front / side / back with the reference blocks as a ghost.
    h.mesh.data.materials.append(_clay("Skin", (0.62, 0.56, 0.52), 0.55))
    sub = h.mesh.modifiers.new("Sub", "SUBSURF")
    sub.levels = sub.render_levels = 1
    ghost = _clay("Ghost", (0.25, 0.45, 0.85), 0.5)
    bsdf = ghost.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Alpha"].default_value = 0.18
    for part, (c, s) in parts.items():
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=_v(c))
        cube = bpy.context.object
        cube.scale = (s[0], s[2], s[1])
        cube.name = "Ref_" + part
        cube.data.materials.append(ghost)
        cube.visible_shadow = False
    floor_y = parts["RightFoot"][0][1] - parts["RightFoot"][1][1] / 2
    bpy.ops.mesh.primitive_plane_add(size=20, location=_v((0, floor_y - 0.001, 0)))
    bpy.context.object.data.materials.append(_clay("Floor", (0.3, 0.31, 0.33), 0.8))
    setup_render(700, 900, 40)
    centre = _v((0, -0.35, 0))
    _light("Key", _v((-4, 5, -6)), centre, 450, 4)
    _light("Fill", _v((5, 2, -4)), centre, 120, 4)
    _light("Rim", _v((0, 4, 6)), centre, 300, 3)
    for view, eye in (("front", (0, -0.35, -14)), ("side", (14, -0.35, 0)), ("back", (0, -0.35, 14))):
        render_shot(os.path.join(out, f"h1_body_{mode}_{view}.png"), _v(eye), centre, ortho_scale=7.4)


def _hand_review(out, lines):
    # Right forearm + hand in the first-person rest grip, weapon design space.
    _reset()
    h = load_base()
    add_twist_bone(h, "r")
    tris = cut_region(h, arm_bones("r"), 0.02)  # forearm, hand and the elbow blend zone
    stretch = repose(h, "fp_grip")
    lines.append("\n## First-person rest grip (right)")
    heads = joint_heads(h)
    for b in ("upperarm_r", "lowerarm_r", "lowerarm_twist_r", "hand_r", "index_01_r", "middle_01_r", "thumb_01_r"):
        lines.append(f"{b:<18} {_fmt(heads[b])}")
    kept = set(arm_bones("r"))
    changed = [f"{b} x{s:.2f}" for b, s in sorted(stretch.items()) if b in kept and abs(s - 1) > 0.01]
    lines.append("stretch on kept bones: " + (", ".join(changed) or "none (anatomical lengths kept)"))
    lines.append(f"finger curl axes (calibrated, axis 0=X 2=Z, sign): {h.curl_axes}")
    lines.append(f"triangles after cut (forearm, hand, elbow stub): {triangle_count(h.mesh)} (cut reported {tris})")

    skin = _clay("Skin", (0.62, 0.56, 0.52), 0.55)
    h.mesh.data.materials.append(skin)
    sub = h.mesh.modifiers.new("Sub", "SUBSURF")
    sub.levels = sub.render_levels = 1
    # Grip proxy: 0.17 wide, top at the origin, leaning back ~19 degrees.
    lean = math.radians(19)
    bottom = (0.0, -0.55 * math.cos(lean), 0.55 * math.sin(lean))
    bpy.ops.mesh.primitive_cylinder_add(radius=0.085, depth=0.55, location=_v(hm.mul(bottom, 0.5)))
    grip = bpy.context.object
    grip.rotation_euler = (-lean, 0, 0)
    grip.scale = (1.0, 1.3, 1.0)
    grip.data.materials.append(_clay("Gun", (0.06, 0.065, 0.07), 0.45, 0.3))
    bpy.ops.mesh.primitive_cube_add(size=1, location=_v((0, 0.06, -0.35)))
    rec = bpy.context.object
    rec.scale = (0.16, 1.1, 0.14)
    rec.data.materials.append(grip.data.materials[0])
    setup_render(900, 700, 48)
    centre = _v((0.02, -0.22, 0.08))
    _light("Key", _v((-1.2, 1.4, -1.0)), centre, 45, 1.2)
    _light("Fill", _v((1.4, 0.4, -0.6)), centre, 15, 1.2)
    _light("Rim", _v((0.4, 0.8, 1.6)), centre, 30, 1)
    shots = {"grip": {}, "fist": FIST, "open": OPEN}
    for name, curls in shots.items():
        clear_pose(h)
        curl_fingers(h, "r", GRIP if name == "grip" else curls)
        grip.hide_render = rec.hide_render = name != "grip"
        render_shot(os.path.join(out, f"h1_hand_{name}_3q.png"), _v((1.1, 0.35, -0.75)), centre, lens=55)
        if name == "grip":
            # First-person check: 70 degrees vertical (spec 5.1 reference FOV),
            # eye up-left of and behind the grip, looking ahead and a bit down.
            eye = (-0.6, 0.55, 1.75)
            render_shot(os.path.join(out, "h1_hand_grip_fpv70.png"), _v(eye), _v(hm.add(eye, (0, -0.12, -1))), fov_v=70)
            render_shot(os.path.join(out, "h1_hand_grip_left.png"), _v((-1.4, -0.1, 0.05)), centre, lens=55)
        else:
            render_shot(os.path.join(out, f"h1_hand_{name}_palm.png"), _v((-1.1, -0.5, -0.6)), centre, lens=55)


def review(out, only=None):
    os.makedirs(out, exist_ok=True)
    lines = ["H1 human base review (tools/blender/human_base.py --review)", f"MPFB2 commit {hm_commit()}"]
    if only in (None, "body"):
        _body_review(out, "natural", lines)
        _body_review(out, "block", lines)
    if only in (None, "hands"):
        _hand_review(out, lines)
    text = "\n".join(lines) + "\n"
    with open(os.path.join(out, "h1_report.txt"), "w", encoding="utf-8") as f:
        f.write(text)
    print(text)


def hm_commit():
    try:
        import fetch_cc0_base

        return fetch_cc0_base.PINNED_COMMIT
    except ImportError:
        return "unknown"


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    parser = argparse.ArgumentParser(description="CC0 human base pipeline (H1)")
    parser.add_argument("--review", metavar="DIR", help="render review shots and write the joint report into DIR")
    parser.add_argument("--only", choices=("body", "hands"), help="limit the review to bodies or hands")
    args = parser.parse_args(argv)
    if args.review:
        review(args.review, args.only)
    else:
        parser.print_help()
