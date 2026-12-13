"""
build_kestrel_body.py - Kestrel third-person body v3 (spec 10, task C1).

One skinned character built on the CC0 human base (human_base.py, task H1):
an anatomical suit on the real body, armour shells that follow the body's own
surface, the Kestrel kit rebuilt at human scale (helmet, thruster pack, left
gate emitter, belt), all skinned to joints named exactly like the R15 parts so
Roblox drives it from the character's Motor6Ds.

    # once: python -I tools/blender/fetch_cc0_base.py
    python tools/blender/build_kestrel_body.py                 # FBX + report + renders
    python tools/blender/build_kestrel_body.py --no-bake       # fast geometry pass (flat looks)
    python tools/blender/build_kestrel_body.py --no-render

Outputs
    assets/models/KestrelBody.fbx                 skinned FBX, 5 meshes + R15 joints
    assets/models/KestrelBody_report.txt          tris, influences, joint table
    assets/models/textures/KestrelBody_*.png      baked PBR maps (also embedded in the FBX)
    assets/renders/characters/kestrel_body_*.png  review renders

Meshes (spec 7.1): Body_Suit (suit, gloves, reinforcement panels), Body_Armor
(armour shells, boots, belt, helmet shell, pack, metal parts), Body_Accent (gold
identifiers; baked light neutral, tinted at runtime), Body_Energy (Neon, no
textures), Body_Visor (Glass, no textures). Each <= 20k tris.

Skinning: suit and boots keep the CC0 weights summed into R15 joints (smooth
deformation); armour, kit and accents are rigid (100 % on one joint) like real
plates. Joints use H1's natural R15 joint table (docs/characters/HUMAN_BASE.md).

Space: design studs (X right, Y up, figure faces -Z), HumanoidRootPart at the
origin, rotated into Blender by DESIGN_TO_BLENDER (design (x, y, z) -> (x, -z, y)).
"""

import argparse
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import bpy  # noqa: E402, I001  (bpy before bmesh/mathutils)
import bmesh  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402
from mathutils.bvhtree import BVHTree  # noqa: E402

import human_base as hb  # noqa: E402
import human_base_math as hm  # noqa: E402
import driftline_kit as kit  # noqa: E402
import driftline_pbr as pbr  # noqa: E402
import build_kestrel_character as v2  # noqa: E402  (v2 shape helpers: lathe, plate, rbox)

REPO = os.path.normpath(os.path.join(HERE, "..", ".."))

# Lithe runner's build (docs/characters/KESTREL.md, ART_BIBLE): a bit leaner than
# the H1 defaults, androgynous.
MACROS = {"gender": 0.5, "muscle": 0.62, "weight": 0.38, "proportions": 0.6}
# Relaxed hand for a single-part R15 hand (fingers cannot move in game).
RELAXED = {"thumb": (10, 14, 12), "index": (14, 20, 12), "middle": (20, 26, 14), "ring": (24, 30, 16), "pinky": (28, 32, 18)}

# The standard Driftline body joints (HUMAN_BASE.md "Natural R15 joints", decided
# 2026-12-13 for D1/C3). The FBX joints sit exactly here so every hero body and
# the standard R15 body share one skeleton; this body's own fitted joints differ
# by <= 0.015 stud (slightly leaner macros), which the skin absorbs.
STANDARD_JOINTS = {"HumanoidRootPart": (0.0, 0.0, 0.0), "LowerTorso": (0.0, -0.169, -0.030), "UpperTorso": (0.0, 0.351, 0.054), "Head": (0.0, 1.759, 0.0)}
for _s, _x in (("Right", 1), ("Left", -1)):
    STANDARD_JOINTS.update(
        {
            _s + "UpperArm": (0.607 * _x, 1.424, -0.051),
            _s + "LowerArm": (0.668 * _x, 0.561, -0.051),
            _s + "Hand": (0.727 * _x, -0.289, -0.051),
            _s + "UpperLeg": (0.362 * _x, -0.199, 0.0),
            _s + "LowerLeg": (0.362 * _x, -1.608, 0.0),
            _s + "Foot": (0.362 * _x, -3.063, 0.0),
        }
    )

MESHES = ("Body_Suit", "Body_Armor", "Body_Accent", "Body_Energy", "Body_Visor")


def _srgb(hex_value):
    hex_value = hex_value.lstrip("#")
    out = []
    for i in (0, 2, 4):
        c = int(hex_value[i : i + 2], 16) / 255
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return tuple(out)


# Colour targets (spec 10 section 5.3 for the shared arm values; HeroVisuals.Kestrel).
COL = {
    "Suit": _srgb("#24324F"),  # navy stretch fabric (= first-person sleeve)
    "Panel": _srgb("#23262C"),  # rubberised graphite reinforcement
    "GloveBack": _srgb("#4E4A45"),
    "GlovePalm": _srgb("#2A2A2C"),
    "Piping": _srgb("#9AA0A8"),
    "GoldMuted": _srgb("#B98A3A"),
    "Armor": _srgb("#30343A"),
    "Boot": _srgb("#1E2024"),
    "Rubber": _srgb("#15171B"),
    "Metal": _srgb("#5A616B"),
    "Gold": _srgb("#F0B03C"),
    "Cyan": _srgb("#3FD8FF"),
    "Visor": _srgb("#0B1220"),
}

# Seams on the suit (procedural, baked into the normal and colour maps): planes in
# design space, with half-space conditions so a plane only marks the region it
# belongs to. (centre, normal, width, conditions [(c, n)], kind)
SEAMS = [
    # torso: centre front zip line, side seams, yoke, waist
    ((0, 0, 0), (1, 0, 0), 0.012, [((0, 0, -0.05), (0, 0, -1)), ((0, 1.55, 0), (0, -1, 0)), ((0, 0.0, 0), (0, 1, 0))], "zip"),
    ((0.42, 0, 0), (1, 0, 0.25), 0.01, [((0, 1.3, 0), (0, -1, 0)), ((0, -0.2, 0), (0, 1, 0)), ((0.5, 0, 0), (-1, 0, 0))], "seam"),
    ((-0.42, 0, 0), (-1, 0, 0.25), 0.01, [((0, 1.3, 0), (0, -1, 0)), ((0, -0.2, 0), (0, 1, 0)), ((-0.5, 0, 0), (1, 0, 0))], "seam"),
    ((0, 1.36, 0), (0, 1, 0.35), 0.01, [((0.47, 0, 0), (-1, 0, 0)), ((-0.47, 0, 0), (1, 0, 0))], "seam"),
    ((0, 0.12, 0), (0, 1, 0), 0.01, [((0.56, 0, 0), (-1, 0, 0)), ((-0.56, 0, 0), (1, 0, 0))], "seam"),
    # arms: front/back lines along the arm (plane through the arm axis), elbow ring
    ((0, 0, -0.05), (0, 0, 1), 0.009, [((0.47, 0, 0), (1, 0, 0)), ((0, 1.5, 0), (0, -1, 0)), ((0, -0.24, 0), (0, 1, 0))], "piping"),
    ((0, 0, -0.05), (0, 0, 1), 0.009, [((-0.47, 0, 0), (-1, 0, 0)), ((0, 1.5, 0), (0, -1, 0)), ((0, -0.24, 0), (0, 1, 0))], "piping"),
    ((0, 0.6, 0), (0, 1, 0), 0.01, [((0.5, 0, 0), (1, 0, 0))], "seam"),
    ((0, 0.6, 0), (0, 1, 0), 0.01, [((-0.5, 0, 0), (-1, 0, 0))], "seam"),
    # legs: in/outseam (plane z = 0 crosses each leg at its inner and outer side)
    ((0, 0, 0.0), (0, 0, 1), 0.009, [((0, -0.25, 0), (0, -1, 0)), ((0.36, 0, 0), (1, 0, 0))], "piping"),
    ((0, 0, 0.0), (0, 0, 1), 0.009, [((0, -0.25, 0), (0, -1, 0)), ((-0.36, 0, 0), (-1, 0, 0))], "piping"),
    ((0, 0, 0.0), (0, 0, 1), 0.01, [((0, -0.25, 0), (0, -1, 0)), ((0.36, 0, 0), (-1, 0, 0)), ((-0.36, 0, 0), (1, 0, 0))], "seam"),
    ((0, -0.75, 0), (0, 1, 0), 0.01, [((0, 0, -0.02), (0, 0, -1)), ((0.05, 0, 0), (1, 0, 0))], "seam"),
    ((0, -0.75, 0), (0, 1, 0), 0.01, [((0, 0, -0.02), (0, 0, -1)), ((-0.05, 0, 0), (-1, 0, 0))], "seam"),
]


# --------------------------------------------------------------------------
# Space helpers
# --------------------------------------------------------------------------


def B(p):
    """design -> Blender vector"""
    return Vector(hm.design_to_blender(tuple(p)))


def D(v):
    """Blender -> design tuple"""
    return hm.blender_to_design(tuple(v))


def M_design(m):
    """A 4x4 transform authored in design space, expressed in Blender space."""
    return kit.DESIGN_TO_BLENDER @ m @ kit.DESIGN_TO_BLENDER.inverted()


