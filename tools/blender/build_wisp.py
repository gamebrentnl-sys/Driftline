"""
build_wisp.py - Driftline's Wisp SMG first-person viewmodel (gun + gloved arms).

Halcyon Dynamics "Wisp SM-3": compact, fast-firing personal defence weapon.
Graphite hard-anodised receiver, cyan-painted hand stops, straight polymer
magazine with a round-count window, vented heat-sink barrel shroud, folding
wire stock and an original hex-framed reflex sight with a cyan holo dot.

Run like build_kestrel.py:
    python tools/blender/build_wisp.py --out assets/models [--render] [--no-bake]
"""

import argparse
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402

import driftline_kit as kit  # noqa: E402
import viewmodel_arms  # noqa: E402
import weapon_kit  # noqa: E402

AIM = (0, 0.36, -0.3)  # holo dot on the reflex lens
MUZZLE = (0, 0.03, -1.3)
EJECT = (0.125, 0.09, -0.26)
MAG_GRAB = (-0.02, -0.62, -0.42)
LEFT_HAND = (-0.02, -0.2, -0.9)
CHARGE = (-0.16, 0.1, -0.62)
TRIGGER = (0, -0.26, -0.09)
COUNTER = None  # set in gun()


def gun():
    global COUNTER
    W = 0.24
    half = W / 2
    fix = []

    # ---- Receiver (Body: graphite) -----------------------------------------
    upper = kit.prism(
        "upper",
        [(0.3, -0.12), (0.3, 0.1), (0.24, 0.17), (-0.5, 0.17), (-0.62, 0.12), (-0.72, 0.02), (-0.74, -0.12)],
        "x",
        -half,
        half,
    )
    cuts = []
    for side in (-1, 1):
        x = side * half
        cuts.append(kit.box("seam", Vector((x, 0.05, -0.3)), (0.016, 0.01, 0.7)))
        cuts.append(kit.box("seam", Vector((x, -0.03, -0.5)), (0.016, 0.15, 0.01)))
        cuts.append(kit.box("flank", Vector((x + side * 0.012, 0.165, -0.25)), (0.05, 0.05, 0.9), (0, 0, side * 45)))
        cuts += weapon_kit.slots("vent", (x, 0.11, -0.52), (0, 0, -0.055), 3, (0.04, 0.03, 0.028))
    cuts.append(kit.box("eject", Vector((half, 0.09, -0.26)), (0.07, 0.07, 0.22)))
    cuts.append(kit.box("slot", Vector((-half, 0.1, -0.6)), (0.05, 0.03, 0.22)))
    kit.cut(upper, *cuts)
    kit.bevel(upper, 0.013, 2, 35)
    marks = [
        weapon_kit.engrave("mark", "WISP SM-3", (-half, -0.02, -0.12), 0.045, "-x"),
        weapon_kit.engrave("mark", "HALCYON DYNAMICS", (-half, -0.085, -0.2), 0.026, "-x"),
    ]
    for side in (-1, 1):
        for z, y in ((0.2, -0.05), (-0.62, 0.0), (-0.42, 0.11)):
            weapon_kit.fastener(fix, "Gun_Dark", (side * half, y, z), (side, 0, 0), 0.016)
    kit.cut(upper, *marks, *fix)
    kit.add("Gun_Body", upper)

    # Cyan hand-stop panels on both sides.
    for side in (-1, 1):
        x0 = side * half
        panel = kit.prism(
            "panel",
            [(-0.36, -0.1), (-0.36, 0.04), (-0.4, 0.08), (-0.66, 0.08), (-0.7, 0.0), (-0.7, -0.1)],
            "x",
            x0 if side > 0 else x0 - 0.02,
            x0 + 0.02 if side > 0 else x0,
        )
        pc = []
        weapon_kit.fastener(pc, "Gun_Dark", (x0 + side * 0.02, -0.03, -0.66), (side, 0, 0), 0.012)
        pc += [kit.box("prib", Vector((x0 + side * 0.02, -0.02, -0.42 - i * 0.05)), (0.02, 0.12, 0.012)) for i in range(4)]
        kit.cut(panel, *pc)
        kit.bevel(panel, 0.007, 2)
        kit.add("Gun_Accent", panel)

    # ---- Lower and magwell (Polymer) ---------------------------------------
    lower = kit.prism("lower", [(0.28, -0.12), (0.24, -0.25), (0.02, -0.25), (-0.26, -0.28), (-0.6, -0.28), (-0.66, -0.12)], "x", -half + 0.015, half - 0.015)
    kit.cut(lower, kit.box("magwell", Vector((0, -0.28, -0.43)), (0.14, 0.12, 0.25)))
    kit.bevel(lower, 0.012, 2)
    kit.add("Gun_Polymer", lower)
    flare = kit.prism("flare", [(-0.28, -0.26), (-0.58, -0.26), (-0.6, -0.32), (-0.26, -0.32)], "x", -0.085, 0.085)
    kit.cut(flare, kit.box("flarein", Vector((0, -0.3, -0.43)), (0.135, 0.2, 0.25)))
    kit.bevel(flare, 0.008, 2)
    kit.add("Gun_Dark", flare)
    weapon_kit.trigger_group()
    weapon_kit.pistol_grip()

    # ---- Barrel shroud (Dark, vented heat sink) and compensator ------------
    shroud = kit.cylinder("shroud", (0, 0.03, -0.7), (0, 0.03, -1.12), 0.085, segments=16)
    sc = []
    for k in range(6):
        a = math.radians(k * 60 + 30)
        for j in range(3):
            sc.append(kit.box("svent", Vector((math.cos(a) * 0.085, 0.03 + math.sin(a) * 0.085, -0.8 - j * 0.1)), (0.06, 0.06, 0.06), (0, 0, k * 60 + 30)))
    kit.cut(shroud, *sc)
    kit.bevel(shroud, 0.006)
    kit.add("Gun_Dark", shroud)
    kit.add("Gun_Metal", kit.cylinder("barrel", (0, 0.03, -0.72), (0, 0.03, -1.18), 0.04, segments=16))
    comp = kit.prism("comp", [(-0.05, -0.04), (0.05, -0.04), (0.065, -0.01), (0.065, 0.08), (0.05, 0.1), (-0.05, 0.1), (-0.065, 0.08), (-0.065, -0.01)], "z", -1.3, -1.14)
    kit.cut(comp, kit.cylinder("bore", (0, 0.03, -1.35), (0, 0.03, -1.1), 0.022, segments=12), *[kit.box("cport", Vector((0, 0.09, -1.18 - i * 0.04)), (0.04, 0.05, 0.018)) for i in range(3)])
    kit.bevel(comp, 0.007, 2)
    kit.add("Gun_Dark", comp)
    # Front hand stop (Accent) under the shroud.
    stop = kit.prism("stop", [(-0.74, -0.12), (-0.78, -0.12), (-0.84, -0.24), (-0.8, -0.26), (-0.74, -0.2)], "x", -0.05, 0.05)
    kit.bevel(stop, 0.01, 2)
    kit.add("Gun_Accent", stop)

    # ---- Top rail and original hex reflex sight -----------------------------
    rail = kit.prism("rail", [(-0.055, 0.17), (0.055, 0.17), (0.055, 0.195), (0.04, 0.21), (-0.04, 0.21), (-0.055, 0.195)], "z", -0.55, 0.15)
    kit.cut(rail, *[kit.box("tooth", Vector((0, 0.21, 0.1 - i * 0.07)), (0.14, 0.03, 0.028), (30, 0, 0)) for i in range(10)])
    kit.bevel(rail, 0.005)
    kit.add("Gun_Dark", rail)
    base = kit.prism("sightbase", [(0.0, 0.21), (-0.42, 0.21), (-0.4, 0.25), (-0.02, 0.25)], "x", -0.075, 0.075)
    kit.bevel(base, 0.008, 2)
    kit.add("Gun_Dark", base)
    # Hex window frame (outer hex minus inner hex), centred on the aim line.
    cy, cz = AIM[1], AIM[2]

    def hexagon(r):
        return [(math.cos(math.radians(30 + 60 * k)) * r, cy + math.sin(math.radians(30 + 60 * k)) * r) for k in range(6)]

    frame = kit.prism("hexframe", hexagon(0.15), "z", cz - 0.02, cz + 0.05)
    kit.cut(frame, kit.prism("hexwin", hexagon(0.118), "z", cz - 0.1, cz + 0.1), kit.box("hexbase", Vector((0, cy - 0.2, cz)), (0.4, 0.12, 0.3)))
    kit.bevel(frame, 0.008, 2)
    kit.add("Gun_Body", frame)
    kit.add("Gun_Dark", kit.bevel(kit.box("hexfoot", Vector((0, 0.24, cz + 0.015)), (0.14, 0.06, 0.08)), 0.008))
    kit.add("Gun_Accent", kit.bevel(kit.box("emitter", Vector((0, 0.26, cz + 0.12)), (0.05, 0.03, 0.06)), 0.006))
    lens = kit.prism("lens", hexagon(0.12), "z", cz - 0.004, cz + 0.004)
    kit.add("Gun_Glass", lens)
    kit.add("Gun_Glow", kit.cylinder("holodot", (0, cy, cz - 0.006), (0, cy, cz - 0.01), 0.009, segments=12))

    # ---- Folding wire stock --------------------------------------------------
    for side in (-1, 1):
        kit.add("Gun_Metal", kit.tube("strut", [(side * 0.06, 0.06, 0.28), (side * 0.065, 0.04, 0.6), (side * 0.06, -0.02, 0.88)], 0.018, 8))
    kit.add("Gun_Dark", kit.bevel(kit.box("hinge", Vector((0, 0.03, 0.31)), (0.18, 0.12, 0.06)), 0.01, 2))
    butt = kit.prism("butt", [(0.86, 0.08), (0.92, 0.08), (0.94, -0.28), (0.88, -0.3), (0.84, -0.12)], "x", -0.085, 0.085)
    kit.bevel(butt, 0.012, 2)
    kit.add("Gun_Polymer", butt)
    pad = kit.box("pad", Vector((0, -0.11, 0.95)), (0.15, 0.34, 0.04))
    kit.bevel(pad, 0.015, 2)
    kit.add("Gun_Rubber", pad)

    # ---- Moving parts ---------------------------------------------------------
    bolt = kit.box("bolt", Vector((half - 0.04, 0.09, -0.26)), (0.03, 0.055, 0.2))
    kit.cut(bolt, *[kit.box("bnotch", Vector((half - 0.022, 0.09, -0.2 - i * 0.06)), (0.02, 0.06, 0.02)) for i in range(2)])
    kit.add("Bolt_Metal", kit.bevel(bolt, 0.005))
    knob = kit.prism("knob", [(-0.56, 0.08), (-0.56, 0.12), (-0.6, 0.13), (-0.66, 0.12), (-0.66, 0.08)], "x", -half - 0.07, -half - 0.005)
    kit.add("Charge_Accent", kit.bevel(knob, 0.007, 2))

    # Ammo screen bezel (left rear) and markings.
    COUNTER = weapon_kit.counter_bezel(-half, 0.02, 0.12)

    # ---- Straight magazine (Mag group) ---------------------------------------
    mag = kit.prism("mag", [(-0.31, -0.2), (-0.55, -0.2), (-0.56, -0.82), (-0.3, -0.82)], "x", -0.065, 0.065)
    mc = [kit.box("mrib", Vector((s * 0.065, -0.34 - i * 0.1, -0.43)), (0.02, 0.025, 0.2)) for s in (-1, 1) for i in range(4)]
    mc.append(kit.box("mwin", Vector((-0.065, -0.52, -0.43)), (0.02, 0.36, 0.04)))
    kit.cut(mag, *mc)
    kit.add("Mag_Polymer", kit.bevel(mag, 0.012, 2))
    mbase = kit.prism("mbase", [(-0.29, -0.81), (-0.57, -0.81), (-0.58, -0.88), (-0.28, -0.88)], "x", -0.08, 0.08)
    kit.add("Mag_Accent", kit.bevel(mbase, 0.01, 2))
    kit.add("Mag_Glow", kit.box("mglow", Vector((-0.06, -0.52, -0.43)), (0.008, 0.34, 0.026)))
    kit.add("Mag_Brass", kit.cylinder("round", (0, -0.2, -0.33), (0, -0.2, -0.53), 0.024, segments=10))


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
    body, accent = (0.035, 0.04, 0.047), (0.04, 0.45, 0.75)
    weapon_kit.define_standard_looks(body=body, accent=accent, wear=0.4)
    weapon_kit.define_arm_looks()
    fallback = {
        "Body": kit.material("Body", body, 0.3, 0.4),
        "Accent": kit.material("Accent", accent, 0.1, 0.38),
        "Dark": kit.material("Dark", (0.018, 0.02, 0.024), 0.75, 0.36),
        "Polymer": kit.material("Polymer", (0.022, 0.024, 0.028), 0.0, 0.62),
        "Metal": kit.material("Metal", (0.32, 0.33, 0.35), 1.0, 0.3),
        "Glow": kit.material("Glow", (0.3, 0.9, 1.0), 0, 0.3, ((0.2, 0.85, 1.0), 10)),
        "Glass": kit.material("Glass", (0.5, 0.75, 0.85), 0, 0.05),
        "Rubber": kit.material("Rubber", (0.016, 0.016, 0.018), 0, 0.85),
        "Brass": kit.material("Brass", (0.6, 0.38, 0.1), 1.0, 0.3),
        "Glove": kit.material("Glove", (0.05, 0.055, 0.065), 0, 0.78),
        "Sleeve": kit.material("Sleeve", (0.03, 0.045, 0.09), 0, 0.85),
        "Armor": kit.material("Armor", (0.06, 0.07, 0.09), 0.1, 0.45),
    }
    glass = fallback["Glass"].node_tree.nodes.get("Principled BSDF")
    glass.inputs["Transmission Weight"].default_value = 1.0
    gun()
    viewmodel_arms.arms(LEFT_HAND, wrap=0.75)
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
    finals, marker_objs, fbx = weapon_kit.export_weapon("Wisp", fallback, markers, args.out, samples=args.samples, bake=not args.no_bake)
    weapon_kit.report("Wisp", finals, os.path.join(args.out, "Wisp_report.md"))
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(os.path.join(args.out, "Wisp.blend")))
    print("Wrote", fbx)
    if args.render:
        import weapon_preview

        weapon_preview.render(os.path.join(args.out, "Wisp"), marker_objs, AIM, shots=args.shots)


if __name__ == "__main__":
    main()
