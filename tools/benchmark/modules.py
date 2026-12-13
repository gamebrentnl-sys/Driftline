"""
modules.py - the benchmark facility's modular kit, one recipe per module.

Conventions (design space, studs): a module's origin is its floor point on
the room-side face of the structure line; the room side is -Z (the module's
"front", Marker_Front). Walls are 8 studs wide (x -4..4) and stand on y = 0.
Floors are 8 x 8 tiles with their walking surface at y = 0. Ceiling pieces
hang below y = 0 (their mounting plane). Collision is NOT part of these
meshes: the layout adds simple boxes (src/shared/Benchmark/Layout.luau).

Run (Blender's Python):
  .venv/bin/python -I tools/benchmark/materials.py          # once
  .venv/bin/python -I tools/benchmark/modules.py --only WallA --render
  .venv/bin/python -I tools/benchmark/modules.py            # all
"""

import argparse
import math
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import envkit as ek  # noqa: E402
import signs  # noqa: E402

FLOOR_OCC = [((-30, -1, -30), (30, 0, 30))]


def chamfered_rect(x0, y0, x1, y1, c):
    """Outline (x, y) of a rectangle with 45-degree corners of size c."""
    return [(x0 + c, y0), (x1 - c, y0), (x1, y0 + c), (x1, y1 - c), (x1 - c, y1), (x0 + c, y1), (x0, y1 - c), (x0, y0 + c)]


def panel(x0, y0, x1, y1, z_front, depth, mat, corner=0.35, bevel=0.05, notch=None):
    """A wall panel plate with cut corners, front face at z_front (toward -Z).
    notch = corners to cut ('tl','tr','bl','br'); default all."""
    pts = []
    corners = notch if notch is not None else ("bl", "br", "tr", "tl")
    c = corner
    # bottom-left, bottom-right, top-right, top-left
    if "bl" in corners:
        pts += [(x0, y0 + c), (x0 + c, y0)]
    else:
        pts += [(x0, y0)]
    if "br" in corners:
        pts += [(x1 - c, y0), (x1, y0 + c)]
    else:
        pts += [(x1, y0)]
    if "tr" in corners:
        pts += [(x1, y1 - c), (x1 - c, y1)]
    else:
        pts += [(x1, y1)]
    if "tl" in corners:
        pts += [(x0 + c, y1), (x0, y1 - c)]
    else:
        pts += [(x0, y1)]
    return ek.prism(pts, "z", z_front, z_front + depth, mat, bevel=bevel)


def seam(obj, x0, y0, x1, y1, z_front, w=0.06, d=0.05):
    """Cut a panel seam groove (horizontal if y0 == y1 else vertical)."""
    if abs(y1 - y0) < 1e-6:
        c = ek.cutter_box((x0, y0 - w / 2, z_front - 0.2), (x1, y0 + w / 2, z_front + d))
    else:
        c = ek.cutter_box((x0 - w / 2, y0, z_front - 0.2), (x0 + w / 2, y1, z_front + d))
    ek.cut(obj, c)


def frame_posts(height, z_front=-0.9, half=0.5, mat="Graphite"):
    """Half posts on both module edges (adjacent modules make one post)."""
    for sx in (-1, 1):
        x_out = 4 * sx
        x_in = x_out - sx * half
        lo, hi = min(x_out, x_in), max(x_out, x_in)
        ek.box((lo, 0, z_front), (hi, height, 0), mat, bevel=0.06)
        # post face plate with fastener column
        ek.box((lo + 0.06 if sx < 0 else lo, 0.2, z_front - 0.08), (hi if sx < 0 else hi - 0.06, height - 0.2, z_front), "PaintBlueGrey", bevel=0.03)
        xb = (x_out + x_in) / 2
        ek.bolt_row((xb, 1.2, z_front - 0.08), (xb, height - 1.2, z_front - 0.08), max(2, int(height / 2.5)), (0, 0, -1), r=0.07)


# --------------------------------------------------------------------------
# Walls
# --------------------------------------------------------------------------


def wall_base(height=12, kick="PaintRed"):
    """Layers 1-2 shared by every lower wall: structure slab, kick base,
    framing rails, posts."""
    ek.low_density(ek.box((-4, 0, 0), (4, height, 0.6), "Graphite", bevel=0.0), 25)  # L1 structure
    frame_posts(height)
    # kick base: dark plinth + coloured kick plate
    ek.box((-3.5, 0, -0.95), (3.5, 0.45, 0), "Graphite", bevel=0.05)
    ek.box((-3.5, 0.45, -0.8), (3.5, 1.45, -0.1), kick, bevel=0.06)
    ek.box((-3.5, 1.45, -0.95), (3.5, 1.7, 0), "Graphite", bevel=0.04)  # rail


def wall_a():
    """Standard corridor wall: big off-white panel with seams and an access
    cover, blue-grey upper band with a recessed light strip and louvers."""
    wall_base()
    # L3 main panel (white), cut corners, seams
    p = panel(-3.45, 1.75, 3.45, 8.25, -0.62, 0.6, "PaintWhite", corner=0.45)
    seam(p, -3.5, 5.6, 3.5, 5.6, -0.62)
    seam(p, 0.9, 1.75, 0.9, 5.6, -0.62)
    # L4 recessed access cover in the lower right field
    cover = panel(1.25, 2.3, 3.0, 4.9, -0.7, 0.12, "PaintLightGrey", corner=0.2, bevel=0.03)
    ek.bolts([(1.45, 2.5, -0.72), (2.8, 2.5, -0.72), (1.45, 4.7, -0.72), (2.8, 4.7, -0.72)], (0, 0, -1), r=0.06, h=0.03)
    ek.cbox((2.12, 3.6, -0.74), (0.5, 0.18, 0.06), "Polymer", bevel=0.02)  # pull handle
    # cable connector + conduit dropping from the band into the panel
    ek.cyl((-2.3, 8.25, -0.9), (-2.3, 6.4, -0.9), 0.16, "Polymer", segments=12)
    ek.cyl((-2.3, 6.45, -0.9), (-2.3, 6.05, -0.9), 0.24, "Steel", segments=12)
    ek.cbox((-2.3, 5.85, -0.78), (0.8, 0.55, 0.32), "Graphite", bevel=0.04)  # junction box
    ek.cbox((-2.05, 5.85, -0.95), (0.12, 0.12, 0.04), "Amber", bevel=0.0, look="Glow")
    # L5 warning plate
    ek.sign_plate((-1.4, 3.6, -0.66), (1.4, 1.4, 0.06), "-z", signs.path("warn_power"), "PaintWhite")
    # mid rail
    ek.box((-3.6, 8.25, -1.0), (3.6, 8.75, 0), "Graphite", bevel=0.06)
    ek.bolt_row((-3.2, 8.5, -1.0), (3.2, 8.5, -1.0), 7, (0, 0, -1), r=0.06)
    # upper band: blue-grey with louvers + light strip
    band = panel(-3.45, 8.75, 3.45, 11.5, -0.5, 0.5, "PaintBlueGrey", corner=0.3, notch=("tl", "tr"))
    ek.cut(band, ek.cutter_box((-3.0, 9.3, -0.7), (-0.6, 10.9, -0.25)))
    ek.box((-2.95, 9.35, -0.3), (-0.65, 10.85, -0.25), "Louver", bevel=0.0)
    for i in range(6):
        y = 9.5 + i * 0.25
        ek.box((-2.95, y, -0.42), (-0.65, y + 0.06, -0.28), "Graphite", bevel=0.0, rot=(30, 0, 0))
    # recessed light strip
    ek.cut(band, ek.cutter_box((0.0, 9.6, -0.7), (3.0, 10.1, -0.3)))
    ek.box((0.0, 9.6, -0.35), (3.0, 10.1, -0.3), "Graphite", bevel=0.0)
    ek.cbox((1.5, 9.85, -0.37), (2.8, 0.22, 0.08), "White", bevel=0.0, look="Glow")
    ek.box((-0.05, 9.55, -0.55), (3.05, 9.62, -0.3), "Steel", bevel=0.0)
    ek.box((-0.05, 10.08, -0.55), (3.05, 10.15, -0.3), "Steel", bevel=0.0)
    # top rail
    ek.box((-3.6, 11.5, -0.9), (3.6, 12.0, 0), "Graphite", bevel=0.05)


