"""
build_calibration.py - the W0 calibration receiver (spec 09 section 6.6).

A 1.2-stud receiver block that exercises every pipeline v2 feature: two-view
shape, chamfered top, inset panels (brand colour floor), a slot row, 6 screws,
stencil text, a knurl patch, a T-rail, an emissive window and a revolved
barrel stub. It is not a weapon; it proves the pipeline before W1-W3.

The same block can also be built with the v1 tools (kit.prism + kit.bevel +
procedural bake) for the before/after comparison.

Run (bpy 5 via `uv pip install bpy`):
    python tools/blender/build_calibration.py --pipeline v2 [--size 4096] [--render]
    python tools/blender/build_calibration.py --pipeline v1 --render
    python tools/blender/build_calibration.py --compare      (needs both renders)

Outputs:
    assets/renders/weapons/Calibration_*.jpg   review renders, contact sheet,
                                               silhouette strip, v1-vs-v2 image
    assets/models/Calibration_report.md        report v2 + render metrics
    build/calibration/                         FBX, 4K textures, bake maps,
                                               RGBA renders (not committed)
"""

import argparse
import json
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "art"))

import bpy  # noqa: E402,I001
from mathutils import Vector  # noqa: E402

import driftline_kit as kit  # noqa: E402
import hardsurface as hs  # noqa: E402
import weapon_kit  # noqa: E402

REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
RENDERS = os.path.join(REPO, "assets", "renders", "weapons")
MODELS = os.path.join(REPO, "assets", "models")
WORK = os.path.join(REPO, "build", "calibration")

# Calibration geometry (design coords, studs). Receiver spans z +0.36 .. -0.84.
SIDE = [(0.36, -0.06), (0.36, 0.1), (0.28, 0.2), (-0.7, 0.2), (-0.84, 0.12), (-0.84, -0.12), (-0.2, -0.12), (-0.12, -0.06)]
TOP = [(0.36, -0.1), (0.36, 0.1), (0.2, 0.13), (-0.84, 0.12), (-0.84, -0.12), (0.2, -0.13)]
X_SIDE = -0.1255  # -x face around the panel (top view tapers 0.13 -> 0.12)
MARKERS = {
    "Root": (0, 0, 0),
    "Front": (0, 0, -1),
    "Top": (0, 1, 0),
    "Aim": (0, 0.29, 0.1),
    "Muzzle": (0, 0.04, -1.32),
    "LeftHand": (-0.02, -0.16, -0.7),
}
SCREWS = [(-0.62, 0.135), (-0.24, 0.135), (-0.62, -0.095), (-0.24, -0.095), (0.12, 0.13), (0.12, -0.03)]


