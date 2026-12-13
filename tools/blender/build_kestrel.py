"""
build_kestrel.py - builds Driftline's Kestrel AR first-person viewmodel
(gun + gloved arms) and exports it as an FBX for Roblox Studio's 3D Importer.

Run (Blender 4.2+ or the `bpy` Python package):
    blender --background --python tools/blender/build_kestrel.py -- --out assets/models
    python tools/blender/build_kestrel.py --out assets/models         (with `pip install bpy`)

Outputs:
    Kestrel.fbx        import this in Studio (see docs/ASSET_IMPORT.md)
    Kestrel.blend      the source scene, if you want to tweak it in Blender
    Kestrel_preview.png  a quick render (with --render)

Design coordinates: studs, root at the top of the pistol grip, gun points -Z,
Y up. Keep the markers: the game reads them to place and scale the model.
"""

import argparse
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import driftline_kit as kit  # noqa: E402

# Points the game also needs (kept as markers in the file).
AIM = (0, 0.355, 0.0)  # centre of the rear aperture, lined up with the front post
MUZZLE = (0, 0.04, -2.24)
EJECT = (0.14, 0.12, -0.32)  # ejection port, right side
MAG_GRAB = (-0.02, -0.62, -0.62)  # where the left hand grabs the mag
LEFT_HAND = (-0.02, -0.24, -1.34)  # left hand rest point on the handguard