def wall_b():
    """Equipment wall: recessed equipment housing (cabinet with display,
    breakers and a vented door) inside a white frame."""
    wall_base(kick="PaintOrange")
    # surround frame (white) with a deep opening
    fr = panel(-3.45, 1.75, 3.45, 8.25, -0.75, 0.75, "PaintWhite", corner=0.45)
    ek.cut(fr, ek.cutter_box((-2.6, 2.4, -1.0), (2.6, 7.6, 0.2)))
    # reveal liner of the opening
    ek.box((-2.62, 2.38, -0.6), (2.62, 7.62, 0.0), "Graphite", bevel=0.0)
    # recessed cabinet body
    ek.box((-2.5, 2.5, -0.45), (2.5, 7.5, -0.2), "PaintBlueGrey", bevel=0.04)
    # left: breaker column
    for i in range(5):
        y = 3.0 + i * 0.85
        ek.cbox((-1.75, y, -0.52), (1.1, 0.6, 0.14), "Polymer", bevel=0.03)
        ek.cbox((-1.95, y, -0.62), (0.18, 0.32, 0.1), "PaintOrange" if i % 2 else "Steel", bevel=0.02)
        ek.cbox((-1.35, y + 0.12, -0.6), (0.18, 0.08, 0.02), "Screen" if i != 3 else "Red", bevel=0, look="Glow")
    # right: display + keypad
    ek.cbox((0.85, 6.1, -0.52), (2.3, 1.6, 0.16), "Graphite", bevel=0.05)
    ek.cbox((0.85, 6.1, -0.61), (2.0, 1.3, 0.02), "Screen", bevel=0, look="Glow")
    ek.cbox((0.85, 4.15, -0.5), (2.3, 1.9, 0.1), "PaintLightGrey", bevel=0.04)
    for i in range(3):
        for j in range(3):
            ek.cbox((0.3 + i * 0.55, 3.7 + j * 0.45, -0.58), (0.38, 0.3, 0.08), "Polymer", bevel=0.02)
    # cable bundle running out of the cabinet top
    for k, x in enumerate((-0.4, -0.15, 0.1)):
        ek.tube([(x, 7.45, -0.38), (x, 7.9, -0.55 - 0.05 * k), (x + 0.1, 8.4, -0.62 - 0.05 * k), (x + 0.1, 9.2, -0.7)], 0.08, "Polymer", sides=8)
    # pipes along the cabinet sides
    for x in (-2.85, 2.85):
        ek.cyl((x, 1.9, -0.95), (x, 8.2, -0.95), 0.14, "Steel", segments=12)
        for y in (2.6, 7.4):
            ek.cbox((x, y, -0.88), (0.45, 0.2, 0.3), "Graphite", bevel=0.03)
    ek.sign_plate((0.85, 7.05, -0.62), (2.2, 0.38, 0.04), "-z", signs.path("label_aux"), "Graphite")
    # mid rail + upper band (plain ribbed)
    ek.box((-3.6, 8.25, -1.0), (3.6, 8.75, 0), "Graphite", bevel=0.06)
    ek.bolt_row((-3.2, 8.5, -1.0), (3.2, 8.5, -1.0), 7, (0, 0, -1), r=0.06)
    band = panel(-3.45, 8.75, 3.45, 11.5, -0.5, 0.5, "PaintWhite", corner=0.3, notch=("tl", "tr"))
    for x in (-2.4, -0.8, 0.8, 2.4):
        seam(band, x, 8.75, x, 11.5, -0.5, w=0.08)
    ek.box((-3.6, 11.5, -0.9), (3.6, 12.0, 0), "Graphite", bevel=0.05)


def wall_c():
    """Service wall: vertical pipe bank with valves in a recessed channel,
    vent grille below, hazard edging."""
    wall_base(kick="PaintRed")
    left = panel(-3.45, 1.75, -1.6, 11.5, -0.62, 0.62, "PaintWhite", corner=0.35, notch=("bl", "tl"))
    right = panel(1.6, 1.75, 3.45, 11.5, -0.62, 0.62, "PaintWhite", corner=0.35, notch=("br", "tr"))
    seam(left, -3.5, 6.0, -1.5, 6.0, -0.62)
    seam(right, 1.5, 6.0, 3.5, 6.0, -0.62)
    # recessed channel back
    ek.box((-1.6, 1.7, -0.25), (1.6, 11.5, 0), "PaintNavy", bevel=0.0)
    for y in (2.2, 5.6, 9.0):
        ek.box((-1.6, y, -0.45), (1.6, y + 0.35, -0.2), "Graphite", bevel=0.03)  # pipe brackets
    # three pipes with flanges and a valve
    for i, x in enumerate((-0.9, 0.0, 0.9)):
        r = 0.26 if i != 1 else 0.32
        ek.cyl((x, 1.7, -0.75), (x, 11.5, -0.75), r, "Steel" if i != 1 else "PaintOrange", segments=20)
        for y in (3.4, 7.8):
            ek.cyl((x, y, -0.75), (x, y + 0.18, -0.75), r + 0.09, "Graphite", segments=20)
    ek.cyl((0.0, 6.2, -1.07), (0.0, 6.2, -1.6), 0.1, "Steel", segments=10)
    ek.ring((0.0, 6.2, -1.6), (0, 0, 1), 0.55, 0.06, "PaintRed", segments=32)
    for a in range(0, 360, 90):
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        ek.cyl((0, 6.2, -1.6), (0.52 * ca, 6.2 + 0.52 * sa, -1.6), 0.04, "PaintRed", segments=8)
    # vent grille on the left panel
    ek.cut(left, ek.cutter_box((-3.0, 2.4, -0.8), (-2.0, 4.6, -0.3)))
    ek.box((-3.0, 2.4, -0.35), (-2.0, 4.6, -0.3), "Louver", bevel=0.0)
    for i in range(8):
        y = 2.55 + i * 0.26
        ek.box((-3.0, y, -0.5), (-2.0, y + 0.05, -0.36), "Graphite", bevel=0.0, rot=(35, 0, 0))
    # hazard edge strips on the channel
    ek.box((-1.75, 1.75, -0.66), (-1.6, 11.5, -0.6), "Hazard", bevel=0.0)
    ek.box((1.6, 1.75, -0.66), (1.75, 11.5, -0.6), "Hazard", bevel=0.0)
    ek.sign_plate((2.5, 4.2, -0.66), (1.2, 1.2, 0.05), "-z", signs.path("warn_pressure"), "PaintWhite")
    ek.sign_plate((2.5, 8.6, -0.66), (1.3, 0.5, 0.05), "-z", signs.path("label_line"), "Graphite")
    ek.box((-3.6, 11.5, -0.9), (3.6, 12.0, 0), "Graphite", bevel=0.05)


def column():
    """Structural column (4 wide, 14 tall): graphite core, white cladding
    with a recessed light slot, base plinth and a top bracket."""
    ek.box((-1.4, 0, -1.4), (1.4, 14, 1.4), "Graphite", bevel=0.08)
    # cladding plates on the 4 sides, leaving the corners as graphite
    for rot in (0, 90, 180, 270):
        a = math.radians(rot)

        def P(x, y, z):
            return (x * math.cos(a) + z * math.sin(a), y, -x * math.sin(a) + z * math.cos(a))

        # front plate (toward -Z before rotation)
        lo = P(-1.05, 1.6, -1.65)
        hi = P(1.05, 11.8, -1.35)
        lo2 = tuple(min(lo[i], hi[i]) for i in range(3))
        hi2 = tuple(max(lo[i], hi[i]) for i in range(3))
        plate = ek.box(lo2, hi2, "PaintWhite", bevel=0.06)
        if rot in (0, 180):
            # light slot
            s0 = P(-0.18, 7.0, -1.75)
            s1 = P(0.18, 11.0, -1.5)
            ek.cut(plate, ek.cutter_box(tuple(min(s0[i], s1[i]) for i in range(3)), tuple(max(s0[i], s1[i]) for i in range(3))))
            g0 = P(-0.1, 7.1, -1.56)
            g1 = P(0.1, 10.9, -1.5)
            ek.box(tuple(min(g0[i], g1[i]) for i in range(3)), tuple(max(g0[i], g1[i]) for i in range(3)), "Cool", bevel=0, look="Glow")
        b0 = P(-0.7, 3.0, -1.7)
        b1 = P(0.7, 3.35, -1.62)
        ek.box(tuple(min(b0[i], b1[i]) for i in range(3)), tuple(max(b0[i], b1[i]) for i in range(3)), "Graphite", bevel=0.02)
    # seams, label, conduit with junction box on the front face (toward -Z)
    for y in (5.2, 9.0):
        ek.box((-1.06, y - 0.04, -1.67), (1.06, y + 0.04, -1.63), "Graphite", bevel=0.0)
    ek.sign_plate((0, 5.9, -1.68), (1.6, 0.4, 0.04), "-z", signs.path("label_line"), "Graphite")
    ek.cyl((1.25, 1.55, -1.75), (1.25, 11.8, -1.75), 0.12, "Polymer", segments=10, bevel=0.0)
    ek.cbox((1.25, 4.2, -1.8), (0.55, 0.8, 0.3), "Graphite", bevel=0.04)
    ek.cbox((1.25, 4.35, -1.96), (0.12, 0.12, 0.03), "Amber", bevel=0.0, look="Glow")
    for y in (2.5, 7.5, 10.5):
        ek.box((1.05, y, -1.95), (1.45, y + 0.15, -1.62), "Steel", bevel=0.01)
    # plinth
    ek.box((-1.75, 0, -1.75), (1.75, 1.2, 1.75), "Graphite", bevel=0.1)
    ek.box((-1.8, 1.2, -1.8), (1.8, 1.55, 1.8), "PaintOrange", bevel=0.05)
    # top bracket (flares into the ceiling beam)
    ek.box((-1.75, 11.8, -1.75), (1.75, 12.6, 1.75), "Graphite", bevel=0.08)
    ek.prism([(-1.6, 12.6), (1.6, 12.6), (2.4, 14.0), (-2.4, 14.0)], "z", -1.2, 1.2, "Graphite", bevel=0.06)
    for x in (-1.5, 1.5):
        ek.bolts([(x, 12.2, -1.77), (x, 12.2, 1.77)], (0, 0, 1), r=0.08)


# --------------------------------------------------------------------------
# Floors
# --------------------------------------------------------------------------


def floor_plate():
    """8 x 8 floor: 4 tread panels in a graphite grid with a steel border
    trim, recessed seams; top surface at y = 0."""
    ek.box((-4, -0.6, -4), (4, -0.25, 4), "Underlay", bevel=0)
    ek.box((-4, -0.25, -4), (4, -0.05, 4), "Graphite", bevel=0.02)  # grid frame
    for ix in (-1, 1):
        for iz in (-1, 1):
            cx, cz = ix * 2, iz * 2
            ek.box((cx - 1.88, -0.2, cz - 1.88), (cx + 1.88, 0.0, cz + 1.88), "TreadPlate" if (ix * iz) > 0 else "FloorPaint", bevel=0.04)
            for dx in (-1.6, 1.6):
                for dz in (-1.6, 1.6):
                    ek.cyl((cx + dx, -0.02, cz + dz), (cx + dx, 0.02, cz + dz), 0.07, "Steel", segments=8, bevel=0.01)