def _link(obj):
    bpy.context.scene.collection.objects.link(obj)
    return obj


def _apply_modifiers(obj):
    dg = bpy.context.evaluated_depsgraph_get()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
    old = obj.data
    obj.modifiers.clear()
    obj.data = mesh
    bpy.data.meshes.remove(old)
    return obj


def _set_rigid(obj, joint):
    for g in list(obj.vertex_groups):
        obj.vertex_groups.remove(g)
    obj.vertex_groups.new(name=joint).add(list(range(len(obj.data.vertices))), 1.0, "REPLACE")
    return obj


# --------------------------------------------------------------------------
# The base body
# --------------------------------------------------------------------------


class Body:
    """The shaped, re-posed CC0 skin with R15 weights, plus lookup helpers."""

    def __init__(self):
        h = hb.load_base(MACROS)
        hb.repose(h, "r15_rest", "natural")
        for side in hm.SIDES:
            hb.curl_fingers(h, side, RELAXED)
        hb.bake_pose(h)
        self.fitted = hm.r15_joints_from_fit({b: hb.joint_heads(h)[b] for b in hm.R15_JOINT_OF_BONE})
        self.joints = hb.rebind_to_r15(h, dict(STANDARD_JOINTS))
        self.h = h
        self.skin = h.mesh
        self.rig = h.rig
        self.names = {g.index: g.name for g in self.skin.vertex_groups}
        self.bvh = BVHTree.FromObject(self.skin, bpy.context.evaluated_depsgraph_get())
        verts = [D(v.co) for v in self.skin.data.vertices]
        self.sole = min(p[1] for p in verts)
        self.top = max(p[1] for p in verts)

    def probe(self, origin, direction, max_dist=10.0):
        """Ray from a design point toward the body; returns (point, normal) in design."""
        d = B(direction).normalized()
        hit = self.bvh.ray_cast(B(origin), d, max_dist)
        if hit[0] is None:
            raise RuntimeError(f"probe missed the body from {origin} along {direction}")
        return D(hit[0]), D(hit[1])

    def surface(self, y, direction, centre=(0.0, 0.0)):
        """Outer surface point at height y in horizontal design direction (dx, dz)
        seen from far outside, around the vertical line through centre (x, z)."""
        dx, dz = direction
        n = math.hypot(dx, dz)
        origin = (centre[0] + dx / n * 6, y, centre[1] + dz / n * 6)
        return self.probe(origin, (-dx, 0.0, -dz))


