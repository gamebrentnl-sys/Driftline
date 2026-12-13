"""
build_breaker.py - Driftline's Breaker pump shotgun first-person viewmodel.

Brask Heavy Industries "Breaker SG-12": a heavy, over-built pump gun. Burnt
bronze painted steel receiver with signal-yellow armour plates, thick barrel
under a vented heat shield, magazine tube, ribbed polymer pump (the support
hand rides it), side-saddle shell carrier, ghost-ring rear sight and a cyan
bead. A small cyan charge strip and the live shell counter are the only
energy elements.

The support hand meshes are named Pump_<Look> so they follow the pump stroke;
the shell being loaded during a reload is the Mag group.

Run like build_kestrel.py:
    python tools/blender/build_breaker.py --out assets/models [--render] [--no-bake]
"""

import argparse
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402

import driftline_kit as kit  # noqa: E402
import driftline_pbr as pbr  # noqa: E402
import viewmodel_arms  # noqa: E402
import weapon_kit  # noqa: E402

AIM = (0, 0.33, 0.0)  # centre of the ghost ring, lined up with the bead
MUZZLE = (0, 0.08, -2.1)
EJECT = (0.15, 0.06, -0.25)
MAG_GRAB = (0.0, -0.34, -0.38)  # loading port, under the receiver
LEFT_HAND = (0.0, -0.18, -1.18)  # on the pump
TRIGGER = (0, -0.26, -0.09)
COUNTER = None