def floor_walkway():
    """8 x 8 walkway tile: anti-slip rubber centre strip, painted borders with
    directional chevrons, steel nosing."""
    ek.box((-4, -0.6, -4), (4, -0.2, 4), "Underlay", bevel=0)
    ek.box((-4, -0.2, -4), (-2.2, 0.0, 4), "FloorPaint", bevel=0.03)
    ek.box((2.2, -0.2, -4), (4, 0.0, 4), "FloorPaint", bevel=0.03)
    ek.box((-2.15, -0.2, -3.98), (2.15, 0.0, 3.98), "Rubber", bevel=0.03)
    for x in (-2.2, 2.2):
        ek.box((x - 0.08, -0.15, -4), (x + 0.08, 0.01, 4), "Steel", bevel=0.02)
    # painted direction marks (thin raised paint)
    for z in (-2.0, 2.0):
        ek.sign_plate((-3.1, 0.006, z), (1.4, 0.012, 1.4), "+y", signs.path("floor_arrow"), "FloorPaint", thickness=0.01)
        ek.sign_plate((3.1, 0.006, z), (1.4, 0.012, 1.4), "+y", signs.path("floor_arrow"), "FloorPaint", thickness=0.01)


def floor_trench():
    """8 x 8 tile with a cable trench under a grate along X, hatches beside."""
    ek.box((-4, -1.6, -4), (4, -1.2, 4), "Underlay", bevel=0)
    for z0, z1 in ((-4, -1.0), (1.0, 4)):
        ek.box((-4, -0.2, z0), (4, 0.0, z1), "FloorPaint", bevel=0.04)
        ek.box((-4, -1.2, z0), (4, -0.2, z1), "Underlay", bevel=0.0)
    # trench walls + cable trays inside
    ek.box((-4, -1.2, -1.0), (4, -1.0, 1.0), "Graphite", bevel=0)
    for i, z in enumerate((-0.55, -0.15, 0.25, 0.6)):
        ek.tube([(-4, -0.85, z), (-1.5, -0.8 - 0.05 * (i % 2), z + 0.05), (1.5, -0.85, z - 0.05), (4, -0.85, z)], 0.11, "Polymer" if i != 2 else "PaintOrange", sides=8)
    # grate cover with steel frame
    ek.box((-4, -0.12, -1.0), (4, -0.02, 1.0), "Grate", bevel=0.0)
    ek.box((-4, -0.2, -1.12), (4, 0.0, -0.95), "Steel", bevel=0.03)
    ek.box((-4, -0.2, 0.95), (4, 0.0, 1.12), "Steel", bevel=0.03)
    # access hatch on one side
    ek.box((-3.2, -0.01, 1.6), (-0.6, 0.02, 3.6), "PaintLightGrey", bevel=0.03)
    ek.cbox((-1.9, 0.03, 2.6), (0.6, 0.04, 0.16), "Polymer", bevel=0.01)
    ek.bolts([(-3.0, 0.02, 1.8), (-0.8, 0.02, 1.8), (-3.0, 0.02, 3.4), (-0.8, 0.02, 3.4)], (0, 1, 0), r=0.06, h=0.03)
    ek.box((0.4, -0.01, -3.6), (3.4, 0.015, -1.6), "Hazard", bevel=0.0)


def wall_upper():
    """Upper hall wall (8 x 12, stacked above the lower walls): blue-grey
    structural panels, a recessed light band, a ventilation box."""
    ek.low_density(ek.box((-4, 0, 0), (4, 12, 0.6), "Graphite", bevel=0.0), 25)
    frame_posts(12)
    ek.box((-3.6, 0, -0.9), (3.6, 0.5, 0), "Graphite", bevel=0.05)
    lower = panel(-3.45, 0.5, 3.45, 5.4, -0.55, 0.55, "PaintBlueGrey", corner=0.4)
    seam(lower, -1.15, 0.5, -1.15, 5.4, -0.55)
    seam(lower, 1.15, 0.5, 1.15, 5.4, -0.55)
    # recessed light band
    ek.box((-3.6, 5.4, -0.25), (3.6, 6.4, 0), "Graphite", bevel=0.0)
    ek.cbox((0, 5.9, -0.3), (6.6, 0.3, 0.08), "White", bevel=0.0, look="Glow")
    ek.box((-3.6, 5.3, -0.95), (3.6, 5.45, -0.2), "Steel", bevel=0.02)
    ek.box((-3.6, 6.35, -0.95), (3.6, 6.5, -0.2), "Steel", bevel=0.02)
    upper = panel(-3.45, 6.5, 3.45, 11.5, -0.55, 0.55, "PaintNavy", corner=0.4)
    seam(upper, -3.5, 9.0, 3.5, 9.0, -0.55)
    # ventilation box with louver face
    ek.box((-2.6, 7.2, -1.4), (0.6, 8.6, -0.55), "PaintLightGrey", bevel=0.06)
    ek.box((-2.4, 7.35, -1.42), (0.4, 8.45, -1.38), "Louver", bevel=0.0)
    for i in range(5):
        y = 7.45 + i * 0.2
        ek.box((-2.4, y, -1.52), (0.4, y + 0.05, -1.4), "Graphite", bevel=0.0, rot=(35, 0, 0))
    ek.cyl((1.6, 7.9, -0.9), (1.6, 11.6, -0.9), 0.22, "Polymer", segments=12)
    ek.cyl((2.3, 7.9, -0.9), (2.3, 11.6, -0.9), 0.16, "PaintOrange", segments=12)
    ek.cbox((1.95, 7.9, -0.85), (1.3, 0.5, 0.4), "Graphite", bevel=0.04)
    ek.box((-3.6, 11.5, -0.9), (3.6, 12.0, 0), "Graphite", bevel=0.05)


def ceiling_bay():
    """8 x 8 ceiling bay hanging below its mounting plane (y = 0): edge
    beams, recessed panel, light fixture with diffuser, round air outlet,
    maintenance hatch."""
    ek.low_density(ek.box((-4, 0, -4), (4, 0.4, 4), "Underlay", bevel=0.0), 20)
    for sx in (-1, 1):  # half beams on the bay edges
        ek.box((sx * 4 - (0.3 if sx > 0 else 0), -1.1, -4), (sx * 4 + (0.3 if sx < 0 else 0), 0, 4), "Graphite", bevel=0.05)
        ek.box((-4, -1.1, sx * 4 - (0.3 if sx > 0 else 0)), (4, 0, sx * 4 + (0.3 if sx < 0 else 0)), "Graphite", bevel=0.05)
    pan = ek.box((-3.7, -0.45, -3.7), (3.7, 0, 3.7), "PaintLightGrey", bevel=0.04)
    for x in (-1.2, 1.2):
        ek.cut(pan, ek.cutter_box((x - 0.03, -0.6, -3.7), (x + 0.03, -0.4, 3.7)))
    # light fixture along Z
    ek.box((-0.75, -0.95, -3.0), (0.75, -0.45, 3.0), "PaintWhite", bevel=0.06)
    ek.box((-0.5, -0.99, -2.8), (0.5, -0.9, 2.8), "White", bevel=0.0, look="Glow")
    for z in (-3.05, 3.05):
        ek.box((-0.8, -1.0, z - 0.1), (0.8, -0.45, z + 0.1), "Graphite", bevel=0.03)
    # round air outlet
    ek.cyl((2.5, -0.45, 2.3), (2.5, -0.7, 2.3), 0.95, "PaintWhite", segments=32, bevel=0.04)
    for r in (0.75, 0.55, 0.35):
        ek.cyl((2.5, -0.7, 2.3), (2.5, -0.78, 2.3), r, "Graphite" if r != 0.55 else "Steel", segments=32, bevel=0.02)
    ek.cyl((2.5, -0.78, 2.3), (2.5, -0.85, 2.3), 0.15, "Graphite", segments=16, bevel=0.02)
    # maintenance hatch
    ek.box((-3.3, -0.52, -3.3), (-1.6, -0.45, -1.6), "PaintWhite", bevel=0.02)
    ek.bolts([(-3.15, -0.52, -3.15), (-1.75, -0.52, -3.15), (-3.15, -0.52, -1.75), (-1.75, -0.52, -1.75)], (0, -1, 0), r=0.05, h=0.03)
    # cable drop to the fixture
    ek.cyl((-0.5, -0.45, 0.0), (-0.5, -0.0, 0.0), 0.08, "Polymer", segments=8)


def beam16():
    """16-stud I-beam under its mounting plane, along X, with stiffeners."""
    ek.box((-8, -0.35, -0.8), (8, 0, 0.8), "Graphite", bevel=0.05)  # top flange
    ek.box((-8, -2.0, -0.8), (8, -1.65, 0.8), "Graphite", bevel=0.05)  # bottom flange
    ek.box((-8, -1.65, -0.18), (8, -0.35, 0.18), "Graphite", bevel=0.03)  # web
    for i in range(9):
        x = -8 + i * 2
        if abs(x) < 7.9:
            for sz in (-1, 1):
                ek.box((x - 0.1, -1.65, sz * 0.18 if sz > 0 else -0.75), (x + 0.1, -0.35, 0.75 if sz > 0 else -0.18), "Graphite", bevel=0.02)
    ek.bolt_row((-7.5, -2.0, -0.5), (7.5, -2.0, -0.5), 9, (0, -1, 0), r=0.07)
    ek.bolt_row((-7.5, -2.0, 0.5), (7.5, -2.0, 0.5), 9, (0, -1, 0), r=0.07)
    for x in (-5.0, 3.0):
        ek.sign_plate((x, -1.0, -0.2), (1.6, 0.5, 0.04), "-z", signs.path("label_line"), "Graphite")


