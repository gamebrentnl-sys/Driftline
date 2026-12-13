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
import viewmodel_arms  # noqa: E402
import weapon_kit  # noqa: E402

# Points the game also needs (kept as markers in the file).
AIM = (0, 0.355, 0.0)  # centre of the rear aperture, lined up with the front post
MUZZLE = (0, 0.04, -2.24)
EJECT = (0.14, 0.12, -0.32)  # ejection port, right side
MAG_GRAB = (-0.02, -0.62, -0.62)  # where the left hand grabs the mag
LEFT_HAND = (-0.02, -0.24, -1.34)  # left hand rest point on the handguard
COUNTER = (-0.148, 0.0, 0.09)  # ammo display screen, faces -X (left)
CHARGE = (-0.18, 0.15, -0.64)  # charging handle
TRIGGER = (0, -0.26, -0.09)  # trigger pivot


def gun():
    W = 0.26  # receiver width
    half = W / 2
    fixings = []  # receiver counterbores, cut at the end

    # ---- Upper receiver (Body: deep blue painted steel) -------------------
    upper = kit.prism(
        "upper",
        [
            (0.36, -0.12),
            (0.36, 0.1),
            (0.3, 0.17),
            (0.24, 0.2),
            (-0.18, 0.2),
            (-0.24, 0.23),
            (-0.86, 0.23),
            (-0.98, 0.15),
            (-1.04, 0.02),
            (-1.04, -0.12),
        ],
        "x",
        -half,
        half,
    )
    cutters = []
    for side in (-1, 1):
        x = side * half
        # Layered panel seams.
        cutters.append(kit.box("seam", Vector((x, 0.06, -0.63)), (0.016, 0.01, 0.7)))
        cutters.append(kit.box("seam", Vector((x, -0.02, -0.26)), (0.016, 0.15, 0.01)))
        cutters.append(kit.box("seam", Vector((x, -0.02, -0.99)), (0.016, 0.15, 0.01)))
        cutters.append(kit.box("seam", Vector((x, 0.13, 0.17)), (0.016, 0.01, 0.3)))
        # Chamfered top flanks.
        cutters.append(kit.box("flank", Vector((x + side * 0.012, 0.215, -0.55)), (0.06, 0.06, 0.62), (0, 0, side * 45)))
        cutters.append(kit.box("flank", Vector((x + side * 0.012, 0.19, 0.04)), (0.05, 0.05, 0.42), (0, 0, side * 45)))
        # Mechanical ventilation above the plates.
        cutters += weapon_kit.slots("vent", (x, 0.155, -0.66), (0, 0, -0.06), 4, (0.04, 0.028, 0.03))
    # Ejection port (right) and charging slot (left).
    cutters.append(kit.box("eject", Vector((half, 0.12, -0.32)), (0.07, 0.075, 0.27)))
    cutters.append(kit.box("slot", Vector((-half, 0.14, -0.56)), (0.05, 0.032, 0.46)))
    # Rear-quarter scallop (tapered back of the receiver).
    for side in (-1, 1):
        cutters.append(kit.box("scallop", Vector((side * (half + 0.04), -0.06, 0.3)), (0.1, 0.12, 0.2), (0, side * 20, 0)))
    # Engraved manufacturer marks (left side, toward the viewer).
    marks = [
        weapon_kit.engrave("mark", "KESTREL KR-7", (-half, 0.0, -0.78), 0.05, "-x"),
        weapon_kit.engrave("mark", "VANTA ARMS  DL-0427", (-half, -0.075, -0.745), 0.03, "-x"),
        weapon_kit.engrave("mark", "5.7 FLUX", (half, -0.03, -0.8), 0.04, "+x"),
    ]
    # Recessed fasteners.
    for side in (-1, 1):
        for z, y in ((0.22, -0.06), (-0.92, 0.12), (-0.92, -0.07), (-0.1, 0.15)):
            weapon_kit.fastener(fixings, "Gun_Dark", (side * half, y, z), (side, 0, 0))
    kit.cut(upper, *cutters)
    kit.bevel(upper, 0.014, 2, 35)
    # Engravings and counterbores after the bevel: crisp edges, fewer triangles.
    kit.cut(upper, *marks, *fixings)
    kit.add("Gun_Body", upper)

    # Side armour plates (Accent: yellow), two layers with a chevron notch.
    for side in (-1, 1):
        x0 = side * half
        base = kit.prism(
            "plate",
            [(-0.12, -0.1), (-0.12, 0.06), (-0.19, 0.1), (-0.52, 0.1), (-0.58, 0.04), (-0.58, -0.1), (-0.42, -0.1), (-0.38, -0.06), (-0.22, -0.06), (-0.18, -0.1)],
            "x",
            x0 if side > 0 else x0 - 0.022,
            x0 + 0.022 if side > 0 else x0,
        )
        plate_cuts = []
        weapon_kit.fastener(plate_cuts, "Gun_Dark", (x0 + side * 0.022, 0.05, -0.16), (side, 0, 0), 0.014)
        weapon_kit.fastener(plate_cuts, "Gun_Dark", (x0 + side * 0.022, 0.05, -0.54), (side, 0, 0), 0.014)
        plate_cuts.append(kit.box("chev", Vector((x0 + side * 0.022, -0.02, -0.35)), (0.02, 0.012, 0.16), (45, 0, 0)))
        kit.cut(base, *plate_cuts)
        kit.bevel(base, 0.008, 2, 35)
        kit.add("Gun_Accent", base)
        top = kit.prism("plate2", [(-0.24, 0.02), (-0.24, 0.07), (-0.27, 0.085), (-0.46, 0.085), (-0.48, 0.07), (-0.48, 0.02)], "x",
                        x0 + (0.02 if side > 0 else -0.034), x0 + (0.034 if side > 0 else -0.02))
        kit.bevel(top, 0.005, 1)
        kit.add("Gun_Accent", top)

    # ---- Lower receiver / magwell (Polymer) --------------------------------
    lower = kit.prism(
        "lower",
        [(0.28, -0.12), (0.24, -0.26), (0.02, -0.26), (-0.2, -0.3), (-0.72, -0.3), (-0.78, -0.2), (-0.78, -0.12)],
        "x",
        -half + 0.02,
        half - 0.02,
    )
    kit.cut(
        lower,
        kit.box("magwell", Vector((0, -0.3, -0.47)), (0.165, 0.12, 0.31)),
        *[kit.box("lrib", Vector((s * (half - 0.02), -0.22, -0.3 - i * 0.07)), (0.02, 0.05, 0.025)) for s in (-1, 1) for i in range(5)],
    )
    kit.bevel(lower, 0.012, 2)
    kit.add("Gun_Polymer", lower)
    # Flared magwell mouth.
    flare = kit.prism("flare", [(-0.3, -0.27), (-0.66, -0.27), (-0.7, -0.33), (-0.26, -0.33)], "x", -half + 0.005, half - 0.005)
    kit.cut(flare, kit.prism("flarein", [(-0.31, -0.2), (-0.64, -0.2), (-0.68, -0.4), (-0.28, -0.4)], "x", -0.087, 0.087))
    kit.bevel(flare, 0.01, 2)
    kit.add("Gun_Dark", flare)
    # Bolt release paddle and ambidextrous selector.
    kit.add("Gun_Dark", kit.bevel(kit.box("paddle", Vector((0, -0.29, -0.24)), (0.1, 0.02, 0.05)), 0.006))
    for side in (-1, 1):
        sel = kit.prism("selector", [(0.12, -0.15), (0.16, -0.12), (0.2, -0.13), (0.2, -0.17), (0.12, -0.19)], "x",
                        side * (half - 0.02) + (0 if side > 0 else -0.016), side * (half - 0.02) + (0.016 if side > 0 else 0))
        kit.bevel(sel, 0.004)
        kit.add("Gun_Accent", sel)
        kit.add("Gun_Dark", kit.cylinder("selpivot", (side * (half - 0.025), -0.16, 0.12), (side * (half - 0.0), -0.16, 0.12), 0.022, segments=12))

    # Trigger guard (Dark), trigger is its own group so it can move.
    guard = kit.prism(
        "guard",
        [(0.0, -0.26), (0.0, -0.42), (-0.22, -0.42), (-0.27, -0.3), (-0.21, -0.3), (-0.18, -0.385), (-0.03, -0.385), (-0.03, -0.26)],
        "x",
        -0.032,
        0.032,
    )
    kit.bevel(guard, 0.008, 2)
    kit.add("Gun_Dark", guard)
    trigger = kit.prism(
        "trigger",
        [(-0.07, -0.26), (-0.075, -0.3), (-0.09, -0.34), (-0.12, -0.37), (-0.115, -0.33), (-0.105, -0.29), (-0.105, -0.26)],
        "x",
        -0.017,
        0.017,
    )
    kit.bevel(trigger, 0.005)
    kit.add("Trigger_Accent", trigger)

    # ---- Pistol grip (Rubber, knurled) with a polymer backstrap -----------
    grip = kit.prism(
        "grip",
        [(0.0, -0.24), (0.21, -0.24), (0.32, -0.6), (0.3, -0.665), (0.14, -0.665), (0.1, -0.6), (0.085, -0.53), (0.095, -0.47), (0.07, -0.42), (0.06, -0.35)],
        "x",
        -0.085,
        0.085,
    )
    grooves = [kit.box("groove", Vector((s * 0.085, -0.33 - i * 0.075, 0.15 + i * 0.022)), (0.02, 0.012, 0.22), (-17, 0, 0)) for s in (-1, 1) for i in range(4)]
    kit.cut(grip, *grooves)
    kit.bevel(grip, 0.022, 3, 30)
    kit.add("Gun_Rubber", grip)
    back = kit.prism("backstrap", [(0.2, -0.25), (0.235, -0.25), (0.345, -0.6), (0.325, -0.672), (0.3, -0.672), (0.32, -0.6)], "x", -0.07, 0.07)
    kit.bevel(back, 0.01, 2)
    kit.add("Gun_Polymer", back)
    kit.add("Gun_Dark", kit.bevel(kit.box("gripcap", Vector((0, -0.675, 0.22)), (0.16, 0.025, 0.2), (-17, 0, 0)), 0.008))

    # ---- Top rail with an original segmented profile ----------------------
    rail = kit.prism("rail", [(-0.06, 0.225), (0.06, 0.225), (0.06, 0.25), (0.045, 0.27), (-0.045, 0.27), (-0.06, 0.25)], "z", -0.88, 0.06)
    teeth = [kit.box("tooth", Vector((0, 0.27, 0.02 - i * 0.075)), (0.16, 0.03, 0.03), (30, 0, 0)) for i in range(12)]
    kit.cut(rail, *teeth)
    kit.bevel(rail, 0.005)
    kit.add("Gun_Dark", rail)

    # Rear sight: base with protective wings and a flip aperture disc.
    rbase = kit.prism("rbase", [(0.07, 0.25), (0.07, 0.29), (0.04, 0.3), (-0.06, 0.3), (-0.08, 0.27), (-0.08, 0.25)], "x", -0.085, 0.085)
    kit.bevel(rbase, 0.008, 2)
    kit.add("Gun_Dark", rbase)
    for side in (-1, 1):
        wing = kit.prism("wing", [(0.04, 0.29), (0.03, 0.44), (0.0, 0.46), (-0.04, 0.42), (-0.05, 0.29)], "x",
                         side * 0.075 - 0.012, side * 0.075 + 0.012)
        kit.bevel(wing, 0.006, 2)
        kit.add("Gun_Dark", wing)
    disc = kit.cylinder("aperture", (0, AIM[1], 0.012), (0, AIM[1], -0.012), 0.062, segments=24)
    kit.cut(disc, kit.cylinder("peep", (0, AIM[1], 0.05), (0, AIM[1], -0.05), 0.03, segments=20))
    kit.bevel(disc, 0.004)
    kit.add("Gun_Dark", disc)
    kit.add("Gun_Dark", kit.box("apstem", Vector((0, 0.305, 0)), (0.03, 0.03, 0.022)))
    # Thin glowing ring around the peep for quick acquisition (subtle).
    kit.add("Gun_Glow", kit.ring("peepring", Vector((0, AIM[1], -0.014)), (0, 0, 1), 0.045, 0.004, 24, 4))

    # Front sight: hooded tower with a cyan-tipped post.
    tower = kit.prism("tower", [(-0.82, 0.23), (-0.86, 0.36), (-0.88, 0.42), (-0.97, 0.42), (-0.99, 0.36), (-1.0, 0.23)], "x", -0.075, 0.075)
    kit.cut(tower, kit.box("towerwin", Vector((0, 0.37, -0.91)), (0.1, 0.1, 0.3)))
    kit.bevel(tower, 0.008, 2)
    kit.add("Gun_Dark", tower)
    kit.add("Gun_Dark", kit.box("post", Vector((0, 0.315, -0.915)), (0.018, 0.09, 0.02)))
    kit.add("Gun_Glow", kit.box("postdot", Vector((0, AIM[1] - 0.004, -0.915)), (0.02, 0.02, 0.022)))

    # ---- Handguard (Body) with coil windows, hex slots and vents -----------
    hg = kit.prism(
        "handguard",
        [(-0.15, -0.17), (0.15, -0.17), (0.175, -0.12), (0.175, 0.1), (0.125, 0.175), (-0.125, 0.175), (-0.175, 0.1), (-0.175, -0.12)],
        "z",
        -1.82,
        -1.0,
    )
    windows = []
    for side in (-1, 1):
        for i in range(3):
            windows.append(kit.box("win", Vector((side * 0.175, 0.03, -1.17 - i * 0.2)), (0.12, 0.15, 0.14)))
        windows += [kit.box("hslot", Vector((side * 0.165, -0.12, -1.12 - i * 0.16)), (0.06, 0.035, 0.1), (0, 0, side * 35)) for i in range(4)]
    windows += weapon_kit.slots("uvent", (0, -0.17, -1.12), (0, 0, -0.1), 7, (0.18, 0.06, 0.035))
    windows.append(kit.box("core", Vector((0, 0.02, -1.41)), (0.25, 0.23, 0.86)))
    hg_fix = []
    for side in (-1, 1):
        for z in (-1.06, -1.76):
            weapon_kit.fastener(hg_fix, "Gun_Dark", (side * 0.175, 0.03, z), (side, 0, 0), 0.016)
    kit.cut(hg, *windows, *hg_fix)
    kit.bevel(hg, 0.012, 2)
    kit.add("Guard_Body", hg)
    # Top cover (Accent stripe) with heat vents.
    cover = kit.prism("cover", [(-0.12, 0.175), (0.12, 0.175), (0.095, 0.215), (-0.095, 0.215)], "z", -1.78, -1.04)
    kit.cut(cover, *weapon_kit.slots("cvent", (0, 0.215, -1.14), (0, 0, -0.09), 7, (0.15, 0.03, 0.035)))
    kit.bevel(cover, 0.006, 2)
    kit.add("Guard_Accent", cover)
    # Front collar.
    collar = kit.prism(
        "collar",
        [(-0.13, -0.15), (0.13, -0.15), (0.155, -0.1), (0.155, 0.09), (0.11, 0.15), (-0.11, 0.15), (-0.155, 0.09), (-0.155, -0.1)],
        "z",
        -1.88,
        -1.82,
    )
    kit.cut(collar, kit.cylinder("cbore", (0, 0.04, -1.95), (0, 0.04, -1.75), 0.06, segments=16))
    kit.bevel(collar, 0.01, 2)
    kit.add("Gun_Dark", collar)

    # Energy coil: dark core, cyan rings separated by brushed heat-sink fins.
    kit.add("Gun_Dark", kit.cylinder("coilcore", (0, 0.02, -1.02), (0, 0.02, -1.8), 0.06, segments=20))
    for i in range(7):
        z = -1.1 - i * 0.1
        kit.add("Gun_Glow", kit.ring("coil", Vector((0, 0.02, z)), (0, 0, 1), 0.074, 0.013, 20, 5))
        if i < 6:
            fin = kit.cylinder("fin", (0, 0.02, z - 0.045), (0, 0.02, z - 0.055), 0.098, segments=20)
            kit.add("Gun_Metal", fin)
    # Feed conduits from the receiver into the coil housing.
    for side in (-1, 1):
        kit.add("Gun_Dark", kit.tube("conduit", [(side * 0.09, -0.1, -0.96), (side * 0.1, -0.11, -1.05), (side * 0.07, -0.08, -1.12)], 0.016, 8))

    # ---- Fluted barrel and muzzle brake -----------------------------------
    barrel = kit.cylinder("barrel", (0, 0.04, -1.84), (0, 0.04, -2.06), 0.052, segments=24)
    flutes = []
    for k in range(6):
        a = math.radians(k * 60)
        flutes.append(kit.box("flute", Vector((math.cos(a) * 0.056, 0.04 + math.sin(a) * 0.056, -1.95)), (0.025, 0.025, 0.16), (0, 0, k * 60 + 45)))
    kit.cut(barrel, *flutes)
    kit.add("Gun_Metal", barrel)
    brake = kit.prism(
        "brake",
        [(-0.06, -0.06), (0.06, -0.06), (0.085, -0.025), (0.085, 0.105), (0.06, 0.135), (-0.06, 0.135), (-0.085, 0.105), (-0.085, -0.025)],
        "z",
        -2.24,
        -2.04,
    )
    kit.cut(
        brake,
        kit.cylinder("bore", (0, 0.04, -2.3), (0, 0.04, -2.0), 0.03, segments=16),
        *[kit.box("port", Vector((0, 0.06, -2.085 - i * 0.05)), (0.3, 0.07, 0.022)) for i in range(3)],
        kit.box("topport", Vector((0, 0.14, -2.12)), (0.05, 0.06, 0.1)),
    )
    kit.bevel(brake, 0.008, 2)
    kit.add("Gun_Dark", brake)
    crown = kit.ring("crown", Vector((0, 0.04, -2.242)), (0, 0, 1), 0.04, 0.008, 20, 6)
    kit.add("Gun_Metal", crown)

    # ---- Skeleton stock (Polymer frame, Body riser, Rubber pad) -----------
    stock = kit.prism(
        "stock",
        [(0.34, 0.08), (0.34, -0.12), (0.78, -0.36), (0.98, -0.38), (0.98, -0.02), (0.88, 0.0), (0.5, 0.06)],
        "x",
        -0.075,
        0.075,
    )
    kit.cut(
        stock,
        kit.prism("hole", [(0.5, 0.0), (0.5, -0.1), (0.78, -0.26), (0.86, -0.26), (0.86, -0.04)], "x", -0.2, 0.2),
        *weapon_kit.slots("sslot", (0.0, -0.32, 0.86), (0, 0, 0.05), 2, (0.3, 0.05, 0.02)),
    )
    kit.bevel(stock, 0.012, 2)
    kit.add("Gun_Polymer", stock)
    riser = kit.prism("riser", [(0.88, 0.0), (0.98, -0.02), (1.0, 0.03), (0.9, 0.055), (0.6, 0.085), (0.5, 0.065)], "x", -0.09, 0.09)
    kit.cut(riser, weapon_kit.engrave("mark", "VANTA", (0.0, 0.07, 0.75), 0.04, "+y", rotation=90))
    kit.bevel(riser, 0.01, 2)
    kit.add("Gun_Body", riser)
    pad = kit.box("pad", Vector((0, -0.18, 1.01)), (0.17, 0.42, 0.06))
    kit.cut(pad, *[kit.box("padrib", Vector((0, -0.34 + i * 0.05, 1.045)), (0.2, 0.015, 0.02)) for i in range(7)])
    kit.bevel(pad, 0.02, 2, 30)
    kit.add("Gun_Rubber", pad)
    # Sling loop.
    kit.add("Gun_Metal", kit.ring("sling", Vector((0, -0.42, 0.93)), (1, 0, 0), 0.035, 0.008, 16, 6))

    # ---- Moving parts -------------------------------------------------------
    # Bolt carrier, visible through the ejection port; cycles on every shot.
    bolt = kit.box("bolt", Vector((half - 0.045, 0.12, -0.32)), (0.035, 0.06, 0.24))
    kit.cut(bolt, *[kit.box("bnotch", Vector((half - 0.025, 0.12, -0.26 - i * 0.06)), (0.02, 0.07, 0.02)) for i in range(3)])
    kit.bevel(bolt, 0.006)
    kit.add("Bolt_Metal", bolt)
    # Charging handle (left side): pulled back on empty reloads.
    handle = kit.prism("handle", [(-0.58, 0.115), (-0.58, 0.165), (-0.62, 0.18), (-0.69, 0.17), (-0.69, 0.115)], "x", -half - 0.09, -half - 0.01)
    kit.bevel(handle, 0.008, 2)
    kit.add("Charge_Accent", handle)
    kit.add("Charge_Dark", kit.box("handlestem", Vector((-half + 0.005, 0.14, -0.62)), (0.04, 0.026, 0.045)))

    # Ammo display bezel on the left rear of the receiver (the game draws the
    # live count on a screen at Marker_Counter).
    bezel = kit.box("bezel", Vector((-half - 0.012, 0.0, 0.09)), (0.024, 0.115, 0.22))
    kit.cut(bezel, kit.box("screen", Vector((-half - 0.026, 0.0, 0.09)), (0.02, 0.08, 0.17)))
    kit.bevel(bezel, 0.006, 2)
    kit.add("Gun_Dark", bezel)

    # ---- Magazine (Mag group): polymer body, yellow base, cyan round window --
    mag = kit.prism(
        "mag",
        [(-0.33, -0.22), (-0.61, -0.22), (-0.66, -0.45), (-0.72, -0.66), (-0.77, -0.82), (-0.47, -0.86), (-0.43, -0.62), (-0.38, -0.4)],
        "x",
        -0.08,
        0.08,
    )
    mag_cuts = [kit.box("magrib", Vector((s * 0.08, -0.36 - i * 0.1, -0.47 - i * 0.04)), (0.02, 0.022, 0.2), (16, 0, 0)) for s in (-1, 1) for i in range(4)]
    mag_cuts.append(kit.box("magwin", Vector((-0.08, -0.52, -0.535)), (0.02, 0.24, 0.05), (16, 0, 0)))
    kit.cut(mag, *mag_cuts)
    kit.bevel(mag, 0.012, 2)
    kit.add("Mag_Polymer", mag)
    base = kit.prism("magbase", [(-0.44, -0.84), (-0.79, -0.8), (-0.81, -0.9), (-0.45, -0.955)], "x", -0.095, 0.095)
    kit.cut(base, *[kit.box("bgrip", Vector((0, -0.93, -0.5 - i * 0.06)), (0.22, 0.02, 0.02), (8, 0, 0)) for i in range(5)])
    kit.bevel(base, 0.012, 2)
    kit.add("Mag_Accent", base)
    kit.add("Mag_Glow", kit.box("magwindow", Vector((-0.074, -0.52, -0.535)), (0.008, 0.22, 0.034), (16, 0, 0)))
    # Top round, visible in the mag lips.
    kit.add("Mag_Brass", kit.cylinder("round", (0, -0.2, -0.36), (0, -0.21, -0.58), 0.028, segments=10))


