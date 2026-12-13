"""
build_kestrel.py - Kestrel AR v3 (Vanta Arms KR-7), weapon pipeline v2 (spec 09, task W1).

Rebuilt on tools/blender/hardsurface.py: every part is a recipe built twice (HIGH for the
bakes, LOW for the game), one 4K Gun texture set, custom normals in the FBX.

Run (bpy 5 via `uv pip install bpy numpy pillow`):
    python tools/blender/build_kestrel.py --blockout            # LOW only, flat colours, ~1-2 min
    python tools/blender/build_kestrel.py --out assets/models   # full build: bakes + textures + FBX
    python tools/blender/build_kestrel.py --out assets/models --render
    python tools/blender/build_kestrel.py --renders-only        # re-render build/kestrel/Kestrel.blend

Outputs (see docs/weapons/PIPELINE_V2.md):
    assets/models/Kestrel.fbx, Kestrel_report.md, textures/Kestrel_Gun_*.png
    assets/renders/weapons/Kestrel_*.jpg, Kestrel_sheet.png, Kestrel_contact.jpg
    build/kestrel/                      bake maps, RGBA renders, .blend (git-ignored)

Design coordinates: studs, X right, Y up, the gun points -Z, root at the top of the
pistol grip. The markers are the contract with the game (and with the hands spec): they
stay within 0.01 stud of the v2 values. The arms are no longer part of this FBX (the hero
arms come from DriftlineAssets.Arms.<Legend>, spec 10); viewmodel_arms.py remains only as
the fallback for the Wisp and Breaker until W2/W3.
"""

import argparse
import json
import math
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
WORK = os.path.join(REPO, "build", "kestrel")

# ---------------------------------------------------------------------------
# Markers (the contract). Values of v2 (build_kestrel.py before W1) unchanged.
# ---------------------------------------------------------------------------
AIM = (0, 0.355, 0.0)  # centre of the rear aperture, lined up with the front post
MUZZLE = (0, 0.04, -2.24)
EJECT = (0.14, 0.12, -0.32)
MAG_GRAB = (-0.02, -0.62, -0.62)
LEFT_HAND = (-0.02, -0.24, -1.34)
COUNTER = (-0.148, 0.0, 0.09)
CHARGE = (-0.18, 0.15, -0.64)
TRIGGER = (0, -0.26, -0.09)
# New (spec 09 section 5.2): support fingers' direction and back of the hand, 0.1 stud from
# Marker_LeftHand. For the Kestrel they are the gun axes (forward = -Z, up = +Y) so the hands
# spec's bind pose (Kestrel AR hold) maps to the identity: SkinnedArms.leftFrame stays identity.
LEFT_HAND_FWD = (LEFT_HAND[0], LEFT_HAND[1], LEFT_HAND[2] - 0.1)
LEFT_HAND_UP = (LEFT_HAND[0], LEFT_HAND[1] + 0.1, LEFT_HAND[2])

MARKERS = {
    "Root": (0, 0, 0),
    "Front": (0, 0, -1),
    "Top": (0, 1, 0),
    "Aim": AIM,
    "Muzzle": MUZZLE,
    "Eject": EJECT,
    "MagGrab": MAG_GRAB,
    "LeftHand": LEFT_HAND,
    "LeftHandFwd": LEFT_HAND_FWD,
    "LeftHandUp": LEFT_HAND_UP,
    "Counter": COUNTER,
    "Charge": CHARGE,
    "Trigger": TRIGGER,
}
# v2 values for the report's delta table (new markers have no previous value).
OLD_MARKERS = {k: v for k, v in MARKERS.items() if k not in ("LeftHandFwd", "LeftHandUp")}

# Receiver half width; plates and bezels reference it.
HW = 0.13
GUARD_HW = 0.178  # handguard half width where the support hand sits (0.356 wide, spec 0.33-0.36)

NAVY = "VantaNavy"
GOLD = "VantaGold"
GM = "GunmetalAnodised"
SLITS_LOW = True


def corner_wedges(x_half, y_top, y_bot, size, z0, z1, top=True, bottom=True):
    """Wedge cutters that turn a rectangular section into an octagon (cuts on the
    four long corners, z0..z1)."""
    out = []
    for s in (-1, 1):
        if top:
            pts = [(s * (x_half - size), y_top + 0.3), (s * (x_half - size), y_top), (s * x_half, y_top - size), (s * (x_half + 0.3), y_top - size), (s * (x_half + 0.3), y_top + 0.3)]
            out.append(hs.prism(pts, "z", z0, z1, min_width=size, depth=size))
        if bottom:
            pts = [(s * (x_half - size), y_bot - 0.3), (s * (x_half - size), y_bot), (s * x_half, y_bot + size), (s * (x_half + 0.3), y_bot + size), (s * (x_half + 0.3), y_bot - 0.3)]
            out.append(hs.prism(pts, "z", z0, z1, min_width=size, depth=size))
    return out


def screws(part, items, x, kind="hex", r=0.0135, material="DarkSteel", normal=(-1, 0, 0)):
    """Fasteners standing on the plane x = const (a recess floor): HIGH-only floaters."""
    for z, y in items:
        shape = hs.screw_torx_like(r) if kind == "torx" else hs.screw_hex(r)
        hs.floater(part, shape, at=(x, y, z), normal=normal, material=material)


# ---------------------------------------------------------------------------
# The recipes
# ---------------------------------------------------------------------------


