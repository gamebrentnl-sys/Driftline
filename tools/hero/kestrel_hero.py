"""
kestrel_hero.py - hero asset 2: Kestrel AR (Vanta Arms KR-7), hand-modelled.

Design coordinates as in spec 09 (studs, X right, Y up, the gun points -Z, root at the top
of the pistol grip). D() maps them to Blender (x, -z, y), a proper rotation, so the FBX
exported with axis_forward=-Z / axis_up=Y comes out in design space again. Markers keep
the v3 values from tools/blender/build_kestrel.py (the hands/IK contract).

Every primary mass is shaped from two or three views (a side profile intersected with a
section or top profile), so nothing is a plain extrusion. Bevels are real geometry
(hardened normals + Weighted Normal); booleans use the EXACT solver.

Parts register as PARTS[(group, look)]. Groups follow ImportedViewmodel (Gun, Guard, Mag,
Bolt, Charge, Trigger); looks are lookdev materials (bake_kestrel.py bakes them all into one
atlas). Glow parts stay separate (Neon in game).

Runs in the container (bpy 5.0, geometry checks) and in the art PC's Blender via MCP.
"""

import math

import bmesh
import bpy
from mathutils import Matrix, Vector

COLL = "KestrelHero"
PARTS = {}

AIM = (0, 0.355, 0.0)
MUZZLE = (0, 0.04, -2.24)
EJECT = (0.14, 0.12, -0.32)
MAG_GRAB = (-0.02, -0.62, -0.62)
LEFT_HAND = (-0.02, -0.24, -1.34)
COUNTER = (-0.148, 0.0, 0.09)
CHARGE = (-0.18, 0.15, -0.64)
TRIGGER = (0, -0.26, -0.09)
MARKERS = {
    "Root": (0, 0, 0),
    "Front": (0, 0, -1),
    "Top": (0, 1, 0),
    "Aim": AIM,
    "Muzzle": MUZZLE,
    "Eject": EJECT,
    "MagGrab": MAG_GRAB,
    "LeftHand": LEFT_HAND,
    "LeftHandFwd": (LEFT_HAND[0], LEFT_HAND[1], LEFT_HAND[2] - 0.1),
    "LeftHandUp": (LEFT_HAND[0], LEFT_HAND[1] + 0.1, LEFT_HAND[2]),
    "Counter": COUNTER,
    "Charge": CHARGE,
    "Trigger": TRIGGER,
}

# bevel presets (width, segments): spec 09 4.4 radii
BIG, PANEL, SMALL = (0.012, 3), (0.007, 2), (0.0035, 2)


def D(x, y, z):
    return Vector((x, -z, y))


def _coll():
    c = bpy.data.collections.get(COLL)
    if c is None:
        c = bpy.data.collections.new(COLL)
        bpy.context.scene.collection.children.link(c)
    return c


def _obj(name, bm, look=None, group="Gun", bevel=PANEL):
    me = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    _coll().objects.link(ob)
    ob["bevel"] = bevel[0]
    ob["seg"] = bevel[1]
    if look is not None:
        PARTS.setdefault((group, look), []).append(ob)
    return ob