def build_v2():
    hs.reset()
    rec = hs.Part("receiver", material="GunmetalAnodised")
    rec.two_view(side=SIDE, top=TOP)
    rec.chamfer_top(0.03)
    # Brand-colour panels both sides (navy floor, raised lip).
    rec.inset_panel("-x", (-0.68, -0.08, -0.18, 0.11), depth=0.012, lip=0.004, material="VantaNavy", surface=X_SIDE)
    rec.inset_panel("+x", (-0.68, -0.08, -0.18, 0.11), depth=0.012, lip=0.004, material="VantaNavy", surface=-X_SIDE)
    # Emissive readout window, rear left.
    rec.inset_panel("-x", (0.02, 0.02, 0.2, 0.075), depth=0.012, lip=0.0, material="Emit", surface=-0.129, corner=0.006)
    # Slot row under the rail (LOW too: 0.024 wide, 0.015 deep).
    rec.cut(hs.slot_row((-0.12, 0.155, -0.74), (0, 0, 0.075), 4, 0.05, 0.024, 0.015, face="-x"))
    # Small lightening slots on the right (HIGH only: 0.012 wide).
    rec.cut(hs.slot_row((0.12, 0.155, -0.74), (0, 0, 0.06), 6, 0.035, 0.012, 0.006, face="+x"))
    rec.edges(radius=0.014, small=0.005, small_below=0.06)

    # Screws (6) on the left side: counterbores on the HIGH, heads as floaters.
    for z, y in SCREWS:
        rec.cut(hs.cylinder((X_SIDE + 0.006, y, z), (X_SIDE - 0.05, y, z), 0.0215, segments=24, min_width=0.043, depth=0.006, low=False))
        hs.floater(rec, hs.screw_torx_like(0.016) if z > 0 else hs.screw_hex(0.016), at=(X_SIDE + 0.004, y, z), normal=(-1, 0, 0), material="DarkSteel")
    # Stencil text on the navy panel + a gold witness plate + chevron.
    hs.floater(rec, hs.stencil_text("KR-CAL  01", 0.045), at=(X_SIDE + 0.0125, 0.045, -0.43), normal=(-1, 0, 0), material="StencilOffWhite", under="VantaNavy")
    hs.floater(rec, hs.stencil_text("VANTA ARMS", 0.026), at=(X_SIDE + 0.0125, -0.02, -0.43), normal=(-1, 0, 0), material="StencilOffWhite", under="VantaNavy")
    hs.floater(rec, hs.label_plate(0.2, 0.036), at=(X_SIDE, -0.04, 0.12), normal=(-1, 0, 0), material="VantaGold")
    hs.floater(rec, hs.chevron_mark(0.06, stroke=0.016), at=(0.0, 0.2015, -0.76), normal=(0, 1, 0), up=(0, 0, -1), material="VantaGold")
    hs.floater(rec, hs.vent_grille(0.12, 0.05, bars=5), at=(X_SIDE, -0.035, -0.5), normal=(-1, 0, 0), material="DarkSteel")

    # Rear polymer block with a knurled rubber pad.
    pad = hs.Part("rear_block", material="BlackPolymer", detail_side="-x")
    pad.two_view(side=[(0.5, -0.05), (0.5, 0.08), (0.34, 0.12), (0.34, -0.07)], top=[(0.5, -0.09), (0.5, 0.09), (0.34, 0.11), (0.34, -0.11)])
    pad.edges(radius=0.012, small=0.005)
    hs.floater(pad, hs.knurl_patch(0.11, 0.1), at=(-0.1, 0.02, 0.42), normal=(-1, 0, 0), material="Rubber")
    hs.floater(pad, hs.knurl_patch(0.11, 0.1), at=(0.1, 0.02, 0.42), normal=(1, 0, 0), material="Rubber")

    # Rail on top (teeth are HIGH-only by size).
    rail = hs.Part("rail", material="DarkSteel")
    solid, teeth = hs.rail(0.22, -0.66, 0.198)
    rail.solid(solid)
    rail.cut(teeth)
    rail.edges(radius=0.006, small=0.003, small_below=0.04)

    # Barrel stub (revolved), crown in bare steel, gold selector knob.
    barrel = hs.Part("barrel", material="DarkSteel")
    barrel.revolve([(0.0, 0.0), (0.075, 0.0), (0.075, 0.06), (0.058, 0.08), (0.058, 0.4), (0.0, 0.4)], (0, 0.04, -0.82))
    barrel.edges(radius=0.008, small=0.008)
    crown = hs.Part("crown", material="BareSteel")
    crown.revolve([(0.0, -0.02), (0.052, -0.02), (0.052, 0.0), (0.064, 0.0), (0.064, 0.08), (0.03, 0.08), (0.0, 0.08)], (0, 0.04, -1.22))
    crown.edges(radius=0.006, small=0.006)
    knob = hs.Part("selector", material="VantaGold", hero=True)
    knob.revolve([(0.0, 0.0), (0.04, 0.0), (0.04, 0.034), (0.03, 0.042), (0.0, 0.042)], (-0.1, 0.07, 0.29), axis_dir=(-1, 0, 0), segments=24)
    knob.edges(radius=0.005, small=0.005)

    lows, highs = hs.build_all()
    return lows, highs