def shell(body, name, keep, planes=(), offset=0.0, thickness=0.0, bevel=0.0, joint=None, smooth=0, decimate=None, relax=None):
    """Copy the skin faces that pass keep(centre, joint, normal) (design space),
    trim them cleanly with planes [(point, normal)] (keeps the side the normal
    points to), push them `offset` out along the normals and solidify outward.
    joint=None keeps the skin's R15 weights (deforms like the suit); a joint
    name makes the piece rigid on that joint."""
    skin = body.skin
    bm = bmesh.new()
    bm.from_mesh(skin.data)
    deform = bm.verts.layers.deform.active
    kill = []
    for f in bm.faces:
        acc = {}
        for v in f.verts:
            for g, w in v[deform].items():
                acc[g] = acc.get(g, 0.0) + w
        j = body.names[max(acc, key=acc.get)] if acc else ""
        if not keep(D(f.calc_center_median()), j, D(f.normal)):
            kill.append(f)
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    for c, n in planes:
        bmesh.ops.bisect_plane(
            bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-5, plane_co=B(c), plane_no=B(n), clear_inner=True
        )
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    if not bm.faces:
        bm.free()
        raise RuntimeError(f"shell {name}: region is empty")
    # Rigid plates are relaxed so they read as moulded plates, not as skin
    # (no anatomy bumps); relaxing before the decimation keeps them smooth.
    for _ in range(relax if relax is not None else (4 if joint else 0)):
        # Relax the whole patch (boots: no toes under the shell).
        bmesh.ops.smooth_vert(bm, verts=[v for v in bm.verts if not v.is_boundary], factor=0.6, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    if smooth:
        # Soften the triangle stair-steps of the cut outline (boundary only).
        edge = [v for v in bm.verts if v.is_boundary]
        for _ in range(smooth):
            bmesh.ops.smooth_vert(bm, verts=edge, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bm.normal_update()
    if offset:
        normals = {v: v.normal.copy() for v in bm.verts}
        for v, n in normals.items():
            v.co += n * offset
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = _link(bpy.data.objects.new(name, mesh))
    for i in range(len(body.names)):
        obj.vertex_groups.new(name=body.names[i])
    for p in mesh.polygons:
        p.use_smooth = True
    # Shells are thinned to a game budget (the skin is dense at hands and feet).
    ratio = decimate if decimate is not None else (0.45 if thickness else 1.0)
    if ratio < 1.0:
        dec = obj.modifiers.new("Decimate", "DECIMATE")
        dec.ratio = ratio
        dec.use_symmetry = False
    if thickness:
        sol = obj.modifiers.new("Solidify", "SOLIDIFY")
        sol.thickness = thickness
        sol.offset = 1.0
        sol.use_even_offset = False
        sol.use_quality_normals = True
        sol.use_rim = True
    if bevel:
        bev = obj.modifiers.new("Bevel", "BEVEL")
        bev.width = bevel
        bev.segments = 1
        bev.limit_method = "ANGLE"
        bev.angle_limit = math.radians(35)
    _apply_modifiers(obj)
    if joint:
        _set_rigid(obj, joint)
    return obj


def chest_plate(body, name, centre, half, y_range_fit, thickness, bevel, offset, taper=0.0, power=3.2, n=9, joint="UpperTorso"):
    """A moulded front plate that is its own simplified shape instead of a cut
    from the skin: the skin's front surface is sampled on a grid and fitted with
    a low-order polynomial (so pectoral and rib bumps vanish), the plate is a
    rounded super-ellipse patch on that smooth surface pushed `offset` forward,
    then solidified and bevelled. `taper` narrows the bottom into a V (0..1)."""
    import numpy as np

    cx, cy = centre
    ax, ay = half
    # Sample the skin over a region a little bigger than the plate and fit
    # z = c0 + c1 x + c2 y + c3 x^2 + c4 x y + c5 y^2 (anatomy is higher order).
    xs = np.linspace(cx - ax * 1.4, cx + ax * 1.4, 9)
    ys = np.linspace(y_range_fit[0], y_range_fit[1], 9)
    rows, zs = [], []
    for y in ys:
        for x in xs:
            try:
                pt, _ = body.probe((x, y, -6.0), (0.0, 0.0, 1.0))
            except RuntimeError:
                continue
            rows.append([1.0, x, y, x * x, x * y, y * y])
            zs.append(pt[2])
    coef, *_ = np.linalg.lstsq(np.array(rows), np.array(zs), rcond=None)

    def surf_z(x, y):
        return float(coef @ np.array([1.0, x, y, x * x, x * y, y * y]))

    bm = bmesh.new()
    grid = {}
    for j in range(n + 1):
        v = -1.0 + 2.0 * j / n
        for i in range(n + 1):
            u = -1.0 + 2.0 * i / n
            norm = (abs(u) ** power + abs(v) ** power) ** (1.0 / power)
            k = max(abs(u), abs(v)) / norm if norm > 1e-9 else 1.0
            uu, vv = u * k, v * k  # square boundary -> rounded boundary
            width = 1.0 - taper * (1.0 - (vv + 1.0) / 2.0)  # bottom narrower
            x = cx + ax * uu * width
            y = cy + ay * vv
            z = surf_z(x, y) - offset  # forward = -Z
            grid[(i, j)] = bm.verts.new(B((x, y, z)))
    for j in range(n):
        for i in range(n):
            bm.faces.new([grid[(i, j)], grid[(i + 1, j)], grid[(i + 1, j + 1)], grid[(i, j + 1)]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.normal_update()
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = _link(bpy.data.objects.new(name, mesh))
    for i in range(len(body.names)):
        obj.vertex_groups.new(name=body.names[i])
    for poly in mesh.polygons:
        poly.use_smooth = True
    sol = obj.modifiers.new("Solidify", "SOLIDIFY")
    sol.thickness = thickness
    sol.offset = 1.0
    sol.use_quality_normals = True
    sol.use_rim = True
    bev = obj.modifiers.new("Bevel", "BEVEL")
    bev.width = bevel
    bev.segments = 1
    bev.limit_method = "ANGLE"
    bev.angle_limit = math.radians(35)
    _apply_modifiers(obj)
    _set_rigid(obj, joint)
    return obj


def hard(obj, joint, transform=None):
    """A hard-surface piece built in design space (v2 helpers / driftline_kit):
    apply its modifiers and object location, optionally transform it (design
    4x4), move it into Blender space and make it rigid on `joint`."""
    obj.data.transform(Matrix.Translation(obj.location))
    obj.location = (0, 0, 0)
    _apply_modifiers(obj)
    if transform is not None:
        obj.data.transform(transform)
    obj.data.transform(kit.DESIGN_TO_BLENDER)
    obj.data.update()
    for p in obj.data.polygons:
        p.use_smooth = True
    return _set_rigid(obj, joint)


def _mirror_x(obj, name=None):
    """Copy of a Blender-space object mirrored across design X (= Blender X),
    with Left/Right vertex groups swapped."""
    copy = obj.copy()
    copy.data = obj.data.copy()
    copy.name = name or (obj.name + "_L")
    _link(copy)
    copy.data.transform(Matrix.Scale(-1, 4, (1, 0, 0)))
    bm = bmesh.new()
    bm.from_mesh(copy.data)
    bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(copy.data)
    bm.free()
    for g in copy.vertex_groups:
        if g.name.startswith("Right"):
            g.name = "Tmp" + g.name[5:]
    for g in copy.vertex_groups:
        if g.name.startswith("Left"):
            g.name = "Right" + g.name[4:]
    for g in copy.vertex_groups:
        if g.name.startswith("Tmp"):
            g.name = "Left" + g.name[3:]
    return copy


# --------------------------------------------------------------------------
# Region predicates
# --------------------------------------------------------------------------


def joints_in(*names):
    s = set(names)
    return lambda c, j, n: j in s


def side_joints(side, *parts):
    pre = "Right" if side > 0 else "Left"
    return {pre + p for p in parts}


def HS(point, normal):
    return (point, normal)


# --------------------------------------------------------------------------
# Build
# --------------------------------------------------------------------------


class Kit:
    """Pieces per (texture set, look) before joining. look -> list of objects."""

    def __init__(self):
        self.pieces = {}  # mesh name -> list of (obj, look)

    def add(self, mesh, look, obj):
        obj["look"] = look
        self.pieces.setdefault(mesh, []).append(obj)
        return obj


def build_suit(body, k):
    """Suit = the skin itself (no head above the collar, no feet inside the boots),
    gloves split into back and palm, reinforcement panels."""
    neck_cut = 1.98
    boot_top = -2.62

    def suit_region(c, j, n):
        return j not in ("LeftHand", "RightHand") and c[1] < neck_cut + 0.05 and c[1] > boot_top - 0.05

    suit = shell(body, "Suit", suit_region, [HS((0, neck_cut, 0), (0, -1, 0)), HS((0, boot_top, 0), (0, 1, 0))])
    k.add("Body_Suit", "Suit", suit)

    for side in (1, -1):
        hand = "RightHand" if side > 0 else "LeftHand"
        wrist = body.joints[hand]
        # Palm faces the thigh (-X for the right hand) and a little forward.
        palm_dir = Vector((-side, 0.0, -0.35)).normalized()

        def back(c, j, n, hand=hand, palm_dir=palm_dir):
            return j == hand and Vector(n).dot(palm_dir) <= 0.15

        def palm(c, j, n, hand=hand, palm_dir=palm_dir):
            return j == hand and Vector(n).dot(palm_dir) > 0.15

        cut = HS((0, wrist[1] + 0.06, 0), (0, -1, 0))
        k.add("Body_Suit", "GloveBack", shell(body, f"GloveBack{side}", back, [cut]))
        k.add("Body_Suit", "GlovePalm", shell(body, f"GlovePalm{side}", palm, [cut]))
        # Glove cuff: a short band over the wrist (rubberised), skinned like the suit.
        k.add(
            "Body_Suit",
            "Panel",
            shell(
                body,
                f"Cuff{side}",
                lambda c, j, n, hand=hand: j in (hand, hand.replace("Hand", "LowerArm")),
                [HS((0, wrist[1] + 0.07, 0), (0, -1, 0)), HS((0, wrist[1] - 0.06, 0), (0, 1, 0))],
                offset=0.012,
                thickness=0.018,
                bevel=0.006,
            ),
        )

    for side in (1, -1):
        x = 0.36 * side
        # Rib panels under the arms (ribbed rubberised fabric).
        k.add(
            "Body_Suit",
            "Ribbed",
            shell(
                body,
                f"RibPanel{side}",
                joints_in("UpperTorso", "LowerTorso"),
                [HS((x, 0, 0), (side, 0, 0)), HS((0, 1.18, 0), (0, -1, 0)), HS((0, 0.3, 0), (0, 1, 0))],
                offset=0.008,
                thickness=0.014,
                bevel=0.005,
            ),
        )
        # Calf panels at the back of the lower leg.
        calf = side_joints(side, "LowerLeg")
        k.add(
            "Body_Suit",
            "Panel",
            shell(
                body,
                f"CalfPanel{side}",
                lambda c, j, n, calf=calf: j in calf,
                [HS((0, 0, 0.02), (0, 0, 1)), HS((0, -1.9, 0), (0, -1, 0)), HS((0, -2.55, 0), (0, 1, 0))],
                offset=0.008,
                thickness=0.014,
                bevel=0.005,
            ),
        )
        # Inner-arm panel (upper arm, facing the torso).
        upper = side_joints(side, "UpperArm")
        k.add(
            "Body_Suit",
            "Panel",
            shell(
                body,
                f"InnerArm{side}",
                lambda c, j, n, upper=upper: j in upper,
                [HS((0.58 * side, 0, 0), (-side, 0, 0)), HS((0, 1.2, 0), (0, -1, 0)), HS((0, 0.72, 0), (0, 1, 0))],
                offset=0.006,
                thickness=0.012,
                bevel=0.004,
            ),
        )


def build_armor(body, k):
    """Armour shells conforming to the body, rigid per joint."""
    # Chest: two pec plates and an abdominal plate with a V bottom (gold chevron on top).
    front = HS((0, 0, -0.1), (0, 0, -1))
    # Chest and abdomen plates are their own simplified moulded shapes on a
    # smoothed fit of the skin (C2 follow-up): no skin lumps, clean bevels.
    for side in (1, -1):
        k.add(
            "Body_Armor",
            "Armor",
            chest_plate(body, f"Pec{side}", (0.235 * side, 1.12), (0.2, 0.22), (0.7, 1.5), 0.05, 0.014, 0.03, power=3.0),
        )
    k.add(
        "Body_Armor",
        "Armor",
        chest_plate(body, "Abdomen", (0.0, 0.64), (0.36, 0.22), (0.3, 1.0), 0.04, 0.012, 0.022, taper=0.55, power=3.4),
    )
    for side in (1, -1):
        # Gold chevron on the abdominal plate: one convex half per side.
        k.add(
            "Body_Accent",
            "Accent",
            shell(
                body,
                f"Chevron{side}",
                joints_in("UpperTorso", "LowerTorso"),
                [front, HS((0.0, 0, 0), (side, 0, 0)), HS((0.3 * side, 0, 0), (-side, 0, 0)),
                 HS((0, 0.6, 0), (-0.45 * side, 1, 0)), HS((0, 0.67, 0), (0.45 * side, -1, 0))],
                offset=0.066,
                thickness=0.012,
                bevel=0.004,
                joint="UpperTorso",
                smooth=2,
                decimate=1.0,
            ),
        )
    # Back plate under the thruster pack.
    k.add(
        "Body_Armor",
        "Armor",
        shell(
            body,
            "BackPlate",
            joints_in("UpperTorso"),
            [HS((0, 0, 0.06), (0, 0, 1)), HS((0.34, 0, 0), (-1, 0, 0)), HS((-0.34, 0, 0), (1, 0, 0)),
             HS((0, 1.42, 0), (0, -1, 0.2)), HS((0, 0.62, 0), (0, 1, 0))],
            offset=0.03,
            thickness=0.045,
            bevel=0.012,
            joint="UpperTorso",
            smooth=2,
        ),
    )
    # Collar ring at the base of the neck.
    k.add(
        "Body_Armor",
        "Armor",
        shell(
            body,
            "Collar",
            joints_in("UpperTorso", "Head"),
            [HS((0, 1.6, 0), (0, 1, 0.3)), HS((0, 1.86, 0), (0, -1, 0)), HS((0.36, 0, 0), (-1, 0, 0)), HS((-0.36, 0, 0), (1, 0, 0))],
            offset=0.035,
            thickness=0.045,
            bevel=0.012,
            joint="UpperTorso",
            smooth=3,
            decimate=0.55,
            relax=8,
        ),
    )
    # Belt (rubber) around the waist.
    k.add(
        "Body_Armor",
        "Rubber",
        shell(
            body,
            "Belt",
            joints_in("LowerTorso", "UpperTorso", "LeftUpperLeg", "RightUpperLeg"),
            [HS((0, -0.13, 0), (0, 1, 0)), HS((0, 0.04, 0), (0, -1, 0))],
            offset=0.022,
            thickness=0.04,
            bevel=0.01,
            joint="LowerTorso",
            smooth=1,
        ),
    )

    for side in (1, -1):
        s = "Right" if side > 0 else "Left"
        # Pauldron over the shoulder, gold line along its lower edge.
        sh = body.joints[s + "UpperArm"]
        upper = side_joints(side, "UpperArm") | {"UpperTorso"}
        pauld = [HS((0.47 * side, 0, 0), (side, 0, 0)), HS((0, sh[1] - 0.36, 0), (0, 1, 0))]
        k.add(
            "Body_Armor",
            "Armor",
            shell(body, f"Pauldron{side}", lambda c, j, n, u=upper: j in u, pauld, 0.035, 0.05, 0.012, s + "UpperArm", 2, decimate=0.55),
        )
        k.add(
            "Body_Accent",
            "Accent",
            shell(
                body,
                f"PauldronLine{side}",
                lambda c, j, n, u=upper: j in u,
                [HS((0.5 * side, 0, 0), (side, 0, 0)), HS((0, sh[1] - 0.31, 0), (0, 1, 0)), HS((0, sh[1] - 0.26, 0), (0, -1, 0))],
                0.1,
                0.012,
                0.004,
                s + "UpperArm",
                2,
                decimate=1.0,
            ),
        )
        # Bracer on the forearm, elbow guard behind the elbow.
        el, wr = body.joints[s + "LowerArm"], body.joints[s + "Hand"]
        fore = side_joints(side, "LowerArm")
        k.add(
            "Body_Armor",
            "Armor",
            shell(
                body,
                f"Bracer{side}",
                lambda c, j, n, f=fore: j in f,
                [HS((0, wr[1] + 0.12, 0), (0, 1, 0)), HS((0, el[1] - 0.22, 0), (0, -1, 0))],
                0.028,
                0.04,
                0.012,
                s + "LowerArm",
                1,
            ),
        )
        arm = side_joints(side, "UpperArm", "LowerArm")
        k.add(
            "Body_Armor",
            "Armor",
            shell(
                body,
                f"Elbow{side}",
                lambda c, j, n, a=arm: j in a,
                [HS((0, 0, 0.0), (0, 0, 1)), HS((0, el[1] + 0.13, 0), (0, -1, 0)), HS((0, el[1] - 0.15, 0), (0, 1, 0))],
                0.03,
                0.04,
                0.01,
                s + "LowerArm",
                2,
            ),
        )
        # Knuckle guard on the back of the hand.
        palm_dir = Vector((-side, 0.0, -0.35)).normalized()
        hand = s + "Hand"
        k.add(
            "Body_Armor",
            "Armor",
            shell(
                body,
                f"Knuckle{side}",
                lambda c, j, n, hand=hand, p=palm_dir: j == hand and Vector(n).dot(p) < -0.55,
                [HS((0, wr[1] - 0.08, 0), (0, -1, 0)), HS((0, wr[1] - 0.3, 0), (0, 1, 0))],
                0.016,
                0.03,
                0.008,
                hand,
                1,
            ),
        )
        # Thigh plate (front-outer), knee cap with a gold line, shin guard.
        hip, knee, ankle = body.joints[s + "UpperLeg"], body.joints[s + "LowerLeg"], body.joints[s + "Foot"]
        thigh = side_joints(side, "UpperLeg")
        k.add(
            "Body_Armor",
            "Armor",
            shell(
                body,
                f"Thigh{side}",
                lambda c, j, n, t=thigh: j in t,
                [HS((hip[0] - 0.06 * side, 0, 0), (side, 0, -0.8)), HS((0, hip[1] - 0.5, 0), (0, -1, 0)), HS((0, knee[1] + 0.42, 0), (0, 1, 0))],
                0.028,
                0.045,
                0.012,
                s + "UpperLeg",
                2,
            ),
        )
        legs = side_joints(side, "UpperLeg", "LowerLeg")
        k.add(
            "Body_Armor",
            "Armor",
            shell(
                body,
                f"Knee{side}",
                lambda c, j, n, l=legs: j in l,
                [HS((0, 0, -0.02), (0, 0, -1)), HS((0, knee[1] + 0.2, 0), (0, -1, 0)), HS((0, knee[1] - 0.2, 0), (0, 1, 0))],
                0.034,
                0.05,
                0.014,
                s + "LowerLeg",
                2,
            ),
        )
        k.add(
            "Body_Accent",
            "Accent",
            shell(
                body,
                f"KneeLine{side}",
                lambda c, j, n, l=legs: j in l,
                [HS((0, 0, -0.08), (0, 0, -1)), HS((0, knee[1] + 0.025, 0), (0, -1, 0)), HS((0, knee[1] - 0.015, 0), (0, 1, 0))],
                0.096,
                0.01,
                0.003,
                s + "LowerLeg",
                1,
                decimate=1.0,
            ),
        )
        shin = side_joints(side, "LowerLeg")
        k.add(
            "Body_Armor",
            "Armor",
            shell(
                body,
                f"Shin{side}",
                lambda c, j, n, sh=shin: j in sh,
                [HS((0, 0, 0.0), (0, 0, -1)), HS((0, knee[1] - 0.24, 0), (0, -1, 0)), HS((0, -2.5, 0), (0, 1, 0))],
                0.028,
                0.04,
                0.012,
                s + "LowerLeg",
                2,
            ),
        )
        # Boot: a rigid foot shell (convex hull of the foot, so no toes show) and a
        # cuff that conforms to the ankle and lower calf and deforms with them.
        feet = side_joints(side, "LowerLeg", "Foot")
        ankle_y = body.joints[s + "Foot"][1]
        k.add("Body_Armor", "Boot", boot_shell(body, f"BootFoot{side}", s + "Foot", ankle_y + 0.08))
        k.add(
            "Body_Armor",
            "Boot",
            shell(
                body,
                f"BootCuff{side}",
                lambda c, j, n, f=feet: j in f,
                [HS((0, -2.56, 0), (0, -1, 0)), HS((0, ankle_y - 0.02, 0), (0, 1, 0))],
                0.026,
                0.04,
                0.01,
                decimate=0.5,
                relax=3,
            ),
        )
        foot = body.joints[s + "Foot"]
        toe = body.surface(body.sole + 0.06, (0, -1), (foot[0], 0))[0]
        heel = body.surface(body.sole + 0.06, (0, 1), (foot[0], 0))[0]
        length = heel[2] - toe[2] + 0.08
        k.add(
            "Body_Armor",
            "Rubber",
            hard(v2.rbox("sole", (foot[0], body.sole + 0.04, (toe[2] + heel[2]) / 2), (0.33, 0.08, length - 0.08), 0.025), s + "Foot"),
        )
        # Heel jet (Tailwind) at the back of the boot.
        k.add(
            "Body_Energy",
            "Energy",
            hard(kit.smooth(kit.cylinder("heeljet", (foot[0], body.sole + 0.16, heel[2] + 0.05), (foot[0], body.sole + 0.16, heel[2] + 0.09), 0.045, 0.045, 20)), s + "Foot"),
        )
        k.add(
            "Body_Armor",
            "Metal",
            hard(kit.smooth(kit.cylinder("heelring", (foot[0], body.sole + 0.16, heel[2] + 0.02), (foot[0], body.sole + 0.16, heel[2] + 0.07), 0.065, 0.06, 20)), s + "Foot"),
        )


def boot_shell(body, name, joint, top_y, offset=0.035):
    """Smooth closed boot around one foot: convex hull of the foot skin below
    top_y, subdivided, pushed out by `offset`, rigid on the Foot joint."""
    x0 = body.joints[joint][0]
    pts = [v.co.copy() for v in body.skin.data.vertices if D(v.co)[1] < top_y and abs(D(v.co)[0] - x0) < 0.3]
    bm = bmesh.new()
    for p in pts:
        bm.verts.new(p)
    res = bmesh.ops.convex_hull(bm, input=bm.verts[:])
    drop = {g for g in res["geom_interior"] + res["geom_unused"] if isinstance(g, bmesh.types.BMVert)}
    bmesh.ops.delete(bm, geom=list(drop), context="VERTS")
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(4), verts=bm.verts[:], edges=bm.edges[:])
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = _link(bpy.data.objects.new(name, mesh))
    sub = obj.modifiers.new("Sub", "SUBSURF")
    sub.levels = 2
    _apply_modifiers(obj)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * offset
    # Flatten the sole so the boot stands on the floor.
    floor = B((0, body.sole, 0)).z
    for v in bm.verts:
        v.co.z = max(v.co.z, floor + 0.01)
    bm.to_mesh(obj.data)
    bm.free()
    dec = obj.modifiers.new("Decimate", "DECIMATE")
    dec.ratio = 0.22
    _apply_modifiers(obj)
    for p in obj.data.polygons:
        p.use_smooth = True
    return _set_rigid(obj, joint)


def build_helmet(body, k):
    """The v2 helmet, scaled to the human head and placed on it."""
    # Head centre from the skin: widest point and front/back extents at eye height.
    neck = body.joints["Head"]
    head_top = body.top
    eye_y = neck[1] + (head_top - neck[1]) * 0.6
    front = body.surface(eye_y, (0, -1))[0]
    back = body.surface(eye_y, (0, 1))[0]
    right = body.surface(eye_y, (1, 0), (0, (front[2] + back[2]) / 2))[0]
    centre = (0.0, eye_y - 0.02, (front[2] + back[2]) / 2 + 0.02)
    # v2 dome radius 0.47 * 0.94 wide around zc = (0, 0.04, 0.03) of the 1.2 block head.
    s = (abs(right[0]) + 0.11) / (0.47 * 0.94)
    zc = Vector((0, 0.04, 0.03))
    m = Matrix.Translation(Vector(centre)) @ Matrix.Scale(s, 4) @ Matrix.Translation(-zc)
    p = "Head"

    def add(mesh, look, obj):
        k.add(mesh, look, hard(obj, p, m))

    add("Body_Armor", "Armor", v2.lathe("dome", [(-0.08, 0.47), (0.12, 0.47), (0.3, 0.41), (0.44, 0.28), (0.51, 0.12), (0.53, 0.0)], segs=40, sx=0.94, sz=1.12, thickness=0.05, center=zc))
    add("Body_Armor", "Armor", v2.lathe("neckguard", [(-0.5, 0.36), (-0.3, 0.45), (-0.08, 0.47)], 62, 298, 28, sx=0.94, sz=1.12, thickness=0.05, center=zc))
    add("Body_Visor", "Visor", v2.lathe("visor", [(-0.16, 0.5), (0.0, 0.515), (0.13, 0.495)], -64, 64, 24, sx=0.94, sz=1.1, thickness=0.025, center=zc))
    add("Body_Energy", "Energy", v2.lathe("visorline", [(-0.19, 0.505), (-0.17, 0.508)], -48, 48, 20, sx=0.94, sz=1.1, thickness=0.012, center=zc))
    add("Body_Armor", "Armor", v2.lathe("mask", [(-0.5, 0.26), (-0.38, 0.38), (-0.22, 0.46), (-0.17, 0.48)], -62, 62, 24, sx=0.94, sz=1.1, thickness=0.05, center=zc))
    for x in (-0.12, 0.12):
        add("Body_Armor", "Rubber", v2.rbox("grille", (x, -0.3, -0.5), (0.11, 0.09, 0.05), 0.012, (0, 0, -18 if x > 0 else 18)))
    # Crest 1.35x the v2 size around its root: at human head scale the v2 crest
    # vanished from the 64 px silhouette (spec 5.4 silhouette keys).
    crest = [(-0.18, 0.5), (0.0, 0.6), (0.4, 0.52), (0.8, 0.26), (0.77, 0.2), (0.35, 0.38), (-0.12, 0.45)]
    crest = [(-0.18 + (z + 0.18) * 1.35, 0.45 + (y - 0.45) * 1.35) for z, y in crest]
    add("Body_Accent", "Accent", v2.plate("crest", crest, "x", -0.035, 0.035, 0.012))
    fin = [(-0.1, 0.12), (0.2, 0.2), (0.6, 0.04), (0.57, -0.02), (0.15, 0.04), (-0.1, -0.02)]
    add("Body_Armor", "Armor", v2.plate("finR", fin, "x", 0.44, 0.49, 0.012))
    add("Body_Armor", "Armor", v2.plate("finL", fin, "x", -0.49, -0.44, 0.012))
    for side in (1, -1):
        add("Body_Armor", "Metal", kit.smooth(kit.cylinder("pod", (0.4 * side, -0.02, 0.02), (0.5 * side, -0.02, 0.02), 0.13, 0.11, 24)))
        add("Body_Energy", "Energy", kit.smooth(kit.ring("podring", (0.505 * side, -0.02, 0.02), (1, 0, 0), 0.075, 0.014, 24, 6)))
    return {"centre": centre, "scale": s}


def build_pack(body, k):
    """Tailwind thruster pack (v2 shapes at 0.72 scale) on the back plate, chest
    Slipstream core on the pec gap."""
    back = body.surface(1.02, (0, 1))[0]
    s = 0.72
    pivot = Vector((0, 0.15, 0.55))  # v2 pack centre (UpperTorso-local)
    anchor = Vector((0, 1.02, back[2] + 0.075 + 0.15 * s + 0.01))
    m = Matrix.Translation(anchor) @ Matrix.Scale(s, 4) @ Matrix.Translation(-pivot)
    p = "UpperTorso"

    def add(mesh, look, obj):
        k.add(mesh, look, hard(obj, p, m))

    add("Body_Armor", "Armor", v2.rbox("pack", (0, 0.15, 0.55), (0.92, 0.95, 0.3), 0.08))
    add("Body_Armor", "Armor", v2.rbox("packplate", (0, 0.28, 0.715), (0.58, 0.55, 0.04), 0.015))
    add("Body_Accent", "Accent", v2.rbox("packstripe", (0, 0.28, 0.74), (0.07, 0.55, 0.025), 0.008))
    for side in (1, -1):
        x = 0.3 * side
        add("Body_Armor", "Metal", kit.smooth(kit.cylinder("nozzle", (x, -0.18, 0.6), (x * 1.15, -0.58, 0.7), 0.12, 0.16, 24)))
        add("Body_Energy", "Energy", kit.smooth(kit.cylinder("flame", (x * 1.15, -0.56, 0.697), (x * 1.16, -0.592, 0.704), 0.115, 0.115, 24)))
        add("Body_Energy", "Energy", v2.rbox("slit", (0.15 * side, 0.28, 0.742), (0.03, 0.45, 0.02), 0.005))
        fin = [(0.45, 0.55), (0.9, 0.9), (0.86, 0.66), (0.52, 0.42)]
        lo, hi = (0.26, 0.31) if side > 0 else (-0.31, -0.26)
        add("Body_Armor", "Armor", v2.plate("packfin", fin, "x", lo, hi, 0.01))
        # Shoulder straps from the pack over the collar.
        add("Body_Armor", "Rubber", v2.rbox("strap", (0.3 * side, 0.62, 0.48), (0.14, 0.12, 0.22), 0.03))

    # Slipstream core between the pec plates.
    core_y = 1.12
    front = body.surface(core_y, (0, -1))[0]
    z = front[2] - 0.085
    k.add("Body_Armor", "Metal", hard(kit.smooth(kit.cylinder("corehousing", (0, core_y, z + 0.02), (0, core_y, z - 0.05), 0.08, 0.072, 24)), p))
    k.add("Body_Energy", "Energy", hard(kit.smooth(kit.cylinder("core", (0, core_y, z - 0.04), (0, core_y, z - 0.065), 0.05, 0.05, 24)), p))


def build_waist_kit(body, k):
    """Buckle, hip pouches, tassets (v2 shapes, placed on the belt)."""
    p = "LowerTorso"
    front = body.surface(-0.045, (0, -1))[0]
    k.add("Body_Accent", "Accent", hard(v2.rbox("buckle", (0, -0.045, front[2] - 0.07), (0.2, 0.12, 0.04), 0.014), p))
    k.add("Body_Energy", "Energy", hard(v2.rbox("buckleled", (0, -0.045, front[2] - 0.095), (0.09, 0.022, 0.01), 0.003), p))
    for side in (1, -1):
        pt, _ = body.surface(-0.1, (0.55 * side, 1))
        k.add("Body_Armor", "Armor", hard(v2.rbox("pouch", (pt[0], -0.12, pt[2] + 0.1), (0.22, 0.2, 0.14), 0.035), p))
        sd, _ = body.surface(-0.25, (side, 0))
        k.add(
            "Body_Armor",
            "Armor",
            hard(v2.rbox("tasset", (sd[0] + 0.06 * side, -0.24, -0.02), (0.045, 0.34, 0.42), 0.016, (0, 0, -8 * side)), p),
        )


def build_emitter(body, k):
    """Crosswind Gate emitter on the left forearm (v2 shapes at forearm scale,
    aligned with the forearm axis)."""
    el, wr = Vector(body.joints["LeftLowerArm"]), Vector(body.joints["LeftHand"])
    mid = (el + wr) / 2
    axis = (el - wr).normalized()
    tilt = math.atan2(-axis.x, axis.y)  # small outward lean of the forearm
    s = 0.6
    m = Matrix.Translation(mid) @ Matrix.Rotation(tilt, 4, "Z") @ Matrix.Scale(s, 4)
    p = "LeftLowerArm"

    def add(mesh, look, obj):
        k.add(mesh, look, hard(obj, p, m))

    add("Body_Armor", "Armor", v2.rbox("emitter", (-0.31, -0.05, 0.0), (0.14, 0.62, 0.26), 0.045))
    fin = [(-0.13, 0.26), (0.13, 0.26), (0.24, 0.46), (-0.04, 0.36)]
    add("Body_Armor", "Armor", v2.plate("emitterfin", fin, "x", -0.38, -0.35, 0.008))
    add("Body_Energy", "Energy", v2.rbox("emitterslot", (-0.385, -0.07, 0.0), (0.02, 0.46, 0.06), 0.005))
    add("Body_Accent", "Accent", v2.rbox("emittertip", (-0.31, -0.38, 0.0), (0.16, 0.05, 0.28), 0.012))


def build(no_bake=False, tex_dir=None, samples=16):
    hb._reset()
    body = Body()
    k = Kit()
    build_suit(body, k)
    build_armor(body, k)
    helmet = build_helmet(body, k)
    build_pack(body, k)
    build_waist_kit(body, k)
    build_emitter(body, k)
    materials(k, no_bake, tex_dir, samples)
    finals = join(body, k)
    body.skin.hide_render = True
    body.skin.hide_set(True)
    return body, finals, helmet


# --------------------------------------------------------------------------
# Materials and baking
# --------------------------------------------------------------------------


def define_looks():
    pbr.define_look("Suit", COL["Suit"], roughness=0.82, grime=0.25, grain=0.5, pattern="weave", pattern_scale=46, pattern_strength=0.18)
    pbr.define_look("Panel", COL["Panel"], roughness=0.78, grime=0.3, grain=0.6, pattern="knurl", pattern_scale=70, pattern_strength=0.12)
    pbr.define_look("Ribbed", COL["Panel"], roughness=0.78, grime=0.3, grain=0.5, pattern="ribs", pattern_scale=34, pattern_strength=0.35)
    pbr.define_look("GloveBack", COL["GloveBack"], roughness=0.72, grime=0.35, grain=0.5, pattern="weave", pattern_scale=60, pattern_strength=0.15)
    pbr.define_look("GlovePalm", COL["GlovePalm"], roughness=0.85, grime=0.4, grain=0.7, pattern="knurl", pattern_scale=90, pattern_strength=0.12)
    pbr.define_look("Armor", COL["Armor"], metallic=0.15, roughness=0.42, wear=0.3, bare=(0.16, 0.17, 0.19), grime=0.4, bevel=0.012)
    pbr.define_look("Boot", COL["Boot"], roughness=0.6, wear=0.15, bare=(0.12, 0.12, 0.13), grime=0.55, bevel=0.01)
    pbr.define_look("Rubber", COL["Rubber"], roughness=0.88, grime=0.4, grain=0.6)
    pbr.define_look("Metal", COL["Metal"], metallic=0.9, roughness=0.32, grime=0.45, pattern="brushed", pattern_scale=30, pattern_strength=0.2)
    # Accent: baked light neutral so SurfaceAppearance.Color can tint it (gold for Kestrel,
    # tier colours on training frames); the review renders apply the gold tint.
    pbr.define_look("Accent", (0.78, 0.78, 0.78), metallic=0.1, roughness=0.38, wear=0.35, bare=(0.62, 0.62, 0.62), grime=0.3, bevel=0.008)


ACCENT_TINT = COL["Gold"]
SETS = {"Body_Suit": ("KestrelBody_Suit", 1024), "Body_Armor": ("KestrelBody_Armor", 1024), "Body_Accent": ("KestrelBody_Accent", 512)}


def _seam_mask(g, coord, seams_of_kind):
    """Sum of seam bands (0..1) for a list of seams in the node graph `g`."""
    total = None
    for c, n, w, conds, _kind in seams_of_kind:
        nb = B(n).normalized()
        d = g.node("ShaderNodeVectorMath", operation="DOT_PRODUCT")
        sub = g.node("ShaderNodeVectorMath", operation="SUBTRACT")
        g.links.new(coord, sub.inputs[0])
        sub.inputs[1].default_value = B(c)
        g.links.new(sub.outputs["Vector"], d.inputs[0])
        d.inputs[1].default_value = nb
        dist = g.math("ABSOLUTE", d.outputs["Value"])
        band = g.math("SUBTRACT", 1.0, g.math("DIVIDE", dist, w), clamp=True)
        for cc, cn in conds:
            sub2 = g.node("ShaderNodeVectorMath", operation="SUBTRACT")
            g.links.new(coord, sub2.inputs[0])
            sub2.inputs[1].default_value = B(cc)
            d2 = g.node("ShaderNodeVectorMath", operation="DOT_PRODUCT")
            g.links.new(sub2.outputs["Vector"], d2.inputs[0])
            d2.inputs[1].default_value = B(cn).normalized()
            band = g.math("MULTIPLY", band, g.math("GREATER_THAN", d2.outputs["Value"], 0.0))
        total = band if total is None else g.math("MAXIMUM", total, band)
    return total


def _suit_extras(mat):
    """Add seams (groove + darker line), the front zip and the piping colour to a
    suit source material made by driftline_pbr.procedural_material."""
    g = pbr._G(mat)
    nt = mat.node_tree
    coord = next(n for n in nt.nodes if n.bl_idname == "ShaderNodeTexCoord").outputs["Object"]
    bump = next(n for n in nt.nodes if n.bl_idname == "ShaderNodeBump")
    height_in = bump.inputs["Height"].links[0].from_socket
    seams = _seam_mask(g, coord, [s for s in SEAMS if s[4] in ("seam", "zip")])
    piping = _seam_mask(g, coord, [s for s in SEAMS if s[4] == "piping"])
    zip_ = _seam_mask(g, coord, [s for s in SEAMS if s[4] == "zip"])
    # Groove at seams, raised round piping, zip teeth as a fine ladder.
    teeth = g.node("ShaderNodeTexWave", wave_type="BANDS", bands_direction="Z", Scale=180.0)
    g.links.new(coord, teeth.inputs["Vector"])
    h = g.math("SUBTRACT", height_in, g.math("MULTIPLY", seams, 0.5))
    h = g.math("ADD", h, g.math("MULTIPLY", piping, 0.45))
    h = g.math("ADD", h, g.math("MULTIPLY", g.math("MULTIPLY", zip_, teeth.outputs["Fac"]), 0.4))
    g.links.new(h, bump.inputs["Height"])
    bump.inputs["Strength"].default_value = 0.6
    ch = pbr._channel_sockets[mat.name]
    col = g.mix_color(g.math("MULTIPLY", seams, 0.6), ch["Color"], tuple(c * 0.45 for c in COL["Suit"]))
    col = g.mix_color(piping, col, COL["Piping"])
    col = g.mix_color(g.math("MULTIPLY", zip_, 0.8), col, COL["Panel"])
    ch["Color"] = col
    ch["Roughness"] = g.mix_float(piping, ch["Roughness"], 0.6)
    bsdf = next(n for n in nt.nodes if n.bl_idname == "ShaderNodeBsdfPrincipled")
    nt.links.new(col, bsdf.inputs["Base Color"])


def _ribs(mat):
    """Horizontal ribs for the rubberised side panels."""
    g = pbr._G(mat)
    nt = mat.node_tree
    coord = next(n for n in nt.nodes if n.bl_idname == "ShaderNodeTexCoord").outputs["Object"]
    bump = next(n for n in nt.nodes if n.bl_idname == "ShaderNodeBump")
    height_in = bump.inputs["Height"].links[0].from_socket
    w = g.node("ShaderNodeTexWave", wave_type="BANDS", bands_direction="Z", Scale=34.0, wave_profile="SIN")
    g.links.new(coord, w.inputs["Vector"])
    g.links.new(g.math("ADD", height_in, g.math("MULTIPLY", w.outputs["Fac"], 0.7)), bump.inputs["Height"])
    bump.inputs["Strength"].default_value = 0.7


def source_material(look):
    real = "Panel" if look == "Ribbed" else look
    mat = pbr.procedural_material(real)
    if look == "Suit":
        _suit_extras(mat)
    elif look == "Ribbed":
        _ribs(mat)
    return mat


def flat_material(name, rgb, metal=0.0, rough=0.5, emission=0.0, glass=False):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*rgb, 1)
    bsdf.inputs["Metallic"].default_value = metal
    bsdf.inputs["Roughness"].default_value = rough
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*rgb, 1)
        bsdf.inputs["Emission Strength"].default_value = emission
    if glass:
        bsdf.inputs["Coat Weight"].default_value = 1.0
        bsdf.inputs["Coat Roughness"].default_value = 0.03
    return mat


FLAT = {
    "Suit": (COL["Suit"], 0, 0.82), "Panel": (COL["Panel"], 0, 0.78), "Ribbed": (COL["Panel"], 0, 0.78),
    "GloveBack": (COL["GloveBack"], 0, 0.72), "GlovePalm": (COL["GlovePalm"], 0, 0.85), "Armor": (COL["Armor"], 0.15, 0.42),
    "Boot": (COL["Boot"], 0, 0.6), "Rubber": (COL["Rubber"], 0, 0.88), "Metal": (COL["Metal"], 0.9, 0.32), "Accent": (COL["Gold"], 0.1, 0.38),
}


def _single_uv(obj, name="Atlas"):
    for uv in list(obj.data.uv_layers):
        obj.data.uv_layers.remove(uv)
    obj.data.uv_layers.new(name=name)


def materials(k, no_bake, tex_dir, samples):
    define_looks()
    energy = flat_material("Body_Energy", COL["Cyan"], 0, 0.3, emission=12.0)
    visor = flat_material("Body_Visor", COL["Visor"], 0.2, 0.16, glass=False)
    for obj, _ in [(o, None) for o in k.pieces.get("Body_Energy", [])]:
        obj.data.materials.clear()
        obj.data.materials.append(energy)
    for obj in k.pieces.get("Body_Visor", []):
        obj.data.materials.clear()
        obj.data.materials.append(visor)
    cache = {}
    for mesh, (set_name, size) in SETS.items():
        objs = k.pieces.get(mesh, [])
        for o in objs:
            _single_uv(o)
        pbr.atlas_uv(objs, margin=0.003)
        if no_bake:
            for o in objs:
                look = o["look"]
                if look not in cache:
                    rgb, metal, rough = FLAT[look]
                    cache[look] = flat_material("flat_" + look, rgb, metal, rough)
                o.data.materials.clear()
                o.data.materials.append(cache[look])
            continue
        bake_objects(set_name, objs, tex_dir, size, samples)


def bake_objects(set_name, objects, out_dir, size, samples):
    """driftline_pbr.bake_set with per-look source materials built here (suit
    seams, ribs); same maps, same final material layout."""
    pbr._setup_cycles(samples)
    images = {ch: pbr._image(f"{set_name}_{ch}", size, ch != "Color") for ch in ("Color", "Normal", "Roughness", "Metalness")}
    src = {}
    for obj in objects:
        look = obj["look"]
        if look not in src:
            src[look] = source_material(look)
        obj.data.materials.clear()
        obj.data.materials.append(src[look])
    targets = {}
    for mat in src.values():
        node = mat.node_tree.nodes.new("ShaderNodeTexImage")
        node.name = "BAKE_TARGET"
        targets[mat.name] = node
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    for channel, img in images.items():
        for mat in src.values():
            nt = mat.node_tree
            targets[mat.name].image = img
            nt.nodes.active = targets[mat.name]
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
        img.filepath_raw = os.path.abspath(os.path.join(out_dir, img.name + ".png"))
        img.file_format = "PNG"
        img.save()
        print("  baked", img.filepath_raw, flush=True)
    final = bpy.data.materials.new(set_name)
    final.use_nodes = True
    nt = final.node_tree
    bsdf = nt.nodes.get("Principled BSDF")

    def tex(channel, non_color):
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = bpy.data.images.load(os.path.abspath(os.path.join(out_dir, f"{set_name}_{channel}.png")))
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
    for mat in src.values():
        bpy.data.materials.remove(mat)
    for img in images.values():
        bpy.data.images.remove(img)


def join(body, k):
    """One object per Body_* mesh, parented to the R15 rig with an Armature modifier."""
    finals = []
    for name in MESHES:
        objs = k.pieces.get(name, [])
        if not objs:
            raise RuntimeError(f"no pieces for {name}")
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        if len(objs) > 1:
            bpy.ops.object.join()
        obj = bpy.context.view_layer.objects.active
        obj.name = obj.data.name = name
        # Keep only joints that carry weight; drop empty groups.
        used = {g.group for v in obj.data.vertices for g in v.groups if g.weight > 0}
        for g in list(obj.vertex_groups):
            if g.index not in used:
                obj.vertex_groups.remove(g)
        obj.parent = body.rig
        obj.modifiers.clear()
        obj.modifiers.new("Armature", "ARMATURE").object = body.rig
        for p in obj.data.polygons:
            p.use_smooth = True
        finals.append(obj)
    return finals


# --------------------------------------------------------------------------
# Report, export, renders
# --------------------------------------------------------------------------


def report_lines(body, finals, helmet):
    parts = hm.read_reference_rig(hb.REFERENCE_RIG)
    ref = hm.r15_joints(parts)
    lines = ["Kestrel body v3 (tools/blender/build_kestrel_body.py)", f"macros: {MACROS}", ""]
    lines.append("joint              FBX joint = standard body    this body's fitted joint, distance   vs ReferenceRig block joint")
    worst_nat = 0.0
    for j in hm.R15_PARENT:
        p = body.joints[j]
        e_nat = hm.length(hm.sub(p, body.fitted[j]))
        worst_nat = max(worst_nat, e_nat)
        e_ref = hm.length(hm.sub(p, ref[j]))
        lines.append(f"{j:<18} {hb._fmt(p):<28} {e_nat:>8.3f}                     {e_ref:.3f}")
    lines.append(f"max distance fitted joint -> standard joint: {worst_nat:.3f} studs (leaner macros than the H1 defaults)")
    verts = [D(o.matrix_world @ v.co) for o in finals for v in o.data.vertices]
    xs = [p[0] for p in verts if p[1] > 1.0]
    lines.append(
        f"height {max(p[1] for p in verts) - min(p[1] for p in verts):.2f} studs (sole {min(p[1] for p in verts):+.2f}, top {max(p[1] for p in verts):+.2f}); "
        f"shoulder width incl. pads {max(xs) - min(xs):.2f} studs (spec 5.4: <= 1.9)"
    )
    lines.append(f"helmet: centre {hb._fmt(helmet['centre'])}, scale vs v2 {helmet['scale']:.3f}")
    total = 0
    for o in finals:
        w = hb.weight_report(o)
        tris = hb.triangle_count(o)
        total += tris
        joints = sorted(g.name for g in o.vertex_groups)
        lines.append(
            f"{o.name:<12} {tris:>6} tris{'  OVER 20k' if tris > 20000 else ''}, max influences {w['max_influences']}, "
            f"worst weight sum error {w['worst_sum_error']:.1e}, unweighted {w['unweighted']}, joints {len(joints)}"
        )
    lines.append(f"total {total} tris")
    return lines


def _roblox_axes(rig, meshes):
    """Scoped change of the data for the Roblox importer, undone by the returned
    function (the review renders and the stride pose still use design axes):

    1. Facing. The design faces Blender +Y; Roblox's importer shows an FBX made
       from that facing backwards (Studio test of PR 157/160: visor behind the
       spine axis), so the whole body is turned 180 degrees about the vertical axis.
    2. Bone frames. Every bone points along -Z with roll 0, so its rest frame is
       Rx(-90 degrees) of the armature's axes instead of following the limb direction.
       The importer takes bone frames as they are in Blender axes (Z up) without the Y-up
       conversion the meshes get (Studio: a +Y bone came out as look (0,1,0)/up (0,0,1) in
       RootPart space, a +90 degree turn about X), so -90 about X in Blender comes out as the
       identity in Roblox. R15 animations rotate about the part's own
       axes; with limb-aligned bone frames the bend directions did not match
       (knees backward, elbows forward in Studio).
    Bone head positions (the R15 joints) stay where they are, apart from the turn.
    """
    assert rig.matrix_world == Matrix.Identity(4), "rig object transform must be identity"
    turn = Matrix.Rotation(math.pi, 4, "Z")
    saved_meshes = []
    for obj in meshes:
        saved_meshes.append((obj, [v.co.copy() for v in obj.data.vertices]))
        obj.data.transform(turn)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    saved_bones = {}
    for eb in rig.data.edit_bones:
        saved_bones[eb.name] = (eb.head.copy(), eb.tail.copy(), eb.roll, eb.use_connect)
    for eb in rig.data.edit_bones:
        eb.use_connect = False
    for eb in rig.data.edit_bones:
        head = turn @ saved_bones[eb.name][0]
        eb.head = head
        eb.tail = head + Vector((0.0, 0.0, -0.05))
        eb.roll = 0.0
    bpy.ops.object.mode_set(mode="OBJECT")
    # Self-check: every bone frame is Rx(-90), the visor is on the -Y
    # (Blender front) side of the spine, and the head joint sits above the root.
    for bone in rig.data.bones:
        rot = bone.matrix_local.to_3x3()
        want = Matrix.Rotation(-math.pi / 2, 3, "X")
        assert all(
            abs(rot[i][j] - want[i][j]) < 1e-4 for i in range(3) for j in range(3)
        ), f"bone {bone.name} frame is not Rx(-90)"
    visor = next((o for o in meshes if o.name == "Body_Visor"), None)
    if visor is not None:
        ys = [v.co.y for v in visor.data.vertices]
        assert sum(ys) / len(ys) < -0.2, "visor must end up on the -Y (Blender front) side"

    def undo():
        for obj, coords in saved_meshes:
            for v, co in zip(obj.data.vertices, coords):
                v.co = co
            obj.data.update()
        bpy.context.view_layer.objects.active = rig
        bpy.ops.object.mode_set(mode="EDIT")
        for eb in rig.data.edit_bones:
            eb.use_connect = False
        for eb in rig.data.edit_bones:
            head, tail, roll, _ = saved_bones[eb.name]
            eb.head, eb.tail, eb.roll = head, tail, roll
        for eb in rig.data.edit_bones:
            eb.use_connect = saved_bones[eb.name][3]
        bpy.ops.object.mode_set(mode="OBJECT")

    return undo


def export(body, finals, path):
    undo = _roblox_axes(body.rig, finals)
    try:
        return hb.export_skinned_fbx(path, finals, body.rig)
    finally:
        undo()


def _tinted_accent(finals):
    """Review renders: multiply the accent's neutral bake by the gold tint, like
    SurfaceAppearance.Color does in game."""
    acc = next(o for o in finals if o.name == "Body_Accent")
    mat = acc.data.materials[0]
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    link = bsdf.inputs["Base Color"].links[0] if bsdf.inputs["Base Color"].links else None
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs[0].default_value = 1.0
    mix.inputs[7].default_value = (*ACCENT_TINT, 1)
    if link:
        nt.links.new(link.from_socket, mix.inputs[6])
    else:
        mix.inputs[6].default_value = bsdf.inputs["Base Color"].default_value
    nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])