def gun():
    global COUNTER
    W = 0.3
    half = W / 2
    fix = []

    # ---- Receiver (Body: burnt bronze) -------------------------------------
    rec = kit.prism(
        "receiver",
        [(0.34, -0.14), (0.34, 0.12), (0.26, 0.2), (-0.56, 0.2), (-0.66, 0.14), (-0.7, -0.02), (-0.7, -0.2), (-0.3, -0.24), (0.1, -0.24)],
        "x",
        -half,
        half,
    )
    cuts = []
    for side in (-1, 1):
        x = side * half
        cuts.append(kit.box("seam", Vector((x, 0.08, -0.2)), (0.016, 0.01, 0.9)))
        cuts.append(kit.box("seam", Vector((x, -0.04, -0.58)), (0.016, 0.2, 0.01)))
        cuts.append(kit.box("flank", Vector((x + side * 0.014, 0.2, -0.18)), (0.06, 0.06, 0.9), (0, 0, side * 45)))
    cuts.append(kit.box("eject", Vector((half, 0.06, -0.25)), (0.08, 0.1, 0.28)))
    cuts.append(kit.box("port", Vector((0, -0.24, -0.38)), (0.13, 0.08, 0.3)))
    kit.cut(rec, *cuts)
    kit.bevel(rec, 0.016, 2, 35)
    marks = [
        weapon_kit.engrave("mark", "BREAKER SG-12", (-half, 0.02, -0.18), 0.05, "-x"),
        weapon_kit.engrave("mark", "BRASK HEAVY IND.", (-half, -0.06, -0.22), 0.028, "-x"),
        weapon_kit.engrave("mark", "12 FLUX SHELL", (half, 0.12, -0.5), 0.032, "+x"),
    ]
    for side in (-1, 1):
        for z, y in ((0.24, -0.08), (-0.62, 0.12), (-0.62, -0.14), (0.24, 0.12)):
            weapon_kit.fastener(fix, "Gun_Dark", (side * half, y, z), (side, 0, 0), 0.02)
    kit.cut(rec, *marks, *fix)
    kit.add("Gun_Body", rec)

    # Yellow armour plates (right side, bigger, with a heat-vent cut-out).
    plate = kit.prism("plate", [(0.16, -0.16), (0.16, 0.06), (0.1, 0.12), (-0.08, 0.12), (-0.1, -0.16)], "x", half, half + 0.025)
    pc = []
    weapon_kit.fastener(pc, "Gun_Dark", (half + 0.025, 0.08, 0.12), (1, 0, 0), 0.014)
    weapon_kit.fastener(pc, "Gun_Dark", (half + 0.025, -0.12, 0.12), (1, 0, 0), 0.014)
    pc += [kit.box("pvent", Vector((half + 0.025, -0.06 + i * 0.05, -0.03)), (0.02, 0.022, 0.1)) for i in range(3)]
    kit.cut(plate, *pc)
    kit.add("Gun_Accent", kit.bevel(plate, 0.008, 2))
    # Left side: side-saddle shell carrier (Polymer) with four shells.
    saddle = kit.prism("saddle", [(-0.38, -0.16), (-0.38, 0.1), (-0.66, 0.1), (-0.66, -0.16)], "x", -half - 0.06, -half)
    kit.add("Gun_Polymer", kit.bevel(saddle, 0.01, 2))
    for i in range(4):
        z = -0.43 - i * 0.065
        kit.add("Gun_Shell", kit.cylinder("shell", (-half - 0.065, -0.2, z), (-half - 0.065, 0.12, z), 0.028, segments=12))
        kit.add("Gun_Brass", kit.cylinder("base", (-half - 0.065, 0.12, z), (-half - 0.065, 0.16, z), 0.031, segments=12))
    # Cyan charge strip (controlled energy indicator) along the left top.
    kit.add("Gun_Dark", kit.bevel(kit.box("stripbez", Vector((-half - 0.008, 0.15, -0.16)), (0.016, 0.03, 0.4)), 0.004))
    kit.add("Gun_Glow", kit.box("strip", Vector((-half - 0.014, 0.15, -0.16)), (0.008, 0.012, 0.36)))

    weapon_kit.trigger_group(top_y=-0.24)
    weapon_kit.pistol_grip()

    # ---- Barrel, heat shield, magazine tube ---------------------------------
    kit.add("Gun_Metal", kit.cylinder("barrel", (0, 0.08, -0.68), (0, 0.08, -2.06), 0.072, segments=24))
    shield = kit.prism("shield", [(-0.1, 0.1), (0.1, 0.1), (0.1, 0.16), (0.06, 0.2), (-0.06, 0.2), (-0.1, 0.16)], "z", -1.95, -0.72)
    kit.cut(shield, *weapon_kit.slots("hvent", (0, 0.2, -0.82), (0, 0, -0.09), 12, (0.09, 0.06, 0.04)), kit.cylinder("bore", (0, 0.08, -2.0), (0, 0.08, -0.6), 0.075, segments=24))
    kit.add("Gun_Dark", kit.bevel(shield, 0.008, 2))
    muzzle = kit.cylinder("muzzle", (0, 0.08, -2.02), (0, 0.08, -2.1), 0.085, segments=24)
    kit.cut(muzzle, kit.cylinder("mbore", (0, 0.08, -2.2), (0, 0.08, -1.9), 0.055, segments=20), *[kit.box("mport", Vector((math.cos(math.radians(a)) * 0.085, 0.08 + math.sin(math.radians(a)) * 0.085, -2.06)), (0.04, 0.04, 0.05), (0, 0, a)) for a in (30, 90, 150)])
    kit.add("Gun_Dark", kit.bevel(muzzle, 0.006))
    kit.add("Gun_Metal", kit.cylinder("tube", (0, -0.11, -0.68), (0, -0.11, -1.86), 0.062, segments=20))
    cap = kit.cylinder("tubecap", (0, -0.11, -1.86), (0, -0.11, -1.94), 0.07, segments=20)
    kit.add("Gun_Accent", kit.bevel(cap, 0.01, 2))
    clamp = kit.prism("clamp", [(-0.09, -0.19), (0.09, -0.19), (0.1, 0.12), (0.06, 0.16), (-0.06, 0.16), (-0.1, 0.12)], "z", -1.8, -1.72)
    kit.cut(clamp, kit.cylinder("c1", (0, 0.08, -1.9), (0, 0.08, -1.6), 0.073, segments=20), kit.cylinder("c2", (0, -0.11, -1.9), (0, -0.11, -1.6), 0.063, segments=20))
    kit.add("Gun_Dark", kit.bevel(clamp, 0.008, 2))

    # ---- Pump (Pump group: rides the tube) ----------------------------------
    pump = kit.prism(
        "pump",
        [(-0.1, -0.22), (0.1, -0.22), (0.125, -0.17), (0.125, -0.04), (0.09, 0.01), (-0.09, 0.01), (-0.125, -0.04), (-0.125, -0.17)],
        "z",
        -1.5,
        -0.88,
    )
    kit.cut(pump, kit.cylinder("pbore", (0, -0.11, -1.6), (0, -0.11, -0.8), 0.064, segments=20), *[kit.box("prib", Vector((s * 0.125, -0.11, -0.96 - i * 0.07)), (0.03, 0.16, 0.025)) for s in (-1, 1) for i in range(8)])
    kit.add("Pump_Polymer", kit.bevel(pump, 0.014, 2))
    for z in (-0.88, -1.5):
        kit.add("Pump_Accent", kit.bevel(kit.prism("pband", [(-0.105, -0.23), (0.105, -0.23), (0.13, -0.17), (0.13, -0.04), (0.095, 0.02), (-0.095, 0.02), (-0.13, -0.04), (-0.13, -0.17)], "z", z - 0.02, z + 0.02), 0.006))
    kit.add("Pump_Metal", kit.cylinder("rail", (0.05, -0.04, -0.7), (0.05, -0.04, -1.0), 0.012, segments=8))

    # ---- Sights: ghost ring and bead -----------------------------------------
    for side in (-1, 1):
        ear = kit.prism("ear", [(0.06, 0.2), (0.05, 0.38), (0.02, 0.4), (-0.03, 0.37), (-0.04, 0.2)], "x", side * 0.07 - 0.012, side * 0.07 + 0.012)
        kit.add("Gun_Dark", kit.bevel(ear, 0.006, 2))
    ringsight = kit.cylinder("ghost", (0, AIM[1], 0.012), (0, AIM[1], -0.012), 0.06, segments=24)
    kit.cut(ringsight, kit.cylinder("ghosthole", (0, AIM[1], 0.05), (0, AIM[1], -0.05), 0.04, segments=24))
    kit.add("Gun_Dark", kit.bevel(ringsight, 0.004))
    kit.add("Gun_Dark", kit.bevel(kit.box("ghostbase", Vector((0, 0.235, 0.0)), (0.16, 0.07, 0.08)), 0.008, 2))
    bead_post = kit.prism("beadpost", [(-1.94, 0.2), (-1.96, 0.27), (-2.0, 0.27), (-2.02, 0.2)], "x", -0.02, 0.02)
    kit.add("Gun_Dark", kit.bevel(bead_post, 0.005))
    kit.add("Gun_Glow", kit.cylinder("bead", (0, AIM[1] - 0.04, -1.98), (0, AIM[1] - 0.04 + 0.001, -1.98), 0.016, segments=12))
    kit.add("Gun_Glow", kit.ring("beadring", Vector((0, AIM[1] - 0.04, -1.98)), (0, 0, 1), 0.016, 0.009, 12, 6))

    # ---- Stock ---------------------------------------------------------------
    stock = kit.prism("stock", [(0.34, 0.14), (0.34, -0.14), (0.7, -0.3), (1.02, -0.4), (1.02, 0.04), (0.9, 0.08), (0.52, 0.12)], "x", -0.09, 0.09)
    kit.cut(stock, kit.prism("shole", [(0.52, 0.04), (0.52, -0.08), (0.78, -0.22), (0.86, -0.22), (0.86, 0.0)], "x", -0.2, 0.2))
    kit.add("Gun_Polymer", kit.bevel(stock, 0.014, 2))
    cheek = kit.prism("cheek", [(0.52, 0.12), (0.9, 0.08), (0.92, 0.12), (0.56, 0.16)], "x", -0.095, 0.095)
    kit.add("Gun_Body", kit.bevel(cheek, 0.01, 2))
    pad = kit.box("pad", Vector((0, -0.18, 1.05)), (0.19, 0.46, 0.07))
    kit.cut(pad, *[kit.box("padrib", Vector((0, -0.36 + i * 0.05, 1.09)), (0.22, 0.015, 0.02)) for i in range(8)])
    kit.add("Gun_Rubber", kit.bevel(pad, 0.02, 2, 30))

    # ---- Moving parts and screen ---------------------------------------------
    bolt = kit.box("bolt", Vector((half - 0.045, 0.06, -0.25)), (0.035, 0.08, 0.24))
    kit.add("Bolt_Metal", kit.bevel(bolt, 0.006))
    COUNTER = weapon_kit.counter_bezel(-half, 0.02, 0.18)

    # Loading shell (Mag group): sits in the loading port, the hand brings it in.
    kit.add("Mag_Shell", kit.cylinder("lshell", (0, -0.25, -0.24), (0, -0.25, -0.52), 0.03, segments=12))
    kit.add("Mag_Brass", kit.cylinder("lbase", (0, -0.25, -0.2), (0, -0.25, -0.24), 0.033, segments=12))