def duct8():
    """Flexible ribbed air duct along X (radius 1), hung by straps."""
    y = -1.7
    ek.cyl((-4, y, 0), (4, y, 0), 1.0, "PaintBlueGrey", segments=32, bevel=0.0)
    for i in range(16):
        x = -3.75 + i * 0.5
        ek.cyl((x - 0.07, y, 0), (x + 0.07, y, 0), 1.07, "PaintBlueGrey", segments=32, bevel=0.03)
    for x in (-2.0, 2.0):
        ek.ring((x, y, 0), (1, 0, 0), 1.12, 0.07, "Steel", segments=32, minor_segments=6)
        ek.cyl((x, y + 1.1, 0), (x, 0, 0), 0.06, "Steel", segments=8)
        ek.cbox((x, -0.1, 0), (0.6, 0.2, 0.6), "Graphite", bevel=0.03)


def duct_joint():
    """Duct coupling: rigid collar with flanges, bolts, a branch outlet."""
    y = -1.7
    ek.cyl((-1.2, y, 0), (1.2, y, 0), 1.15, "PaintWhite", segments=32, bevel=0.05)
    for x in (-1.2, 1.2):
        ek.cyl((x - 0.12, y, 0), (x + 0.12, y, 0), 1.3, "Graphite", segments=32, bevel=0.03)
    ek.cyl((0, y - 0.5, 0), (0, y - 1.6, 0), 0.5, "PaintWhite", segments=24, bevel=0.04)
    ek.cyl((0, y - 1.5, 0), (0, y - 1.75, 0), 0.65, "Graphite", segments=24, bevel=0.03)
    ek.cyl((0, y - 1.74, 0), (0, y - 1.8, 0), 0.5, "Louver", segments=24, bevel=0.0)
    ek.sign_plate((0, y + 0.3, -1.18), (1.4, 0.5, 0.05), "-z", signs.path("label_aux"), "Graphite")
    ek.cbox((0, -0.15, 0), (2.4, 0.3, 0.8), "Graphite", bevel=0.04)
    ek.cyl((-0.9, -0.3, 0), (-0.9, y + 1.1, 0), 0.07, "Steel", segments=8)
    ek.cyl((0.9, -0.3, 0), (0.9, y + 1.1, 0), 0.07, "Steel", segments=8)


def cable_tray8():
    """Cable tray along X with a bundle of cables and trapeze hangers."""
    y = -1.0
    ek.box((-4, y - 0.08, -0.9), (4, y, 0.9), "Graphite", bevel=0.02)
    for sz in (-1, 1):
        ek.box((-4, y - 0.08, sz * 0.9 - 0.05), (4, y + 0.45, sz * 0.9 + 0.05), "Steel", bevel=0.02)
    cols = ["Polymer", "Polymer", "PaintOrange", "Polymer", "PaintBlueGrey", "Polymer"]
    for i, c in enumerate(cols):
        z = -0.65 + i * 0.26
        r = 0.11 if c == "Polymer" else 0.09
        ek.tube([(-4, y + r, z), (-1.5, y + r + 0.03 * (i % 3), z + 0.03), (1.5, y + r, z - 0.04), (4, y + r, z)], r, c, sides=8)
    for x in (-3.0, 3.0):
        ek.box((x - 0.12, y - 0.3, -1.1), (x + 0.12, y - 0.08, 1.1), "Graphite", bevel=0.03)
        for sz in (-1, 1):
            ek.cyl((x, y - 0.3, sz * 1.0), (x, 0, sz * 1.0), 0.05, "Steel", segments=8)


def pipe_run8():
    """Three service pipes along X with clamps and a flange pair."""
    specs = [(-0.6, -1.0, 0.32, "PaintWhite"), (0.3, -1.1, 0.24, "Steel"), (1.0, -0.95, 0.2, "PaintOrange")]
    for z, y, r, m in specs:
        ek.cyl((-4, y, z), (4, y, z), r, m, segments=20, bevel=0.0)
        ek.cyl((-0.15, y, z), (0.15, y, z), r + 0.1, "Graphite", segments=20, bevel=0.03)
    for x in (-2.5, 2.5):
        ek.box((x - 0.15, -1.55, -1.1), (x + 0.15, -1.4, 1.4), "Graphite", bevel=0.03)
        for zz in (-1.0, 1.3):
            ek.cyl((x, -1.4, zz), (x, 0, zz), 0.06, "Steel", segments=8)
        for z, y, r, m in specs:
            ek.ring((x, y, z), (1, 0, 0), r + 0.04, 0.05, "Steel", segments=20, minor_segments=6)


def railing8():
    """Guard railing along X, on the floor (y = 0), room side -Z."""
    for x in (-3.9, 0.0, 3.9):
        ek.box((x - 0.14, 0, -0.14), (x + 0.14, 3.6, 0.14), "Graphite", bevel=0.04)
        ek.box((x - 0.3, 0, -0.3), (x + 0.3, 0.12, 0.3), "Graphite", bevel=0.03)
    ek.cyl((-4, 3.6, 0), (4, 3.6, 0), 0.13, "PaintOrange", segments=16, bevel=0.0)
    ek.cyl((-4, 2.2, 0), (4, 2.2, 0), 0.08, "Steel", segments=12, bevel=0.0)
    ek.box((-4, 0, -0.05), (4, 0.6, 0.05), "Hazard", bevel=0.01)


def bridge8():
    """8-long walkway bridge along X, 6 wide, grate deck, railings."""
    ek.box((-4, -0.25, -2.7), (4, -0.05, 2.7), "Grate", bevel=0.0)
    for sz in (-1, 1):
        ek.box((-4, -1.2, sz * 2.85 - 0.18), (4, 0.05, sz * 2.85 + 0.18), "Graphite", bevel=0.05)
        ek.box((-4, -1.2, sz * 2.85 - 0.18 - (0.1 if sz < 0 else 0)), (4, -1.05, sz * 2.85 + 0.18 + (0.1 if sz > 0 else 0)), "Graphite", bevel=0.03)
    for x in (-3.0, 0.0, 3.0):
        ek.box((x - 0.12, -1.2, -2.7), (x + 0.12, -0.25, 2.7), "Graphite", bevel=0.03)
    for sz in (-1, 1):
        z = sz * 2.85
        for x in (-3.9, 0.0, 3.9):
            ek.box((x - 0.12, 0.05, z - 0.12), (x + 0.12, 3.6, z + 0.12), "Graphite", bevel=0.04)
        ek.cyl((-4, 3.6, z), (4, 3.6, z), 0.12, "PaintOrange", segments=16, bevel=0.0)
        ek.cyl((-4, 2.1, z), (4, 2.1, z), 0.08, "Steel", segments=12, bevel=0.0)
        ek.box((-4, 0.05, z - 0.04), (4, 0.5, z + 0.04), "PaintOrange", bevel=0.01)
    ek.cyl((-4, -0.7, 0.0), (4, -0.7, 0.0), 0.18, "Polymer", segments=12, bevel=0.0)


def platform_ring():
    """Observation ring around the reactor (inner r 7, outer 12) at y = 0,
    on struts down to the hall floor (y = -10). Bridge gap on -X."""
    ek.lathe([(7.0, -0.25), (12.0, -0.25), (12.0, -0.05), (7.0, -0.05)], "Grate", segments=48)
    ek.lathe([(11.8, -1.3), (12.25, -1.3), (12.25, 0.1), (11.8, 0.1)], "Graphite", segments=48)
    ek.lathe([(6.8, -1.3), (7.2, -1.3), (7.2, 0.6), (6.8, 0.6)], "Graphite", segments=48)
    ek.lathe([(8.9, -1.25), (9.3, -1.25), (9.3, -0.25), (8.9, -0.25)], "Graphite", segments=48)
    for k in range(24):
        a = math.radians(k * 15)
        ca, sa = math.cos(a), -math.sin(a)
        # radial joists
        p0 = (7.1 * ca, -0.75, 7.1 * sa)
        p1 = (11.9 * ca, -0.75, 11.9 * sa)
        ek.cyl(p0, p1, 0.16, "Graphite", segments=6, bevel=0.0)
        deg = k * 15
        if 160 <= deg <= 200:
            continue
        # rail posts
        ek.cyl((12.0 * ca, 0.1, 12.0 * sa), (12.0 * ca, 3.6, 12.0 * sa), 0.12, "Graphite", segments=8, bevel=0.02)
    # top / mid rails as arcs (lathe tubes), skipping the bridge gap (-X = 180 deg)
    for y, rr, m in ((3.6, 0.13, "PaintOrange"), (2.1, 0.08, "Steel")):
        ek.lathe([(12.0 - rr, y - rr), (12.0 + rr, y - rr), (12.0 + rr, y + rr), (12.0 - rr, y + rr)], m, segments=48, a0=-160, a1=160)
    ek.lathe([(11.96, 0.1), (12.04, 0.1), (12.04, 0.55), (11.96, 0.55)], "Hazard", segments=48, a0=-160, a1=160)
    # struts to the hall floor
    for k in range(6):
        a = math.radians(30 + k * 60)
        ca, sa = math.cos(a), -math.sin(a)
        ek.cyl((10.5 * ca, -1.3, 10.5 * sa), (12.5 * ca, -10.0, 12.5 * sa), 0.45, "Graphite", segments=12, bevel=0.04)
        ek.cbox((12.5 * ca, -9.8, 12.5 * sa), (1.6, 0.4, 1.6), "Graphite", bevel=0.05)