def gun():
    W = 0.26  # receiver width
    half = W / 2

    # ---- Upper receiver (Body) -------------------------------------------
    upper = kit.prism(
        "upper",
        [
            (0.36, -0.12),
            (0.36, 0.1),
            (0.26, 0.2),
            (-0.18, 0.2),
            (-0.26, 0.23),
            (-0.86, 0.23),
            (-1.0, 0.13),
            (-1.04, -0.02),
            (-1.04, -0.12),
        ],
        "x",
        -half,
        half,
    )
    cutters = []
    # Panel lines (thin grooves) on both sides.
    for side in (-1, 1):
        x = side * half
        cutters.append(kit.box("g1", Vector((x, 0.05, -0.62)), (0.02, 0.012, 0.74)))
        cutters.append(kit.box("g2", Vector((x, -0.02, -0.25)), (0.02, 0.15, 0.012)))
        cutters.append(kit.box("g3", Vector((x, -0.02, -0.99)), (0.02, 0.15, 0.012), (0, 0, 0)))
        cutters.append(kit.box("g4", Vector((x, 0.13, 0.15)), (0.02, 0.012, 0.3)))
    # Ejection port (right side) and charging slot (left side).
    cutters.append(kit.box("eject", Vector((half, 0.12, -0.32)), (0.06, 0.07, 0.26)))
    cutters.append(kit.box("slot", Vector((-half, 0.14, -0.55)), (0.04, 0.03, 0.42)))
    # Lightening cut along the top flanks.
    for side in (-1, 1):
        cutters.append(
            kit.box("flank", Vector((side * (half + 0.01), 0.21, -0.56)), (0.05, 0.05, 0.5), (0, 0, side * 45))
        )
    kit.cut(upper, *cutters)
    kit.bevel(upper, 0.014)
    kit.add("Gun_Body", upper)

    # Side armour plates (Accent): raised, chamfered, with a notch.
    for side in (-1, 1):
        plate = kit.prism(
            "plate",
            [(-0.12, -0.1), (-0.12, 0.06), (-0.2, 0.1), (-0.5, 0.1), (-0.56, 0.04), (-0.56, -0.1)],
            "x",
            side * half - (0.0 if side > 0 else 0.02),
            side * half + (0.02 if side > 0 else 0.0),
        )
        kit.bevel(plate, 0.008)
        kit.add("Gun_Accent", plate)

    # ---- Lower receiver / magwell (Dark) -----------------------------------
    lower = kit.prism(
        "lower",
        [
            (0.28, -0.12),
            (0.24, -0.26),
            (0.02, -0.26),
            (-0.22, -0.3),
            (-0.7, -0.3),
            (-0.76, -0.12),
        ],
        "x",
        -half + 0.02,
        half - 0.02,
    )
    kit.cut(lower, kit.box("magwell", Vector((0, -0.3, -0.47)), (0.16, 0.1, 0.3)))
    kit.bevel(lower, 0.012)
    kit.add("Gun_Dark", lower)

    # Trigger guard and trigger.
    guard = kit.prism(
        "guard",
        [(0.0, -0.26), (0.0, -0.42), (-0.22, -0.42), (-0.26, -0.3), (-0.21, -0.3), (-0.18, -0.38), (-0.03, -0.38), (-0.03, -0.26)],
        "x",
        -0.03,
        0.03,
    )
    kit.bevel(guard, 0.006)
    kit.add("Gun_Dark", guard)
    trigger = kit.prism(
        "trigger",
        [(-0.07, -0.26), (-0.08, -0.33), (-0.12, -0.37), (-0.11, -0.3), (-0.11, -0.26)],
        "x",
        -0.018,
        0.018,
    )
    kit.add("Gun_Accent", trigger)

    # ---- Pistol grip (Rubber) ----------------------------------------------
    grip = kit.prism(
        "grip",
        [(0.0, -0.24), (0.22, -0.24), (0.33, -0.62), (0.3, -0.66), (0.14, -0.66), (0.1, -0.6), (0.06, -0.42)],
        "x",
        -0.085,
        0.085,
    )
    texture = [kit.box("rib", Vector((s * 0.085, -0.34 - i * 0.07, 0.16 + i * 0.02)), (0.02, 0.018, 0.2), (-17, 0, 0)) for s in (-1, 1) for i in range(4)]
    kit.cut(grip, *texture)
    kit.bevel(grip, 0.02, 2, 30)
    kit.add("Gun_Rubber", grip)

    # ---- Top rail with sights (Dark) ---------------------------------------
    rail = kit.box("rail", Vector((0, 0.25, -0.42)), (0.12, 0.05, 0.9))
    teeth = [kit.box("tooth", Vector((0, 0.27, 0.0 - i * 0.075)), (0.14, 0.02, 0.03)) for i in range(12)]
    kit.cut(rail, *teeth)
    kit.bevel(rail, 0.006)
    kit.add("Gun_Dark", rail)

    # Rear aperture sight: a block with two ears and a peep hole at AIM.
    rear = kit.box("rear", Vector((0, 0.34, 0.0)), (0.16, 0.18, 0.06))
    kit.cut(rear, kit.cylinder("peep", (0, AIM[1], 0.1), (0, AIM[1], -0.1), 0.032, segments=16))
    kit.cut(rear, kit.box("peeptop", Vector((0, 0.44, 0)), (0.06, 0.1, 0.1)))
    kit.bevel(rear, 0.01)
    kit.add("Gun_Dark", rear)

    # Front sight tower with protective ears; the post tip glows.
    tower = kit.prism(
        "tower",
        [(-0.84, 0.23), (-0.88, 0.4), (-0.97, 0.4), (-1.0, 0.23)],
        "x",
        -0.07,
        0.07,
    )
    kit.cut(tower, kit.box("towerwin", Vector((0, 0.36, -0.92)), (0.09, 0.1, 0.3)))
    kit.bevel(tower, 0.008)
    kit.add("Gun_Dark", tower)
    post = kit.box("post", Vector((0, 0.32, -0.92)), (0.018, 0.08, 0.02))
    kit.add("Gun_Dark", post)
    kit.add("Gun_Glow", kit.box("postdot", Vector((0, AIM[1] - 0.005, -0.92)), (0.02, 0.02, 0.022)))

    # ---- Handguard (Body) with open sides showing the energy coil ----------
    hg = kit.prism(
        "handguard",
        [(-0.15, -0.16), (0.15, -0.16), (0.17, -0.1), (0.17, 0.1), (0.12, 0.17), (-0.12, 0.17), (-0.17, 0.1), (-0.17, -0.1)],
        "z",
        -1.82,
        -1.0,
    )
    windows = []
    for side in (-1, 1):
        for i in range(3):
            z = -1.16 - i * 0.2
            windows.append(kit.box("win", Vector((side * 0.17, 0.02, z)), (0.12, 0.16, 0.14)))
    for i in range(5):
        windows.append(kit.box("vent", Vector((0, -0.16, -1.14 - i * 0.13)), (0.2, 0.06, 0.04)))
    windows.append(kit.box("core", Vector((0, 0.02, -1.41)), (0.24, 0.22, 0.86)))
    kit.cut(hg, *windows)
    kit.bevel(hg, 0.012)
    kit.add("Gun_Body", hg)

    # Handguard top cover (Accent stripe) and front cap.
    cover = kit.prism("cover", [(-0.12, 0.17), (0.12, 0.17), (0.09, 0.21), (-0.09, 0.21)], "z", -1.78, -1.04)
    kit.cut(cover, *[kit.box("cvent", Vector((0, 0.2, -1.15 - i * 0.1)), (0.2, 0.03, 0.03)) for i in range(6)])
    kit.bevel(cover, 0.006)
    kit.add("Gun_Accent", cover)

    # Energy coil inside the handguard (Glow) on a dark core.
    kit.add("Gun_Dark", kit.cylinder("coilcore", (0, 0.02, -1.02), (0, 0.02, -1.8), 0.065, segments=16))
    for i in range(7):
        z = -1.1 - i * 0.1
        kit.add("Gun_Glow", kit.ring("coil", Vector((0, 0.02, z)), (0, 0, 1), 0.078, 0.016, 20, 6))

    # ---- Barrel and muzzle brake (Dark) ------------------------------------
    kit.add("Gun_Dark", kit.cylinder("barrel", (0, 0.04, -1.8), (0, 0.04, -2.08), 0.05, segments=16))
    brake = kit.prism(
        "brake",
        [(-0.06, -0.06), (0.06, -0.06), (0.085, -0.02), (0.085, 0.1), (0.06, 0.13), (-0.06, 0.13), (-0.085, 0.1), (-0.085, -0.02)],
        "z",
        -2.24,
        -2.04,
    )
    kit.cut(
        brake,
        kit.cylinder("bore", (0, 0.04, -2.3), (0, 0.04, -2.0), 0.03, segments=12),
        *[kit.box("port", Vector((0, 0.06, -2.09 - i * 0.05)), (0.3, 0.06, 0.022)) for i in range(3)],
    )
    kit.bevel(brake, 0.008)
    kit.add("Gun_Dark", brake)

    # ---- Stock (Dark frame, Body cap, Rubber pad) -------------------------
    # Drops low and stays short so it tucks into the shoulder below the camera.
    stock = kit.prism(
        "stock",
        [(0.34, 0.08), (0.34, -0.12), (0.78, -0.36), (0.98, -0.38), (0.98, -0.02), (0.88, 0.0), (0.5, 0.06)],
        "x",
        -0.075,
        0.075,
    )
    kit.cut(
        stock,
        kit.prism("hole", [(0.5, 0.0), (0.5, -0.1), (0.8, -0.26), (0.86, -0.26), (0.86, -0.04)], "x", -0.2, 0.2),
    )
    kit.bevel(stock, 0.012)
    kit.add("Gun_Dark", stock)
    cap = kit.prism("cap", [(0.88, 0.0), (0.98, -0.02), (1.0, 0.03), (0.9, 0.05), (0.6, 0.08), (0.5, 0.06)], "x", -0.09, 0.09)
    kit.bevel(cap, 0.01)
    kit.add("Gun_Body", cap)
    pad = kit.box("pad", Vector((0, -0.18, 1.01)), (0.17, 0.42, 0.06))
    kit.bevel(pad, 0.02, 2, 30)
    kit.add("Gun_Rubber", pad)

    # ---- Small hardware ------------------------------------------------------
    # Charging handle (left side), bolt carrier visible in the ejection port.
    kit.add("Gun_Accent", kit.box("handle", Vector((-half - 0.05, 0.14, -0.62)), (0.09, 0.05, 0.06)))
    kit.add("Gun_Dark", kit.box("handlestem", Vector((-half - 0.01, 0.14, -0.62)), (0.04, 0.025, 0.04)))
    kit.add("Gun_Dark", kit.box("bolt", Vector((half - 0.04, 0.12, -0.32)), (0.03, 0.05, 0.22)))
    # Screws.
    for side in (-1, 1):
        for z, y in ((0.2, -0.06), (-0.7, 0.16), (-0.7, -0.07), (-0.08, 0.16)):
            x = side * (half + 0.004)
            kit.add("Gun_Dark", kit.cylinder("screw", (x - side * 0.01, y, z), (x + side * 0.01, y, z), 0.018, segments=8))
    # Ammo counter window on the left side (Glow) in a dark bezel.
    kit.add("Gun_Dark", kit.box("bezel", Vector((-half - 0.012, 0.0, 0.08)), (0.02, 0.1, 0.2)))
    kit.add("Gun_Glow", kit.box("counter", Vector((-half - 0.02, 0.0, 0.08)), (0.01, 0.06, 0.15)))
    # Selector lever.
    kit.add("Gun_Accent", kit.box("selector", Vector((-half - 0.012, -0.16, 0.12)), (0.02, 0.035, 0.1), (25, 0, 0)))

    # ---- Magazine (Mag group, moved by the reload animation) ---------------
    mag = kit.prism(
        "mag",
        [(-0.33, -0.22), (-0.61, -0.22), (-0.76, -0.82), (-0.47, -0.86)],
        "x",
        -0.08,
        0.08,
    )
    kit.cut(mag, *[kit.box("magrib", Vector((s * 0.08, -0.4 - i * 0.1, -0.5 - i * 0.03)), (0.02, 0.025, 0.22), (14, 0, 0)) for s in (-1, 1) for i in range(4)])
    kit.bevel(mag, 0.012)
    kit.add("Mag_Body", mag)
    base = kit.prism("magbase", [(-0.44, -0.84), (-0.78, -0.8), (-0.8, -0.9), (-0.45, -0.95)], "x", -0.095, 0.095)
    kit.bevel(base, 0.012)
    kit.add("Mag_Accent", base)
    kit.add("Mag_Glow", kit.box("magwindow", Vector((-0.083, -0.5, -0.53)), (0.01, 0.2, 0.04), (14, 0, 0)))


