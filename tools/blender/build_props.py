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
    SluiceGateWide / SluiceGateNarrow  radial gate leaf 21 / 11 wide (WorldKit.radialGate)
    HoistDrum  length 6, diameter 3.2 with pedestals, gear, motor (WorldKit.hoistDrum)
    ValveWheel  diameter 2.4 handwheel + stem/yoke (WorldKit.valveWheel; scaled uniformly)
    PipeElbow45  45-degree flanged elbow, pipe diameter 4 (WorldKit.pipeElbow; scaled uniformly)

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


# --------------------------------------------------------------------------
# Tidewall machinery: sluice gate leaf, hoist drum, valve wheel, pipe elbow
# --------------------------------------------------------------------------


def arc_band(name, cx, cy, r0, r1, a0, a1, z0, z1, segments=24):
    """Curved slab: ring sector in the XY plane (centre cx, cy; angles in
    radians from +X), radii r0..r1, extruded over z0..z1."""
    outer = [(cx + r1 * math.cos(a0 + (a1 - a0) * i / segments), cy + r1 * math.sin(a0 + (a1 - a0) * i / segments)) for i in range(segments + 1)]
    inner = [(cx + r0 * math.cos(a0 + (a1 - a0) * i / segments), cy + r0 * math.sin(a0 + (a1 - a0) * i / segments)) for i in range(segments, -1, -1)]
    return kit.prism(name, outer + inner, "z", z0, z1)


def sluice_gate(width):
    """Radial (Tainter) gate leaf, convex side toward +X, bottom at y 0,
    matching the faceted Part leaf in Tidewall (4 x 4.2 high, centre bulge
    at x 0, edges ~1.4 back). Skin plate tinted in game."""
    R, cy, h = 26.0, 8.4, 17.0
    cx = -R
    a = math.asin((h / 2 + 0.2) / R)
    hw = width / 2
    skin = arc_band("Skin", cx, cy, R - 0.25, R + 0.25, -a, a, -hw, hw, 32)
    kit.add("Skin_Accent", kit.smooth(skin))
    # Splice straps and a hazard band on the water face.
    for y in (4.2, 8.4, 12.6):
        ang = math.asin((y - cy) / R)
        pb.part(arc_band(f"Strap{y}", cx, cy, R + 0.2, R + 0.34, ang - 0.012, ang + 0.012, -hw, hw, 2), "PaintedPanelDark")
    ang0 = math.asin((0.15 - cy) / R)
    pb.part(arc_band("HazardBand", cx, cy, R + 0.2, R + 0.3, ang0, ang0 + 0.045, -hw + 0.2, hw - 0.2, 3), "Hazard")
    # Horizontal girders behind the skin (web + back flange).
    for y in (1.6, 6.1, 10.7, 15.3):
        ang = math.asin((y - cy) / R)
        x = cx + (R - 0.25) * math.cos(ang)
        pb.part(kit.bevel(kit.box(f"Web{y}", (x - 0.55, y, 0), (1.1, 0.25, width - 0.6), (0, 0, math.degrees(ang))), 0.03), "PaintedPanelDark")
        bx = cx + (R - 1.35) * math.cos(ang)
        pb.part(kit.bevel(kit.box(f"Flange{y}", (bx, y, 0), (0.2, 0.9, width - 0.6), (0, 0, math.degrees(ang))), 0.03), "PaintedPanelDark")
    # Vertical stiffeners and end plates (follow the curve).
    n = max(2, round(width / 3.5))
    for i in range(1, n):
        z = -hw + width * i / n
        pb.part(arc_band(f"Stiff{i}", cx, cy, R - 1.3, R - 0.25, -a + 0.01, a - 0.01, z - 0.1, z + 0.1, 16), "RawSteel")
    for side in (-1, 1):
        z = side * (hw - 0.15)
        pb.part(arc_band(f"EndPlate{side}", cx, cy, R - 1.5, R + 0.3, -a, a, z - 0.15, z + 0.15, 24), "PaintedPanelDark")
        pb.part(arc_band(f"SideSeal{side}", cx, cy, R - 0.1, R + 0.35, -a, a, side * hw, side * (hw + 0.18), 24), "Rubber")
        # Trunnion arm stubs at the girders' ends.
        for y in (3.0, 13.8):
            ang = math.asin((y - cy) / R)
            x = cx + (R - 1.5) * math.cos(ang)
            pb.part(kit.bevel(kit.box(f"ArmStub{side}{y}", (x - 0.9, y, z), (1.8, 0.9, 0.6), (0, 0, math.degrees(ang) * 0.5)), 0.05), "RawSteel")
    # Bottom seal.
    xb = cx + R * math.cos(-a)
    yb = cy + R * math.sin(-a)
    pb.part(kit.box("BottomSeal", (xb, yb - 0.08, 0), (0.6, 0.18, width)), "Rubber")
    # Lifting lugs and pins where the hoist cables attach (gap * 0.3 from centre).
    xt = cx + (R - 0.6) * math.cos(a)
    for side in (-1, 1):
        z = side * (width + 1) * 0.3
        for dz in (-0.35, 0.35):
            pb.part(kit.bevel(kit.box(f"Lug{side}{dz}", (xt, h + 0.25, z + dz), (1.2, 1.4, 0.2)), 0.04), "RawSteel")
        pb.part(kit.cylinder(f"Pin{side}", (xt, h + 0.5, z - 0.55), (xt, h + 0.5, z + 0.55), 0.2, segments=12), "BrushedAluminum")