def build_recipes():
    # ===== Upper receiver (primary mass 1) ==================================
    up = hs.Part("upper", group="Gun", look="Body", material=GM)
    up.two_view(
        side=[(0.36, -0.12), (0.36, 0.10), (0.30, 0.17), (0.24, 0.20), (-0.18, 0.20), (-0.24, 0.23), (-0.86, 0.23), (-0.98, 0.15), (-1.04, 0.02), (-1.04, -0.12)],
        top=[(0.36, -0.112), (0.36, 0.112), (0.14, HW), (-0.90, HW), (-1.04, 0.116), (-1.04, -0.116), (-0.90, -HW), (0.14, -HW)],
    )
    up.chamfer_top(0.022, top_y=0.23, x_half=HW, z_range=(-1.0, -0.22))
    up.chamfer_top(0.020, top_y=0.20, x_half=HW, z_range=(-0.2, 0.4))
    up.edges(radius=0.014, small=0.005, small_below=0.06)
    # Left bolted side plate: recessed navy plate with a raised lip, 6 hex screws on the lip.
    up.inset_panel("-x", (-0.74, -0.095, -0.12, 0.105), depth=0.012, lip=0.004, material=NAVY, surface=-HW, corner=0.012)
    # Right: smaller plate behind the ejection port.
    up.inset_panel("+x", (-0.84, -0.095, -0.5, 0.095), depth=0.012, lip=0.004, material=NAVY, surface=HW, corner=0.012)
    # Charging slot (left) and ejection port (right).
    up.cut(hs.box((-HW, 0.152, -0.56), (0.05, 0.032, 0.46), min_width=0.032, depth=0.025))
    up.cut(hs.box((HW, 0.12, -0.32), (0.07, 0.075, 0.27), min_width=0.075, depth=0.035))
    # Ventilation above the right plate (LOW too) and small lightening slots at the rear (HIGH only).
    up.cut(hs.slot_row((HW, 0.165, -0.50), (0, 0, -0.07), 4, 0.05, 0.026, 0.02, face="+x", low=False))
    up.cut(hs.slot_row((HW, 0.04, 0.2), (0, 0.055, 0), 3, 0.05, 0.012, 0.006, face="+x"))
    # Rear scallop: relief cut each side of the rear quarter.
    for s in (-1, 1):
        up.cut(hs.box((s * (HW + 0.045), -0.065, 0.31), (0.1, 0.1, 0.2), (0, s * 22, 0), min_width=0.1, depth=0.05))
    # Screws on the left plate lip (6) and the right plate (4).
    screws(up, [(-0.17, 0.08), (-0.43, 0.08), (-0.69, 0.08), (-0.17, -0.07), (-0.69, -0.07), (-0.43, -0.07)], -HW + 0.012, kind="hex")
    screws(up, [(-0.55, 0.07), (-0.79, 0.07), (-0.55, -0.07), (-0.79, -0.07)], HW - 0.012, kind="torx", normal=(1, 0, 0))
    # Stencils on the navy plate.
    hs.floater(up, hs.stencil_text("KR-7", 0.052), at=(-HW + 0.0125, 0.035, -0.28), normal=(-1, 0, 0), material="StencilOffWhite", under=NAVY)
    hs.floater(up, hs.stencil_text("VANTA ARMS · DL-0427", 0.022), at=(-HW + 0.0125, -0.04, -0.43), normal=(-1, 0, 0), material="StencilOffWhite", under=NAVY)
    hs.floater(up, hs.stencil_text("KESTREL", 0.03), at=(-HW + 0.0125, -0.075, -0.30), normal=(-1, 0, 0), material="StencilOffWhite", under=NAVY)
    hs.floater(up, hs.stencil_text("5.7 FLUX", 0.03), at=(HW - 0.0125, 0.0, -0.67), normal=(1, 0, 0), material="StencilOffWhite", under=NAVY)
    hs.floater(up, hs.chevron_mark(0.05, stroke=0.013), at=(-HW + 0.012, -0.075, -0.60), normal=(-1, 0, 0), up=(0, 0, -1), material=GOLD)
    # Pins and a vent grille on the right (tertiary).
    for z in (-0.12, -0.92):
        hs.floater(up, hs.pin(0.009), at=(-HW, 0.0, z), normal=(-1, 0, 0), material="BareSteel")
    hs.floater(up, hs.vent_grille(0.14, 0.05, bars=5), at=(HW, -0.02, 0.05), normal=(1, 0, 0), material="DarkSteel")

    # Navy top cover over the rear of the receiver (inset panel on +y).
    up.inset_panel("+y", (-0.085, -0.04, 0.085, 0.28), depth=0.01, lip=0.003, material=NAVY, surface=0.20, corner=0.012)

    # ===== Lower receiver + magwell (primary mass 2) ========================
    low = hs.Part("lower", group="Gun", look="Polymer", material="BlackPolymer")
    low.two_view(
        side=[(0.28, -0.12), (0.24, -0.26), (0.02, -0.26), (-0.2, -0.30), (-0.72, -0.30), (-0.78, -0.20), (-0.78, -0.12)],
        top=[(0.28, -0.105), (0.28, 0.105), (-0.2, 0.115), (-0.78, 0.115), (-0.78, -0.115), (-0.2, -0.115)],
    )
    low.cut(hs.box((0, -0.30, -0.47), (0.165, 0.2, 0.31), min_width=0.165, depth=0.1))
    low.cut(hs.slot_row((HW - 0.02, -0.215, -0.30), (0, 0, -0.07), 5, 0.04, 0.016, 0.006, face="+x"))
    low.cut(hs.slot_row((-HW + 0.02, -0.215, -0.30), (0, 0, -0.07), 5, 0.04, 0.016, 0.006, face="-x"))
    low.edges(radius=0.012, small=0.005)
    hs.floater(low, hs.stencil_text("DL-0427-A", 0.02), at=(-0.115, -0.2, 0.0), normal=(-1, 0, 0), material="StencilOffWhite", under="BlackPolymer")
    # Flared magwell mouth: bevelled lip.
    flare = hs.Part("magwell_lip", group="Gun", look="Dark", material="DarkSteel")
    flare.two_view(
        side=[(-0.3, -0.27), (-0.66, -0.27), (-0.70, -0.335), (-0.26, -0.335)],
        top=[(-0.26, -0.125), (-0.26, 0.125), (-0.70, 0.125), (-0.70, -0.125)],
    )
    flare.cut(hs.prism([(-0.31, -0.2), (-0.64, -0.2), (-0.68, -0.4), (-0.28, -0.4)], "x", -0.087, 0.087, min_width=0.17, depth=0.1))
    flare.edges(radius=0.011, small=0.005)
    # Mag release button (left) and bolt release paddle.
    rel = hs.Part("mag_release", group="Gun", look="Dark", material="DarkSteel")
    rel.solid(hs.prism([(0.04, -0.22), (0.04, -0.17), (0.0, -0.165), (-0.02, -0.22)], "x", -HW - 0.014, -HW + 0.01))
    rel.edges(radius=0.006, small=0.004)
    pad = hs.Part("paddle", group="Gun", look="Dark", material="DarkSteel")
    pad.solid(hs.box((0, -0.29, -0.24), (0.1, 0.02, 0.05)))
    pad.edges(radius=0.006, small=0.004)

    # ===== Selector (gold tip) on the left, ambidextrous right ==============
    for s in (-1, 1):
        sel = hs.Part("selector_pivot" + ("L" if s < 0 else "R"), group="Gun", look="Dark", material="DarkSteel")
        sel.revolve([(0.0, 0.0), (0.03, 0.0), (0.03, 0.016), (0.022, 0.022), (0.0, 0.022)], (s * (HW - 0.005), -0.15, 0.12), axis_dir=(s, 0, 0), segments=24)
        sel.edges(radius=0.006, small=0.005)
        lever = hs.Part("selector_lever" + ("L" if s < 0 else "R"), group="Gun", look="Accent", material=GOLD, hero=(s < 0))
        lever.solid(hs.prism([(0.145, -0.15), (0.115, -0.135), (0.07, -0.14), (0.07, -0.165), (0.115, -0.17)], "x", s * (HW + 0.014) - (0.008 if s < 0 else -0.0), s * (HW + 0.014) + (0.0 if s < 0 else 0.008)))
        lever.edges(radius=0.004, small=0.003)

    # ===== Trigger guard =====================================================
    guard = hs.Part("trigger_guard", group="Gun", look="Dark", material="DarkSteel")
    guard.solid(hs.prism([(0.0, -0.26), (0.0, -0.42), (-0.22, -0.42), (-0.27, -0.3), (-0.21, -0.3), (-0.18, -0.385), (-0.03, -0.385), (-0.03, -0.26)], "x", -0.032, 0.032))
    guard.edges(radius=0.008, small=0.005)
    trig = hs.Part("trigger", group="Trigger", look="Metal", material="BareSteel")
    trig.solid(hs.prism([(-0.07, -0.26), (-0.075, -0.3), (-0.09, -0.34), (-0.12, -0.37), (-0.115, -0.33), (-0.105, -0.29), (-0.105, -0.26)], "x", -0.017, 0.017))
    trig.edges(radius=0.005, small=0.004)

    # ===== Pistol grip (shared right-hand ergonomics, unchanged shape) =======
    grip = hs.Part("grip", group="Gun", look="Rubber", material="Rubber", organic=True)
    grip.solid(hs.prism([(0.0, -0.24), (0.21, -0.24), (0.32, -0.6), (0.3, -0.665), (0.14, -0.665), (0.1, -0.6), (0.085, -0.53), (0.095, -0.47), (0.07, -0.42), (0.06, -0.35)], "x", -0.085, 0.085))
    for s in (-1, 1):
        for i in range(4):
            grip.cut(hs.box((s * 0.085, -0.33 - i * 0.075, 0.15 + i * 0.022), (0.02, 0.012, 0.22), (-17, 0, 0), low=False))
    grip.edges(radius=0.02, small=0.008)
    for s in (-1, 1):
        hs.floater(grip, hs.knurl_patch(0.1, 0.16), at=(s * 0.0865, -0.42, 0.2), normal=(s, 0, 0), up=(0, 0, 1), material="Rubber")
    back = hs.Part("backstrap", group="Gun", look="Polymer", material="BlackPolymer")
    back.solid(hs.prism([(0.2, -0.25), (0.235, -0.25), (0.345, -0.6), (0.325, -0.672), (0.3, -0.672), (0.32, -0.6)], "x", -0.07, 0.07))
    back.edges(radius=0.01, small=0.005)
    cap = hs.Part("gripcap", group="Gun", look="Dark", material="DarkSteel")
    cap.solid(hs.box((0, -0.675, 0.22), (0.16, 0.025, 0.2), (-17, 0, 0)))
    cap.edges(radius=0.008, small=0.005)

    # ===== Top rail (T-rail, step follows the receiver step) ================
    for nm, z0, z1, y in (("rail_rear", 0.30, -0.2, 0.20), ("rail_main", -0.2, -0.9, 0.23)):
        r = hs.Part(nm, group="Gun", look="Dark", material="DarkSteel")
        solid, teeth = hs.rail(z0, z1, y)
        r.solid(solid)
        r.cut(teeth)
        r.edges(radius=0.006, small=0.003, small_below=0.04)

    # ===== Rear aperture tower (hero detail) ================================
    rbase = hs.Part("rear_sight_base", group="Gun", look="Dark", material="DarkSteel", hero=True)
    rbase.two_view(
        side=[(0.07, 0.25), (0.07, 0.29), (0.04, 0.30), (-0.06, 0.30), (-0.08, 0.27), (-0.08, 0.25)],
        top=[(0.07, -0.085), (0.07, 0.085), (-0.08, 0.075), (-0.08, -0.075)],
    )
    rbase.edges(radius=0.008, small=0.004)
    for s in (-1, 1):
        wing = hs.Part("sight_wing" + ("L" if s < 0 else "R"), group="Gun", look="Dark", material="DarkSteel", hero=True)
        wing.solid(hs.prism([(0.04, 0.29), (0.03, 0.44), (0.0, 0.46), (-0.04, 0.42), (-0.05, 0.29)], "x", s * 0.075 - 0.012, s * 0.075 + 0.012))
        wing.edges(radius=0.006, small=0.004)
    aperture = hs.Part("aperture", group="Gun", look="Dark", material="DarkSteel", hero=True)
    aperture.solid(hs.cylinder((0, AIM[1], 0.012), (0, AIM[1], -0.012), 0.062, segments=32))
    aperture.cut(hs.cylinder((0, AIM[1], 0.05), (0, AIM[1], -0.05), 0.03, segments=24, min_width=0.06, depth=0.05))
    aperture.edges(radius=0.004, small=0.003)
    stem = hs.Part("aperture_stem", group="Gun", look="Dark", material="DarkSteel", hero=True)
    stem.solid(hs.box((0, 0.305, 0), (0.03, 0.03, 0.022)))
    # elevation dial on the right of the rear base
    dial = hs.Part("elev_dial", group="Gun", look="Dark", material="BareSteel", hero=True)
    dial.revolve([(0.0, 0.0), (0.024, 0.0), (0.024, 0.02), (0.02, 0.024), (0.0, 0.024)], (0.075, 0.27, 0.015), axis_dir=(1, 0, 0), segments=20)
    dial.edges(radius=0.004, small=0.003)
    hs.floater(dial, hs.knurl_patch(0.04, 0.02), at=(0.0985, 0.27, 0.015), normal=(1, 0, 0), material="BareSteel")
    ring = hs.Part("peep_ring", group="Gun", look="Glow", material="Emit")
    ring.solid(hs.cylinder((0, AIM[1], -0.0125), (0, AIM[1], -0.0185), 0.042, segments=24))

    # ===== Front sight tower (hooded, glowing insert) =======================
    tower = hs.Part("front_tower", group="Gun", look="Dark", material="DarkSteel", hero=True)
    tower.two_view(
        side=[(-0.82, 0.23), (-0.86, 0.36), (-0.88, 0.42), (-0.97, 0.42), (-0.99, 0.36), (-1.0, 0.23)],
        top=[(-0.82, -0.075), (-0.82, 0.075), (-1.0, 0.065), (-1.0, -0.065)],
    )
    tower.cut(hs.box((0, 0.37, -0.91), (0.1, 0.1, 0.3), min_width=0.1, depth=0.1))
    tower.edges(radius=0.008, small=0.004)
    post = hs.Part("front_post", group="Gun", look="Dark", material="DarkSteel", hero=True)
    post.solid(hs.box((0, 0.315, -0.915), (0.018, 0.09, 0.02)))
    dot = hs.Part("post_insert", group="Gun", look="Glow", material="Emit")
    dot.solid(hs.box((0, AIM[1] - 0.004, -0.915), (0.02, 0.02, 0.022)))

    # ===== Handguard / shroud (primary mass 3, octagonal, narrows 8 %) ======
    hg = hs.Part("handguard", group="Guard", look="Body", material=GM)
    hg.two_view(
        side=[(-1.0, -0.17), (-1.0, 0.175), (-1.48, 0.175), (-1.56, 0.158), (-1.82, 0.158), (-1.84, 0.13), (-1.84, -0.1), (-1.72, -0.15), (-1.5, -0.17)],
        top=[(-1.0, -0.185), (-1.0, 0.185), (-1.1, GUARD_HW), (-1.55, GUARD_HW), (-1.82, 0.163), (-1.82, -0.163), (-1.55, -GUARD_HW), (-1.1, -GUARD_HW)],
    )
    hg.cut(corner_wedges(0.19, 0.175, -0.17, 0.05, -1.0, -1.82))
    # Chamber under the slits (the coil band lives here) and the barrel bore.
    hg.cut(hs.box((0, 0.03, -1.40), (0.24, 0.15, 0.50), min_width=0.15, depth=0.1))
    # Navy side panels (the visible brand colour), 4 angled slits each showing the coil band.
    for s in (-1, 1):
        face = "-x" if s < 0 else "+x"
        hg.inset_panel(face, (-1.07, -0.115, -1.60, 0.115), depth=0.012, lip=0.004, material=NAVY, surface=s * GUARD_HW, corner=0.014)
        hg.cut(hs.slot_row((s * GUARD_HW, 0.03, -1.24), (0, 0, -0.1), 4, 0.075, 0.034, 0.06, face=face, rotation=18 * s, low=SLITS_LOW))
        screws(hg, [(-1.10, 0.085), (-1.10, -0.085), (-1.57, 0.085), (-1.57, -0.085)], s * (GUARD_HW - 0.012), kind="hex", r=0.012, normal=(s, 0, 0))
    hg.cut(hs.slot_row((0, 0.175, -1.15), (0, 0, -0.08), 6, 0.05, 0.026, 0.03, face="+y", low=False))
    hg.cut(hs.slot_row((0, -0.17, -1.12), (0, 0, -0.09), 6, 0.05, 0.026, 0.02, face="-y", low=False))
    hg.edges(radius=0.012, small=0.005, small_below=0.07)
    hs.floater(hg, hs.stencil_text("FLUX COIL 5.7", 0.024), at=(-GUARD_HW + 0.0118, -0.085, -1.33), normal=(-1, 0, 0), material="StencilOffWhite", under=NAVY)
    hs.floater(hg, hs.chevron_mark(0.04, stroke=0.011), at=(-GUARD_HW + 0.0118, 0.085, -1.52), normal=(-1, 0, 0), up=(0, 0, -1), material=GOLD, under=NAVY)

    # Coil core (dark) and the one cyan coil band.
    core = hs.Part("coil_core", group="Guard", look="Dark", material="DarkSteel")
    core.solid(hs.cylinder((0, 0.02, -1.0), (0, 0.02, -1.82), 0.052, segments=20))
    core.edges(radius=0.004, small=0.004)
    for i in range(3):
        fin = hs.Part(f"coil_fin{i}", group="Guard", look="Metal", material="BareSteel")
        z = -1.19 - i * 0.2
        fin.solid(hs.cylinder((0, 0.02, z), (0, 0.02, z - 0.03), 0.07, segments=24))
        fin.edges(radius=0.004, small=0.003)
    band = hs.Part("coil_band", group="Guard", look="Glow", material="Emit")
    band.solid(hs.cylinder((0, 0.02, -1.30), (0, 0.02, -1.48), 0.056, segments=20))

    # Conduits from the receiver into the shroud (cable floaters on the HIGH only).
    # Front collar.
    collar = hs.Part("collar", group="Gun", look="Dark", material="DarkSteel")
    collar.solid(hs.prism([(-0.13, -0.15), (0.13, -0.15), (0.155, -0.1), (0.155, 0.09), (0.11, 0.15), (-0.11, 0.15), (-0.155, 0.09), (-0.155, -0.1)], "z", -1.88, -1.82))
    collar.cut(hs.cylinder((0, 0.04, -1.95), (0, 0.04, -1.75), 0.058, segments=20, min_width=0.1, depth=0.1))
    collar.edges(radius=0.01, small=0.005)
    for a in (35, 145, 215, 325):
        hs.floater(collar, hs.screw_hex(0.011), at=(0.1 * math.cos(math.radians(a)), 0.04 + 0.1 * math.sin(math.radians(a)), -1.88), normal=(0, 0, -1), material="BareSteel")

    # ===== Barrel and three-chamber muzzle brake =============================
    barrel = hs.Part("barrel", group="Gun", look="Dark", material="DarkSteel")
    barrel.revolve([(0.0, 0.0), (0.052, 0.0), (0.052, 0.22), (0.0, 0.22)], (0, 0.04, -1.84), segments=24)
    for k in range(6):
        a = math.radians(k * 60)
        barrel.cut(hs.box((math.cos(a) * 0.056, 0.04 + math.sin(a) * 0.056, -1.95), (0.025, 0.025, 0.16), (0, 0, k * 60 + 45), min_width=0.025, depth=0.012))
    barrel.edges(radius=0.006, small=0.004)
    brake = hs.Part("brake", group="Gun", look="Dark", material="DarkSteel")
    brake.revolve([(0.0, 0.0), (0.08, 0.0), (0.088, 0.02), (0.088, 0.17), (0.074, 0.2), (0.0, 0.2)], (0, 0.04, -2.04), segments=32)
    brake.cut(hs.cylinder((0, 0.04, -2.3), (0, 0.04, -2.0), 0.03, segments=20, min_width=0.06, depth=0.3))
    for i in range(3):
        brake.cut(hs.box((0, 0.06, -2.095 - i * 0.05), (0.3, 0.07, 0.022), min_width=0.022, depth=0.05))
    brake.cut(hs.box((0, 0.14, -2.12), (0.05, 0.06, 0.1), min_width=0.05, depth=0.05))
    brake.edges(radius=0.009, small=0.005)
    crown = hs.Part("crown", group="Gun", look="Metal", material="BareSteel")
    crown.revolve([(0.03, -0.0), (0.04, 0.0), (0.04, 0.012), (0.03, 0.012)], (0, 0.04, -2.23), segments=20)
    crown.edges(radius=0.003, small=0.003)

    # ===== Skeleton stock (primary mass 4) ===================================
    stock = hs.Part("stock", group="Gun", look="Polymer", material="BlackPolymer")
    stock.two_view(
        side=[(0.34, 0.08), (0.34, -0.12), (0.78, -0.36), (0.98, -0.38), (0.98, -0.02), (0.88, 0.0), (0.5, 0.06)],
        top=[(0.34, -0.085), (0.34, 0.085), (0.98, 0.07), (0.98, -0.07)],
    )
    stock.cut(hs.prism([(0.5, 0.0), (0.5, -0.1), (0.78, -0.26), (0.86, -0.26), (0.86, -0.04)], "x", -0.2, 0.2, min_width=0.1, depth=0.2))
    stock.cut(hs.slot_row((0, -0.32, 0.86), (0, 0, 0.05), 2, 0.3, 0.05, 0.02, face="-y"))
    stock.edges(radius=0.012, small=0.006)
    for s in (-1, 1):
        hs.floater(stock, hs.screw_torx_like(0.012), at=(s * 0.0735, -0.1, 0.62), normal=(s, 0, 0), material="DarkSteel")
        hs.floater(stock, hs.screw_torx_like(0.012), at=(s * 0.0735, -0.28, 0.9), normal=(s, 0, 0), material="DarkSteel")
    riser = hs.Part("cheek_riser", group="Gun", look="Body", material=GM)
    riser.two_view(
        side=[(0.88, 0.0), (0.98, -0.02), (1.0, 0.03), (0.9, 0.055), (0.6, 0.085), (0.5, 0.065)],
        top=[(0.5, -0.09), (0.5, 0.09), (1.0, 0.075), (1.0, -0.075)],
    )
    riser.edges(radius=0.01, small=0.005)
    hs.floater(riser, hs.stencil_text("VANTA", 0.04), at=(0.0, 0.07, 0.75), normal=(0, 1, 0), up=(0, 0, -1), material="StencilOffWhite")
    pad_ = hs.Part("butt_pad", group="Gun", look="Rubber", material="Rubber")
    pad_.solid(hs.box((0, -0.18, 1.01), (0.17, 0.42, 0.06)))
    for i in range(7):
        pad_.cut(hs.box((0, -0.34 + i * 0.05, 1.045), (0.2, 0.015, 0.02), low=False))
    pad_.edges(radius=0.018, small=0.008)
    sling = hs.Part("sling_loop", group="Gun", look="Metal", material="DarkSteel")
    sling.revolve([(0.0, 0.0), (0.035, 0.0), (0.035, 0.014), (0.0, 0.014)], (0.0, -0.42, 0.93), axis_dir=(1, 0, 0), segments=20)
    sling.cut(hs.cylinder((-0.05, -0.42, 0.93), (0.05, -0.42, 0.93), 0.02, segments=16, min_width=0.04, depth=0.1))
    sling.edges(radius=0.004, small=0.003)

    # ===== Ammo bezel (left rear), the game draws the live count on it =======
    bez = hs.Part("counter_bezel", group="Gun", look="Dark", material="DarkSteel")
    bez.solid(hs.box((-HW - 0.012, 0.0, 0.09), (0.024, 0.115, 0.22)))
    bez.cut(hs.box((-HW - 0.026, 0.0, 0.09), (0.02, 0.08, 0.17), min_width=0.08, depth=0.012))
    bez.edges(radius=0.006, small=0.004)

    # ===== Moving parts =======================================================
    bolt = hs.Part("bolt_carrier", group="Bolt", look="Metal", material="BareSteel")
    bolt.solid(hs.box((HW - 0.045, 0.12, -0.32), (0.035, 0.06, 0.24)))
    for i in range(3):
        bolt.cut(hs.box((HW - 0.025, 0.12, -0.26 - i * 0.06), (0.02, 0.07, 0.02), low=True))
    bolt.edges(radius=0.006, small=0.003)
    handle = hs.Part("charge_handle", group="Charge", look="Dark", material=GM)
    handle.solid(hs.prism([(-0.58, 0.115), (-0.58, 0.165), (-0.62, 0.18), (-0.69, 0.17), (-0.69, 0.115)], "x", -HW - 0.09, -HW - 0.02))
    handle.solid(hs.box((-HW + 0.005, 0.14, -0.62), (0.04, 0.026, 0.045)))
    handle.edges(radius=0.008, small=0.004)
    tip = hs.Part("charge_tip", group="Charge", look="Accent", material=GOLD)
    tip.solid(hs.prism([(-0.58, 0.115), (-0.58, 0.165), (-0.62, 0.18), (-0.69, 0.17), (-0.69, 0.115)], "x", -HW - 0.12, -HW - 0.09))
    tip.edges(radius=0.006, small=0.004)

    # ===== Magazine (primary mass 5) =========================================
    mag = hs.Part("mag", group="Mag", look="Polymer", material="BlackPolymer")
    mag.two_view(
        side=[(-0.33, -0.22), (-0.61, -0.22), (-0.655, -0.45), (-0.715, -0.66), (-0.77, -0.82), (-0.47, -0.86), (-0.43, -0.62), (-0.38, -0.4)],
        top=[(-0.33, -0.08), (-0.33, 0.08), (-0.77, 0.08), (-0.77, -0.08)],
    )
    for s in (-1, 1):
        mag.cut(hs.slot_row((s * 0.08, -0.60, -0.58), (0, -0.085, -0.014), 3, 0.2, 0.022, 0.006, face="-x" if s < 0 else "+x", rotation=-8))
    mag.cut(hs.box((-0.08, -0.52, -0.535), (0.02, 0.24, 0.05), (16, 0, 0), min_width=0.05, depth=0.01))
    mag.edges(radius=0.011, small=0.005)
    hs.floater(mag, hs.label_plate(0.2, 0.012), at=(-0.0805, -0.42, -0.515), normal=(-1, 0, 0), material=GOLD, up=(0, 0, 1))
    hs.floater(mag, hs.stencil_text("30", 0.04), at=(-0.0805, -0.62, -0.63), normal=(-1, 0, 0), material="StencilOffWhite", under="BlackPolymer")
    mbase = hs.Part("mag_base", group="Mag", look="Accent", material=GOLD)
    mbase.two_view(
        side=[(-0.44, -0.84), (-0.79, -0.80), (-0.81, -0.90), (-0.45, -0.955)],
        top=[(-0.44, -0.095), (-0.44, 0.095), (-0.81, 0.095), (-0.81, -0.095)],
    )
    for i in range(5):
        mbase.cut(hs.box((0, -0.93, -0.5 - i * 0.06), (0.22, 0.02, 0.02), (8, 0, 0), low=False))
    mbase.edges(radius=0.011, small=0.005)
    for z in (-0.52, -0.74):
        hs.floater(mbase, hs.rivet(0.009), at=(-0.0952, -0.88, z), normal=(-1, 0, 0), material="DarkSteel")
    glass = hs.Part("mag_window", group="Mag", look="Glow", material="Emit")
    glass.solid(hs.box((-0.074, -0.52, -0.535), (0.008, 0.22, 0.034), (16, 0, 0)))
    rnd = hs.Part("top_round", group="Mag", look="Brass", material="Brass")
    rnd.solid(hs.cylinder((0, -0.2, -0.36), (0, -0.21, -0.58), 0.028, segments=12))


