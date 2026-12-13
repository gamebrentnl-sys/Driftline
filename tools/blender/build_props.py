"""
build_props.py - Blender mesh versions of the Coil Station hero props with
baked PBR textures (see prop_baker.py), exported one FBX per prop to
assets/models/props/<Name>.fbx.

Props match the sizes SciFiKit builds with Parts, so the game can swap the
Part version for the mesh once it's imported (src/server/Interior/PropLibrary.luau):
    Reactor   radius 3, height 20 (SciFiKit.reactor)
    Crate     5 x 4 x 5 (SciFiKit.crate default; scaled per crate in game)
    Console   width 5 (SciFiKit.console default; scaled in X in game)
    DoorFrame opening 10 x 11 (SciFiKit.doorFrame; only swapped at that size)
    LightFixture  3.4 x 0.4 x 1.6 ceiling fixture (SciFiKit.lightFixture)
    Vent      diameter 4 (SciFiKit.vent; scaled uniformly)
    PumpHousing  length 28, diameter 8 (WorldKit.pumpHousing; shell tinted in game)

Mesh names: <Group>_<Look>. Look = Baked (textured), Glow (Neon in game),
Glass, Accent (tinted in game). Marker_Root/Front/Top give position,
direction and scale, as with the Kestrel.

Run:
    python tools/blender/build_props.py [--only Reactor] [--res 1024] [--render]
"""

import argparse
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402

import asset_registry  # noqa: E402
import driftline_kit as kit  # noqa: E402
import prop_baker as pb  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
TEXTURES = os.path.join(ROOT, "assets", "textures")

# SciFiKit.Colors (sRGB 0-255) as linear tints.
PANEL = pb.rgb(196, 204, 216)
INSET = pb.rgb(150, 160, 178)
STEEL = pb.rgb(88, 100, 122)
NAVY = pb.rgb(34, 42, 66)
DARK = pb.rgb(24, 27, 34)
BAND = pb.rgb(196, 58, 48)
ORANGE = pb.rgb(255, 132, 36)

TAU = 2 * math.pi


def disc(name, y0, y1, r, segments=48):
    return kit.cylinder(name, (0, y0, 0), (0, y1, 0), r, segments=segments)


def bolt_ring(name, y, radius, count, size=0.18, library="RawSteel"):
    for i in range(count):
        a = TAU * i / count
        pb.part(
            kit.cylinder(
                f"{name}{i}",
                (radius * math.cos(a), y, radius * math.sin(a)),
                (radius * math.cos(a), y + 0.12, radius * math.sin(a)),
                size,
                segments=8,
            ),
            library,
        )


# --------------------------------------------------------------------------
# Reactor
# --------------------------------------------------------------------------