def hoist_drum():
    """Gantry hoist: drum (axis X, length 6, diameter 3.2, centre at the
    origin) on two bearing pedestals standing on the deck 2.3 below, with a
    spur gear, motor and brake. Drum tinted in game."""
    kit.add("Drum_Accent", kit.smooth(kit.cylinder("Drum", (-2.4, 0, 0), (2.4, 0, 0), 1.5, segments=40)))
    for side in (-1, 1):
        kit.add("Drum_Accent", kit.bevel(kit.cylinder(f"Cheek{side}", (side * 2.4, 0, 0), (side * 2.7, 0, 0), 2.0, segments=40), 0.04))
        # Bearing pedestal and cap.
        pb.part(kit.bevel(kit.box(f"Pedestal{side}", (side * 3.3, -1.25, 0), (0.9, 2.1, 1.8)), 0.06), "PaintedPanelDark")
        pb.part(kit.box(f"Sole{side}", (side * 3.3, -2.25, 0), (1.4, 0.12, 2.4)), "RawSteel")
        pb.part(kit.cylinder(f"Bearing{side}", (side * 2.9, 0, 0), (side * 3.7, 0, 0), 0.62, segments=24), "RawSteel")
        for bz in (-0.95, 0.95):
            pb.part(kit.cylinder(f"Anchor{side}{bz}", (side * 3.3, -2.19, bz), (side * 3.3, -2.0, bz), 0.1, segments=6), "RawSteel")
    pb.part(kit.cylinder("Shaft", (-4.2, 0, 0), (4.2, 0, 0), 0.32, segments=16), "BrushedAluminum")
    # Wire rope wraps on the middle of the drum.
    for i in range(9):
        x = -1.6 + i * 0.32
        pb.part(kit.ring(f"Wrap{i}", (x, 0, 0), (1, 0, 0), 1.6, 0.14, 24, 6), "RawSteel")
    # Spur gear with teeth, pinion and motor on the +X end.
    pb.part(kit.cylinder("Gear", (3.9, 0, 0), (4.2, 0, 0), 1.75, segments=40), "RawSteel")
    for k in range(28):
        ang = TAU * k / 28
        pb.part(kit.box(f"Tooth{k}", (4.05, 1.85 * math.sin(ang), 1.85 * math.cos(ang)), (0.3, 0.22, 0.22), (math.degrees(ang), 0, 0)), "RawSteel")
    pb.part(kit.cylinder("Pinion", (3.9, -1.25, 1.1), (4.2, -1.25, 1.1), 0.55, segments=16), "RawSteel")
    pb.part(kit.bevel(kit.box("Motor", (4.9, -1.35, 1.1), (1.3, 1.5, 1.5)), 0.08), "PaintedPanel", NAVY)
    for k in range(5):
        pb.part(kit.box(f"MotorFin{k}", (4.9, -1.35, 1.1 - 0.6 + k * 0.3), (1.2, 1.62, 0.06)), "PaintedPanel", NAVY)
    pb.part(kit.bevel(kit.box("MotorBase", (4.9, -2.2, 1.1), (1.6, 0.2, 1.8)), 0.03), "RawSteel")
    # Brake drum and caliper on the -X end.
    pb.part(kit.cylinder("BrakeDrum", (-4.3, 0, 0), (-3.9, 0, 0), 0.9, segments=24), "BrushedAluminum")
    pb.part(kit.bevel(kit.box("Caliper", (-4.1, -0.8, 0), (0.6, 0.6, 1.4)), 0.05), "PaintedPanelRed")
    kit.add("Brake_Glow", kit.box("BrakeLamp", (-4.1, -0.45, -0.72), (0.25, 0.12, 0.05)))


