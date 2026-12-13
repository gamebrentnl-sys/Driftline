"""
glove_hero.py - hero asset 3: Kestrel's first-person gloves (docs/benchmark/HERO_ASSETS.md).

Builds on the v3 skinned arms (tools/blender/build_kestrel_arms_v3.py: CC0 base,
39-bone rig, skin weights, hand poses, sleeve, bracer) and replaces what read as
weak in the v3 close-ups:

    * the four loose knuckle bricks -> a moulded knuckle plate per hand: a thin
      base plate that follows the glove plus four raised, pillowed pads
    * plain finger backs -> a raised pad on every proximal phalanx and the thumb,
      each rigid to its own finger bone so it bends with the finger
    * an open cuff -> a wrap-around wrist strap (the gold pull tab sits on it)
    * one shared 1024 set -> 2048, with the gloves weighted up in the atlas
    * colours lifted a step: Roblox renders the v3 values close to black
      (lesson from the Kestrel round 4 read)

The rig, bone names, markers and hand poses are unchanged, so the runtime
(SkinnedArms, HandPoses, ClipPlayer) works on it as is.

Run (container, bpy venv; once: python -I tools/blender/fetch_cc0_base.py):

    .venv/bin/python tools/hero/glove_hero.py            # bake + renders (~15 min on 4 CPUs)
    .venv/bin/python tools/hero/glove_hero.py --no-bake  # clay preview

Outputs: assets/models/hero/GloveHero.fbx (+ report), renders in /tmp/glove_hero/renders.
"""

import argparse
import math
import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.normpath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(REPO, "tools", "blender"))

import bpy  # noqa: E402, F401, I001  (bpy before bmesh)
import bmesh  # noqa: E402
from mathutils import Vector  # noqa: E402

import build_kestrel_arms_v3 as v3  # noqa: E402
import human_base as hb  # noqa: E402

NAME = "GloveHero"
FINGERS4 = ("index", "middle", "ring", "pinky")

# Lifted one step from v3 (spec 5.3 values read near-black in Roblox).
LOOKS = dict(v3.LOOKS)
LOOKS.update(
    {
        "GloveBack": ("#565A57", 0.72, 0.0),
        "GlovePalm": ("#34343A", 0.85, 0.0),
        "GloveTips": ("#6A6F78", 0.58, 0.0),
        "GloveCuff": ("#454A52", 0.62, 0.0),
        "Knuckle": ("#4A505A", 0.46, 0.0),
        "Strap": ("#2F3238", 0.74, 0.0),
        "Sleeve": ("#2B3B5C", 0.80, 0.0),
        "SleeveRib": ("#2B3B5C", 0.82, 0.0),
        "Bracer": ("#3A3F47", 0.42, 0.6),
    }
)


def hand_shell(bvh, centre, u, v, n, ulen, vlen, lift, thick, rows=7, cols=9, round_u=0.55, round_v=0.55, taper=0.0):
    """A pillowed pad that hugs the surface under it. u/v span the pad, n points
    away from the surface. Rays go down -n from above, so the pad follows the
    glove's curvature; the top is domed toward its border. Returns a bmesh."""
    bm = bmesh.new()
    outer, inner = [], []
    for i in range(rows):
        a = 2 * i / (rows - 1) - 1
        row_o, row_i = [], []
        for j in range(cols):
            b = 2 * j / (cols - 1) - 1
            q = centre + u * (a * ulen / 2) + v * (b * vlen / 2 * (1 - taper * (1 - a) / 2))
            p, _ = v3._surface_point(bvh, q + n * 0.25, -n, 0.25)
            dome = (1 - round_u * abs(a) ** 4) * (1 - round_v * abs(b) ** 4)
            row_i.append(bm.verts.new(p + n * lift))
            row_o.append(bm.verts.new(p + n * (lift + thick * dome)))
        outer.append(row_o)
        inner.append(row_i)
    for i in range(rows - 1):
        for j in range(cols - 1):
            bm.faces.new((outer[i][j], outer[i][j + 1], outer[i + 1][j + 1], outer[i + 1][j]))
            bm.faces.new((inner[i][j], inner[i + 1][j], inner[i + 1][j + 1], inner[i][j + 1]))
    ring = [(0, j) for j in range(cols)] + [(i, cols - 1) for i in range(1, rows)]
    ring += [(rows - 1, j) for j in range(cols - 2, -1, -1)] + [(i, 0) for i in range(rows - 2, 0, -1)]
    for k in range(len(ring)):
        a, b = ring[k], ring[(k + 1) % len(ring)]
        bm.faces.new((outer[a[0]][a[1]], inner[a[0]][a[1]], inner[b[0]][b[1]], outer[b[0]][b[1]]))
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    return bm


def _perp(v, axis):
    return (v - axis * v.dot(axis)).normalized()