def console():
    """Angled operator console, 4 wide, front at -Z, on the floor."""
    ek.prism([(-1.3, 0), (1.2, 0), (1.2, 2.6), (0.6, 3.6), (-0.2, 3.6), (-1.3, 2.9)], "x", -2.0, 2.0, "Graphite", bevel=0.06)
    for x in (-2.05, 2.05):
        ek.prism([(-1.4, 0), (1.3, 0), (1.3, 2.7), (0.65, 3.7), (-0.25, 3.7), (-1.4, 3.0)], "x", x - 0.12, x + 0.12, "PaintWhite", bevel=0.04)
    # angled screen on the top face (between (z=-1.3,y=2.9) and (z=-0.2,y=3.6))
    ek.cbox((0, 3.25, -0.75), (3.2, 0.12, 1.1), "Polymer", bevel=0.03, rot=(32, 0, 0))
    ek.cbox((0, 3.33, -0.72), (2.9, 0.04, 0.85), "Screen", bevel=0.0, look="Glow", rot=(32, 0, 0))
    ek.cbox((0, 2.35, -1.42), (3.6, 0.9, 0.12), "PaintLightGrey", bevel=0.03)
    for i in range(6):
        ek.cbox((-1.4 + i * 0.56, 2.45, -1.5), (0.32, 0.22, 0.08), "PaintOrange" if i == 4 else "Polymer", bevel=0.02)
    ek.box((-1.9, 0, -1.4), (1.9, 0.3, 1.3), "Graphite", bevel=0.03)
    ek.box((-1.6, 0.4, -1.42), (1.6, 1.8, -1.33), "Louver", bevel=0.0)
    ek.tube([(0.8, 0.3, 1.2), (0.8, 0.15, 1.8), (0.9, 0.12, 2.6)], 0.12, "Polymer", sides=8)


def _polar(r, deg, y):
    a = math.radians(deg)
    return (r * math.cos(a), y, -r * math.sin(a))


def reactor():
    """Flux reactor, origin at the hall floor centre, 38 tall (to the hall
    ceiling). Layers from the floor up: octagonal reinforced plinth with
    hazard band and mounting brackets, white service tier with access
    panels, ribbed lower housing fed by coolant loops, glass containment
    column with stacked energy bands and struts, layered upper housing,
    crown conduits into the ceiling."""
    # plinth (octagon)
    ek.lathe([(0, 0), (12.0, 0), (12.0, 1.6), (11.5, 2.2), (0, 2.2)], "Graphite", segments=8)
    ek.lathe([(11.95, 0.55), (12.12, 0.55), (12.12, 1.2), (11.95, 1.2)], "Hazard", segments=8)
    # service tier
    ek.lathe([(0, 2.2), (10.0, 2.2), (10.0, 3.7), (9.4, 4.3), (8.2, 4.3), (8.2, 4.7), (0, 4.7)], "PaintWhite", segments=48)
    ek.lathe([(10.0, 2.2), (10.15, 2.2), (10.15, 2.6), (10.0, 2.6)], "Graphite", segments=48)
    for k in range(12):
        deg = k * 30 + 15
        x, _, z = _polar(10.02, deg, 0)
        # access panel: a box tangent to the drum
        ek.cbox((x, 3.05, z), (2.2, 1.0, 0.14), "PaintLightGrey", bevel=0.03, rot=(0, deg - 90, 0))
        hx, _, hz = _polar(10.1, deg, 0)
        ek.cbox((hx, 3.05, hz), (0.5, 0.14, 0.1), "Polymer", bevel=0.02, rot=(0, deg - 90, 0))
    for k in range(8):  # mounting brackets on the plinth
        deg = k * 45 + 22.5
        a = math.radians(deg)
        ek.prism([(0, 2.2), (2.4, 2.2), (2.4, 2.7), (0.6, 5.6), (0, 5.6)], "x", -0.35, 0.35, "Graphite", bevel=0.05)
        obj = ek._parts[-1]["obj"]
        from mathutils import Matrix
        obj.data.transform(Matrix.Rotation(math.radians(90), 4, "Y"))  # profile along +X
        obj.data.transform(Matrix.Translation((8.0, 0, 0)))
        obj.data.transform(Matrix.Rotation(a, 4, "Y"))
        bx, _, bz = _polar(9.6, deg, 0)
        ek.bolts([(bx, 2.22, bz)], (0, 1, 0), r=0.16, h=0.08)
    # lower housing with ribs and inset channels
    ek.lathe([(0, 4.7), (7.2, 4.7), (7.2, 9.0), (6.6, 9.6), (5.6, 9.6), (5.6, 10.0), (0, 10.0)], "PaintWhite", segments=48)
    for k in range(16):
        deg = k * 22.5
        x, _, z = _polar(7.35, deg, 0)
        ek.cbox((x, 6.9, z), (0.4, 4.4, 0.55), "Graphite", bevel=0.05, rot=(0, deg - 90, 0))
        if k % 2:
            x2, _, z2 = _polar(7.22, deg + 11.25, 0)
            ek.cbox((x2, 6.6, z2), (1.6, 2.6, 0.08), "PaintNavy", bevel=0.02, rot=(0, deg + 11.25 - 90, 0))
            x3, _, z3 = _polar(7.27, deg + 11.25, 0)
            ek.cbox((x3, 7.5, z3), (0.9, 0.12, 0.06), "Cool", bevel=0.0, look="Glow", rot=(0, deg + 11.25 - 90, 0))
    # coolant loops (orange) from the service tier into the housing
    for k in range(4):
        deg = 45 + k * 90
        pts = [_polar(9.4, deg, 4.3), _polar(9.4, deg, 7.4), _polar(8.9, deg, 8.6), _polar(7.6, deg, 8.9), _polar(7.0, deg, 8.9)]
        ek.tube(pts, 0.5, "PaintOrange", sides=16)
        for y in (5.2, 6.6):
            ek.cyl(_polar(9.4, deg, y - 0.15), _polar(9.4, deg, y + 0.15), 0.62, "Graphite", segments=16, bevel=0.03)
        ek.cyl(_polar(9.4, deg, 4.3), _polar(9.4, deg, 4.75), 0.75, "Steel", segments=16, bevel=0.04)
    # containment column
    ek.cyl((0, 10.0, 0), (0, 27.0, 0), 4.6, "Window", segments=48, bevel=0.0, look="Glass")
    ek.cyl((0, 10.0, 0), (0, 27.0, 0), 1.9, "Cool", segments=24, bevel=0.0, look="Glow")
    for i in range(10):
        y = 11.0 + i * 1.6
        ek.lathe([(4.62, y), (5.15, y), (5.15, y + 0.55), (4.62, y + 0.55)], "Cool", segments=48, look="Glow")
        ek.lathe([(4.6, y + 0.62), (5.35, y + 0.62), (5.45, y + 0.8), (5.35, y + 0.98), (4.6, y + 0.98)], "Graphite", segments=48)
    ek.lathe([(4.6, 10.0), (6.0, 10.0), (6.0, 10.8), (4.6, 10.8)], "Steel", segments=48)
    for k in range(6):
        deg = k * 60 + 30
        x, _, z = _polar(5.75, deg, 0)
        ek.cbox((x, 18.5, z), (0.7, 17.0, 0.9), "Graphite", bevel=0.06, rot=(0, deg - 90, 0))
        xs, _, zs = _polar(6.22, deg, 0)
        ek.cbox((xs, 18.5, zs), (0.3, 15.0, 0.08), "PaintWhite", bevel=0.02, rot=(0, deg - 90, 0))
    # upper housing
    ek.lathe([(0, 26.6), (6.2, 26.6), (6.2, 27.2), (7.2, 27.9), (7.6, 30.4), (6.6, 31.4), (4.0, 31.9), (0, 31.9)], "PaintWhite", segments=48)
    ek.lathe([(7.25, 28.4), (7.75, 28.4), (7.75, 29.6), (7.25, 29.6)], "Graphite", segments=48)
    ek.lathe([(7.74, 28.75), (7.8, 28.75), (7.8, 29.25), (7.74, 29.25)], "Cool", segments=48, look="Glow")
    for k in range(8):
        deg = k * 45
        x, _, z = _polar(7.0, deg, 0)
        ek.cbox((x, 30.9, z), (1.2, 1.2, 0.9), "Graphite", bevel=0.06, rot=(-25, deg - 90, 0))
    # crown conduits into the ceiling
    for k in range(4):
        deg = k * 90 + 45
        p0 = _polar(3.2, deg, 31.9)
        ek.tube([p0, _polar(3.6, deg, 34.0), _polar(5.0, deg, 36.0), _polar(6.0, deg, 38.0)], 0.7, "PaintBlueGrey", sides=16)
        ek.cyl(_polar(3.2, deg, 31.85), _polar(3.25, deg, 32.5), 0.95, "Graphite", segments=16, bevel=0.04)
        ek.cyl(_polar(6.0, deg, 37.3), _polar(6.0, deg, 38.0), 0.95, "Graphite", segments=16, bevel=0.04)
    ek.cyl((0, 31.9, 0), (0, 38.0, 0), 1.4, "Graphite", segments=24, bevel=0.05)
    for y in (33.0, 35.0, 37.0):
        ek.cyl((0, y, 0), (0, y + 0.3, 0), 1.7, "Steel", segments=24, bevel=0.03)
    # floor power conduits leaving the plinth
    for k in range(4):
        deg = k * 90
        ek.tube([_polar(11.0, deg, 1.6), _polar(12.6, deg, 1.0), _polar(14.0, deg, 0.4), _polar(16.0, deg, 0.35)], 0.4, "Polymer", sides=12)
        ek.cbox(_polar(15.0, deg, 0.4), (0.8, 0.8, 1.4), "Graphite", bevel=0.05, rot=(0, deg - 90, 0))
    # signage on the four axis sides of the service tier and plinth
    for normal, pos in (("-z", (0, 3.0, -10.15)), ("+z", (0, 3.0, 10.15)), ("-x", (-10.15, 3.0, 0)), ("+x", (10.15, 3.0, 0))):
        size = (2.6, 0.55, 0.06) if "z" in normal else (0.06, 0.55, 2.6)
        ek.sign_plate(pos, size, normal, signs.path("label_core"), "Graphite")
    for normal, pos in (("-z", (0, 1.2, -12.2)), ("+z", (0, 1.2, 12.2))):
        ek.sign_plate(pos, (6.0, 0.6, 0.06), normal, signs.path("stencil_core"), "PaintWhite")