# ---------------------------------------------------------------------------
# Compose options (handling polish and extra wear points, design coordinates)
# ---------------------------------------------------------------------------

CONTACTS = [
    ((-0.09, -0.45, 0.2), 0.14),  # grip left
    ((0.09, -0.45, 0.2), 0.14),  # grip right
    ((-0.02, -0.17, -1.34), 0.18),  # handguard under the support hand
    ((-0.12, -0.9, -0.62), 0.12),  # mag base
    ((-0.2, 0.15, -0.64), 0.08),  # charging handle
    ((0.0, -0.2, 1.02), 0.14),  # butt pad
]
EXPOSURE = [
    ((0, 0.04, -2.24), 0.14),  # muzzle
    ((0, -0.2, 1.0), 0.12),  # stock heel
    ((0, -0.9, -0.62), 0.12),  # mag floor
    ((0, 0.3, 0.0), 0.1),  # rear sight
]


# ---------------------------------------------------------------------------
# Blockout sheet (spec 09 section 8: the gate before the HIGH detail)
# ---------------------------------------------------------------------------

BLOCKOUT_COLOURS = {
    "Body": (0.22, 0.23, 0.26),
    "Polymer": (0.09, 0.09, 0.10),
    "Dark": (0.12, 0.13, 0.14),
    "Rubber": (0.05, 0.05, 0.055),
    "Metal": (0.55, 0.56, 0.58),
    "Accent": (0.55, 0.40, 0.12),
    "Glow": (0.25, 0.7, 0.9),
    "Brass": (0.5, 0.35, 0.12),
}