# ----------------------------------------------------------------------------
# Gloved arms
# ----------------------------------------------------------------------------


def _hand_frame(position, rx=0.0, ry=0.0, rz=0.0):
    return (
        Matrix.Translation(Vector(position))
        @ Matrix.Rotation(math.radians(ry), 4, "Y")
        @ Matrix.Rotation(math.radians(rx), 4, "X")
        @ Matrix.Rotation(math.radians(rz), 4, "Z")
    )


def _transform(frame, points):
    return [tuple(frame @ Vector(p)) for p in points]


def _place(obj, frame):
    obj.data.transform(frame)
    return obj


def _finger(frame, height, start_deg, end_deg, ax, az, radius, steps=7, center=(0, 0)):
    pts = []
    for i in range(steps):
        a = math.radians(start_deg + (end_deg - start_deg) * i / (steps - 1))
        pts.append((center[0] + (ax + radius) * math.cos(a), height, center[1] - (az + radius) * math.sin(a)))
    return _transform(frame, pts)


def arm(points, radii, group):
    """Forearm + upper arm: sleeve segments, an elbow pad and a vambrace."""
    wrist, elbow, shoulder = (Vector(p) for p in points)
    kit.add(group + "_Sleeve", kit.smooth(kit.cylinder("forearm", wrist, elbow, radii[0], radii[1], segments=14)))
    kit.add(group + "_Sleeve", kit.smooth(kit.cylinder("upperarm", elbow, shoulder, radii[1] * 1.05, radii[1] * 1.25, segments=14)))
    pad = kit.cylinder("elbowpad", elbow - (elbow - wrist).normalized() * 0.06, elbow + (shoulder - elbow).normalized() * 0.12, radii[1] * 1.22, radii[1] * 1.22, segments=10)
    kit.bevel(pad, 0.02)
    kit.add(group + "_Armor", pad)
    # Vambrace: a chamfered plate on top of the forearm.
    direction = (elbow - wrist).normalized()
    start = wrist + direction * 0.18
    end = wrist + direction * 0.7
    brace = kit.cylinder("brace", start, end, radii[0] * 1.18, radii[1] * 1.12, segments=6)
    kit.bevel(brace, 0.015)
    kit.add(group + "_Armor", brace)
    # Glove cuff.
    kit.add(group + "_Glove", kit.smooth(kit.cylinder("cuff", wrist - direction * 0.02, wrist + direction * 0.14, radii[0] * 1.12, radii[0] * 1.1, segments=14)))
    # Straps across the sleeve.
    for t in (0.82, 0.92):
        p = wrist + (elbow - wrist) * t
        strap = kit.ring("strap", p, elbow - wrist, radii[0] + (radii[1] - radii[0]) * t + 0.004, 0.012, 16, 4)
        kit.add(group + "_Armor", strap)