def mech_door():
    """Heavy mechanical doorway, 16 wide x 14 tall, opening 8 x 10 in the
    middle, built symmetric (both faces dressed), wall line at z = 0."""
    for side in (-1, 1):  # side blocks
        x0, x1 = (-8, -4.6) if side < 0 else (4.6, 8)
        ek.box((x0, 0, -1.6), (x1, 14, 1.6), "Graphite", bevel=0.08)
        for f in (-1, 1):
            z0, z1 = (-1.95, -1.6) if f < 0 else (1.6, 1.95)
            ek.box((x0 + 0.4, 1.4, z0), (x1 - 0.3, 9.6, z1), "PaintWhite", bevel=0.06)
            ek.box((x0 + 0.4, 0.0, z0 - (0.05 if f < 0 else 0)), (x1 - 0.3, 1.4, z1 + (0.05 if f > 0 else 0)), "PaintOrange", bevel=0.05)
            ek.box((x0 + 0.6, 10.0, z0), (x1 - 0.5, 13.4, z1), "PaintBlueGrey", bevel=0.06)
            zf = z0 if f < 0 else z1
            n = "-z" if f < 0 else "+z"
            ek.bolt_row((x0 + 0.7, 9.3, zf), (x1 - 0.6, 9.3, zf), 4, (0, 0, f), r=0.07)
    # header housing with a chamfered underside
    ek.prism([(-4.6, 10.0), (4.6, 10.0), (4.6, 14), (-4.6, 14)], "z", -1.4, 1.4, "Graphite", bevel=0.08)
    for f in (-1, 1):
        zz = (-2.2, -1.4) if f < 0 else (1.4, 2.2)
        ek.prism([(-4.6, 10.6), (4.6, 10.6), (5.4, 11.4), (5.4, 13.2), (-5.4, 13.2), (-5.4, 11.4)], "z", zz[0], zz[1], "PaintBlueGrey", bevel=0.07)
        zs = zz[0] if f < 0 else zz[1]
        ek.sign_plate((0, 12.0, zs + f * 0.03), (5.0, 1.25, 0.06), "-z" if f < 0 else "+z", signs.path("label_maint"), "Graphite")
        for x in (-4.0, 4.0):
            ek.cbox((x, 12.0, zs + f * 0.12), (0.45, 0.45, 0.2), "Graphite", bevel=0.04)
            ek.cbox((x, 12.0, zs + f * 0.25), (0.3, 0.3, 0.08), "Amber", bevel=0.0, look="Glow")
        # hydraulic rams from header to jambs
        for sx in (-1, 1):
            p0 = (sx * 3.2, 10.7, zs + f * 0.35)
            p1 = (sx * 4.4, 7.0, zs + f * 0.35)
            ek.cyl(p0, (p0[0] + (p1[0] - p0[0]) * 0.55, p0[1] + (p1[1] - p0[1]) * 0.55, p0[2]), 0.28, "Graphite", segments=16, bevel=0.03)
            ek.cyl(p0, p1, 0.12, "Steel", segments=12, bevel=0.0)
            ek.cyl((p1[0], p1[1] - 0.2, p1[2]), (p1[0], p1[1] + 0.2, p1[2]), 0.3, "Graphite", segments=12, bevel=0.03)
    # reinforced surround frame (orange inner jambs with hazard edges)
    for sx in (-1, 1):
        x0, x1 = (-4.6, -4.0) if sx < 0 else (4.0, 4.6)
        ek.box((x0, 0, -1.3), (x1, 10.0, 1.3), "PaintOrange", bevel=0.05)
        ek.box((x0 + (0.45 if sx < 0 else 0), 0.3, -1.32), (x1 - (0.0 if sx < 0 else 0.45), 9.7, -1.25), "Hazard", bevel=0.0)
        ek.box((x0 + (0.45 if sx < 0 else 0), 0.3, 1.25), (x1 - (0.0 if sx < 0 else 0.45), 9.7, 1.32), "Hazard", bevel=0.0)
        # door leaf edge visible in the slot (door open)
        ek.box((sx * 4.0 - (0.1 if sx > 0 else -0.1) - (0.6 if sx > 0 else 0), 0.05, -0.3), (sx * 4.0 + (0.6 if sx < 0 else 0) - (0.1 if sx > 0 else -0.1), 9.9, 0.3), "PaintLightGrey", bevel=0.04)
    ek.box((-4.6, 9.6, -1.3), (4.6, 10.2, 1.3), "PaintOrange", bevel=0.05)
    for sx in (-1, 1):
        ek.prism([(sx * 4.0, 9.6), (sx * 4.0, 8.9), (sx * 3.3, 9.6)], "z", -1.3, 1.3, "PaintOrange", bevel=0.03)
    # threshold
    ek.box((-4.0, -0.2, -1.6), (4.0, 0.06, 1.6), "Steel", bevel=0.03)
    ek.box((-4.0, 0.0, -0.25), (4.0, 0.08, 0.25), "Grate", bevel=0.0)


def hall_pillar():
    """Tall structural pier (38 high) standing proud of the hall walls, every
    16 studs: graphite I-section, white cladding in three storeys, collar
    brackets where the wall rows meet, a cable riser, knee brace on top."""
    H = 38.0
    ek.box((-2.0, 0, -2.4), (2.0, H, 0), "Graphite", bevel=0.1)
    # flanges
    for sx in (-1, 1):
        ek.box((sx * 2.0 - (0.35 if sx > 0 else 0), 0, -2.8), (sx * 2.0 + (0.35 if sx < 0 else 0), H, -2.3), "Graphite", bevel=0.06)
    # white cladding storeys with seams and access covers
    for y0, y1 in ((1.6, 11.4), (12.8, 23.4), (24.8, 35.2)):
        c = panel(-1.55, y0, 1.55, y1, -2.75, 0.3, "PaintWhite", corner=0.35)
        seam(c, -1.6, (y0 + y1) / 2, 1.6, (y0 + y1) / 2, -2.75)
        ek.box((-0.9, y0 + 0.8, -2.82), (0.9, y0 + 2.4, -2.74), "PaintLightGrey", bevel=0.02)
        ek.bolts([(-0.75, y0 + 0.95, -2.83), (0.75, y0 + 0.95, -2.83), (-0.75, y0 + 2.25, -2.83), (0.75, y0 + 2.25, -2.83)], (0, 0, -1), r=0.05, h=0.03)
    # collar brackets at the row joints
    for y in (11.4, 23.4, 35.2):
        ek.box((-2.6, y, -3.1), (2.6, y + 1.4, 0), "PaintBlueGrey", bevel=0.08)
        ek.bolt_row((-2.2, y + 0.7, -3.1), (2.2, y + 0.7, -3.1), 5, (0, 0, -1), r=0.08)
        ek.cbox((0, y + 0.7, -3.14), (1.8, 0.3, 0.06), "White", bevel=0.0, look="Glow")
    # base: plinth with hazard and anchor bolts
    ek.box((-2.8, 0, -3.4), (2.8, 1.0, 0), "Graphite", bevel=0.1)
    ek.box((-2.82, 1.0, -3.42), (2.82, 1.6, -0.2), "Hazard", bevel=0.03)
    ek.bolts([(-2.3, 1.0, -3.0), (2.3, 1.0, -3.0), (-2.3, 1.0, -0.6), (2.3, 1.0, -0.6)], (0, 1, 0), r=0.14, h=0.12)
    # cable riser on the right flange
    for k, r in enumerate((0.16, 0.12, 0.12)):
        x = 2.55 + k * 0.32
        ek.cyl((x, 1.6, -1.2), (x, H, -1.2), r, "Polymer" if k else "PaintOrange", segments=10, bevel=0.0)
    for y in range(4, 36, 5):
        ek.box((2.35, y, -1.5), (3.4, y + 0.25, -0.9), "Steel", bevel=0.02)
    # knee brace into the ceiling
    ek.prism([(-2.0, H - 4.0), (2.0, H - 4.0), (3.2, H), (-3.2, H)], "z", -2.8, 0, "Graphite", bevel=0.08)
    ek.sign_plate((0, 18.0, -3.07), (2.0, 1.0, 0.06), "-z", signs.path("mark_c3"), "Graphite")


def wall_upper_b():
    """Upper hall wall variant: white bulkhead with a deep window band of
    dark instrument screens behind glass, big painted bay number."""
    ek.low_density(ek.box((-4, 0, 0), (4, 12, 0.6), "Graphite", bevel=0.0), 25)
    frame_posts(12)
    ek.box((-3.6, 0, -0.9), (3.6, 0.5, 0), "Graphite", bevel=0.05)
    low = panel(-3.45, 0.5, 3.45, 4.6, -0.65, 0.65, "PaintWhite", corner=0.4)
    seam(low, -3.5, 2.6, 3.5, 2.6, -0.65)
    ek.sign_plate((-1.6, 2.6, -0.69), (2.4, 1.2, 0.04), "-z", signs.path("mark_02"), "PaintWhite")
    # window band (recess, sill, mullions, glass, screens behind)
    ek.box((-3.6, 4.6, -1.3), (3.6, 5.0, 0), "Graphite", bevel=0.06)  # sill
    ek.box((-3.6, 4.95, -0.3), (3.6, 7.6, 0), "PaintNavy", bevel=0.0)  # recess back
    for x in (-2.0, 0.0, 2.0):
        ek.cbox((x, 6.25, -0.5), (1.6, 1.8, 0.1), "Polymer", bevel=0.03)
        ek.cbox((x, 6.3, -0.56), (1.4, 1.4, 0.02), "Screen", bevel=0.0, look="Glow")
    for x in (-3.4, -1.0, 1.0, 3.4):
        ek.box((x - 0.12, 5.0, -1.0), (x + 0.12, 7.6, -0.2), "Graphite", bevel=0.03)
    ek.box((-3.5, 5.0, -0.82), (3.5, 7.6, -0.78), "Window", bevel=0.0, look="Glass")
    ek.box((-3.6, 7.6, -1.1), (3.6, 8.1, 0), "Graphite", bevel=0.06)  # head
    up = panel(-3.45, 8.1, 3.45, 11.5, -0.55, 0.55, "PaintLightGrey", corner=0.35)
    for x in (-1.15, 1.15):
        seam(up, x, 8.1, x, 11.5, -0.55)
    ek.cbox((0, 9.8, -0.62), (5.6, 0.25, 0.08), "White", bevel=0.0, look="Glow")
    ek.box((-3.6, 11.5, -0.9), (3.6, 12.0, 0), "Graphite", bevel=0.05)


