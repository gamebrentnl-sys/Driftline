"""
build_kestrel_character.py - builds Kestrel's third-person armor set: rigid
hard-surface pieces that are welded onto a standard R15 character at runtime
(src/server/Characters/HeroArmor.luau). The player's own R15 body stays the
rig, so hitboxes, collisions and all existing animations keep working.

Run (Blender 4.2+ or the `bpy` Python package):
    blender --background --python tools/blender/build_kestrel_character.py -- --out assets/models
    python tools/blender/build_kestrel_character.py --out assets/models --render

Outputs:
    KestrelCharacter.fbx            import in Studio (docs/ASSET_IMPORT.md)
    KestrelCharacter.blend          source scene (armor + reference mannequin)
    KestrelCharacter_*.png          review renders (with --render)

Conventions
    Design coordinates: studs, X right, Y up, -Z forward, origin = centre of
    the HumanoidRootPart of a reference R15 rig at scale 1 (REF below; the same
    numbers live in src/shared/Characters/ReferenceRig.luau).
    Mesh names: <R15PartName>_<Look>, e.g. UpperTorso_Armor, LeftLowerArm_Energy.
    The game welds each mesh to that body part and scales it per axis to the
    player's actual part size. Looks come from HeroVisuals.Kestrel.looks.
    Marker_Root/Front/Top give position, direction and scale, like the
    viewmodels, so importer settings don't matter.
"""

import argparse
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402, I001
import bmesh  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import driftline_kit as kit  # noqa: E402