def right_hand():
    # Grip-local frame: origin at the top of the grip, axis down the grip.
    frame = _hand_frame((0, -0.25, 0.11), rx=-19)
    ax, az = 0.085, 0.1  # grip half-thickness (x) and half-depth (z)
    # Fingers wrap around the front from the right side to the left side.
    for i, h in enumerate((-0.1, -0.17, -0.24, -0.3)):
        r = 0.034 - i * 0.002
        pts = _finger(frame, h, -25, 165 - i * 5, ax, az, r)
        kit.add("RightArm_Glove", kit.tube("finger", pts, r, 8))
    # Index finger rests on the trigger.
    trig = _transform(frame, [(0.1, 0.0, 0.0), (0.095, 0.01, -0.12), (0.06, -0.02, -0.21), (0.0, -0.06, -0.24)])
    kit.add("RightArm_Glove", kit.tube("index", trig, 0.032, 8))
    # Palm wraps the back of the grip.
    palm = kit.prism(
        "palm",
        [(0.13, 0.04), (0.16, -0.36), (0.08, -0.38), (-0.02, -0.36), (-0.04, 0.02)],
        "x",
        -0.02,
        0.14,
    )
    _place(palm, _hand_frame((0, -0.25, 0.11), rx=-19))
    kit.bevel(palm, 0.03, 2, 30)
    kit.add("RightArm_Glove", palm)
    # Knuckle armour plate.
    plate = kit.box("knuckle", Vector((0.125, -0.2, -0.04)), (0.04, 0.26, 0.13))
    _place(plate, frame)
    kit.bevel(plate, 0.012)
    kit.add("RightArm_Armor", plate)
    # Thumb up the left side toward the receiver.
    thumb = _transform(frame, [(-0.02, -0.18, 0.13), (-0.1, -0.08, 0.08), (-0.13, 0.03, 0.0), (-0.13, 0.08, -0.08)])
    kit.add("RightArm_Glove", kit.tube("thumb", thumb, 0.036, 8, taper=0.85))
    wrist = frame @ Vector((0.05, -0.28, 0.22))
    return wrist