def wall_d():
    """Machinery wall: deep recessed housing with a horizontal pressure tank
    on saddles (banded, hazard ring, gauge, feed pipe), angled hood above."""
    wall_base(kick="PaintOrange")
    fr = panel(-3.45, 1.75, 3.45, 8.25, -0.75, 0.75, "PaintWhite", corner=0.45)
    ek.cut(fr, ek.cutter_box((-3.0, 2.2, -1.0), (3.0, 7.4, 0.2)))
    ek.box((-3.02, 2.18, -0.6), (3.02, 7.42, 0.0), "Graphite", bevel=0.0)  # reveal
    ek.box((-3.0, 2.2, -0.15), (3.0, 7.4, 0.0), "PaintNavy", bevel=0.0)  # recess back
    for x in (-1.5, 0.0, 1.5):
        ek.box((x - 0.04, 2.2, -0.2), (x + 0.04, 7.4, -0.14), "Graphite", bevel=0.0)
    # tank along X
    y, z, r = 4.2, -1.15, 1.05
    ek.cyl((-2.2, y, z), (2.2, y, z), r, "PaintWhite", segments=32, bevel=0.05)
    for sx in (-1, 1):
        prof = [(0, 0), (r, 0), (r * 0.92, 0.35 * sx), (r * 0.6, 0.62 * sx), (0, 0.72 * sx)]
        ek.lathe(prof, "PaintWhite", center=(sx * 2.2, y, z), segments=32, axis="x")
    for x in (-1.6, 1.6):
        ek.cyl((x - 0.1, y, z), (x + 0.1, y, z), r + 0.06, "Steel", segments=32, bevel=0.02)
    ek.cyl((-0.35, y, z), (0.35, y, z), r + 0.02, "Hazard", segments=32, bevel=0.0)
    for x in (-1.6, 1.6):  # saddles
        ek.prism([(-0.9, 2.2), (0.9, 2.2), (0.9, 3.2), (0.5, 3.45), (-0.5, 3.45), (-0.9, 3.2)], "x", x - 0.18, x + 0.18, "Graphite", bevel=0.04)
        obj = ek._parts[-1]["obj"]
        from mathutils import Matrix
        obj.data.transform(Matrix.Translation((0, 0, z)))
    # feed pipe, valve and gauge
    ek.cyl((1.2, y + r - 0.1, z), (1.2, 7.3, z), 0.16, "Steel", segments=12)
    ek.cyl((1.2, 6.4, z), (1.2, 6.65, z), 0.26, "PaintRed", segments=12, bevel=0.03)
    ek.tube([(1.2, 7.3, z), (1.2, 7.7, z + 0.2), (1.2, 8.0, -0.7)], 0.16, "Steel", sides=12)
    ek.cyl((-1.0, y + r - 0.05, z), (-1.0, y + r + 0.25, z), 0.08, "Steel", segments=8)
    ek.cyl((-1.0, y + r + 0.45, z - 0.15), (-1.0, y + r + 0.45, z + 0.15), 0.26, "Graphite", segments=20, bevel=0.03)
    ek.cyl((-1.0, y + r + 0.45, z - 0.17), (-1.0, y + r + 0.45, z - 0.15), 0.2, "PaintWhite", segments=20, bevel=0.0)
    ek.sign_plate((2.35, 5.9, -0.2), (0.9, 0.9, 0.04), "-z", signs.path("warn_pressure"), "PaintWhite")
    # angled hood
    ek.prism([(-0.8, 7.4), (0, 7.4), (0, 8.25), (-0.4, 8.25)], "x", -3.0, 3.0, "PaintBlueGrey", bevel=0.05)
    ek.cbox((0, 7.6, -0.62), (5.0, 0.12, 0.3), "White", bevel=0.0, look="Glow")
    ek.box((-3.6, 8.25, -1.0), (3.6, 8.75, 0), "Graphite", bevel=0.06)
    band = panel(-3.45, 8.75, 3.45, 11.5, -0.5, 0.5, "PaintLightGrey", corner=0.3, notch=("tl", "tr"))
    ek.cut(band, ek.cutter_box((-3.0, 9.3, -0.7), (3.0, 10.9, -0.25)))
    ek.box((-3.0, 9.3, -0.3), (3.0, 10.9, -0.25), "Louver", bevel=0.0)
    for i in range(6):
        yy = 9.45 + i * 0.25
        ek.box((-3.0, yy, -0.42), (3.0, yy + 0.06, -0.28), "Graphite", bevel=0.0, rot=(30, 0, 0))
    ek.box((-3.6, 11.5, -0.9), (3.6, 12.0, 0), "Graphite", bevel=0.05)


def wall_e():
    """Side door: recessed sliding door (closed) in an orange reinforced
    surround, vision slit, keypad, bay number; reads as depth in the wall."""
    ek.low_density(ek.box((-4, 0, 0.8), (4, 12, 1.4), "Graphite", bevel=0.0), 25)
    frame_posts(12)
    # side panels
    for sx in (-1, 1):
        x0, x1 = (-3.45, -2.6) if sx < 0 else (2.6, 3.45)
        ek.box((x0, 0, -0.75), (x1, 11.5, 0.8), "PaintWhite", bevel=0.05)
    # door recess walls (thickness of the wall visible)
    ek.box((-2.6, 0, -0.3), (-2.45, 9.0, 0.8), "Graphite", bevel=0.0)
    ek.box((2.45, 0, -0.3), (2.6, 9.0, 0.8), "Graphite", bevel=0.0)
    ek.box((-2.6, 8.85, -0.3), (2.6, 9.0, 0.8), "Graphite", bevel=0.0)
    # surround: orange jambs + header with chamfered corners
    for sx in (-1, 1):
        ek.box((sx * 2.6 - (0.45 if sx > 0 else 0), 0, -0.95), (sx * 2.6 + (0.45 if sx < 0 else 0), 9.0, -0.3), "PaintOrange", bevel=0.05)
    ek.prism([(-3.05, 9.0), (3.05, 9.0), (3.05, 9.5), (2.6, 9.95), (-2.6, 9.95), (-3.05, 9.5)], "z", -0.95, -0.3, "PaintOrange", bevel=0.05)
    for sx in (-1, 1):
        ek.prism([(sx * 2.15, 9.0), (sx * 2.15, 8.6), (sx * 1.75, 9.0)], "z", -0.85, -0.3, "PaintOrange", bevel=0.02)
    ek.box((-3.6, 9.95, -0.95), (3.6, 11.5, 0.0), "PaintBlueGrey", bevel=0.06)
    ek.sign_plate((0, 10.7, -0.98), (2.6, 1.0, 0.04), "-z", signs.path("mark_k9"), "PaintBlueGrey")
    # door leaves (closed, recessed 0.6)
    for sx in (-1, 1):
        x0, x1 = (-2.45, 0.0) if sx < 0 else (0.0, 2.45)
        ek.box((x0, 0.05, 0.2), (x1, 8.85, 0.5), "PaintLightGrey", bevel=0.04)
        ek.box((x0 + 0.25, 1.0, 0.16), (x1 - 0.25, 2.2, 0.2), "Graphite", bevel=0.02)
        ek.box((x0 + 0.25, 3.6, 0.16), (x1 - 0.25, 7.8, 0.2), "PaintWhite", bevel=0.02)
    ek.box((-0.06, 0.05, 0.12), (0.06, 8.85, 0.2), "Hazard", bevel=0.0)
    ek.box((-1.8, 5.4, 0.14), (-0.6, 7.6, 0.2), "Graphite", bevel=0.02)
    ek.box((-1.7, 5.5, 0.12), (-0.7, 7.5, 0.14), "Cool", bevel=0.0, look="Glow")
    # keypad on the right panel
    ek.cbox((3.0, 4.6, -0.82), (0.6, 0.95, 0.14), "Graphite", bevel=0.03)
    ek.cbox((3.0, 4.85, -0.9), (0.42, 0.28, 0.02), "Screen", bevel=0.0, look="Glow")
    for j in range(2):
        ek.cbox((3.0, 4.35 - j * 0.22, -0.9), (0.4, 0.14, 0.03), "Polymer", bevel=0.01)
    ek.cbox((3.0, 5.4, -0.88), (0.16, 0.16, 0.04), "Red", bevel=0.0, look="Glow")
    ek.box((-3.6, 11.5, -0.9), (3.6, 12.0, 0), "Graphite", bevel=0.05)
    # threshold
    ek.box((-2.45, 0.0, -0.3), (2.45, 0.06, 0.8), "Steel", bevel=0.02)


