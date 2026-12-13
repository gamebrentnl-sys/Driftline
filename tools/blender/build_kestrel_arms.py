"""
build_kestrel_arms.py - Kestrel's first-person hands and forearms, separate
from any weapon, following the arms convention agreed with the viewmodel code
(docs/VIEWMODEL_ARMS.md, "v2"):

    Model ReplicatedStorage.DriftlineAssets.Arms.Kestrel
      RightHand_<Look>, RightForearm_<Look>, LeftHand_<Look>, LeftForearm_<Look>
      Marker_RightPalm     grip centre of the right hand
      Marker_RightPalmFwd  1 stud along the axis the fingers wrap around (= weapon forward)
      Marker_RightPalmUp   1 stud towards the back of the hand
      Marker_RightWrist    forearm pivot (where the forearm meets the glove cuff)
      Marker_RightElbow    end of the forearm (aim this at the shoulder point)
      ... same for Left; plus Marker_Root/Front/Top for scale, like every FBX.

Hand frame (design coordinates, studs): origin = grip centre, -Z = wrap axis
(weapon forward), +Y = back of the hand. Right hand: wrapped round a
0.17 x 0.2 grip, index finger forward along the trigger. Left hand: cupped
round a 0.34 wide handguard. The right hand is built at x = +2, the left at
x = -2, so the two never overlap in the file; markers carry the real frames.

Run:
    python tools/blender/build_kestrel_arms.py --out assets/models --render
"""

import argparse
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402, I001
from mathutils import Vector  # noqa: E402

import driftline_kit as kit  # noqa: E402

LOOKS = {
    "Glove": ("#2B2F36", 0.0, 0.75, 0),
    "Sleeve": ("#1B2A4A", 0.0, 0.85, 0),
    "Armor": ("#2E3238", 0.15, 0.42, 0),
    "Accent": ("#F0B03C", 0.1, 0.38, 0),
    "Energy": ("#3FD8FF", 0.0, 0.3, 14),
    "Trim": ("#D9DEE5", 0.05, 0.45, 0),
    "Rubber": ("#15171B", 0.0, 0.9, 0),
}


def _srgb(hex_value):
    hex_value = hex_value.lstrip("#")
    out = []
    for i in (0, 2, 4):
        c = int(hex_value[i : i + 2], 16) / 255
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return tuple(out)


def hand(side, origin, grip_half_w, grip_half_h, trigger_finger):
    """side: "Right" or "Left". Builds in a mirrored frame for Left (x -> -x)."""
    s = 1 if side == "Right" else -1
    ox, oy, oz = origin

    def P(x, y, z):
        return (ox + s * x, oy + y, oz + z)

    H, F = side + "Hand", side + "Forearm"
    w, h = grip_half_w, grip_half_h
    back_y = h + 0.1

    # Back of the hand and palm block, sitting on top of the grip.
    kit.add(H + "_Glove", kit.bevel(kit.box("palm", Vector(P(0.02, h + 0.05, 0.03)), (0.27, 0.11, 0.34)), 0.05, 3, 30))
    # Segmented low-profile knuckle guard (graphite polymer).
    for i, z in enumerate((-0.1, -0.03, 0.04)):
        kit.add(H + "_Armor", kit.bevel(kit.box("knuckle", Vector(P(0.04, back_y + 0.01, z)), (0.22, 0.035, 0.06)), 0.012, 2, 30))
    # Gold pull tab on the cuff.
    kit.add(H + "_Accent", kit.bevel(kit.box("tab", Vector(P(0.0, back_y - 0.01, 0.24)), (0.07, 0.03, 0.08)), 0.01, 1, 30))

    # Fingers wrap over the +x side of the grip and under it.
    fingers = [(-0.12, 0.034), (-0.04, 0.036), (0.04, 0.034), (0.11, 0.03)]
    for idx, (z, r) in enumerate(fingers):
        if trigger_finger and idx == 0:
            # Index finger forward along the trigger.
            pts = [P(0.12, h + 0.02, -0.12), P(0.15, h - 0.08, -0.24), P(0.12, -0.02, -0.34), P(0.08, -0.06, -0.38)]
            kit.add(H + "_Glove", kit.tube("index", pts, r, 8, taper=0.8))
            continue
        pts = [
            P(0.12, h + 0.03, z),
            P(w + 0.06, h - 0.02, z),
            P(w + 0.07, -h * 0.4, z),
            P(w * 0.5, -h - 0.05, z),
            P(-w * 0.35, -h - 0.04, z + 0.01),
        ]
        kit.add(H + "_Glove", kit.tube("finger", pts, r, 8, taper=0.8))
    # Grip pads on the finger tips (lighter, touch-sensitive).
    # Thumb on the -x side.
    thumb = [P(-0.1, h + 0.02, 0.1), P(-w - 0.05, h - 0.06, 0.0), P(-w - 0.05, -0.04, -0.09), P(-w + 0.01, -0.08, -0.15)]
    kit.add(H + "_Glove", kit.tube("thumb", thumb, 0.04, 8, taper=0.85))

    # Cuff and forearm (forearm runs back along +z from the wrist).
    wrist = P(0.0, h + 0.02, 0.24)
    elbow = P(0.05 * 1, h + 0.06, 1.65)
    kit.add(H + "_Rubber", kit.smooth(kit.cylinder("cuff", P(0.0, h + 0.02, 0.2), P(0.0, h + 0.02, 0.34), 0.115, 0.112, 20)))
    kit.add(F + "_Sleeve", kit.smooth(kit.cylinder("sleeve", wrist, elbow, 0.1, 0.13, 20)))
    # Diagonal ribbed panel on top of the forearm (airflow motif) with bone piping.
    for i in range(5):
        z = 0.55 + i * 0.12
        kit.add(F + "_Sleeve", kit.bevel(kit.box("rib", Vector(P(0.0, h + 0.14 + i * 0.004, z)), (0.11, 0.02, 0.05), (0, 25 * s, 0)), 0.006, 1, 30))
    kit.add(F + "_Trim", kit.smooth(kit.cylinder("piping", P(0.11, h + 0.04, 0.42), P(0.125, h + 0.06, 1.5), 0.01, 0.01, 6)))

    if side == "Left":
        # Crosswind Gate emitter on the outer (-x) side of the left forearm.
        kit.add(F + "_Armor", kit.bevel(kit.box("emitter", Vector(P(0.12, h + 0.04, 0.7)), (0.1, 0.16, 0.6)), 0.03, 2, 30))
        kit.add(F + "_Armor", kit.prism("fin", [(0.45, 0.0), (0.95, 0.0), (1.05, 0.16), (0.6, 0.08)], "x",
                                        min(P(0.165, 0, 0)[0], P(0.185, 0, 0)[0]), max(P(0.165, 0, 0)[0], P(0.185, 0, 0)[0])))
        # Move the fin up to the emitter height.
        fin = kit._groups[F + "_Armor"][-1]
        fin.location = Vector((0, h + 0.1, oz))
        kit.add(F + "_Energy", kit.box("slot", Vector(P(0.175, h + 0.04, 0.7)), (0.012, 0.04, 0.44)))
        kit.add(F + "_Accent", kit.bevel(kit.box("tip", Vector(P(0.12, h + 0.04, 0.39)), (0.11, 0.17, 0.04)), 0.01, 1, 30))
    else:
        # Thin aerodynamic splint on the right forearm.
        kit.add(F + "_Armor", kit.bevel(kit.box("splint", Vector(P(0.1, h + 0.06, 0.75)), (0.05, 0.12, 0.7)), 0.02, 2, 30))

    return [
        kit.marker(side + "Palm", P(0, 0, 0)),
        kit.marker(side + "PalmFwd", P(0, 0, -1)),
        kit.marker(side + "PalmUp", P(0, 1, 0)),
        kit.marker(side + "Wrist", wrist),
        kit.marker(side + "Elbow", elbow),
    ]