def ext(pts, axis, a0, a1, look=None, group="Gun", bevel=PANEL, name="p", taper=1.0, pivot=(0.0, 0.0)):
    """Extrude a 2D outline. axis 'x': pts are (z, y); 'y': (x, z); 'z': (x, y).
    taper scales the a1 end about pivot (2D)."""
    bm = bmesh.new()

    def co(u, v, w, s):
        u = pivot[0] + (u - pivot[0]) * s
        v = pivot[1] + (v - pivot[1]) * s
        if axis == "x":
            return D(w, v, u)
        if axis == "y":
            return D(u, w, v)
        return D(u, v, w)

    a = [bm.verts.new(co(u, v, a0, 1.0)) for u, v in pts]
    b = [bm.verts.new(co(u, v, a1, taper)) for u, v in pts]
    bm.faces.new(a)
    bm.faces.new(b[::-1])
    n = len(pts)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((a[i], a[j], b[j], b[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _obj(name, bm, look, group, bevel)


def box(lo, hi, look=None, group="Gun", bevel=PANEL, name="b"):
    (x0, y0, z0), (x1, y1, z1) = lo, hi
    return ext([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], "z", z0, z1, look, group, bevel, name)


def cyl(c, axis, a0, a1, r, look=None, group="Gun", bevel=SMALL, name="c", seg=24, r1=None):
    """Cylinder along a design axis ('x', 'y' or 'z') through 2D centre c."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r, radius2=r if r1 is None else r1, depth=abs(a1 - a0))
    mid = (a0 + a1) / 2
    if axis == "z":
        rot, pos = Matrix.Rotation(math.pi / 2, 3, "X"), D(c[0], c[1], mid)
    elif axis == "x":
        rot, pos = Matrix.Rotation(math.pi / 2, 3, "Y"), D(mid, c[1], c[0])
    else:
        rot, pos = Matrix.Identity(3), D(c[0], mid, c[1])
    bmesh.ops.rotate(bm, verts=bm.verts, matrix=rot)
    bmesh.ops.translate(bm, verts=bm.verts, vec=pos)
    for f in bm.faces:
        f.smooth = True
    return _obj(name, bm, look, group, bevel)


def chamfer(u0, v0, u1, v1, c, corners=(1, 1, 1, 1)):
    bl, br, tr, tl = [c * k for k in corners]
    p = []
    p += [(u0, v0 + bl), (u0 + bl, v0)] if bl else [(u0, v0)]
    p += [(u1 - br, v0), (u1, v0 + br)] if br else [(u1, v0)]
    p += [(u1, v1 - tr), (u1 - tr, v1)] if tr else [(u1, v1)]
    p += [(u0 + tl, v1), (u0, v1 - tl)] if tl else [(u0, v1)]
    return p


def _join(objs):
    if len(objs) == 1:
        return objs[0]
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    return objs[0]


def _bool(target, others, op):
    tool = _join(list(others))
    m = target.modifiers.new("B", "BOOLEAN")
    m.operation = op
    m.object = tool
    m.solver = "EXACT"
    bpy.context.view_layer.objects.active = target
    bpy.ops.object.modifier_apply(modifier=m.name)
    bpy.data.objects.remove(tool, do_unlink=True)
    return target


def cut(target, *cutters):
    return _bool(target, cutters, "DIFFERENCE")


def isect(target, other):
    return _bool(target, [other], "INTERSECT")


# ---------------------------------------------------------------------------
# Parts
# ---------------------------------------------------------------------------


def upper_receiver():
    sec = [(-0.13, 0.02), (0.13, 0.02), (0.13, 0.205), (0.1, 0.265), (-0.1, 0.265), (-0.13, 0.205)]
    up = ext(sec, "z", 0.32, -0.97, "Gunmetal", bevel=BIG, name="Upper")
    side = [(0.32, 0.0), (0.32, 0.2), (0.27, 0.28), (-0.78, 0.28), (-0.97, 0.165), (-0.97, 0.0)]
    isect(up, ext(side, "x", -0.2, 0.2, name="UpperSide"))
    top = [(-0.11, 0.32), (0.11, 0.32), (0.135, 0.2), (0.135, -0.97), (-0.135, -0.97), (-0.135, 0.2)]
    isect(up, ext(top, "y", -0.1, 0.4, name="UpperTop"))
    # ejection port (right), charging slot (left), forward assist step
    cut(
        up,
        box((0.095, 0.07, -0.46), (0.2, 0.175, -0.19), name="PortCut"),
        box((-0.2, 0.128, -0.84), (-0.112, 0.172, -0.3), name="SlotCut"),
        ext(chamfer(-0.18, 0.205, -0.62, 0.3, 0.02, (0, 0, 0, 1)), "x", 0.115, 0.2, name="StepCut"),
    )
    # bolt visible through the port, with grooves
    bolt = box((0.04, 0.08, -0.455), (0.112, 0.168, -0.195), "Steel", "Bolt", SMALL, "BoltCarrier")
    cut(bolt, *[box((0.1, 0.09 + i * 0.024, -0.46), (0.13, 0.1 + i * 0.024, -0.19), name="BG") for i in range(3)])
    # extractor claw on the port's front edge
    box((0.1, 0.11, -0.44), (0.12, 0.14, -0.42), "Steel", "Bolt", SMALL, "Claw")
    # port dust-cover hinge rod along the bottom edge
    cyl((0.135, 0.07), "z", -0.47, -0.18, 0.008, "Steel", bevel=(0, 0), name="Hinge", seg=10)


def side_plate():
    """Bolted left plate (VantaNavy) with screws, stencil and chevron."""
    outline = chamfer(-0.62, 0.035, -0.04, 0.122, 0.022, (1, 0, 1, 1))
    plate = ext(outline, "x", -0.146, -0.127, "Navy", bevel=SMALL, name="SidePlate")
    cut(plate, box((-0.16, 0.05, -0.2), (-0.14, 0.106, -0.08), name="PlateRecess"))
    for z, y in ((-0.07, 0.05), (-0.07, 0.106), (-0.33, 0.05), (-0.33, 0.106), (-0.595, 0.05), (-0.595, 0.106)):
        cyl((z, y), "x", -0.152, -0.143, 0.0095, "Steel", bevel=(0, 0), name="Screw", seg=6)
        cyl((z, y), "x", -0.1535, -0.151, 0.004, "Polymer", bevel=(0, 0), name="ScrewHex", seg=6)
    # small gold chevron near the front of the plate
    ext([(-0.56, 0.06), (-0.53, 0.078), (-0.56, 0.096), (-0.55, 0.096), (-0.52, 0.078), (-0.55, 0.06)], "x", -0.1485, -0.145, "Gold", bevel=(0, 0), name="Chevron")


def charging_handle():
    stem = box((-0.2, 0.135, -0.665), (-0.11, 0.165, -0.615), "Steel", "Charge", SMALL, "ChStem")
    del stem
    knob = ext(chamfer(-0.71, 0.115, -0.585, 0.19, 0.03), "x", -0.235, -0.19, "Gunmetal", "Charge", PANEL, "ChKnob")
    cut(knob, *[box((-0.24, 0.12 + i * 0.018, -0.72), (-0.23, 0.127 + i * 0.018, -0.57), name="Grip") for i in range(4)])
    ext(chamfer(-0.7, 0.125, -0.595, 0.18, 0.02), "x", -0.243, -0.234, "Gold", "Charge", SMALL, "ChTip")


def lower_receiver():
    side = [(0.3, 0.02), (0.3, -0.07), (0.2, -0.24), (-0.43, -0.24), (-0.47, -0.2), (-0.86, -0.2), (-0.93, -0.12), (-0.93, 0.02)]
    low = ext(side, "x", -0.12, 0.12, "Gunmetal", bevel=BIG, name="Lower")
    top = [(-0.1, 0.3), (0.1, 0.3), (0.12, 0.18), (0.12, -0.93), (-0.12, -0.93), (-0.12, 0.18)]
    isect(low, ext(top, "y", -0.3, 0.1, name="LowerTop"))
    # parting line between upper and lower
    cut(low, box((-0.2, 0.012, -0.95), (0.2, 0.02, 0.32), name="Parting"))
    # lightening pockets on both sides (secondary forms)
    cut(low, *[ext(chamfer(-0.4, -0.195, -0.14, -0.05, 0.025), "x", sx - 0.009, sx + 0.009, name="Pocket") for sx in (-0.12, 0.12)])
    # mag well: flared section, bevelled lip
    well = ext([(-0.118, -0.19), (0.118, -0.19), (0.136, -0.355), (-0.136, -0.355)], "z", -0.44, -0.84, "Gunmetal", bevel=BIG, name="Well")
    isect(well, ext([(-0.44, -0.18), (-0.84, -0.18), (-0.86, -0.26), (-0.83, -0.355), (-0.47, -0.355), (-0.44, -0.3)], "x", -0.2, 0.2, name="WellSide"))
    cut(well, box((-0.071, -0.5, -0.8), (0.071, -0.17, -0.49), name="WellHole"))
    cut(well, ext([(-0.1, -0.37), (0.1, -0.37), (0.08, -0.335), (-0.08, -0.335)], "z", -0.47, -0.82, name="Lip"))
    # mag release + selector + pins + counter bezel
    cyl((-0.42, -0.25), "x", -0.132, -0.115, 0.022, "Steel", name="MagRelease", seg=16)
    cyl((0.06, -0.1), "x", -0.134, -0.115, 0.034, "Gunmetal", bevel=SMALL, name="SelectorHub", seg=20)
    sel = ext([(0.06, -0.09), (-0.03, -0.075), (-0.035, -0.105), (0.06, -0.11)], "x", -0.142, -0.13, "Steel", bevel=SMALL, name="Selector")
    del sel
    ext([(-0.012, -0.072), (-0.036, -0.075), (-0.04, -0.106), (-0.016, -0.108)], "x", -0.144, -0.13, "Gold", bevel=SMALL, name="SelTip")
    for z, y in ((-0.08, -0.17), (0.2, -0.15), (-0.62, -0.14)):
        cyl((z, y), "x", -0.126, -0.117, 0.012, "Steel", bevel=(0, 0), name="Pin", seg=12)
        cyl((z, y), "x", 0.117, 0.126, 0.012, "Steel", bevel=(0, 0), name="PinR", seg=12)
    bez = box((-0.152, -0.065, -0.005), (-0.118, 0.008, 0.185), "Polymer", bevel=SMALL, name="Bezel")
    cut(bez, box((-0.16, -0.05, 0.015), (-0.14, -0.005, 0.165), name="Screen"))


def grip_and_trigger():
    grip = ext([(0.0, -0.24), (0.21, -0.24), (0.32, -0.6), (0.3, -0.665), (0.14, -0.665), (0.1, -0.6), (0.085, -0.53), (0.095, -0.47), (0.07, -0.42), (0.06, -0.35)], "x", -0.085, 0.085, "Rubber", bevel=(0.02, 3), name="Grip")
    cut(grip, *[box((s * 0.085 - 0.01, -0.34 - i * 0.075, 0.08 + i * 0.022), (s * 0.085 + 0.01, -0.328 - i * 0.075, 0.3 + i * 0.022), name="Groove") for s in (-1, 1) for i in range(4)])
    ext([(0.2, -0.25), (0.235, -0.25), (0.345, -0.6), (0.325, -0.672), (0.3, -0.672), (0.32, -0.6)], "x", -0.07, 0.07, "Polymer", bevel=SMALL, name="Backstrap")
    ext(chamfer(0.12, -0.69, 0.33, -0.66, 0.01), "x", -0.08, 0.08, "Polymer", bevel=SMALL, name="GripCap")
    guard = ext([(0.0, -0.24), (0.0, -0.42), (-0.22, -0.42), (-0.27, -0.3), (-0.21, -0.3), (-0.18, -0.385), (-0.03, -0.385), (-0.03, -0.24)], "x", -0.032, 0.032, "Polymer", bevel=SMALL, name="TGuard")
    del guard
    ext([(-0.07, -0.24), (-0.075, -0.3), (-0.09, -0.34), (-0.12, -0.37), (-0.115, -0.33), (-0.105, -0.29), (-0.105, -0.24)], "x", -0.017, 0.017, "Steel", "Trigger", SMALL, "Trigger")


def top_rail():
    sec = [(-0.06, 0.26), (0.06, 0.26), (0.06, 0.28), (0.076, 0.29), (0.076, 0.306), (-0.076, 0.306), (-0.076, 0.29), (-0.06, 0.28)]
    rail = ext(sec, "z", 0.28, -0.78, "Polymer", bevel=SMALL, name="Rail")
    cut(rail, *[box((-0.1, 0.289, z - 0.012), (0.1, 0.31, z + 0.012), name="Tooth") for z in [0.22 - i * 0.06 for i in range(17)]])


def sights():
    # rear aperture on a clamp
    ext(chamfer(-0.07, 0.3, 0.08, 0.325, 0.01, (0, 0, 1, 1)), "x", -0.08, 0.08, "Polymer", bevel=SMALL, name="RearBase")
    tower = ext([(-0.045, 0.32), (0.045, 0.32), (0.04, 0.34), (0.035, 0.392), (-0.035, 0.392), (-0.04, 0.34)], "z", -0.022, 0.022, "Gunmetal", bevel=SMALL, name="RearTower")
    cut(tower, cyl((0.355, 0.0), "z", -0.05, 0.05, 0.017, name="Aperture", seg=20))
    for s in (-1, 1):
        ext([(-0.05, 0.31), (0.06, 0.31), (0.06, 0.37), (0.02, 0.405), (-0.05, 0.405)], "x", s * 0.05 - 0.008, s * 0.05 + 0.008, "Gunmetal", bevel=SMALL, name="RearWing")
    cyl((0.0, 0.338), "x", 0.058, 0.082, 0.018, "Steel", name="ElevDial", seg=16)
    # front tower on the handguard
    ext(chamfer(-1.82, 0.155, -1.64, 0.205, 0.02, (0, 0, 1, 1)), "x", -0.07, 0.07, "Gunmetal", bevel=PANEL, name="FrontBase")
    for s in (-1, 1):
        ext([(-1.79, 0.19), (-1.67, 0.19), (-1.7, 0.38), (-1.77, 0.38)], "x", s * 0.05 - 0.008, s * 0.05 + 0.008, "Gunmetal", bevel=SMALL, name="FrontWing")
    box((-0.008, 0.2, -1.737), (0.008, 0.352, -1.722), "Steel", bevel=(0, 0), name="Post")
    box((-0.005, 0.336, -1.7215), (0.005, 0.348, -1.7195), "Glow", "Gun", (0, 0), "PostInsert")


def handguard():
    w, c, y0, y1 = 0.176, 0.058, -0.222, 0.165
    sec = [(-w + c, y0), (w - c, y0), (w, y0 + c), (w, y1 - c), (w - c, y1), (-w + c, y1), (-w, y1 - c), (-w, y0 + c)]
    piv = (0.0, (y0 + y1) / 2)
    hg = ext(sec, "z", -0.93, -1.86, "Gunmetal", "Guard", BIG, "Shroud", taper=0.92, pivot=piv)
    # top shaping: front end slopes down a little
    isect(hg, ext([(-0.9, -0.3), (-0.9, 0.2), (-1.8, 0.2), (-1.86, 0.15), (-1.86, -0.3)], "x", -0.3, 0.3, name="HgSide"))
    slits = []
    glows = []
    for s in (-1, 1):
        for i in range(4):
            z = -1.17 - i * 0.12
            ang = math.radians(28)
            pts = [(z, -0.1), (z - 0.035, -0.1), (z - 0.035 - 0.15 * math.tan(ang), 0.05), (z - 0.15 * math.tan(ang), 0.05)]
            slits.append(ext(pts, "x", s * 0.12, s * 0.3, name="Slit"))
            glows.append(ext(pts, "x", s * 0.118, s * 0.126, "Glow", "Guard", (0, 0), "Coil"))
    # two lightening grooves along the top (seen from the shoulder)
    slits += [box((sx - 0.009, 0.148, -1.62), (sx + 0.009, 0.2, -1.0), name="TopGroove") for sx in (-0.045, 0.045)]
    # flutes under the support hand
    slits += [box((sx - 0.007, -0.24, -1.56), (sx + 0.007, -0.21, -1.0), name="Flute") for sx in (-0.06, 0.0, 0.06)]
    cut(hg, *slits)
    # VantaNavy side panels with the same slits
    for s in (-1, 1):
        x0 = s * 0.155
        x1 = s * 0.176
        pan = ext(chamfer(-1.78, -0.12, -1.04, 0.075, 0.03), "x", min(x0, x1), max(x0, x1), "Navy", "Guard", SMALL, "SidePanel")
        isect(pan, ext([(-w + c - 0.05, y0 - 0.05), (w - c + 0.05, y0 - 0.05), (w + 0.02, y0 + c), (w + 0.02, y1 - c), (w - c + 0.05, y1 + 0.05), (-w + c - 0.05, y1 + 0.05), (-w - 0.02, y1 - c), (-w - 0.02, y0 + c)], "z", -0.93, -1.86, name="PanelClip", taper=0.92, pivot=piv))
        sl = []
        for i in range(4):
            z = -1.17 - i * 0.12
            ang = math.radians(28)
            pts = [(z, -0.1), (z - 0.035, -0.1), (z - 0.035 - 0.15 * math.tan(ang), 0.05), (z - 0.15 * math.tan(ang), 0.05)]
            sl.append(ext(pts, "x", s * 0.1, s * 0.3, name="Slit2"))
        cut(pan, *sl)
        for z in (-1.07, -1.75):
            cyl((z, -0.09), "x", min(s * 0.17, s * 0.183), max(s * 0.17, s * 0.183), 0.009, "Steel", "Guard", (0, 0), "PanScrew", 6)
            cyl((z, 0.045), "x", min(s * 0.17, s * 0.183), max(s * 0.17, s * 0.183), 0.009, "Steel", "Guard", (0, 0), "PanScrew", 6)
    # hand stop under the front, QD socket, end cap
    ext([(-1.6, -0.2), (-1.66, -0.2), (-1.68, -0.27), (-1.635, -0.275)], "x", -0.045, 0.045, "Polymer", "Guard", SMALL, "HandStop")
    cyl((0.0, -1.0), "y", -0.235, -0.2, 0.024, "Steel", "Guard", SMALL, "QD", 16)
    cap = ext([(-0.13, -0.15), (0.13, -0.15), (0.15, -0.12), (0.15, 0.12), (0.13, 0.15), (-0.13, 0.15), (-0.15, 0.12), (-0.15, -0.12)], "z", -1.86, -1.9, "Steel", "Guard", SMALL, "EndCap")
    del cap


def barrel():
    cyl((0.0, 0.04), "z", -1.92, -2.09, 0.034, "Steel", bevel=(0, 0), name="Barrel", seg=24)
    cyl((0.0, 0.04), "z", -1.88, -1.93, 0.05, "Steel", bevel=SMALL, name="BarrelNut", seg=6)
    r, c = 0.058, 0.022
    oct_ = [(-r + c, 0.04 - r), (r - c, 0.04 - r), (r, 0.04 - r + c), (r, 0.04 + r - c), (r - c, 0.04 + r), (-r + c, 0.04 + r), (-r, 0.04 + r - c), (-r, 0.04 - r + c)]
    brake = ext(oct_, "z", -2.08, -2.24, "Gunmetal", bevel=SMALL, name="Brake")
    cut(brake, *[box((-0.1, 0.04 - 0.038, z - 0.011), (0.1, 0.04 + 0.03, z + 0.011), name="Chamber") for z in (-2.115, -2.16, -2.205)], *[box((-0.012, 0.06, z - 0.006), (0.012, 0.12, z + 0.006), name="TopPort") for z in (-2.115, -2.16, -2.205)], cyl((0.0, 0.04), "z", -2.3, -2.0, 0.022, name="Bore", seg=16))


def stock():
    cyl((0.0, 0.12), "z", 0.3, 0.5, 0.058, "Gunmetal", bevel=SMALL, name="Tube", seg=24)
    ext([(0.3, 0.06), (0.36, 0.06), (0.36, 0.18), (0.3, 0.18)], "x", -0.08, 0.08, "Gunmetal", bevel=SMALL, name="EndPlate")
    outer = [(0.42, 0.215), (0.98, 0.195), (1.025, 0.16), (1.025, -0.38), (0.975, -0.405), (0.9, -0.37), (0.42, -0.05)]
    stk = ext(outer, "x", -0.048, 0.048, "Polymer", bevel=PANEL, name="Stock")
    cut(stk, ext([(0.53, 0.14), (0.92, 0.125), (0.94, 0.1), (0.94, -0.28), (0.91, -0.29), (0.55, -0.03)], "x", -0.1, 0.1, name="StockHole"))
    isect(stk, ext([(-0.06, 0.4), (0.06, 0.4), (0.06, 1.1), (-0.06, 1.1)], "y", -0.5, 0.3, name="StockTop"))
    ext(chamfer(0.55, 0.205, 0.9, 0.235, 0.012, (0, 0, 1, 1)), "x", -0.04, 0.04, "Navy", bevel=SMALL, name="Cheek")
    ext(chamfer(1.02, -0.415, 1.075, 0.2, 0.02), "x", -0.062, 0.062, "Rubber", bevel=PANEL, name="ButtPad")
    cyl((0.97, -0.33), "x", -0.06, 0.06, 0.014, "Steel", bevel=(0, 0), name="SlingPin", seg=12)


def magazine():
    n = 8
    front = [(-0.785 - 0.09 * (t / n) ** 1.6, -0.2 - 0.66 * t / n) for t in range(n + 1)]
    rear = [(-0.505 - 0.11 * (t / n) ** 1.6, -0.2 - 0.66 * t / n) for t in range(n + 1)]
    pts = front + rear[::-1]
    mag = ext(pts, "x", -0.066, 0.066, "Polymer", "Mag", PANEL, "Mag")
    cut(mag, *[box((s * 0.066 - 0.006, -0.68 - i * 0.04, -1.0), (s * 0.066 + 0.006, -0.67 - i * 0.04, -0.4), name="Rib") for s in (-1, 1) for i in range(4)])
    band = ext(pts, "x", -0.07, 0.07, name="BandSrc")
    isect(band, box((-0.2, -0.44, -1.2), (0.2, -0.415, -0.3), name="BandY"))
    PARTS.setdefault(("Mag", "Gold"), []).append(band)
    band["bevel"], band["seg"] = 0.0, 0
    fz0, fz1 = front[-1][0], rear[-1][0]
    ext(chamfer(fz0 - 0.015, -0.9, fz1 + 0.015, -0.86, 0.012), "x", -0.075, 0.075, "Steel", "Mag", SMALL, "FloorPlate")
    for z in (fz0 + 0.06, fz1 - 0.06):
        cyl((z, -0.88), "x", -0.08, -0.07, 0.01, "Steel", "Mag", (0, 0), "Rivet", 10)


def stencils():
    def text(body, size, at, look="Stencil"):
        cu = bpy.data.curves.new("txt", "FONT")
        cu.body = body
        cu.size = size
        cu.extrude = 0.0006
        cu.align_x = "CENTER"
        cu.align_y = "CENTER"
        ob = bpy.data.objects.new("txt", cu)
        _coll().objects.link(ob)
        # text lies in its local XY plane; face it to -X (the gun's left side)
        ob.rotation_euler = (math.pi / 2, 0, -math.pi / 2)
        ob.location = at
        bpy.context.view_layer.update()
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.convert(target="MESH")
        ob = bpy.context.view_layer.objects.active
        ob["bevel"], ob["seg"] = 0.0, 0
        PARTS.setdefault(("Gun", look), []).append(ob)
        return ob

    text("KR-7", 0.05, D(-0.1475, 0.08, -0.4))
    text("VANTA ARMS  DL-0427", 0.017, D(-0.1215, -0.222, -0.27))
    text("5.8 FLX", 0.016, D(-0.0675, -0.6, -0.63))


def build():
    c = _coll()
    for o in list(c.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    PARTS.clear()
    upper_receiver()
    side_plate()
    charging_handle()
    lower_receiver()
    grip_and_trigger()
    top_rail()
    sights()
    handguard()
    barrel()
    stock()
    magazine()
    stencils()
    return PARTS


def finish():
    """Bevel + weighted normals, apply, join per (group, look) -> {key: obj}."""
    joined = {}
    for key, objs in PARTS.items():
        objs = [o for o in objs if o.name in bpy.data.objects]
        for o in objs:
            w, s = o.get("bevel", 0.0), o.get("seg", 0)
            if w > 0 and s > 0:
                m = o.modifiers.new("Bevel", "BEVEL")
                m.width = w
                m.segments = s
                m.profile = 0.6
                m.limit_method = "ANGLE"
                m.angle_limit = math.radians(30)
                m.harden_normals = True
                m.use_clamp_overlap = True
            wn = o.modifiers.new("WN", "WEIGHTED_NORMAL")
            wn.keep_sharp = True
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
            bpy.context.view_layer.objects.active = o
        bpy.ops.object.convert(target="MESH")
        ob = _join(objs)
        ob.name = ob.data.name = f"{key[0]}__{key[1]}"
        joined[key] = ob
    return joined


def markers():
    # drop stale markers (e.g. from another export in the same file): a name clash
    # would export them as Marker_Root.001 and the game would not find them
    for o in list(bpy.data.objects):
        if o.name.split(".")[0] in {f"Marker_{n}" for n in MARKERS}:
            bpy.data.objects.remove(o, do_unlink=True)
    out = []
    for name, p in MARKERS.items():
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=0.01)
        bmesh.ops.translate(bm, verts=bm.verts, vec=D(*p))
        out.append(_obj(f"Marker_{name}", bm))
    return out


def tri_count(objs):
    return {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs}
