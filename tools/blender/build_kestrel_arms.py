"""
build_kestrel_arms.py - Kestrel's first-person hands and forearms, separate
from any weapon, following the arms convention agreed with the viewmodel code
(docs/VIEWMODEL_ARMS.md, "v2"):

    Model ReplicatedStorage.DriftlineAssets.Arms.Kestrel
      RightHand_<Look>, RightForearm_<Look>, LeftHand_<Look>, LeftForearm_<Look>
      Marker_RightPalm     palm centre (optional reference)
      Marker_RightWrist    forearm pivot (where the forearm meets the glove cuff)
      Marker_RightElbow    end of the forearm (aim this at the shoulder point)
      ... same for Left; plus Marker_Root/Front/Top for scale, like every FBX.

Pose (revised with the weapons thread): both hands are authored directly in
weapon design space on the furniture every Driftline gun shares (studs, grip
top at the origin, -Z forward, Y up). Right hand around the pistol grip
(palm ~ (0, -0.25, 0.11), index on the trigger), forearm back to RIGHT_ELBOW.
Left hand cupping a 0.35-wide handguard from below with its palm at LEFT_PALM
(the game moves it to each weapon's Marker_LeftHand), forearm to LEFT_ELBOW.
The game aims each forearm from Marker_<Side>Wrist at its shoulder point.
The hand pose itself is the shared one from build_kestrel.py.

Run:
    python tools/blender/build_kestrel_arms.py --out assets/models --render
"""

import argparse
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402, I001
from mathutils import Matrix, Vector  # noqa: E402

import driftline_kit as kit  # noqa: E402

# Weapon design space, shared with every Driftline gun (weapon_kit.py):
# grip top at the origin, -Z forward, Y up.
RIGHT_PALM = (0, -0.25, 0.11)
RIGHT_ELBOW = (0.5, -0.95, 1.25)
LEFT_PALM = (-0.02, -0.24, 0.0)  # the game moves it to each weapon's Marker_LeftHand
LEFT_ELBOW = (-0.55, -0.95, 0.94)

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


def _forearm_frame(wrist, elbow, outward_x):
    """Matrix whose local +Z runs wrist -> elbow and local +X points to the
    arm's outer side (world +X for the right arm, -X for the left)."""
    wrist, elbow = Vector(wrist), Vector(elbow)
    z = (elbow - wrist).normalized()
    x = Vector((outward_x, 0, 0))
    x = (x - z * x.dot(z)).normalized()
    y = z.cross(x).normalized()
    m = Matrix((x, y, z)).transposed().to_4x4()
    return Matrix.Translation(wrist) @ m, (elbow - wrist).length


def _local(obj, frame):
    obj.data.transform(frame)
    return obj


def forearm(side, wrist, elbow):
    s = 1 if side == "Right" else -1
    F = side + "Forearm"
    frame, length = _forearm_frame(wrist, elbow, s)
    # Sleeve, gold-tabbed glove cuff, ribbed airflow panel, bone piping.
    kit.add(F + "_Sleeve", kit.smooth(_local(kit.cylinder("sleeve", (0, 0, 0.08), (0, 0, length), 0.095, 0.125, 20), frame)))
    kit.add(side + "Hand_Rubber", kit.smooth(_local(kit.cylinder("cuff", (0, 0, -0.03), (0, 0, 0.12), 0.108, 0.106, 20), frame)))
    kit.add(side + "Hand_Accent", kit.bevel(_local(kit.box("tab", Vector((0, 0.11, 0.06)), (0.06, 0.03, 0.07)), frame), 0.01, 1, 30))
    for i in range(5):
        z = 0.32 + i * 0.1
        rib = kit.box("rib", Vector((0, 0.108 + i * 0.003, z)), (0.1, 0.02, 0.045), (0, 25 * s, 0))
        kit.add(F + "_Sleeve", kit.bevel(_local(rib, frame), 0.006, 1, 30))
    kit.add(F + "_Trim", kit.smooth(_local(kit.cylinder("piping", (0.1, 0.03, 0.2), (0.12, 0.04, length - 0.15), 0.01, 0.01, 6), frame)))
    if side == "Left":
        # Crosswind Gate emitter on the outer side of the left forearm.
        kit.add(F + "_Armor", kit.bevel(_local(kit.box("emitter", Vector((0.12, 0.02, 0.5)), (0.09, 0.15, 0.55)), frame), 0.03, 2, 30))
        kit.add(F + "_Armor", kit.bevel(_local(kit.box("fin", Vector((0.17, 0.1, 0.62)), (0.025, 0.08, 0.36), (25, 0, 0)), frame), 0.008, 1, 30))
        kit.add(F + "_Energy", _local(kit.box("slot", Vector((0.168, 0.02, 0.5)), (0.012, 0.04, 0.4)), frame))
        kit.add(F + "_Accent", kit.bevel(_local(kit.box("tip", Vector((0.12, 0.02, 0.21)), (0.1, 0.16, 0.035)), frame), 0.01, 1, 30))
    else:
        kit.add(F + "_Armor", kit.bevel(_local(kit.box("splint", Vector((0.1, 0.05, 0.5)), (0.045, 0.11, 0.6)), frame), 0.02, 2, 30))
    return [kit.marker(side + "Wrist", tuple(Vector(wrist))), kit.marker(side + "Elbow", tuple(Vector(elbow)))]


def hands():
    """Pose: the shared viewmodel hand pose from build_kestrel.py (weapon design
    space), regrouped as <Side>Hand_<Look>."""
    import build_kestrel as pose

    pose.LEFT_HAND = LEFT_PALM
    right_wrist = pose.right_hand()
    left_wrist = pose.left_hand()
    for old, new in (("RightArm_", "RightHand_"), ("LeftArm_", "LeftHand_")):
        for group in [g for g in list(kit._groups) if g.startswith(old)]:
            kit._groups.setdefault(new + group[len(old) :], []).extend(kit._groups.pop(group))
    return right_wrist, left_wrist


def render(path, hidden):
    import preview

    scene = bpy.context.scene
    for obj in hidden:
        obj.hide_render = True
    preview._setup(scene)
    scene.cycles.samples = 40
    # Stand-in pistol grip and handguard so the pose reads (not exported).
    mat = bpy.data.materials.new("GripMat")
    mat.use_nodes = True
    mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.25, 0.26, 0.28, 1)
    for name, center, size, rot in (
        ("Grip", (0, -0.22, 0.08), (0.17, 0.46, 0.2), (-19, 0, 0)),
        ("Guard", (-0.02, -0.03, -0.1), (0.35, 0.26, 0.9), (0, 0, 0)),
    ):
        obj = kit.box(name, Vector(center), size, rot)
        obj.data.transform(kit.DESIGN_TO_BLENDER)
        obj.data.materials.append(mat)
    for name, loc, target in (
        ("_right", preview._design(1.6, 0.3, -0.9), preview._design(0.1, -0.3, 0.3)),
        ("_left", preview._design(-1.6, -0.9, -0.9), preview._design(-0.1, -0.3, 0.2)),
    ):
        preview._camera(scene, loc, target, 45)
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
    right_wrist, left_wrist = hands()
    markers = forearm("Right", right_wrist, RIGHT_ELBOW)
    markers += forearm("Left", left_wrist, LEFT_ELBOW)
    markers += [kit.marker("RightPalm", RIGHT_PALM), kit.marker("LeftPalm", LEFT_PALM)]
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