def reactor():
    r, height = 3.0, 20.0
    core_bottom, core_top = 3.3, height - 4.5
    core_h = core_top - core_bottom

    # Stepped plinth with bevelled edges and bolt rings.
    pb.part(kit.bevel(disc("Step1", 0, 1.2, r * 1.7), 0.08, 2), "PaintedPanel", NAVY)
    bolt_ring("Step1Bolt", 1.2, r * 1.6, 24)
    pb.part(kit.bevel(disc("Step2", 1.2, 2.2, r * 1.45), 0.06, 2), "RawSteel")
    kit.add("Plinth_Glow", kit.ring("PlinthGlow", (0, 2.25, 0), (0, 1, 0), r * 1.32, 0.07, 64, 6))
    pb.part(kit.bevel(disc("Step3", 2.25, 3.3, r * 1.25), 0.06, 2), "PaintedPanel", PANEL)
    # Access hatches around the top step.
    for i in range(6):
        a = TAU * i / 6 + TAU / 12
        c = (r * 1.25 * math.cos(a), 2.75, r * 1.25 * math.sin(a))
        pb.part(kit.box(f"Hatch{i}", c, (1.4, 0.7, 0.12), (0, -math.degrees(a) + 90, 0)), "PaintedPanelDark")

    # Core and containment.
    kit.add("Core_Glow", kit.smooth(disc("Core", core_bottom, core_top, r * 0.45, 32)))
    kit.add("Shell_Glass", kit.smooth(disc("Containment", core_bottom, core_top, r * 0.85, 48)))
    collars = max(2, int(core_h // 4))
    for i in range(collars + 1):
        y = core_bottom + i * core_h / collars
        pb.part(kit.bevel(disc(f"Collar{i}", y - 0.35, y + 0.35, r * 0.98), 0.05, 2), "RawSteel")
        kit.add("Collar_Glow", kit.ring(f"CollarGlow{i}", (0, y, 0), (0, 1, 0), r * 1.0, 0.06, 48, 6))
    # Struts with caps and feet.
    for k in range(6):
        a = TAU * k / 6
        x, z = r * 1.05 * math.cos(a), r * 1.05 * math.sin(a)
        pb.part(kit.smooth(kit.cylinder(f"Strut{k}", (x, core_bottom, z), (x, core_top, z), 0.32, segments=12)), "RawSteel")
        kit.add("Cap_Accent", kit.bevel(kit.box(f"Cap{k}", (x, core_top, z), (0.9, 0.6, 0.9)), 0.05))
        pb.part(kit.bevel(kit.box(f"Foot{k}", (x, core_bottom, z), (1.1, 0.8, 1.1)), 0.06), "PaintedPanelDark")
    # Crown.
    pb.part(kit.bevel(disc("Crown", core_top, core_top + 1.6, r * 1.2), 0.08, 2), "PaintedPanel", PANEL)
    for i in range(16):
        a = TAU * i / 16
        c = (r * 1.2 * math.cos(a), core_top + 0.8, r * 1.2 * math.sin(a))
        pb.part(kit.box(f"Rib{i}", c, (0.25, 1.2, 0.3), (0, -math.degrees(a), 0)), "RawSteel")
    pb.part(disc("CrownTrim", core_top + 1.6, core_top + 1.9, r * 1.05), "PaintedPanelRed")
    pb.part(kit.bevel(disc("CrownTop", core_top + 1.9, core_top + 2.9, r * 0.8), 0.06, 2), "RawSteel")
    bolt_ring("CrownBolt", core_top + 2.9, r * 0.7, 16)
    kit.add("Crown_Glow", disc("CrownGlow", core_top + 2.9, core_top + 3.1, r * 0.55, 32))
    # Coolant pipes from the crown out and down, with flanges.
    for k in range(4):
        a = TAU * k / 4 + TAU / 8
        d = (math.cos(a), math.sin(a))
        y = core_top + 1.2
        p1 = (d[0] * r * 1.1, y, d[1] * r * 1.1)
        p2 = (d[0] * r * 2.5, y, d[1] * r * 2.5)
        p3 = (d[0] * r * 2.6, y - 0.4, d[1] * r * 2.6)
        p4 = (d[0] * r * 2.6, 0.5, d[1] * r * 2.6)
        lib = "RawSteel" if k % 2 == 0 else "PaintedPanelRed"
        pb.part(kit.tube(f"Pipe{k}", [p1, p2, p3, p4], 0.45, 12), lib)
        for t in (0.25, 0.6):
            fy = 0.5 + (y - 0.9) * t
            pb.part(
                kit.cylinder(f"Flange{k}_{t}", (p4[0], fy - 0.12, p4[2]), (p4[0], fy + 0.12, p4[2]), 0.62, segments=16),
                "RawSteel",
            )
        pb.part(kit.bevel(kit.box(f"PipeFoot{k}", (p4[0], 0.3, p4[2]), (1.6, 0.6, 1.6)), 0.05), "PaintedPanelDark")


# --------------------------------------------------------------------------
# Crate (5 x 4 x 5)
# --------------------------------------------------------------------------


def crate():
    sx, sy, sz = 5.0, 4.0, 5.0
    body = kit.bevel(kit.box("Body", (0, sy / 2, 0), (sx - 0.4, sy, sz - 0.4)), 0.06)
    # Recessed side panels.
    cutters = []
    for side in (-1, 1):
        cutters.append(kit.box(f"CutX{side}", (side * (sx / 2 - 0.2), sy * 0.33, 0), (0.24, sy * 0.38, sz - 1.8)))
        cutters.append(kit.box(f"CutZ{side}", (0, sy * 0.33, side * (sz / 2 - 0.2)), (sx - 1.8, sy * 0.38, 0.24)))
    pb.part(kit.cut(body, *cutters), "PaintedPanel", PANEL)
    for x in (-1, 1):
        for z in (-1, 1):
            pb.part(
                kit.bevel(kit.box(f"Corner{x}{z}", (x * (sx / 2 - 0.3), sy / 2, z * (sz / 2 - 0.3)), (0.7, sy + 0.1, 0.7)), 0.08, 2),
                "PaintedPanel",
                NAVY,
            )
            pb.part(kit.box(f"Foot{x}{z}", (x * (sx / 2 - 0.5), 0.08, z * (sz / 2 - 0.5)), (0.9, 0.16, 0.9)), "Rubber")
    kit.add("Stripe_Accent", kit.box("Stripe", (0, sy * 0.62, 0), (sx - 0.2, 0.6, sz - 0.2)))
    pb.part(kit.bevel(kit.box("Lid", (0, sy + 0.1, 0), (sx - 1.2, 0.2, sz - 1.2)), 0.04), "PaintedPanel", INSET)
    for x in (-1, 1):
        pb.part(kit.bevel(kit.box(f"Handle{x}", (x * 1.2, sy + 0.28, 0), (0.25, 0.18, 1.6)), 0.04), "RawSteel")
    kit.add("Status_Glow", kit.box("Status", (sx * 0.25, sy * 0.35, -sz / 2 - 0.02), (0.5, 0.25, 0.1)))
    # Stencil plate.
    pb.part(kit.box("Plate", (-sx * 0.2, sy * 0.35, -sz / 2 - 0.03), (1.4, 0.5, 0.06)), "PaintedPanelDark")


# --------------------------------------------------------------------------
# Console (width 5)
# --------------------------------------------------------------------------


def console():
    w = 5.0
    pb.part(kit.bevel(kit.box("Body", (0, 1.5, 0), (w, 3, 2)), 0.06), "RawSteel")
    pb.part(kit.box("Kick", (0, 0.3, -0.05), (w, 0.6, 2.1)), "PaintedPanel", NAVY)
    pb.part(kit.bevel(kit.box("Deck", (0, 3.1, -0.1), (w, 0.4, 2.2), (-15, 0, 0)), 0.05), "PaintedPanel", NAVY)
    pb.part(kit.bevel(kit.box("ScreenFrame", (0, 4.3, 0.7), (w - 0.6, 2, 0.14), (-12, 0, 0)), 0.04), "PaintedPanelDark")
    kit.add("Screen_Glow", kit.box("Screen", (0, 4.3, 0.6), (w - 1, 1.6, 0.15), (-12, 0, 0)))
    for i in range(1, 5):
        kit.add(
            "Buttons_Glow",
            kit.box(f"Button{i}", (-w / 2 + i * w / 5, 3.35, -0.3), (0.3, 0.1, 0.3), (-15, 0, 0)),
        )
    # Side vents and a cable conduit at the back.
    for side in (-1, 1):
        for j in range(4):
            pb.part(kit.box(f"Vent{side}{j}", (side * (w / 2 + 0.02), 1.0 + j * 0.35, 0), (0.05, 0.14, 1.4)), "PaintedPanelDark")
    pb.part(kit.smooth(kit.cylinder("Conduit", (-w / 2 + 0.6, 0, 1.05), (-w / 2 + 0.6, 3.2, 1.05), 0.22, segments=12)), "Rubber")

# --------------------------------------------------------------------------
# Door frame (opening 10 x 11; the frame base is the floor center of the
# opening, -Z = the side the hazard plates face)
# --------------------------------------------------------------------------


def door_frame():
    w, h = 10.0, 11.0
    for side in (-1, 1):
        x = side * (w / 2 + 0.7)
        jamb = kit.bevel(kit.box(f"Jamb{side}", (x, (h + 1.4) / 2, 0), (1.4, h + 1.4, 2)), 0.08, 2)
        groove = kit.box(f"Groove{side}", (x, h / 2, -1.0), (0.5, h - 2, 0.12))
        pb.part(kit.cut(jamb, groove), "PaintedPanel", NAVY)
        kit.add("Trim_Accent", kit.box(f"Trim{side}", (side * (w / 2 + 0.15), h / 2, 0), (0.3, h, 2.1)))
        # Hazard plate and a hydraulic piston on the front face.
        pb.part(kit.box(f"Hazard{side}", (x, 2.2, -1.05), (1.2, 3, 0.1)), "Hazard")
        pb.part(kit.smooth(kit.cylinder(f"Piston{side}", (x, 4.2, -1.12), (x, h - 1.2, -1.12), 0.16, segments=12)), "BrushedAluminum")
        for y in (4.0, h - 1.0):
            pb.part(kit.bevel(kit.box(f"PistonMount{side}{y}", (x, y, -1.1), (0.6, 0.4, 0.3)), 0.03), "RawSteel")
        for y in (0.6, h + 0.6):
            for z in (-0.6, 0.6):
                pb.part(kit.cylinder(f"Bolt{side}{y}{z}", (x + side * 0.7, y, z), (x + side * 0.76, y, z), 0.1, segments=8), "RawSteel")
    header = kit.bevel(kit.box("Header", (0, h + 0.7, 0), (w + 2.8, 1.4, 2)), 0.08, 2)
    pb.part(header, "PaintedPanel", NAVY)
    kit.add("Trim_Accent", kit.box("HeaderTrim", (0, h + 0.15, 0), (w, 0.3, 2.1)))
    pb.part(kit.box("StatusPlate", (0, h + 0.8, -1.03), (3.2, 0.7, 0.08)), "PaintedPanelDark")
    kit.add("Status_Glow", kit.box("Status", (0, h + 0.8, -1.08), (2.4, 0.3, 0.06)))
    # Floor threshold plate.
    pb.part(kit.bevel(kit.box("Threshold", (0, 0.05, 0), (w + 2.8, 0.1, 2.2)), 0.03), "FloorPlate")


# --------------------------------------------------------------------------
# Ceiling light fixture (housing 3.4 x 0.4 x 1.6, origin = housing center)
# --------------------------------------------------------------------------


def light_fixture():
    pb.part(kit.bevel(kit.box("Housing", (0, 0.05, 0), (3.4, 0.3, 1.6)), 0.04, 2), "PaintedPanelDark")
    # Frame lip around the diffuser and end caps.
    for z in (-0.75, 0.75):
        pb.part(kit.box(f"Lip{z}", (0, -0.15, z), (3.4, 0.1, 0.1)), "BrushedAluminum")
    for x in (-1.65, 1.65):
        pb.part(kit.bevel(kit.box(f"Cap{x}", (x, -0.08, 0), (0.12, 0.3, 1.6)), 0.02), "BrushedAluminum")
    # Grille bars across the tubes.
    for i in range(5):
        x = -1.2 + i * 0.6
        pb.part(kit.box(f"Bar{i}", (x, -0.26, 0), (0.05, 0.04, 1.5)), "RawSteel")
    # Hanger brackets on top.
    for x in (-1.2, 1.2):
        pb.part(kit.box(f"Hanger{x}", (x, 0.3, 0), (0.12, 0.2, 0.9)), "RawSteel")
    for off in (-0.4, 0.4):
        kit.add("Tubes_Glow", kit.smooth(kit.cylinder(f"Tube{off}", (-1.5, -0.2, off), (1.5, -0.2, off), 0.08, segments=12)))


# --------------------------------------------------------------------------
# Wall vent (diameter 4; frame faces -Z, origin = frame center)
# --------------------------------------------------------------------------


def vent():
    d = 4.0
    frame = kit.bevel(kit.box("Frame", (0, 0, 0), (d + 1, d + 1, 0.4)), 0.06, 2)
    hole = kit.cylinder("Hole", (0, 0, 0.5), (0, 0, -0.5), d / 2 - 0.05, segments=48)
    pb.part(kit.cut(frame, hole), "PaintedPanel", STEEL)
    for x in (-1, 1):
        for y in (-1, 1):
            pb.part(kit.cylinder(f"Bolt{x}{y}", (x * (d / 2 + 0.2), y * (d / 2 + 0.2), -0.2), (x * (d / 2 + 0.2), y * (d / 2 + 0.2), -0.28), 0.12, segments=8), "RawSteel")
    pb.part(kit.ring("Rim", (0, 0, -0.22), (0, 0, 1), d / 2, 0.12, 48, 8), "BrushedAluminum")
    # Duct sleeve and dark back.
    sleeve = kit.cylinder("Sleeve", (0, 0, -0.1), (0, 0, 1.2), d / 2, segments=48)
    inner = kit.cylinder("SleeveIn", (0, 0, -0.2), (0, 0, 1.3), d / 2 - 0.12, segments=48)
    pb.part(kit.cut(sleeve, inner), "RawSteel")
    pb.part(kit.cylinder("Back", (0, 0, 1.1), (0, 0, 1.2), d / 2 - 0.1, segments=48), "PaintedPanelDark")
    # Angled fan blades and hub.
    for k in range(6):
        a = k * 60
        blade = kit.box(f"Blade{k}", (0, 0, 0), (d / 2 - 0.5, 0.55, 0.06), (20, 0, 0))
        blade.location = (0, 0, 0)
        import mathutils
        rot = mathutils.Matrix.Rotation(math.radians(a), 4, "Z") @ mathutils.Matrix.Translation(((d / 2 - 0.5) / 2 + 0.45, 0, 0.5))
        blade.data.transform(rot)
        pb.part(blade, "BrushedAluminum")
    kit.add("Hub_Accent", kit.cylinder("Hub", (0, 0, 0.3), (0, 0, 0.7), 0.5, segments=24))
    # Front grille: horizontal bars across the opening.
    for i in range(-4, 5):
        y = i * 0.42
        half = math.sqrt(max(0.0, (d / 2) ** 2 - y * y))
        if half > 0.2:
            pb.part(kit.box(f"Grille{i}", (0, y, -0.12), (2 * half, 0.07, 0.07)), "RawSteel")

# --------------------------------------------------------------------------
# Pump housing (WorldKit.pumpHousing at length 28, diameter 8; axis along X,
# origin = floor point under the center). The shell is an Accent mesh so the
# game tints it per pump (teal / galvanized); everything else is baked.
# --------------------------------------------------------------------------


def pump_housing():
    length, d = 28.0, 8.0
    r = d / 2
    ay = r + 1.2
    shell = kit.smooth(kit.cylinder("Shell", (-length / 2 + 0.8, ay, 0), (length / 2 - 0.8, ay, 0), r, segments=48))
    kit.add("Shell_Accent", shell)
    for side in (-1, 1):
        kit.add(
            "Shell_Accent",
            kit.smooth(kit.cylinder(f"Bell{side}", (side * (length / 2 - 0.8), ay, 0), (side * length / 2, ay, 0), r, r * 0.82, segments=48)),
        )
        pb.part(kit.cylinder(f"EndPlate{side}", (side * length / 2, ay, 0), (side * (length / 2 + 0.25), ay, 0), r * 0.7, segments=32), "RawSteel")
        bolt_x = side * (length / 2 + 0.25)
        for k in range(10):
            a = TAU * k / 10
            y, z = ay + r * 0.58 * math.sin(a), r * 0.58 * math.cos(a)
            pb.part(kit.cylinder(f"EndBolt{side}{k}", (bolt_x, y, z), (bolt_x + side * 0.12, y, z), 0.12, segments=8), "RawSteel")
    # Flanges with bolt rings.
    for i, f in enumerate((-0.5, -0.17, 0.17, 0.5)):
        x = f * (length - 0.8)
        pb.part(kit.bevel(kit.cylinder(f"Flange{i}", (x - 0.4, ay, 0), (x + 0.4, ay, 0), r + 0.4, segments=48), 0.05, 2), "PaintedPanelDark")
        for k in range(20):
            a = TAU * k / 20
            y, z = ay + (r + 0.2) * math.sin(a), (r + 0.2) * math.cos(a)
            for sx in (-1, 1):
                pb.part(kit.cylinder(f"FBolt{i}{k}{sx}", (x + sx * 0.4, y, z), (x + sx * 0.52, y, z), 0.1, segments=6), "RawSteel")
    # Saddles with gussets and anchor bolts.
    for i, f in enumerate((-0.32, 0.32)):
        x = f * length
        pb.part(kit.bevel(kit.box(f"Saddle{i}", (x, ay / 2, 0), (2, ay, d * 0.8)), 0.05), "PaintedPanelDark")
        for side in (-1, 1):
            pb.part(kit.box(f"Gusset{i}{side}", (x + side * 1.1, 1.6, 0), (0.2, 1.6, d * 0.6)), "RawSteel")
        for zx in (-1, 1):
            for zz in (-1, 1):
                pb.part(kit.cylinder(f"Anchor{i}{zx}{zz}", (x + zx * 0.7, 0.8, zz * d * 0.32), (x + zx * 0.7, 1.05, zz * d * 0.32), 0.14, segments=8), "RawSteel")
    # Foundation plinth.
    pb.part(kit.bevel(kit.box("Foundation", (0, 0.4, 0), (length + 2, 0.8, d + 2)), 0.08, 2), "Concrete")
    # Inspection hatch with bolts, lifting lugs, an instrument box with a gauge.
    hx, hy = length * 0.12, ay + 0.4
    pb.part(kit.bevel(kit.box("Hatch", (hx, hy, -r - 0.05), (3, 2.4, 0.3)), 0.04), "FloorPlate")
    for bx in (-1.3, 1.3):
        for by in (-1.0, 1.0):
            pb.part(kit.cylinder(f"HatchBolt{bx}{by}", (hx + bx, hy + by, -r - 0.2), (hx + bx, hy + by, -r - 0.3), 0.09, segments=6), "RawSteel")
    for x in (-length * 0.22, length * 0.22):
        pb.part(kit.bevel(kit.box(f"Lug{x}", (x, ay + r + 0.3, 0), (0.4, 0.8, 1.2)), 0.04), "RawSteel")
    pb.part(kit.bevel(kit.box("Instrument", (-length * 0.1, ay + 1.4, -r - 0.35), (1.6, 1.4, 0.7)), 0.05), "PaintedPanelDark")
    pb.part(kit.cylinder("Gauge", (-length * 0.1, ay + 1.5, -r - 0.7), (-length * 0.1, ay + 1.5, -r - 0.78), 0.45, segments=24), "BrushedAluminum")
    pb.part(kit.tube("Conduit", [(-length * 0.1, ay + 0.7, -r - 0.4), (-length * 0.1, 1.6, -r - 0.6), (-length * 0.1 - 1, 0.9, -r - 0.8)], 0.12, 8), "Rubber")


PROPS = {
    "Reactor": (reactor, 2048),
    "Crate": (crate, 1024),
    "Console": (console, 1024),
    "DoorFrame": (door_frame, 1024),
    "LightFixture": (light_fixture, 512),
    "Vent": (vent, 512),
    "PumpHousing": (pump_housing, 2048),
}

def build(name, res, out_dir, render):
    builder, default_res = PROPS[name]
    kit.reset_scene()
    flats = {
        "Glow": kit.material("Glow", (0.45, 0.8, 1.0), 0, 0.3, ((0.43, 0.75, 1.0), 10)),
        "Glass": kit.material("Glass", (0.6, 0.8, 1.0), 0, 0.05),
        "Accent": kit.material("Accent", (1.0, 0.25, 0.03), 0.1, 0.45),
    }
    builder()
    body, images = pb.bake_body(name, TEXTURES, res or default_res)
    pb.save_images(images, os.path.join(out_dir, "textures"), name)
    others = kit.bake_groups(flats)
    markers = [kit.marker("Root", (0, 0, 0)), kit.marker("Front", (0, 0, -1)), kit.marker("Top", (0, 1, 0))]
    objects = [body] + others + markers
    lo, hi = pb.footprint([body] + others)
    kit.to_blender_space(objects)
    # Glow/glass/accent get a plain unwrap (no textures, but the importer wants UVs).
    kit.smart_uv(others)
    path = os.path.join(out_dir, f"{name}.fbx")
    pb.export(path, objects)
    print(f"{name}: bounds {tuple(round(v, 2) for v in lo)} .. {tuple(round(v, 2) for v in hi)}")
    print(kit.triangle_report([body] + others))
    print("Wrote", path)
    tris = sum(len(p.vertices) - 2 for o in [body] + others for p in o.data.polygons)
    asset_registry.register(
        f"env.prop.{name.lower()}",
        category="environment",
        source="tools/blender/build_props.py",
        export=f"assets/models/props/{name}.fbx",
        dependencies=["mat.library"],
        stats={
            "tris": tris,
            "meshes": 1 + len(others),
            "textureSize": res or default_res,
            "dimensions": [round(hi[i] - lo[i], 2) for i in range(3)],
        },
        notes="Baked PBR (color with AO, roughness, metalness, normal). Swapped in by PropLibrary once imported.",
    )
    if render:
        _render(name, objects, markers, out_dir, lo, hi)


def _render(name, objects, markers, out_dir, lo, hi):
    """Review render: neutral studio light (cool key, warm rim, soft fill)."""
    import preview
    from mathutils import Vector

    for m in markers:
        m.hide_render = True
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 64
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 1280, 720
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    world = bpy.data.worlds.new("World")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.08, 0.1, 0.14, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.0
    scene.world = world
    size = max(hi.x - lo.x, hi.y - lo.y, hi.z - lo.z)
    c = (lo + hi) / 2
    target = preview._design(c.x, c.y, c.z)
    e = size**2
    preview._light("Key", "AREA", preview._design(c.x - size, c.y + size, c.z - size), target, 60 * e, (0.75, 0.85, 1.0), size)
    preview._light("Rim", "AREA", preview._design(c.x + size, c.y + size * 0.5, c.z + size), target, 40 * e, (1.0, 0.6, 0.3), size)
    preview._light("Fill", "AREA", preview._design(c.x + size, c.y, c.z - size), target, 15 * e, (0.6, 0.7, 1.0), size * 2)
    floor = kit.box("Floor", (c.x, lo.y - 0.05, c.z), (size * 6, 0.1, size * 6))
    kit.to_blender_space([floor])
    floor.data.materials.append(kit.material("FloorMat", (0.05, 0.06, 0.08), 0.2, 0.6))
    loc = preview._design(c.x - size * 1.3, c.y + size * 0.35, c.z - size * 1.9)
    preview._camera(scene, loc, target + Vector((0, 0, 0)), 35)
    scene.render.filepath = os.path.abspath(os.path.join(out_dir, "previews", f"{name}.png"))
    bpy.ops.render.render(write_still=True)
    print("Rendered", scene.render.filepath)


def main():
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    parser = argparse.ArgumentParser()
    parser.add_argument("--only")
    parser.add_argument("--res", type=int)
    parser.add_argument("--out", default=os.path.join(ROOT, "assets", "models", "props"))
    parser.add_argument("--render", action="store_true")
    args = parser.parse_args(argv)
    os.makedirs(args.out, exist_ok=True)
    for name in [args.only] if args.only else PROPS:
        build(name, args.res, args.out, args.render)


if __name__ == "__main__":
    main()