def build_v1():
    """Same block with the v1 tools: one side profile extruded, flat bevels,
    procedural bake (driftline_pbr) - the 'toy' look W0 replaces."""
    import driftline_pbr as pbr

    weapon_kit.define_standard_looks((0.018, 0.045, 0.13), (0.85, 0.52, 0.02))
    body = kit.prism("rec", SIDE, "x", -0.13, 0.13)
    cutters = [kit.box("panel", Vector((s * 0.13, 0.015, -0.43)), (0.024, 0.19, 0.5)) for s in (-1, 1)]
    cutters += [kit.box("win", Vector((-0.13, 0.0475, 0.11)), (0.024, 0.055, 0.18))]
    cutters += weapon_kit.slots("slot", (-0.13, 0.155, -0.74), (0, 0, 0.075), 4, (0.03, 0.024, 0.05))
    for z, y in SCREWS:
        weapon_kit.fastener(cutters, "Gun_Dark", (-0.13, y, z), (-1, 0, 0), 0.016)
    cutters.append(weapon_kit.engrave("txt", "KR-CAL  01", (-0.13, 0.045, -0.43), 0.045))
    kit.cut(body, *cutters)
    kit.bevel(body, 0.012, 2)
    kit.add("Gun_Body", body)
    for s in (-1, 1):
        kit.add("Gun_Accent", kit.bevel(kit.box("plate", Vector((s * 0.122, 0.015, -0.43)), (0.012, 0.18, 0.48)), 0.004))
    kit.add("Gun_Polymer", kit.bevel(kit.prism("blk", [(0.5, -0.05), (0.5, 0.08), (0.34, 0.12), (0.34, -0.07)], "x", -0.1, 0.1), 0.01, 2))
    kit.add("Gun_Dark", kit.bevel(kit.prism("rail", [(-0.06, 0.198), (0.06, 0.198), (0.06, 0.248), (-0.06, 0.248)], "z", -0.66, 0.22), 0.006))
    kit.add("Gun_Dark", kit.cylinder("barrel", (0, 0.04, -0.82), (0, 0.04, -1.22), 0.058, segments=24))
    kit.add("Gun_Metal", kit.cylinder("crown", (0, 0.04, -1.22), (0, 0.04, -1.30), 0.064, segments=24))
    kit.add("Gun_Glow", kit.box("glow", Vector((-0.125, 0.0475, 0.11)), (0.01, 0.05, 0.17)))
    fallback = {k: kit.material(k, (0.2, 0.2, 0.2)) for k in ("Body", "Accent", "Dark", "Polymer", "Metal", "Rubber")}
    fallback["Glow"] = kit.material("Glow", (0.3, 0.9, 1.0), 0, 0.3, ((0.2, 0.85, 1.0), 6))
    finals = kit.bake_groups(fallback)
    gun = [o for o in finals if not o.name.endswith("Glow")]
    pbr.atlas_uv(gun)
    tex = os.path.join(WORK, "v1")
    os.makedirs(tex, exist_ok=True)
    pbr.bake_set("CalibrationV1_Gun", gun, lambda o: o.name.split("_", 1)[1], tex, 2048, 16)
    kit.to_blender_space(finals)
    return finals


def main():
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    ap = argparse.ArgumentParser()
    ap.add_argument("--pipeline", choices=["v1", "v2"], default="v2")
    ap.add_argument("--size", type=int, default=2048, help="2048 for the calibration block (see PIPELINE_V2.md); guns use 4096")
    ap.add_argument("--render", action="store_true")
    ap.add_argument("--samples", type=int, default=64)
    ap.add_argument("--scale", type=float, default=1.0, help="render resolution scale (1 = 1920x1080)")
    ap.add_argument("--compare", action="store_true", help="only build the v1-vs-v2 comparison image")
    ap.add_argument("--renders-only", action="store_true", help="re-render from build/calibration/Calibration.blend")
    args = ap.parse_args(argv)
    os.makedirs(WORK, exist_ok=True)
    os.makedirs(RENDERS, exist_ok=True)
    if args.compare:
        compare()
        return

    import weapon_preview as wp

    kit.reset_scene()
    t0 = time.time()
    w, h = int(1920 * args.scale), int(1080 * args.scale)
    if args.pipeline == "v1":
        build_v1()
        if args.render:
            wp.render_v2("CalibrationV1", os.path.join(WORK, "v1_renders"), os.path.join(WORK, "v1_work"), rigs=["neutral"],
                         shots=["side", "3q", "detail_receiver"], samples=args.samples, width=w, height=h)
        print(f"v1 done in {time.time() - t0:.0f}s")
        return

    if args.renders_only:
        bpy.ops.wm.open_mainfile(filepath=os.path.join(WORK, "Calibration.blend"))
        markers = [o for o in bpy.data.objects if o.name.startswith("Marker_")]
        md = render_and_measure(wp, markers, w, h, args.samples, None)
        report = os.path.join(MODELS, "Calibration_report.md")
        if os.path.exists(report):
            text = open(report).read()
            head = text.split("## Render metrics")[0].rstrip()
            with open(report, "w") as f:
                f.write(head + "\n\n## Render metrics (spec 09 section 4.6)\n\n" + md + "\n")
        return

    lows, highs = build_v2()
    t_build = time.time() - t0
    result = weapon_kit.export_weapon_v2(
        "Calibration",
        lows,
        highs,
        MARKERS,
        WORK,
        "Calibration",
        size=args.size,
        texture_dir=os.path.join(WORK, "textures"),
        work_dir=os.path.join(WORK, "_work"),
        compose_options=dict(
            contacts=[((-0.1, 0.02, 0.42), 0.12), ((0.1, 0.02, 0.42), 0.12), ((-0.13, -0.05, -0.7), 0.1)],
            exposure_points=[((0, 0.04, -1.3), 0.12), ((0, -0.12, -0.84), 0.1)],
        ),
    )
    result["seconds"]["build"] = t_build
    stats_path = os.path.join(WORK, "_work", "Calibration_stats.json")
    with open(stats_path, "w") as f:
        json.dump(dict(stats=result["stats"], density=result["density"], bake=result["bake"], meshes=result["meshes"],
                       seconds=result["seconds"], fbx_mb=result["fbx_mb"]), f, indent=2, default=str)
    metrics_md = None
    if args.render:
        metrics_md = render_and_measure(wp, result["markers"], w, h, args.samples, result)
    weapon_kit.report_v2(result, os.path.join(MODELS, "Calibration_report.md"), metrics=metrics_md)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(WORK, "Calibration.blend"))
    print(f"v2 done in {time.time() - t0:.0f}s")