def _studio(floor_y):
    bpy.ops.mesh.primitive_plane_add(size=30, location=B((0, floor_y - 0.002, 0)))
    floor = bpy.context.object
    floor.data.materials.append(hb._clay("Floor", (0.13, 0.135, 0.145), 0.75))
    scene = hb.setup_render(900, 1200, 64)
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.11, 0.115, 0.125, 1)
    scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0.6
    c = B((0, -0.3, 0))
    hb._light("Key", B((-5, 4.5, -6)), c, 900, 5)
    hb._light("Fill", B((6, 1.5, -4)), c, 260, 5)
    hb._light("Rim", B((2, 5, 7)), c, 900, 3)
    hb._light("Rim2", B((-4, 3, 6)), c, 400, 3)
    return floor


def pose(body, angles):
    """angles {joint: (x, y, z) degrees} about the joint's local axes (design-aligned)."""
    hb._activate(body.rig, "POSE")
    for pb in body.rig.pose.bones:
        pb.rotation_mode = "XYZ"
        pb.rotation_euler = (0, 0, 0)
    for j, (x, y, z) in angles.items():
        body.rig.pose.bones[j].rotation_euler = (math.radians(x), math.radians(y), math.radians(z))
    bpy.ops.object.mode_set(mode="OBJECT")