def left_hand():
    # Hand under the handguard, fingers wrapping up the far (right) side.
    center = Vector(LEFT_HAND)
    frame = _hand_frame(center, rz=0)
    palm = kit.box("lpalm", Vector((-0.04, -0.03, 0.0)), (0.2, 0.09, 0.24), (0, 0, 12))
    _place(palm, frame)
    kit.bevel(palm, 0.03, 2, 30)
    kit.add("LeftArm_Glove", palm)
    for i, dz in enumerate((-0.09, -0.03, 0.03, 0.09)):
        pts = []
        for k in range(7):
            a = math.radians(-100 + 110 * k / 6)
            pts.append((0.02 + 0.19 * math.cos(a), 0.22 + 0.21 * math.sin(a), dz - i * 0.005))
        r = 0.033 - abs(i - 1.5) * 0.002
        kit.add("LeftArm_Glove", kit.tube("lfinger", _transform(frame, pts), r, 8))
    thumb = _transform(frame, [(-0.1, -0.02, 0.08), (-0.17, 0.06, 0.0), (-0.19, 0.12, -0.12)])
    kit.add("LeftArm_Glove", kit.tube("lthumb", thumb, 0.036, 8, taper=0.85))
    plate = kit.box("lknuckle", Vector((-0.02, -0.085, -0.02)), (0.16, 0.03, 0.2), (0, 0, 12))
    _place(plate, frame)
    kit.bevel(plate, 0.01)
    kit.add("LeftArm_Armor", plate)
    return frame @ Vector((-0.14, -0.06, 0.14))