def main():
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default="assets/models")
    parser.add_argument("--render", action="store_true")
    parser.add_argument("--no-bake", action="store_true", help="skip texture baking (fast geometry check)")
    parser.add_argument("--samples", type=int, default=24)
    parser.add_argument("--shots", nargs="*", help="review renders to make (default: all)")
    args = parser.parse_args(argv)
    os.makedirs(args.out, exist_ok=True)

    kit.reset_scene()
    # Kestrel identity: deep blue painted steel, signal-yellow plates, cyan energy.
    weapon_kit.define_standard_looks(body=(0.018, 0.045, 0.13), accent=(0.85, 0.52, 0.02), wear=0.45)
    weapon_kit.define_arm_looks()
    # Flat fallback materials (used for preview renders before baking and by
    # Studio if the textures are missing).
    fallback = {
        "Body": kit.material("Body", (0.018, 0.045, 0.13), 0.15, 0.42),
        "Accent": kit.material("Accent", (0.85, 0.52, 0.02), 0.1, 0.38),
        "Dark": kit.material("Dark", (0.018, 0.02, 0.024), 0.75, 0.36),
        "Polymer": kit.material("Polymer", (0.022, 0.024, 0.028), 0.0, 0.62),
        "Metal": kit.material("Metal", (0.32, 0.33, 0.35), 1.0, 0.3),
        "Glow": kit.material("Glow", (0.3, 0.9, 1.0), 0, 0.3, ((0.2, 0.85, 1.0), 10)),
        "Rubber": kit.material("Rubber", (0.016, 0.016, 0.018), 0, 0.85),
        "Brass": kit.material("Brass", (0.6, 0.38, 0.1), 1.0, 0.3),
        "Glove": kit.material("Glove", (0.05, 0.055, 0.065), 0, 0.78),
        "Sleeve": kit.material("Sleeve", (0.03, 0.045, 0.09), 0, 0.85),
        "Armor": kit.material("Armor", (0.06, 0.07, 0.09), 0.1, 0.45),
    }

    gun()
    viewmodel_arms.arms(LEFT_HAND)
    markers = {
        "Root": (0, 0, 0),
        "Front": (0, 0, -1),
        "Top": (0, 1, 0),
        "Aim": AIM,
        "Muzzle": MUZZLE,
        "Eject": EJECT,
        "MagGrab": MAG_GRAB,
        "LeftHand": LEFT_HAND,
        "Counter": COUNTER,
        "Charge": CHARGE,
        "Trigger": TRIGGER,
    }
    finals, marker_objs, fbx = weapon_kit.export_weapon(
        "Kestrel", fallback, markers, args.out, samples=args.samples, bake=not args.no_bake
    )
    weapon_kit.report("Kestrel", finals, os.path.join(args.out, "Kestrel_report.md"))
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(os.path.join(args.out, "Kestrel.blend")))
    print("Wrote", fbx)

    if args.render:
        import weapon_preview

        weapon_preview.render(os.path.join(args.out, "Kestrel"), marker_objs, AIM, shots=args.shots)


if __name__ == "__main__":
    main()