# Reference R15 (block) rig: part -> (centre, size). Keep in sync with
# src/shared/Characters/ReferenceRig.luau.
REF = {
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

# Kestrel palette (HeroVisuals.Kestrel). Linear-ish values for Cycles previews.
def _srgb(hex_value):
    hex_value = hex_value.lstrip("#")
    out = []
    for i in (0, 2, 4):
        c = int(hex_value[i : i + 2], 16) / 255
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return tuple(out)


LOOKS = {
    # look: (hex, metallic, roughness, emission strength)
    "Suit": ("#1B2A4A", 0.0, 0.85, 0),
    "Armor": ("#2E3238", 0.15, 0.42, 0),
    "Accent": ("#F0B03C", 0.1, 0.38, 0),
    "Energy": ("#3FD8FF", 0.0, 0.3, 14),
    "Trim": ("#D9DEE5", 0.05, 0.45, 0),
    "Rubber": ("#15171B", 0.0, 0.9, 0),
    "Metal": ("#5A616B", 0.9, 0.32, 0),
    "Visor": ("#0B1220", 0.2, 0.08, 0),
    "Glove": ("#2B2F36", 0.0, 0.75, 0),
}

# --------------------------------------------------------------------------
# Geometry helpers (part-local design coordinates)
# --------------------------------------------------------------------------


def _orient_outward(bm, center_fn):
    for face in bm.faces:
        c = face.calc_center_median()
        if face.normal.dot(c - center_fn(c)) < 0:
            face.normal_flip()


def lathe(name, profile, a0=0, a1=360, segs=32, sx=1.0, sz=1.0, thickness=0.05, center=(0, 0, 0)):
    """Shell of revolution around the local Y axis. profile: [(y, r), ...]
    bottom to top. Angles in degrees: 0 = front (-Z), 90 = right (+X).
    Partial arcs give open shells (plates); thickness is solidified inward."""
    full = (a1 - a0) >= 359.9
    n = segs if full else segs + 1
    bm = bmesh.new()
    rows = []
    for y, r in profile:
        row = []
        for i in range(n):
            a = math.radians(a0 + (a1 - a0) * i / segs)
            row.append(bm.verts.new((math.sin(a) * r * sx, y, -math.cos(a) * r * sz)))
        rows.append(row)
    for j in range(len(rows) - 1):
        for i in range(segs):
            i2 = (i + 1) % n
            quad = (rows[j][i], rows[j][i2], rows[j + 1][i2], rows[j + 1][i])
            if len({tuple(v.co) for v in quad}) == 4:
                bm.faces.new(quad)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.verts.ensure_lookup_table()
    _orient_outward(bm, lambda c: Vector((0, c.y, 0)))
    bmesh.ops.translate(bm, vec=Vector(center), verts=bm.verts)
    obj = kit._from_bmesh(name, bm)
    if thickness:
        mod = obj.modifiers.new("Solidify", "SOLIDIFY")
        mod.thickness = thickness
        mod.offset = -1
        mod.use_even_offset = True
    kit.smooth(obj)
    return obj


def plate(name, outline, axis, lo, hi, bevel=0.025):
    obj = kit.prism(name, outline, axis, lo, hi)
    return kit.bevel(obj, bevel, 2, 30)


def rbox(name, center, size, bevel=0.03, rotation=(0, 0, 0)):
    return kit.bevel(kit.box(name, Vector(center), size, rotation), bevel, 2, 30)


def put(part, look, obj):
    """Place obj (built in part-local coords) on the reference part and queue it."""
    obj.location = Vector(REF[part][0])
    kit.add(f"{part}_{look}", obj)
    return obj


def mirror_groups():
    """Duplicate every queued Right* group into its Left* counterpart."""
    for group in [g for g in list(kit._groups) if g.startswith("Right")]:
        target = "Left" + group[len("Right") :]
        for obj in kit._groups[group]:
            copy = obj.copy()
            copy.data = obj.data.copy()
            bpy.context.scene.collection.objects.link(copy)
            copy.data.transform(Matrix.Scale(-1, 4, (1, 0, 0)))
            bm = bmesh.new()
            bm.from_mesh(copy.data)
            bmesh.ops.reverse_faces(bm, faces=bm.faces)
            bm.to_mesh(copy.data)
            bm.free()
            copy.location.x = -obj.location.x
            kit.add(target, copy)


# --------------------------------------------------------------------------
# Body: anatomical suit segments that replace the R15 block parts visually.
# Each R15 part is a rigid segment, so every segment is a closed solid with
# rounded ends that overlap the neighbouring segment at the joint.
# --------------------------------------------------------------------------


def capsule(name, profile, sx=1.0, sz=1.0, segs=24, center=(0, 0, 0)):
    """Closed solid of revolution: profile [(y, r)] bottom to top, ends at r=0."""
    pts = [(profile[0][0] - 0.0001, 0.0)] + list(profile) + [(profile[-1][0] + 0.0001, 0.0)]
    return lathe(name, pts, segs=segs, sx=sx, sz=sz, thickness=0, center=center)


def build_body():
    # Head and neck under the helmet (tight balaclava).
    put("Head", "Suit", capsule("neck", [(-0.66, 0.17), (-0.4, 0.2), (-0.2, 0.3), (0.0, 0.36), (0.25, 0.36), (0.42, 0.25)],
                                sx=0.95, sz=1.05))
    # Upper torso: chest, ribcage, shoulders; narrower than the 2-stud block.
    put("UpperTorso", "Suit", capsule("chest", [(-0.84, 0.5), (-0.5, 0.6), (-0.1, 0.72), (0.3, 0.84), (0.55, 0.9),
                                                (0.7, 0.8), (0.82, 0.5), (0.86, 0.2)], sx=1.0, sz=0.5, segs=32))
    put("LowerTorso", "Suit", capsule("pelvis", [(-0.34, 0.55), (-0.2, 0.64), (0.1, 0.62), (0.26, 0.54)],
                                      sx=1.0, sz=0.6, segs=32))
    # Right side (mirrored to the left later).
    put("RightUpperArm", "Suit", capsule("deltoid", [(0.05, 0.2), (0.25, 0.33), (0.45, 0.33), (0.62, 0.18)],
                                         center=(-0.12, 0, 0)))
    put("RightUpperArm", "Suit", capsule("upperarm", [(-0.66, 0.22), (-0.4, 0.25), (0.1, 0.28), (0.5, 0.3)]))
    put("RightLowerArm", "Suit", capsule("forearm", [(-0.6, 0.17), (-0.3, 0.2), (0.15, 0.24), (0.45, 0.24), (0.6, 0.2)]))
    put("RightUpperLeg", "Suit", capsule("thigh", [(-0.68, 0.28), (-0.3, 0.31), (0.2, 0.36), (0.5, 0.38), (0.68, 0.32)],
                                         sz=0.95))
    put("RightLowerLeg", "Suit", capsule("calf", [(-0.68, 0.19), (-0.3, 0.22), (0.1, 0.28), (0.4, 0.28), (0.64, 0.25)],
                                         sz=0.95))


# --------------------------------------------------------------------------
# Armor and equipment
# --------------------------------------------------------------------------


def helmet():
    p = "Head"
    zc = (0, 0.04, 0.03)
    put(p, "Armor", lathe("dome", [(-0.08, 0.47), (0.12, 0.47), (0.3, 0.41), (0.44, 0.28), (0.51, 0.12), (0.53, 0.0)],
                          segs=40, sx=0.94, sz=1.12, thickness=0.05, center=zc))
    put(p, "Armor", lathe("neckguard", [(-0.5, 0.36), (-0.3, 0.45), (-0.08, 0.47)], 62, 298, 28,
                          sx=0.94, sz=1.12, thickness=0.05, center=zc))
    put(p, "Visor", lathe("visor", [(-0.16, 0.5), (0.0, 0.515), (0.13, 0.495)], -64, 64, 24,
                          sx=0.94, sz=1.1, thickness=0.025, center=zc))
    put(p, "Energy", lathe("visorline", [(-0.19, 0.505), (-0.17, 0.508)], -48, 48, 20,
                           sx=0.94, sz=1.1, thickness=0.012, center=zc))
    put(p, "Armor", lathe("mask", [(-0.5, 0.26), (-0.38, 0.38), (-0.22, 0.46), (-0.17, 0.48)], -62, 62, 24,
                          sx=0.94, sz=1.1, thickness=0.05, center=zc))
    for x in (-0.12, 0.12):
        put(p, "Rubber", rbox("grille", (x, -0.3, -0.5), (0.11, 0.09, 0.05), 0.012, (0, 0, -18 if x > 0 else 18)))
    crest = [(-0.18, 0.5), (0.0, 0.6), (0.4, 0.52), (0.8, 0.26), (0.77, 0.2), (0.35, 0.38), (-0.12, 0.45)]
    put(p, "Accent", plate("crest", crest, "x", -0.035, 0.035, 0.012))
    fin = [(-0.1, 0.12), (0.2, 0.2), (0.6, 0.04), (0.57, -0.02), (0.15, 0.04), (-0.1, -0.02)]
    put(p, "Armor", plate("finR", fin, "x", 0.44, 0.49, 0.012))
    put(p, "Armor", plate("finL", fin, "x", -0.49, -0.44, 0.012))
    for side in (1, -1):
        put(p, "Metal", kit.smooth(kit.cylinder("pod", (0.4 * side, -0.02, 0.02), (0.5 * side, -0.02, 0.02), 0.13, 0.11, 24)))
        put(p, "Energy", kit.smooth(kit.ring("podring", (0.505 * side, -0.02, 0.02), (1, 0, 0), 0.075, 0.014, 24, 6)))


def torso():
    p = "UpperTorso"
    chest = [(-0.72, 0.66), (0.72, 0.66), (0.86, 0.3), (0.55, -0.42), (0.0, -0.62), (-0.55, -0.42), (-0.86, 0.3)]
    put(p, "Armor", plate("chest", chest, "z", -0.5, -0.4, 0.035))
    for side in (1, -1):
        pec = [(0.07 * side, 0.6), (0.68 * side, 0.6), (0.76 * side, 0.3), (0.45 * side, 0.04), (0.07 * side, 0.18)]
        if side < 0:
            pec = list(reversed(pec))
        put(p, "Armor", plate("pec", pec, "z", -0.56, -0.48, 0.022))
    chevron = [(-0.52, -0.02), (0.0, -0.36), (0.52, -0.02), (0.52, -0.13), (0.0, -0.48), (-0.52, -0.13)]
    put(p, "Accent", plate("chevron", chevron, "z", -0.535, -0.49, 0.01))
    put(p, "Metal", kit.smooth(kit.cylinder("corehousing", (0, 0.3, -0.5), (0, 0.3, -0.6), 0.11, 0.1, 24)))
    put(p, "Energy", kit.smooth(kit.cylinder("core", (0, 0.3, -0.585), (0, 0.3, -0.615), 0.07, 0.07, 24)))
    put(p, "Armor", lathe("collar", [(0.62, 0.42), (0.76, 0.38), (0.88, 0.3)], segs=32, sz=0.85, thickness=0.045))
    # Flexible side panels (ribbed fabric reinforcement) and harness.
    for side in (1, -1):
        put(p, "Rubber", rbox("rib", (0.8 * side, -0.15, 0.0), (0.08, 0.7, 0.62), 0.03, (0, 0, 6 * side)))
        put(p, "Accent", rbox("ribline", (0.84 * side, -0.15, -0.2), (0.02, 0.6, 0.04), 0.008, (0, 0, 6 * side)))
        put(p, "Rubber", rbox("strap", (0.42 * side, 0.74, 0.0), (0.22, 0.06, 1.0), 0.02))
    # Back: Tailwind propulsion pack.
    put(p, "Armor", rbox("pack", (0, 0.15, 0.55), (0.92, 0.95, 0.3), 0.08))
    put(p, "Trim", rbox("packplate", (0, 0.28, 0.715), (0.58, 0.55, 0.04), 0.015))
    put(p, "Accent", rbox("packstripe", (0, 0.28, 0.74), (0.07, 0.55, 0.025), 0.008))
    for side in (1, -1):
        x = 0.3 * side
        put(p, "Metal", kit.smooth(kit.cylinder("nozzle", (x, -0.18, 0.6), (x * 1.15, -0.58, 0.7), 0.12, 0.16, 24)))
        put(p, "Energy", kit.smooth(kit.cylinder("flame", (x * 1.15, -0.56, 0.697), (x * 1.16, -0.592, 0.704), 0.115, 0.115, 24)))
        put(p, "Energy", rbox("slit", (0.15 * side, 0.28, 0.742), (0.03, 0.45, 0.02), 0.005))
        fin = [(0.45, 0.55), (0.9, 0.9), (0.86, 0.66), (0.52, 0.42)]
        lo, hi = (0.26, 0.31) if side > 0 else (-0.31, -0.26)
        put(p, "Armor", plate("packfin", fin, "x", lo, hi, 0.01))


def waist():
    p = "LowerTorso"
    put(p, "Rubber", lathe("belt", [(-0.06, 0.64), (0.1, 0.645)], segs=32, sz=0.62, thickness=0.05))
    put(p, "Accent", rbox("buckle", (0, 0.02, -0.4), (0.28, 0.17, 0.05), 0.018))
    put(p, "Energy", rbox("buckleled", (0, 0.02, -0.43), (0.13, 0.03, 0.012), 0.004))
    for side in (1, -1):
        put(p, "Armor", rbox("pouch", (0.42 * side, -0.02, 0.42), (0.3, 0.28, 0.18), 0.045))
        put(p, "Armor", rbox("tasset", (0.68 * side, -0.3, 0.0), (0.06, 0.48, 0.6), 0.022, (0, 0, -10 * side)))


def right_arm():
    p = "RightUpperArm"
    put(p, "Armor", lathe("pauldron", [(0.05, 0.38), (0.25, 0.4), (0.42, 0.36), (0.56, 0.24), (0.62, 0.1), (0.63, 0.0)],
                          -40, 220, 28, sz=0.95, thickness=0.045, center=(-0.06, 0.0, 0)))
    put(p, "Accent", lathe("pauldronline", [(0.03, 0.385), (0.1, 0.395)], -40, 220, 28,
                           sz=0.95, thickness=0.018, center=(-0.06, 0.0, 0)))
    put(p, "Rubber", lathe("bicep", [(-0.3, 0.29), (-0.16, 0.295)], segs=24, thickness=0.035))
    p = "RightLowerArm"
    put(p, "Armor", lathe("bracer", [(-0.5, 0.2), (-0.2, 0.25), (0.15, 0.28)], segs=28, sx=1.05, thickness=0.04))
    put(p, "Trim", rbox("splint", (0.27, -0.15, 0.0), (0.04, 0.5, 0.13), 0.012))
    put(p, "Armor", lathe("elbow", [(0.36, 0.27), (0.52, 0.28), (0.64, 0.2)], 70, 290, 20, thickness=0.035))
    p = "RightHand"
    # Glove: back of hand + fingers in a relaxed curl, below the wrist.
    put(p, "Glove", capsule("hand", [(-0.48, 0.08), (-0.35, 0.16), (-0.1, 0.2), (0.12, 0.17), (0.2, 0.12)],
                            sx=0.6, sz=1.0, segs=20))
    put(p, "Glove", capsule("thumb", [(-0.3, 0.05), (-0.18, 0.07), (0.0, 0.08)], segs=12, center=(-0.06, -0.05, -0.15)))
    put(p, "Armor", rbox("knuckle", (0.12, -0.2, 0.0), (0.05, 0.16, 0.3), 0.018))
    put(p, "Rubber", lathe("cuff", [(0.08, 0.2), (0.22, 0.21)], segs=20, sx=0.75, thickness=0.03))


def left_forearm_emitter():
    # Crosswind Gate emitter: left forearm only (built directly on the left side).
    p = "LeftLowerArm"
    put(p, "Armor", rbox("emitter", (-0.31, -0.05, 0.0), (0.14, 0.62, 0.26), 0.045))
    fin = [(-0.13, 0.26), (0.13, 0.26), (0.24, 0.46), (-0.04, 0.36)]
    put(p, "Armor", plate("emitterfin", fin, "x", -0.38, -0.35, 0.008))
    put(p, "Energy", rbox("emitterslot", (-0.385, -0.07, 0.0), (0.02, 0.46, 0.06), 0.005))
    put(p, "Accent", rbox("emittertip", (-0.31, -0.38, 0.0), (0.16, 0.05, 0.28), 0.012))


def right_leg():
    p = "RightUpperLeg"
    put(p, "Armor", lathe("thigh", [(-0.2, 0.35), (0.15, 0.4), (0.45, 0.4)], -62, 62, 20, sz=0.95, thickness=0.045))
    put(p, "Rubber", lathe("thighstrap", [(-0.18, 0.335), (-0.06, 0.345)], segs=24, sz=0.95, thickness=0.03))
    put(p, "Armor", rbox("pocket", (0.36, -0.05, 0.05), (0.12, 0.38, 0.4), 0.035))
    p = "RightLowerLeg"
    put(p, "Armor", lathe("knee", [(0.38, 0.3), (0.55, 0.33), (0.7, 0.27)], -60, 60, 20, sz=0.95, thickness=0.05))
    put(p, "Accent", lathe("kneeline", [(0.47, 0.335), (0.52, 0.338)], -40, 40, 16, sz=0.95, thickness=0.012))
    put(p, "Armor", lathe("shin", [(-0.5, 0.23), (-0.1, 0.28), (0.3, 0.3)], -66, 66, 20, sz=0.95, thickness=0.04))
    ridge = [(-0.24, -0.45), (-0.3, 0.25), (-0.32, 0.27), (-0.3, -0.45)]
    put(p, "Trim", plate("shinridge", ridge, "x", -0.02, 0.02, 0.006))
    p = "RightFoot"
    boot = [(-0.6, -0.13), (0.35, -0.13), (0.37, 0.26), (0.1, 0.33), (-0.28, 0.14), (-0.58, 0.0)]
    put(p, "Armor", plate("boot", boot, "x", -0.23, 0.23, 0.07))
    put(p, "Rubber", rbox("sole", (0, -0.17, -0.12), (0.5, 0.09, 1.02), 0.03))
    put(p, "Suit", capsule("ankle", [(0.05, 0.2), (0.25, 0.22), (0.62, 0.2)], sz=0.95))
    put(p, "Accent", rbox("bootline", (0.235, 0.08, -0.2), (0.02, 0.05, 0.6), 0.006))
    put(p, "Energy", kit.smooth(kit.cylinder("heeljet", (0, 0.0, 0.36), (0, 0.0, 0.41), 0.08, 0.08, 20)))


# --------------------------------------------------------------------------
# Preview mannequin (not exported): the reference R15 body in the suit colour

# --------------------------------------------------------------------------


def mannequin(materials):
    objs = []
    for part, (center, size) in REF.items():
        look = "Glove" if part.endswith("Hand") else ("Rubber" if part.endswith("Foot") else "Suit")
        obj = kit.bevel(kit.box("Mannequin_" + part, Vector(center), size), 0.06, 2, 30)
        obj.data.materials.append(materials[look])
        objs.append(obj)
    return objs


def main():
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default="assets/models")
    parser.add_argument("--render", action="store_true")
    parser.add_argument("--renders", default="assets/renders")
    args = parser.parse_args(argv)
    os.makedirs(args.out, exist_ok=True)

    kit.reset_scene()
    materials = {
        look: kit.material(look, _srgb(hx), metal, rough, ((_srgb(hx), em) if em else None))
        for look, (hx, metal, rough, em) in LOOKS.items()
    }

    build_body()
    helmet()
    torso()
    waist()
    right_arm()
    right_leg()
    mirror_groups()
    left_forearm_emitter()
    finals = kit.bake_groups(materials)
    markers = [kit.marker("Root", (0, 0, 0)), kit.marker("Front", (0, 0, -1)), kit.marker("Top", (0, 1, 0))]
    body = []  # the R15 block parts are hidden in game; mannequin() is kept for debugging

    objects = finals + markers
    kit.to_blender_space(objects + body)
    for o in finals:
        if len(o.data.polygons) == 0:
            raise RuntimeError("empty mesh " + o.name)
    kit.smart_uv(finals)

    report = kit.triangle_report(finals)
    total = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in finals)
    print("Kestrel character armor:")
    print(report)
    print(f"  {'TOTAL':<22} {total:>6} tris in {len(finals)} meshes")
    with open(os.path.join(args.out, "KestrelCharacter_report.txt"), "w") as f:
        f.write(report + f"\n  {'TOTAL':<22} {total:>6} tris in {len(finals)} meshes\n")

    fbx = os.path.join(args.out, "KestrelCharacter.fbx")
    kit.export_fbx(fbx, objects)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(os.path.join(args.out, "KestrelCharacter.blend")))
    print("Wrote", fbx)

    if args.render:
        import character_preview

        os.makedirs(args.renders, exist_ok=True)
        character_preview.render(os.path.join(args.renders, "KestrelCharacter.png"), markers)


if __name__ == "__main__":
    main()