def hand_parts(h, frames, gbvh, side):
    """Knuckle plate, finger pads and wrist strap for one hand."""
    heads = hb.joint_heads(h)
    fingers, palm, _ = hb.hand_frame(h, side)
    back = -hb._v(tuple(palm)).normalized()
    fdir = hb._v(tuple(fingers)).normalized()
    knuckles = [hb._v(heads[f"{f}_01_{side}"]) for f in FINGERS4]
    line = _perp(knuckles[3] - knuckles[0], fdir)
    span = (knuckles[3] - knuckles[0]).length
    parts = []
    # Knuckle plate: thin base over the four knuckles, then a raised pad on each.
    centre = sum(knuckles, Vector()) / 4 - fdir * 0.03
    parts.append((hand_shell(gbvh, centre, fdir, line, back, 0.085, span + 0.05, 0.002, 0.006, rows=6, cols=12, round_u=0.8, round_v=0.8), f"hand_{side}", "Knuckle"))
    for i, k in enumerate(knuckles):
        nb = [knuckles[j] for j in (i - 1, i + 1) if 0 <= j < 4]
        spacing = sum((k - x).length for x in nb) / len(nb)
        c = k - fdir * 0.028
        parts.append((hand_shell(gbvh, c, fdir, line, back, 0.05, spacing * 0.78, 0.0065, 0.011), f"hand_{side}", "Knuckle"))
    # Back-of-hand armour panel over the metacarpals, dark like the strap.
    wrist = hb._v(heads[f"hand_{side}"])
    mid = sum(knuckles, Vector()) / 4
    c = wrist.lerp(mid, 0.5)
    parts.append((hand_shell(gbvh, c, fdir, line, back, (mid - wrist).length * 0.55, span * 0.95, 0.003, 0.011, rows=8, cols=10, round_u=0.75, round_v=0.75, taper=0.3), f"hand_{side}", "Strap"))
    # Finger pads on the proximal phalanges (rigid to the finger bone).
    for f in (*FINGERS4, "thumb"):
        seg = "02" if f == "thumb" else "01"
        a = hb._v(heads[f"{f}_{seg}_{side}"])
        b = hb._v(heads[f"{f}_0{int(seg) + 1}_{side}"])
        d = (b - a).normalized()
        n = _perp(back, d)
        w = _perp(d.cross(n), d)
        length = (b - a).length
        width = 0.042 if f != "pinky" else 0.034
        if f == "thumb":
            # The thumb's back faces away from the palm across the hand.
            n = _perp(n + w * (0.6 if side == "r" else -0.6), d)
            w = _perp(d.cross(n), d)
            width = 0.046
        parts.append((hand_shell(gbvh, a.lerp(b, 0.52), d, w, n, length * 0.62, width, 0.003, 0.008, rows=5, cols=6), f"{f}_{seg}_{side}", "Knuckle"))
    # Wrist strap around the cuff band (skin weights, like the cuff).
    fr = frames[side]
    bm, _ = v3._shell(gbvh, fr, -0.085, -0.048, fr.perp(back), 105, 0.001, 0.0065, rows=4, cols=20, taper=0.0, chamfer=0.4)
    parts.append((bm, None, "Strap"))
    return parts


def run(do_bake=True, do_render=True, samples=32):
    out = "/tmp/glove_hero"
    rdir = os.path.join(out, "renders")
    os.makedirs(rdir, exist_ok=True)
    # Point the v3 builder at the hero setup.
    v3.NAME = NAME
    v3.LOOKS = LOOKS
    v3.TEXTURE_SIZE = 2048
    v3.UV_WEIGHT["Arms_Glove"] = 2.1
    v3.ARMOR_MATERIALS = ["Knuckle", "Tab", "Bracer", "Strap"]
    # Rest pose: put the left palm on the hero Kestrel's Marker_LeftHand (the guard
    # sits 5 cm lower than the old gun's); the runtime IK targets that marker anyway.
    w = v3.FIT["l"]["wrist"]
    v3.FIT["l"]["wrist"] = (w[0] - 0.014, w[1] - 0.054, w[2] - 0.023)
    v3.WEAPON_FBX = os.path.join(REPO, "assets", "models", "hero", "KestrelHero.fbx")
    base_make_armor = v3.make_armor
    v3.make_armor = lambda h, frames, glove, sleeve: base_make_armor(h, frames, glove, sleeve, hand_parts=hand_parts)
    # HandPoses.luau is owned by v3; the rig is the same, so do not rewrite it here.
    v3.write_hand_poses = lambda *a, **k: None
    bake_fn = v3.bake
    v3.bake = lambda objects, out_dir: bake_fn(objects, out_dir, size=2048, samples=16)
    v3.build(out, do_bake=do_bake, do_render=do_render, render_dir=rdir, samples=samples)
    dest = os.path.join(REPO, "assets", "models", "hero")
    shutil.copy(os.path.join(out, f"{NAME}.fbx"), dest)
    shutil.copy(os.path.join(out, f"{NAME}_report.txt"), dest)
    print("copied to", dest)


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    ap = argparse.ArgumentParser()
    ap.add_argument("--no-bake", action="store_true")
    ap.add_argument("--no-render", action="store_true")
    ap.add_argument("--samples", type=int, default=32)
    a = ap.parse_args(argv)
    run(not a.no_bake, not a.no_render, a.samples)