STRIDE = {
    "RightUpperLeg": (32, 0, 0), "RightLowerLeg": (-38, 0, 0), "RightFoot": (10, 0, 0),
    "LeftUpperLeg": (-24, 0, 0), "LeftLowerLeg": (-22, 0, 0),
    "RightUpperArm": (-28, 0, 8), "RightLowerArm": (40, 0, 0),
    "LeftUpperArm": (30, 0, -8), "LeftLowerArm": (45, 0, 0),
    "UpperTorso": (0, 12, 0), "LowerTorso": (6, 0, 0), "Head": (-4, -8, 0),
}


def render_reviews(body, finals, out, v2_fbx=None):
    os.makedirs(out, exist_ok=True)
    _tinted_accent(finals)
    _studio(body.sole)
    c = (0, -0.35, 0)
    shots = {
        "front": (0, 0.2, -16),
        "3q": (9.5, 1.2, -13),
        "side": (16, 0.2, 0),
        "back": (-6, 0.6, 15),
    }
    for name, eye in shots.items():
        hb.render_shot(os.path.join(out, f"kestrel_body_{name}.png"), B(eye), B(c), ortho_scale=7.0 if name != "3q" else None, lens=85)
    # Close-ups: helmet and torso 3/4, left forearm emitter.
    bpy.context.scene.render.resolution_x, bpy.context.scene.render.resolution_y = 1000, 1000
    hb.render_shot(os.path.join(out, "kestrel_body_head.png"), B((2.6, 2.6, -4.2)), B((0, 1.7, -0.05)), lens=85)
    hb.render_shot(os.path.join(out, "kestrel_body_back_detail.png"), B((-3.2, 2.0, 4.4)), B((0, 1.0, 0.3)), lens=85)
    hb.render_shot(os.path.join(out, "kestrel_body_emitter.png"), B((-3.6, 0.9, -2.6)), B((-0.75, 0.2, -0.05)), lens=85)
    # Deformation check: a running stride on the R15 joints.
    bpy.context.scene.render.resolution_x, bpy.context.scene.render.resolution_y = 900, 1200
    pose(body, STRIDE)
    hb.render_shot(os.path.join(out, "kestrel_body_pose_stride.png"), B((10, 1.0, -12)), B(c), lens=85)
    hb.render_shot(os.path.join(out, "kestrel_body_pose_stride_side.png"), B((16, 0.2, 0)), B(c), ortho_scale=7.0)
    pose(body, {})
    silhouettes(body, finals, out, v2_fbx)