def _flat_material(name, rgb):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.5
    return mat


def render_blockout(lows, out_path_prefix, samples=24, scale=0.5):
    """Flat-coloured LOW renders: left, top, front, rear (orthographic) + fp, and the 64 px
    silhouette of the left view. Returns the list of PNGs."""
    import weapon_preview as wp

    for key, obj in lows.items():
        look = key.split("_", 1)[1]
        obj.data.materials.clear()
        obj.data.materials.append(_flat_material(key, BLOCKOUT_COLOURS.get(look, (0.2, 0.2, 0.2))))
    scene = bpy.context.scene
    w, h = int(1920 * scale), int(1080 * scale)
    wp._setup_v2(scene, w, h, samples)
    cfg = wp.read_config("Kestrel")
    objs = [o for o in scene.objects if o.type == "MESH"]
    lo, hi = wp._design_bounds(objs)
    cams = wp.shot_cameras(cfg, lo, hi, AIM)
    c = (lo + hi) / 2
    ext = hi - lo
    cams["rear"] = dict(location=Vector((c.x, c.y, hi.z + 4.0)), target=c, ortho=max(ext.y, ext.x) * 1.6)
    wp.apply_rig(scene, "neutral", cfg, c)
    out = {}
    for shot in ("side", "fp", "3q", "inspect_left", "top", "front", "rear"):
        wp._camera_v2(scene, **cams[shot])
        path = f"{out_path_prefix}_{shot}.png"
        scene.render.filepath = os.path.abspath(path)
        bpy.ops.render.render(write_still=True)
        out[shot] = path
    return out