def valve_wheel():
    """Handwheel on a valve bonnet: wheel centre at the origin (axis Y,
    diameter 2.4), stem and yoke down to the pipe top 0.8 below. Rim tinted."""
    kit.add("Rim_Accent", kit.smooth(kit.ring("Rim", (0, 0, 0), (0, 1, 0), 1.08, 0.13, 32, 8)))
    for k in range(5):
        ang = TAU * k / 5
        pb.part(kit.cylinder(f"Spoke{k}", (0.2 * math.cos(ang), 0, 0.2 * math.sin(ang)), (1.0 * math.cos(ang), 0, 1.0 * math.sin(ang)), 0.06, segments=8), "BrushedAluminum")
    pb.part(kit.bevel(kit.cylinder("Hub", (0, -0.12, 0), (0, 0.14, 0), 0.24, segments=16), 0.02), "RawSteel")
    pb.part(kit.cylinder("Stem", (0, 0.14, 0), (0, -0.6, 0), 0.08, segments=10), "BrushedAluminum")
    pb.part(kit.cylinder("StemTop", (0, 0.14, 0), (0, 0.3, 0), 0.06, segments=8), "BrushedAluminum")
    for side in (-1, 1):
        pb.part(kit.bevel(kit.box(f"YokePost{side}", (side * 0.32, -0.42, 0), (0.12, 0.42, 0.22)), 0.02), "PaintedPanelDark")
    pb.part(kit.bevel(kit.box("YokeTop", (0, -0.2, 0), (0.8, 0.1, 0.3)), 0.02), "PaintedPanelDark")
    pb.part(kit.bevel(kit.cylinder("Bonnet", (0, -0.63, 0), (0, -0.8, 0), 0.5, segments=20), 0.02), "PaintedPanelDark")
    for k in range(6):
        ang = TAU * k / 6
        pb.part(kit.cylinder(f"BonnetBolt{k}", (0.4 * math.cos(ang), -0.63, 0.4 * math.sin(ang)), (0.4 * math.cos(ang), -0.56, 0.4 * math.sin(ang)), 0.05, segments=6), "RawSteel")
    kit.add("Tag_Accent", kit.box("Tag", (0.55, -0.35, 0.18), (0.02, 0.3, 0.2)))


def _arc_pipe(name, radius, bend, angle, t, segments=16, sides=24):
    """Tube along the elbow arc: starts at (0, 0, t) heading -Z and turns
    toward +Y by `angle` around the centre (0, bend, t)."""
    import bmesh
    from mathutils import Vector

    bm = bmesh.new()
    rings = []
    for i in range(segments + 1):
        phi = angle * i / segments
        c = Vector((0, bend - bend * math.cos(phi), t - bend * math.sin(phi)))
        n = Vector((0, -math.cos(phi), -math.sin(phi)))
        ring = []
        for j in range(sides):
            b = TAU * j / sides
            ring.append(bm.verts.new(c + radius * (math.cos(b) * Vector((1, 0, 0)) + math.sin(b) * n)))
        rings.append(ring)
    for i in range(segments):
        for j in range(sides):
            k = (j + 1) % sides
            bm.faces.new((rings[i][j], rings[i][k], rings[i + 1][k], rings[i + 1][j]))
    bm.faces.new(rings[0])
    bm.faces.new(list(reversed(rings[-1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return kit._from_bmesh(name, bm)


def pipe_elbow_45():
    """45-degree flanged elbow for diameter 4 pipe. The corner (where the two
    pipe axes meet) is the origin; the inlet runs along +Z, flow heads -Z and
    turns up (+Y). Built slightly oversize so it sleeves the pipe Parts."""
    angle, bend, r = math.radians(45), 2.4, 2.15
    t = bend * math.tan(angle / 2)
    pb.part(kit.smooth(_arc_pipe("Bend", r, bend, angle, t)), "RawSteel")
    ends = [((0, 0, t), (0, 0, 1)), ((0, bend - bend * math.cos(angle), t - bend * math.sin(angle)), (0, math.sin(angle), -math.cos(angle)))]
    for i, (p, d) in enumerate(ends):
        p0 = tuple(p[k] - d[k] * 0.05 for k in range(3))
        p1 = tuple(p[k] + d[k] * 0.45 for k in range(3))
        pb.part(kit.bevel(kit.cylinder(f"Flange{i}", p0, p1, 2.7, segments=40), 0.04, 2), "PaintedPanelDark")
        # Bolt heads around the flange (on the side away from the bend).
        from mathutils import Vector

        dv = Vector(d)
        u = dv.orthogonal().normalized()
        v = dv.cross(u)
        for k in range(12):
            b = TAU * k / 12
            c = Vector(p1) + 2.4 * (math.cos(b) * u + math.sin(b) * v)
            pb.part(kit.cylinder(f"Bolt{i}{k}", tuple(c), tuple(c + dv * 0.15), 0.13, segments=6), "RawSteel")
    pb.part(kit.bevel(kit.box("Plate", (2.2, 0.6, t * 0.2), (0.06, 0.8, 1.4)), 0.01), "BrushedAluminum")


PROPS = {
    "Reactor": (reactor, 2048),
    "Crate": (crate, 1024),
    "Console": (console, 1024),
    "DoorFrame": (door_frame, 1024),
    "LightFixture": (light_fixture, 512),
    "Vent": (vent, 512),
    "PumpHousing": (pump_housing, 2048),
    "SluiceGateWide": (lambda: sluice_gate(21.0), 2048),
    "SluiceGateNarrow": (lambda: sluice_gate(11.0), 1024),
    "HoistDrum": (hoist_drum, 1024),
    "ValveWheel": (valve_wheel, 512),
    "PipeElbow45": (pipe_elbow_45, 512),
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