def silhouettes(body, finals, out, v2_fbx):
    """64 px tall silhouette strip: v3 front / side / 3-4 next to the v2 rigid set
    (spec 11 criterion 9). Black on light grey, rendered at 64 px height."""
    scene = bpy.context.scene
    black = hb._clay("Sil", (0, 0, 0), 1.0)
    for o in list(scene.objects):
        if o.type == "MESH" and o not in finals:
            o.hide_render = True
    saved = {o: list(o.data.materials) for o in finals}
    for o in finals:
        o.data.materials.clear()
        o.data.materials.append(black)
    v2_objs = []
    if v2_fbx and os.path.isfile(v2_fbx):
        before = set(bpy.data.objects)
        bpy.ops.import_scene.fbx(filepath=v2_fbx, axis_forward="-Z", axis_up="Y")
        v2_objs = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
        for o in v2_objs:
            o.data.materials.clear()
            o.data.materials.append(black)
            o.location.x += 4.0  # v2 stands to the right
            o.hide_render = True
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (1, 1, 1, 1)
    scene.world.node_tree.nodes["Background"].inputs[1].default_value = 1.0
    for light in [o for o in scene.objects if o.type == "LIGHT"]:
        light.hide_render = True
    scene.cycles.samples = 16
    scene.view_settings.view_transform = "Standard"
    frames = []
    for name, eye in (("front", (0, -0.3, -16)), ("side", (16, -0.3, 0)), ("3q", (11, -0.3, -11))):
        for which, objs, dx in (("v3", finals, 0.0), ("v2", v2_objs, 4.0)):
            if not objs:
                continue
            for o in finals + v2_objs:
                o.hide_render = o not in objs
            scene.render.resolution_x, scene.render.resolution_y = 48, 64
            path = os.path.join(out, f"_sil_{which}_{name}.png")
            hb.render_shot(path, B((eye[0] + dx, eye[1], eye[2])), B((dx, -0.35, 0)), ortho_scale=6.6)
            frames.append((which, name, path))
    _strip(frames, os.path.join(out, "kestrel_body_silhouette_64px.png"))
    for _, _, p in frames:
        os.remove(p)
    for o, mats in saved.items():
        o.data.materials.clear()
        for m in mats:
            o.data.materials.append(m)