def sheet_image(pngs, out_path, tris, label="Kestrel AR v3 blockout (LOW, flat colours)"):
    from PIL import Image, ImageDraw

    cell = (960, 540)
    sheet = Image.new("RGB", (cell[0] * 2, cell[1] * 4), (128, 130, 134))
    d = ImageDraw.Draw(sheet)
    names = ["side", "fp", "3q", "inspect_left", "top", "front", "rear"]
    for i, n in enumerate(names):
        img = Image.open(pngs[n]).convert("RGBA")
        base = Image.new("RGBA", img.size, (128, 130, 134, 255))
        base.alpha_composite(img)
        sheet.paste(base.convert("RGB").resize(cell, Image.LANCZOS), ((i % 2) * cell[0], (i // 2) * cell[1]))
        d.text(((i % 2) * cell[0] + 8, (i // 2) * cell[1] + 6), n, fill=(255, 255, 255))
    # silhouette strip (64 px tall) in the last cell
    sil = Image.open(pngs["side"]).convert("RGBA")
    alpha = sil.split()[3]
    bbox = alpha.getbbox()
    mask = alpha.crop(bbox)
    scale = 64.0 / mask.height
    mask = mask.resize((max(1, int(mask.width * scale)), 64), Image.LANCZOS)
    strip = Image.new("L", (cell[0], cell[1]), 255)
    black = Image.new("L", mask.size, 0)
    strip.paste(black, (24, 24), mask)
    sheet.paste(strip.convert("RGB"), (cell[0], cell[1] * 3))
    d.text((cell[0] + 8, cell[1] * 3 + 6), f"64 px silhouette | {label} | {tris} tris", fill=(0, 0, 0))
    sheet.save(out_path, quality=90)


def main():
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.join(REPO, "assets", "models"))
    ap.add_argument("--blockout", action="store_true", help="LOW only, flat colours, writes Kestrel_sheet.png and exits")
    ap.add_argument("--size", type=int, default=4096)
    ap.add_argument("--margin", type=int, default=8, help="UV island padding in px at 4K (spec target 16, hard minimum 8; 8 gives +11 points of UV use on the Kestrel)")
    ap.add_argument("--uvtest", action="store_true", help="LOW only: unwrap + pack and print the density report")
    ap.add_argument("--render", action="store_true")
    ap.add_argument("--samples", type=int, default=64)
    ap.add_argument("--scale", type=float, default=1.0, help="render resolution scale (1 = 1920x1080)")
    ap.add_argument("--renders-only", action="store_true", help="re-render from build/kestrel/Kestrel.blend")
    ap.add_argument("--recompose", action="store_true", help="re-run only the numpy composer on the saved bake maps (~2 min, no 50 min bake): textures, FBX, report; add --render for the review renders")
    args = ap.parse_args(argv)
    os.makedirs(WORK, exist_ok=True)
    os.makedirs(RENDERS, exist_ok=True)

    import weapon_preview as wp

    kit.reset_scene()
    hs.reset()
    t0 = time.time()
    w, h = int(1920 * args.scale), int(1080 * args.scale)

    if args.renders_only:
        bpy.ops.wm.open_mainfile(filepath=os.path.join(WORK, "Kestrel.blend"))
        markers = [o for o in bpy.data.objects if o.name.startswith("Marker_")]
        md = render_and_measure(wp, markers, w, h, args.samples)
        update_report_metrics(args.out, md)
        return

    if args.recompose:
        recompose(args, wp, w, h)
        return

    build_recipes()
    lows, highs = hs.build_all(low_only=args.blockout)
    print(f"recipes built in {time.time() - t0:.0f}s")

    if args.uvtest:
        import hardsurface as _hs

        textured = [o for k, o in lows.items() if k.split("_", 1)[1] not in ("Glow", "Glass", "Lens")]
        rep = _hs.unwrap_and_pack(textured, args.size, margin_px=args.margin)
        print("UVTEST", json.dumps({k: (round(v, 3) if isinstance(v, float) else v) for k, v in rep.items()}))
        return

    if args.blockout:
        tris = {k: hs.tri_count(o) for k, o in lows.items()}
        for k, v in sorted(tris.items()):
            print(f"  {k}: {v}")
        total = sum(tris.values())
        print(f"LOW triangles (blockout, no floaters): {total}")
        markers = [kit.marker(k, v) for k, v in MARKERS.items()]
        kit.to_blender_space(list(lows.values()) + markers)
        for m in markers:
            m.hide_render = True
        pngs = render_blockout(lows, os.path.join(WORK, "blockout"), scale=0.5 if args.scale == 1.0 else args.scale)
        sheet_image(pngs, os.path.join(RENDERS, "Kestrel_sheet.png"), total)
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(WORK, "Kestrel_blockout.blend"))
        return

    t_build = time.time() - t0
    result = weapon_kit.export_weapon_v2(
        "Kestrel",
        lows,
        highs,
        MARKERS,
        args.out,
        "Kestrel",
        size=args.size,
        margin_px=args.margin,
        work_dir=os.path.join(WORK, "_work"),
        compose_options=dict(contacts=CONTACTS, exposure_points=EXPOSURE),
    )
    result["seconds"]["build"] = t_build
    with open(os.path.join(WORK, "_work", "Kestrel_stats.json"), "w") as f:
        json.dump(dict(stats=result["stats"], density=result["density"], bake=result["bake"], meshes=result["meshes"],
                       seconds=result["seconds"], fbx_mb=result["fbx_mb"]), f, indent=2, default=str)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(WORK, "Kestrel.blend"))
    metrics_md = None
    if args.render:
        metrics_md = render_and_measure(wp, result["markers"], w, h, args.samples)
    weapon_kit.report_v2(result, os.path.join(args.out, "Kestrel_report.md"), previous_markers=OLD_MARKERS, metrics=metrics_md)
    print(f"Kestrel v3 done in {time.time() - t0:.0f}s")


def recompose(args, wp, w, h):
    """Material/wear changes do not need a new bake: reload the saved maps (build/kestrel/_work),
    compose again, rewrite the textures, re-export the FBX and rewrite the report."""
    import texture_composer as tc
    import weapon_materials as wm

    t0 = time.time()
    bpy.ops.wm.open_mainfile(filepath=os.path.join(WORK, "Kestrel.blend"))
    saved = json.load(open(os.path.join(WORK, "_work", "Kestrel_stats.json")))
    maps = tc.load_maps(os.path.join(WORK, "_work", "Kestrel_maps.npz"))
    res = tc.compose(maps, "Kestrel", contacts=CONTACTS, exposure_points=EXPOSURE, px_per_stud=saved["density"]["px_per_stud_median"])
    stats = res.pop("stats")
    stats.pop("curvature", None)
    tex_dir = os.path.join(args.out, "textures")
    paths = tc.write_set(res, tex_dir, "Kestrel_Gun")
    for img in bpy.data.images:
        for key, path in paths.items():
            if img.filepath and os.path.basename(img.filepath).endswith(f"Kestrel_Gun_{key}.png"):
                img.filepath = os.path.abspath(path)
                img.reload()
    finals = [o for o in bpy.data.objects if o.type == "MESH" and not o.name.startswith("Marker_")]
    markers = [o for o in bpy.data.objects if o.name.startswith("Marker_")]
    fbx = os.path.join(args.out, "Kestrel.fbx")
    embedded = weapon_kit._export_fbx_v2(fbx, finals + markers, embed=True)
    if os.path.getsize(fbx) > 60 * 1024 * 1024:
        embedded = weapon_kit._export_fbx_v2(fbx, finals + markers, embed=False)
    result = dict(
        name="Kestrel", palette="Kestrel", finals=finals, markers=markers, marker_values=dict(MARKERS), textures=paths, fbx=fbx,
        fbx_mb=os.path.getsize(fbx) / 1048576, embedded=embedded, density=saved["density"], bake=saved["bake"], stats=stats,
        meshes=saved["meshes"], surface_area=saved["density"]["surface_area"], size=saved["bake"]["size"],
        seconds=dict(saved["seconds"], recompose=time.time() - t0),
    )
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(WORK, "Kestrel.blend"))
    metrics_md = render_and_measure(wp, markers, w, h, args.samples) if args.render else None
    weapon_kit.report_v2(result, os.path.join(args.out, "Kestrel_report.md"), previous_markers=OLD_MARKERS, metrics=metrics_md)
    print(f"recomposed in {time.time() - t0:.0f}s")


def render_and_measure(wp, marker_objs, w, h, samples):
    import weapon_metrics

    rr = wp.render_v2("Kestrel", RENDERS, os.path.join(WORK, "_work"), hidden=marker_objs, aim=AIM, markers=MARKERS,
                      weapon_id="Kestrel", samples=samples, width=w, height=h)
    wp.contact_sheet("Kestrel", rr["pngs"], os.path.join(RENDERS, "Kestrel_contact.jpg"))
    sil = [rr["pngs"][("neutral", "side")]]
    weapon_metrics.silhouette_strip(sil, os.path.join(RENDERS, "Kestrel_silhouette.png"))
    stats_path = os.path.join(WORK, "_work", "Kestrel_stats.json")
    res, md = weapon_metrics.evaluate(os.path.join(WORK, "_work", "Kestrel_renders.json"), None, None)
    with open(os.path.join(WORK, "_work", "Kestrel_metrics.json"), "w") as f:
        json.dump(res, f, indent=2)
    with open(os.path.join(WORK, "_work", "Kestrel_metrics.md"), "w") as f:
        f.write(md + "\n")
    print(md)
    return md


def update_report_metrics(out_dir, md):
    report = os.path.join(out_dir, "Kestrel_report.md")
    if not os.path.exists(report):
        return
    text = open(report).read()
    head = text.split("## Render metrics")[0].rstrip()
    with open(report, "w") as f:
        f.write(head + "\n\n## Render metrics (spec 09 section 4.6)\n\n" + md + "\n")


if __name__ == "__main__":
    main()