def main():
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default="assets/models")
    parser.add_argument("--render", action="store_true")
    parser.add_argument("--no-bake", action="store_true")
    parser.add_argument("--samples", type=int, default=24)
    parser.add_argument("--shots", nargs="*")
    args = parser.parse_args(argv)
    os.makedirs(args.out, exist_ok=True)

    kit.reset_scene()
    body, accent = (0.12, 0.055, 0.025), (0.85, 0.52, 0.02)
    weapon_kit.define_standard_looks(body=body, accent=accent, wear=0.6)
    pbr.define_look("Shell", (0.45, 0.035, 0.03), metallic=0.0, roughness=0.5, grime=0.3)
    weapon_kit.define_arm_looks()
    fallback = {
        "Body": kit.material("Body", body, 0.25, 0.45),
        "Accent": kit.material("Accent", accent, 0.1, 0.38),
        "Dark": kit.material("Dark", (0.018, 0.02, 0.024), 0.75, 0.36),
        "Polymer": kit.material("Polymer", (0.022, 0.024, 0.028), 0.0, 0.62),
        "Metal": kit.material("Metal", (0.32, 0.33, 0.35), 1.0, 0.3),
        "Glow": kit.material("Glow", (0.3, 0.9, 1.0), 0, 0.3, ((0.2, 0.85, 1.0), 10)),
        "Rubber": kit.material("Rubber", (0.016, 0.016, 0.018), 0, 0.85),
        "Brass": kit.material("Brass", (0.6, 0.38, 0.1), 1.0, 0.3),
        "Shell": kit.material("Shell", (0.45, 0.035, 0.03), 0, 0.5),
        "Glove": kit.material("Glove", (0.05, 0.055, 0.065), 0, 0.78),
        "Sleeve": kit.material("Sleeve", (0.03, 0.045, 0.09), 0, 0.85),
        "Armor": kit.material("Armor", (0.06, 0.07, 0.09), 0.1, 0.45),
    }
    gun()
    viewmodel_arms.arms(LEFT_HAND, wrap=0.68, left_group="Pump")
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
        "Trigger": (0, -0.24, -0.09),
    }
    finals, marker_objs, fbx = weapon_kit.export_weapon("Breaker", fallback, markers, args.out, samples=args.samples, bake=not args.no_bake)
    weapon_kit.report("Breaker", finals, os.path.join(args.out, "Breaker_report.md"))
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(os.path.join(args.out, "Breaker.blend")))
    print("Wrote", fbx)
    if args.render:
        import weapon_preview

        weapon_preview.render(os.path.join(args.out, "Breaker"), marker_objs, AIM, shots=args.shots)


if __name__ == "__main__":
    main()