def _strip(frames, path):
    """Paste the 48x64 silhouettes into one strip (v3 row, v2 row), 4x nearest-neighbour
    upscaled copy next to the 1:1 strip so the 64 px read can be judged by eye."""
    imgs = {}
    for which, name, p in frames:
        im = bpy.data.images.load(p)
        imgs[(which, name)] = (list(im.pixels), im.size[0], im.size[1])
        bpy.data.images.remove(im)
    rows = sorted({w for w, _ in imgs}, key=lambda w: 0 if w == "v3" else 1)
    cols = ["front", "side", "3q"]
    cw, chh, gap = 48, 64, 4
    W1, H1 = len(cols) * (cw + gap), len(rows) * (chh + gap)
    scale = 4
    W, H = W1 + W1 * scale + gap * 4, H1 * scale
    px = [0.85] * (W * H * 4)
    for r, which in enumerate(rows):
        for ci, name in enumerate(cols):
            if (which, name) not in imgs:
                continue
            src, w, hgt = imgs[(which, name)]
            for y in range(hgt):
                for x in range(w):
                    i = (y * w + x) * 4
                    val = src[i : i + 4]
                    # 1:1 copy (top-left block); Blender pixels start bottom-left.
                    ox, oy = ci * (cw + gap) + x, (H - H1) + (len(rows) - 1 - r) * (chh + gap) + y
                    j = (oy * W + ox) * 4
                    px[j : j + 4] = val
                    for sy in range(scale):
                        for sx in range(scale):
                            ox2 = W1 + gap * 4 + (ci * (cw + gap) + x) * scale + sx
                            oy2 = ((len(rows) - 1 - r) * (chh + gap) + y) * scale + sy
                            j2 = (oy2 * W + ox2) * 4
                            px[j2 : j2 + 4] = val
    out = bpy.data.images.new("strip", W, H)
    out.pixels = px
    out.filepath_raw = path
    out.file_format = "PNG"
    out.save()