def ceiling_glass():
    """Deep lightbox coffer: beams, stepped double frame, glazed panel with a
    cool light box behind, edge strips. Mount plane y = 0."""
    for sx in (-1, 1):
        ek.box((sx * 4 - (0.3 if sx > 0 else 0), -1.1, -4), (sx * 4 + (0.3 if sx < 0 else 0), 0, 4), "Graphite", bevel=0.05)
        ek.box((-4, -1.1, sx * 4 - (0.3 if sx > 0 else 0)), (4, 0, sx * 4 + (0.3 if sx < 0 else 0)), "Graphite", bevel=0.05)
    # first step frame
    for sx in (-1, 1):
        ek.box((sx * 3.7 - (0.6 if sx > 0 else 0), -0.6, -3.7), (sx * 3.7 + (0.6 if sx < 0 else 0), 0.0, 3.7), "PaintLightGrey", bevel=0.04)
        ek.box((-3.1, -0.6, sx * 3.7 - (0.6 if sx > 0 else 0)), (3.1, 0.0, sx * 3.7 + (0.6 if sx < 0 else 0)), "PaintLightGrey", bevel=0.04)
    # second step (deeper)
    for sx in (-1, 1):
        ek.box((sx * 3.1 - (0.35 if sx > 0 else 0), -0.15, -3.1), (sx * 3.1 + (0.35 if sx < 0 else 0), 0.8, 3.1), "Graphite", bevel=0.03)
        ek.box((-2.75, -0.15, sx * 3.1 - (0.35 if sx > 0 else 0)), (2.75, 0.8, sx * 3.1 + (0.35 if sx < 0 else 0)), "Graphite", bevel=0.03)
    ek.box((-2.75, 0.6, -2.75), (2.75, 0.64, 2.75), "Window", bevel=0.0, look="Glass")
    ek.box((-2.7, 0.9, -2.7), (2.7, 0.95, 2.7), "Cool", bevel=0.0, look="Glow")
    ek.low_density(ek.box((-3.5, 0.95, -3.5), (3.5, 1.2, 3.5), "Underlay", bevel=0.0), 20)
    for x in (-0.06, ):
        ek.box((x, 0.2, -2.75), (x + 0.12, 0.62, 2.75), "Graphite", bevel=0.0)
        ek.box((-2.75, 0.2, x), (2.75, 0.62, x + 0.12), "Graphite", bevel=0.0)
    for sx in (-1, 1):
        ek.box((sx * 3.15 - 0.05, -0.64, -3.0), (sx * 3.15 + 0.05, -0.6, 3.0), "White", bevel=0.0, look="Glow")


def floor_edge():
    """Wall-base trim along X (front -Z): drainage channel with grate, steel
    kick angle, conduit. Sits on top of the floor tiles at the wall."""
    ek.box((-4, 0.0, -0.18), (4, 0.6, 0.0), "Steel", bevel=0.03)  # kick angle
    ek.box((-4, 0.0, -1.0), (4, 0.05, -0.18), "Graphite", bevel=0.01)
    ek.box((-4, 0.05, -0.95), (4, 0.07, -0.25), "Grate", bevel=0.0)
    ek.cyl((-4, 0.32, -0.32), (4, 0.32, -0.32), 0.12, "Polymer", segments=10, bevel=0.0)
    for x in (-3.0, 0.0, 3.0):
        ek.box((x - 0.1, 0.18, -0.48), (x + 0.1, 0.5, -0.18), "Graphite", bevel=0.02)


def capacitor_bank():
    """Free-standing capacitor bank (6 wide x 4 deep): three banded white
    capacitor cans with glowing collars on a graphite plinth, steel busbars,
    louvered control cabinet behind, cable drops into the floor."""
    ek.box((-3.0, 0, -2.0), (3.0, 0.8, 2.0), "Graphite", bevel=0.08)
    ek.box((-3.02, 0.55, -2.02), (3.02, 0.8, 2.02), "Hazard", bevel=0.02)
    for i, x in enumerate((-1.9, 0.0, 1.9)):
        z = -0.6
        ek.cyl((x, 0.8, z), (x, 1.2, z), 0.95, "Graphite", segments=32, bevel=0.04)
        ek.cyl((x, 1.2, z), (x, 5.6, z), 0.8, "PaintWhite", segments=32, bevel=0.04)
        for y in (2.2, 3.6):
            ek.cyl((x, y, z), (x, y + 0.18, z), 0.84, "Graphite", segments=32, bevel=0.02)
        ek.cyl((x, 4.6, z), (x, 4.85, z), 0.83, "Cool", segments=32, bevel=0.0, look="Glow")
        ek.cyl((x, 5.6, z), (x, 6.0, z), 0.9, "Graphite", segments=32, bevel=0.04)
        ek.cyl((x, 6.0, z), (x, 6.5, z), 0.25, "Steel", segments=12, bevel=0.03)
        for k in range(3):
            ek.cyl((x, 6.5 + k * 0.12, z), (x, 6.56 + k * 0.12, z), 0.38, "Polymer", segments=12, bevel=0.0)
        ek.sign_plate((x, 3.0, z - 0.82), (0.7, 0.35, 0.03), "-z", signs.path("label_line"), "Graphite")
    ek.box((-2.6, 6.75, -0.75), (2.6, 6.95, -0.45), "Steel", bevel=0.03)  # busbar
    # cabinet behind
    ek.box((-2.8, 0.8, 0.6), (2.8, 5.2, 1.9), "PaintBlueGrey", bevel=0.08)
    ek.box((-2.5, 1.2, 0.56), (-0.2, 4.6, 0.6), "Louver", bevel=0.0)
    for k in range(10):
        y = 1.35 + k * 0.32
        ek.box((-2.5, y, 0.42), (-0.2, y + 0.06, 0.56), "Graphite", bevel=0.0, rot=(30, 0, 0))
    ek.box((0.2, 2.8, 0.5), (2.5, 4.6, 0.6), "PaintLightGrey", bevel=0.03)
    ek.cbox((1.35, 4.0, 0.47), (1.8, 0.5, 0.04), "Screen", bevel=0.0, look="Glow")
    ek.box((-2.9, 5.2, 0.5), (2.9, 5.5, 2.0), "Graphite", bevel=0.05)
    for x in (-1.6, 0.0, 1.6):
        ek.tube([(x, 6.9, -0.6), (x, 7.4, 0.2), (x, 6.6, 1.2), (x, 5.5, 1.3)], 0.12, "Polymer", sides=8)


# --------------------------------------------------------------------------

MODULES = {
    # name: (builder, texture size, occluders, notes)
    "WallA": (wall_a, 1024, FLOOR_OCC + [((-30, -1, 0), (30, 30, 1))], "Corridor wall, white panel + louvers + light strip"),
    "WallB": (wall_b, 1024, FLOOR_OCC + [((-30, -1, 0), (30, 30, 1))], "Equipment wall with recessed cabinet"),
    "WallC": (wall_c, 1024, FLOOR_OCC + [((-30, -1, 0), (30, 30, 1))], "Service wall with pipe bank and valve"),
    "Column": (column, 1024, FLOOR_OCC, "Structural column 14 tall"),
    "FloorPlate": (floor_plate, 1024, [], "8x8 tread/paint floor"),
    "FloorWalkway": (floor_walkway, 1024, [], "8x8 walkway with rubber strip"),
    "FloorTrench": (floor_trench, 1024, [], "8x8 cable trench with grate"),
    "WallUpper": (wall_upper, 1024, [((-30, -1, 0), (30, 30, 1))], "Upper hall wall"),
    "CeilingBay": (ceiling_bay, 1024, [((-30, 0, -30), (30, 2, 30))], "8x8 ceiling bay with light + air outlet"),
    "Beam16": (beam16, 1024, [((-30, 0, -30), (30, 2, 30))], "16-long I-beam"),
    "Duct8": (duct8, 512, [((-30, 0, -30), (30, 2, 30))], "Flexible ribbed duct"),
    "DuctJoint": (duct_joint, 512, [((-30, 0, -30), (30, 2, 30))], "Duct coupling with outlet"),
    "CableTray8": (cable_tray8, 512, [((-30, 0, -30), (30, 2, 30))], "Cable tray"),
    "PipeRun8": (pipe_run8, 512, [((-30, 0, -30), (30, 2, 30))], "Service pipes"),
    "Railing8": (railing8, 512, FLOOR_OCC, "Guard railing"),
    "Bridge8": (bridge8, 1024, [], "Walkway bridge"),
    "PlatformRing": (platform_ring, 2048, [((-40, -11, -40), (40, -10, 40))], "Observation ring around the reactor"),
    "Console": (console, 512, FLOOR_OCC, "Operator console"),
    "Reactor": (reactor, 2048, FLOOR_OCC, "Flux reactor, 38 tall"),
    "HallPillar": (hall_pillar, 2048, FLOOR_OCC + [((-30, -1, 0), (30, 60, 1))], "38-tall structural pier for the hall walls"),
    "WallD": (wall_d, 1024, FLOOR_OCC + [((-30, -1, 0), (30, 30, 1))], "Machinery wall with pressure tank"),
    "WallE": (wall_e, 1024, FLOOR_OCC + [((-30, -1, 1.4), (30, 30, 2))], "Recessed sliding side door"),
    "CeilingGlass": (ceiling_glass, 1024, [], "Deep glazed lightbox coffer"),
    "FloorEdge": (floor_edge, 512, FLOOR_OCC + [((-30, -1, 0), (30, 30, 1))], "Wall-base drainage trim"),
    "CapacitorBank": (capacitor_bank, 1024, FLOOR_OCC, "Free-standing capacitor bank for the hall floor"),
    "WallUpperB": (wall_upper_b, 1024, [((-30, -1, 0), (30, 30, 1))], "Upper hall wall with window band and bay number"),
    "MechDoor": (mech_door, 2048, FLOOR_OCC, "Heavy mechanical doorway 16 x 14 (opening 8 x 10)"),
}


def main():
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    p = argparse.ArgumentParser()
    p.add_argument("--only", nargs="*")
    p.add_argument("--render", action="store_true")
    a = p.parse_args(argv)
    signs.build_all()
    names = a.only or list(MODULES)
    for name in names:
        builder, res, occ, notes = MODULES[name]
        t = time.time()
        ek.reset()
        builder()
        render = os.path.join(ek.BUILD, "renders", f"{name}.png") if a.render else None
        ek.bake_module(name, res, occluders=occ, render=render, notes=notes)
        print(f"== {name} done in {time.time() - t:.0f} s")


if __name__ == "__main__":
    main()