def arms():
    rw = right_hand()
    arm([rw, (0.5, -0.95, 1.25), (0.85, -1.7, 2.3)], (0.095, 0.125), "RightArm")
    lw = left_hand()
    arm([lw, (-0.55, -0.95, -0.4), (-1.0, -1.7, 0.7)], (0.09, 0.12), "LeftArm")


def main():
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default="assets/models")
    parser.add_argument("--render", action="store_true")
    args = parser.parse_args(argv)
    os.makedirs(args.out, exist_ok=True)

    kit.reset_scene()
    materials = {
        "Body": kit.material("Body", (0.075, 0.09, 0.12), 0.35, 0.42),
        "Dark": kit.material("Dark", (0.02, 0.022, 0.026), 0.6, 0.38),
        "Accent": kit.material("Accent", (1.0, 0.27, 0.03), 0.1, 0.4),
        "Glow": kit.material("Glow", (0.3, 0.8, 1.0), 0, 0.3, ((0.25, 0.75, 1.0), 12)),
        "Rubber": kit.material("Rubber", (0.03, 0.03, 0.035), 0, 0.85),
        "Glove": kit.material("Glove", (0.62, 0.64, 0.68), 0, 0.7),
        "Sleeve": kit.material("Sleeve", (0.08, 0.1, 0.16), 0, 0.8),
        "Armor": kit.material("Armor", (0.14, 0.16, 0.2), 0.3, 0.45),
    }

    gun()
    arms()
    finals = kit.bake_groups(materials)
    markers = [
        kit.marker("Root", (0, 0, 0)),
        kit.marker("Front", (0, 0, -1)),
        kit.marker("Top", (0, 1, 0)),
        kit.marker("Aim", AIM),
        kit.marker("Muzzle", MUZZLE),
        kit.marker("Eject", EJECT),
        kit.marker("MagGrab", MAG_GRAB),
        kit.marker("LeftHand", LEFT_HAND),
    ]
    objects = finals + markers
    kit.to_blender_space(objects)
    kit.smart_uv(finals)

    print("Kestrel viewmodel:")
    print(kit.triangle_report(finals))
    fbx = os.path.join(args.out, "Kestrel.fbx")
    kit.export_fbx(fbx, objects)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(os.path.join(args.out, "Kestrel.blend")))
    print("Wrote", fbx)

    if args.render:
        import preview

        preview.render(os.path.join(args.out, "Kestrel_preview.png"), markers)


if __name__ == "__main__":
    main()