def main():
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    ap = argparse.ArgumentParser(description="Kestrel third-person body v3 (spec 10 C1)")
    ap.add_argument("--out", default=os.path.join(REPO, "assets", "models"))
    ap.add_argument("--renders", default=os.path.join(REPO, "assets", "renders", "characters"))
    ap.add_argument("--no-bake", action="store_true", help="skip PBR baking (flat looks, fast)")
    ap.add_argument("--no-render", action="store_true")
    ap.add_argument("--samples", type=int, default=16, help="bake samples")
    args = ap.parse_args(argv)
    tex_dir = os.path.join(args.out, "textures")
    os.makedirs(tex_dir, exist_ok=True)
    body, finals, helmet = build(args.no_bake, tex_dir, args.samples)
    lines = report_lines(body, finals, helmet)
    fbx = os.path.join(args.out, "KestrelBody.fbx")
    lines.append("")
    lines.append(export(body, finals, fbx))
    problems = hb.check_fbx_roundtrip(fbx, hm.R15_PARENT)
    lines.append("FBX round trip: " + ("OK" if not problems else "; ".join(problems)))
    text = "\n".join(lines) + "\n"
    with open(os.path.join(args.out, "KestrelBody_report.txt"), "w", encoding="utf-8") as f:
        f.write(text)
    print(text, flush=True)
    if not args.no_render:
        render_reviews(body, finals, args.renders, os.path.join(args.out, "KestrelCharacter.fbx"))


if __name__ == "__main__":
    main()