def render(path, hidden):
    import preview

    scene = bpy.context.scene
    for obj in hidden:
        obj.hide_render = True
    preview._setup(scene)
    scene.cycles.samples = 40
    # Stand-in grips so the pose reads (not exported).
    for x, (w, h) in ((2, (0.085, 0.1)), (-2, (0.17, 0.1))):
        grip = kit.box("Grip", Vector((x, 0, -0.2)), (2 * w, 2 * h, 1.2))
        grip.data.transform(kit.DESIGN_TO_BLENDER)
        mat = bpy.data.materials.new("GripMat")
        mat.use_nodes = True
        mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.3, 0.3, 0.32, 1)
        grip.data.materials.append(mat)
    for name, loc, target in (
        ("_right", preview._design(3.4, 0.9, -1.3), preview._design(2, 0.05, 0.3)),
        ("_left", preview._design(-3.4, 0.9, -1.3), preview._design(-2, 0.05, 0.3)),
    ):
        preview._camera(scene, loc, target, 50)
        base, ext = os.path.splitext(path)
        scene.render.filepath = os.path.abspath(base + name + ext)
        bpy.ops.render.render(write_still=True)
        print("Rendered", scene.render.filepath)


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
    markers = hand("Right", (2, 0, 0), 0.085, 0.1, True)
    markers += hand("Left", (-2, 0, 0), 0.17, 0.1, False)
    finals = kit.bake_groups(materials)
    markers += [kit.marker("Root", (0, 0, 0)), kit.marker("Front", (0, 0, -1)), kit.marker("Top", (0, 1, 0))]
    objects = finals + markers
    kit.to_blender_space(objects)
    kit.smart_uv(finals)

    report = kit.triangle_report(finals)
    total = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in finals)
    print(report)
    print(f"  {'TOTAL':<22} {total:>6} tris in {len(finals)} meshes")
    with open(os.path.join(args.out, "KestrelArms_report.txt"), "w") as f:
        f.write(report + f"\n  {'TOTAL':<22} {total:>6} tris in {len(finals)} meshes\n")
    fbx = os.path.join(args.out, "KestrelArms.fbx")
    kit.export_fbx(fbx, objects)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(os.path.join(args.out, "KestrelArms.blend")))
    print("Wrote", fbx)
    if args.render:
        os.makedirs(args.renders, exist_ok=True)
        render(os.path.join(args.renders, "KestrelArms.png"), markers)


if __name__ == "__main__":
    main()