def render_and_measure(wp, marker_objs, w, h, samples, result):
    import weapon_metrics

    rr = wp.render_v2("Calibration", RENDERS, os.path.join(WORK, "_work"), hidden=marker_objs, aim=MARKERS["Aim"],
                      markers=MARKERS, samples=samples, width=w, height=h)
    wp.contact_sheet("Calibration", rr["pngs"], os.path.join(RENDERS, "Calibration_contact.jpg"))
    sil = [rr["pngs"][("neutral", "side")]]
    v1_side = os.path.join(WORK, "v1_work", "CalibrationV1_neutral_side.png")
    if os.path.exists(v1_side):
        sil.append(v1_side)
    weapon_metrics.silhouette_strip(sil, os.path.join(RENDERS, "Calibration_silhouette.png"))
    res, md = weapon_metrics.evaluate(os.path.join(WORK, "_work", "Calibration_renders.json"), None, sil if len(sil) > 1 else None)
    with open(os.path.join(WORK, "_work", "Calibration_metrics.json"), "w") as f:
        json.dump(res, f, indent=2)
    with open(os.path.join(WORK, "_work", "Calibration_metrics.md"), "w") as f:
        f.write(md + "\n")
    print(md)
    return md


def compare():
    """Side-by-side v1 vs v2 (same block, same neutral rig and cameras)."""
    from PIL import Image, ImageDraw

    rows = []
    for shot in ("side", "3q", "detail_receiver"):
        a = os.path.join(WORK, "v1_work", f"CalibrationV1_neutral_{shot}.png")
        b = os.path.join(WORK, "_work", f"Calibration_neutral_{shot}.png")
        if not (os.path.exists(a) and os.path.exists(b)):
            continue
        pair = []
        for p in (a, b):
            img = Image.open(p).convert("RGBA")
            base = Image.new("RGBA", img.size, (128, 130, 134, 255))
            base.alpha_composite(img)
            pair.append(base.convert("RGB").resize((960, 540), Image.LANCZOS))
        row = Image.new("RGB", (1920, 540))
        row.paste(pair[0], (0, 0))
        row.paste(pair[1], (960, 0))
        d = ImageDraw.Draw(row)
        d.text((12, 10), f"v1 (prism + flat bevel + procedural bake) / {shot}", fill=(255, 255, 255))
        d.text((972, 10), f"v2 (two-view + HIGH->LOW bake + composer) / {shot}", fill=(255, 255, 255))
        rows.append(row)
    sheet = Image.new("RGB", (1920, 540 * len(rows)))
    for i, r in enumerate(rows):
        sheet.paste(r, (0, i * 540))
    out = os.path.join(RENDERS, "Calibration_v1_vs_v2.jpg")
    q = 90
    while True:
        sheet.save(out, quality=q, optimize=True)
        if os.path.getsize(out) <= 600 * 1024 or q <= 60:
            break
        q -= 5
    print("Wrote", out)


if __name__ == "__main__":
    main()
