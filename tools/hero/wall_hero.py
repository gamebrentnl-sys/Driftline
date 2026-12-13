"""
wall_hero.py - hero asset 1: the industrial wall module "WallHero".

Hand-designed, not a kit assembly. Read the design notes before changing
proportions: docs/benchmark/HERO_ASSETS.md.

Runs inside Blender (Blender MCP on the art PC, or `bpy` in the container).
Blender space: X along the wall, -Y = the wall's front (towards the player),
Z up, 1 unit = 1 stud. Module 8 wide (x -4..4) x 14 tall, back face y = 0.
The left pilaster belongs to this module, so modules tile every 8 studs.

Form hierarchy
- large: pilaster (1 x 1.3 deep), plinth with a sloped top, header with a
  deep chamfered soffit; together they frame one bay.
- medium: inside the bay, a quiet lower panel, a dark mid-band and a tall
  upper panel with one cut corner; panels stand proud of a recessed
  backing so they cast shadow lines.
- small: one vent, one conduit with three clamps, a status light, a stencil
  plate and bolts only where parts join.

Meshes are split by material (Paint_White, Paint_Dark, Metal, Rubber,
Glow) so each can carry its own tiling PBR set; bevels are real geometry
(Bevel modifier, harden normals) plus a Weighted Normal modifier.
"""

import math

import bmesh
import bpy
from mathutils import Vector

COLL = "WallHero"
PARTS = {}  # material -> list of bmesh-ready objects
CUTS = []  # (target, cutter) boolean differences, applied in finish()


def _new_obj(name, bm, mat):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.data.collections[COLL].objects.link(obj)
    PARTS.setdefault(mat, []).append(obj)
    return obj


def prism(points, plane, a0, a1, mat, name="p", bevel=0.035):
    """Extrude a 2D outline. plane 'xz': points are (x, z), extruded along y
    from a0 to a1. 'yz': (y, z) along x. 'xy': (x, y) along z."""
    bm = bmesh.new()

    def co(u, v, w):
        if plane == "xz":
            return Vector((u, w, v))
        if plane == "yz":
            return Vector((w, u, v))
        return Vector((u, v, w))

    bottom = [bm.verts.new(co(u, v, a0)) for u, v in points]
    top = [bm.verts.new(co(u, v, a1)) for u, v in points]
    n = len(points)
    bm.faces.new(bottom[::-1])
    bm.faces.new(top)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((bottom[i], bottom[j], top[j], top[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = _new_obj(name, bm, mat)
    obj["bevel"] = bevel
    return obj


def box(lo, hi, mat, name="b", bevel=0.035):
    (x0, y0, z0), (x1, y1, z1) = lo, hi
    return prism([(x0, z0), (x1, z0), (x1, z1), (x0, z1)], "xz", y0, y1, mat, name, bevel)


def cyl(p0, p1, r, mat, name="c", segments=24, bevel=0.0):
    bm = bmesh.new()
    p0, p1 = Vector(p0), Vector(p1)
    axis = p1 - p0
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segments, radius1=r, radius2=r, depth=axis.length)
    rot = Vector((0, 0, 1)).rotation_difference(axis.normalized())
    bmesh.ops.rotate(bm, verts=bm.verts, matrix=rot.to_matrix())
    bmesh.ops.translate(bm, verts=bm.verts, vec=(p0 + p1) / 2)
    for f in bm.faces:
        f.smooth = True
    obj = _new_obj(name, bm, mat)
    obj["bevel"] = bevel
    return obj


def chamfered_rect(x0, z0, x1, z1, c, corners=(1, 1, 1, 1)):
    """Rectangle outline in (u, v) with 45-degree cut corners of size c
    (corners: bottom-left, bottom-right, top-right, top-left)."""
    bl, br, tr, tl = [c * k for k in corners]
    pts = []
    pts += [(x0, z0 + bl), (x0 + bl, z0)] if bl else [(x0, z0)]
    pts += [(x1 - br, z0), (x1, z0 + br)] if br else [(x1, z0)]
    pts += [(x1, z1 - tr), (x1 - tr, z1)] if tr else [(x1, z1)]
    pts += [(x0 + tl, z1), (x0, z1 - tl)] if tl else [(x0, z1)]
    return pts


def build():
    if COLL in bpy.data.collections:
        old = bpy.data.collections[COLL]
        for o in list(old.objects):
            bpy.data.objects.remove(o, do_unlink=True)
    else:
        bpy.context.scene.collection.children.link(bpy.data.collections.new(COLL))
    PARTS.clear()
    CUTS.clear()

    # --- large forms --------------------------------------------------------
    # recessed backing of the bay (dark, mostly in shadow)
    box((-3.0, -0.25, 1.1), (4.0, 0.0, 11.8), "Paint_Dark", "Backing", bevel=0.0)
    # pilaster: 1 wide, 1.3 deep, big chamfers on the front edges, a shallow
    # groove down its face that the conduit visually belongs to
    pil = [(0.0, 0.0), (0.0, -1.0), (-0.22, -1.3), (-0.78, -1.3), (-1.0, -1.0), (-1.0, 0.0)]
    prism([(x - 3.0, y) for x, y in pil], "xy", 0.0, 14.0, "Paint_Dark", "Pilaster", bevel=0.04)
    box((-3.62, -1.34, 0.0), (-3.38, -1.26, 14.0), "Metal", "PilasterGroove", bevel=0.01)
    # plinth: sloped top so it reads as a heavy base, rubber kick strip
    plinth = [(0.0, 0.0), (-0.95, 0.0), (-0.95, 0.75), (-0.55, 1.15), (0.0, 1.15)]
    prism(plinth, "yz", -3.0, 4.0, "Paint_White", "Plinth", bevel=0.04)
    box((-3.0, -1.0, 0.0), (4.0, -0.93, 0.28), "Rubber", "KickStrip", bevel=0.015)
    # header: deep soffit with a chamfered underside and a recessed light slot
    header = [(0.0, 11.8), (-0.35, 11.8), (-1.15, 12.6), (-1.15, 14.0), (0.0, 14.0)]
    prism(header, "yz", -3.0, 4.0, "Paint_Dark", "Header", bevel=0.04)
    # light slot set into the chamfer, shielded by a lip so the source is hidden
    slot = [(-0.55, 12.05), (-0.95, 12.45), (-1.0, 12.4), (-0.6, 12.0)]
    prism(slot, "yz", -2.6, 3.6, "Glow", "LightSlot", bevel=0.0)
    lip = [(-0.98, 12.42), (-1.12, 12.56), (-1.2, 12.5), (-1.06, 12.36)]
    prism(lip, "yz", -2.7, 3.7, "Metal", "LightLip", bevel=0.01)

    # --- medium forms: the bay ---------------------------------------------
    # lower panel: quiet, slightly proud, cut lower corners
    prism(chamfered_rect(-2.75, 1.35, 3.75, 4.7, 0.3, (1, 1, 0, 0)), "xz", -0.55, -0.25, "Paint_White", "PanelLow", bevel=0.04)
    # mid-band: dark structural rail, stands furthest out
    prism(chamfered_rect(-3.0, 4.85, 4.0, 5.85, 0.18, (1, 1, 1, 1))[::-1], "xz", -0.78, -0.25, "Paint_Dark", "MidBand", bevel=0.04)
    # upper panel in two parts. The lower part stands plumb and holds the vent;
    # the upper part is folded back 3 degrees under the header, so the wall
    # catches the soffit light in two different values.
    vent_panel = prism([(-2.75, 6.0), (3.75, 6.0), (3.75, 8.6), (-2.75, 8.6)], "xz", -0.5, -0.25, "Paint_White", "PanelMid", bevel=0.04)
    fold = prism([(-0.25, 8.72), (-0.5, 8.72), (-0.36, 11.55), (-0.25, 11.55)], "yz", -2.75, 3.75, "Paint_White", "PanelFold", bevel=0.04)
    # big cut corner on the folded part (top-right), cut by a boolean prism
    CUTS.append((fold, prism([(2.55, 11.7), (3.9, 11.7), (3.9, 10.35)], "xz", -0.8, 0.1, "Cut", "CutCorner", bevel=0.0)))
    # recessed seam between them, in shadow
    box((-2.75, -0.3, 8.6), (3.75, -0.26, 8.72), "Paint_Dark", "PanelSeam", bevel=0.0)

    # --- small forms ---------------------------------------------------------
    # vent in the upper panel's lower-right: recessed frame + 7 slanted slats
    box((1.35, -0.56, 6.45), (3.35, -0.5, 6.55), "Metal", "VentFrameB", bevel=0.01)
    box((1.35, -0.56, 8.05), (3.35, -0.5, 8.15), "Metal", "VentFrameT", bevel=0.01)
    box((1.35, -0.56, 6.45), (1.45, -0.5, 8.15), "Metal", "VentFrameL", bevel=0.01)
    box((3.25, -0.56, 6.45), (3.35, -0.5, 8.15), "Metal", "VentFrameR", bevel=0.01)
    box((1.45, -0.32, 6.55), (3.25, -0.26, 8.05), "Paint_Dark", "VentBack", bevel=0.0)
    CUTS.append((vent_panel, box((1.45, -0.7, 6.55), (3.25, -0.28, 8.05), "Cut", "CutVent", bevel=0.0)))
    for i in range(7):
        z = 6.68 + i * 0.2
        slat = [(-0.5, z), (-0.32, z - 0.12), (-0.3, z - 0.09), (-0.48, z + 0.03)]
        prism(slat, "yz", 1.45, 3.25, "Metal", f"Slat{i}", bevel=0.0)
    # conduit along the pilaster with three clamps
    cyl((-1.82, -0.42, 1.15), (-1.82, -0.42, 11.8), 0.13, "Metal", "Conduit", segments=20)
    for z in (2.6, 6.9, 10.6):
        box((-2.0, -0.62, z - 0.11), (-1.64, -0.25, z + 0.11), "Metal", "Clamp", bevel=0.02)
    # status light + stencil plate on the mid-band
    box((-2.4, -0.82, 5.2), (-2.1, -0.78, 5.5), "Glow", "Status", bevel=0.0)
    box((-1.7, -0.81, 5.12), (0.6, -0.78, 5.58), "Metal", "LabelPlate", bevel=0.01)
    # service pipes: a pair running the full module width at z ~10, so they
    # continue from module to module and pass through each pilaster (collars)
    for z, r in ((9.95, 0.17), (10.5, 0.12)):
        cyl((-4.0, -0.82, z), (4.0, -0.82, z), r, "Metal", "Pipe", segments=20)
        for x in (-4.0, -2.95):
            cyl((x - 0.06, -0.82, z), (x + 0.06, -0.82, z), r + 0.07, "Metal", "Collar", segments=20)
        for x in (0.2, 2.9):
            box((x - 0.12, -1.05, z - r - 0.05), (x + 0.12, -0.25, z - r + 0.02), "Metal", "PipeSaddle", bevel=0.015)
    # pilaster collar at the mid-band height ties the band into the frame
    collar = [(0.08, -0.0), (0.08, -1.08), (-0.18, -1.4), (-0.82, -1.4), (-1.08, -1.08), (-1.08, 0.0)]
    prism([(x - 3.0, y) for x, y in collar], "xy", 4.85, 5.85, "Paint_Accent", "PilasterCollar", bevel=0.03)
    # lower panel: a recessed pull slot and a small stencil plate, nothing more
    box((2.4, -0.58, 2.7), (3.3, -0.5, 3.0), "Metal", "PullSlot", bevel=0.01)
    # bolts only at joints: header/pilaster and plinth corners
    for x, z in ((-2.75, 11.6), (3.75, 11.6), (-2.75, 1.3), (3.75, 1.3)):
        cyl((x, -0.3, z), (x, -0.4, z), 0.07, "Metal", "Bolt", segments=12)
    return PARTS


def finish(width=0.035):
    """Bevel (geometry) + weighted normals, then join per material."""
    for target, cutter in CUTS:
        m = target.modifiers.new("Cut", "BOOLEAN")
        m.operation = "DIFFERENCE"
        m.object = cutter
        m.solver = "EXACT"
        bpy.context.view_layer.objects.active = target
        bpy.ops.object.modifier_apply(modifier=m.name)
    for cutter in PARTS.pop("Cut", []):
        bpy.data.objects.remove(cutter, do_unlink=True)
    joined = {}
    for mat, objs in PARTS.items():
        for o in objs:
            w = o.get("bevel", width)
            if w > 0:
                m = o.modifiers.new("Bevel", "BEVEL")
                m.width = w
                m.segments = 2
                m.limit_method = "ANGLE"
                m.angle_limit = math.radians(30)
                m.harden_normals = True
            wn = o.modifiers.new("WN", "WEIGHTED_NORMAL")
            wn.keep_sharp = True
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.convert(target="MESH")
        bpy.ops.object.join()
        obj = bpy.context.view_layer.objects.active
        obj.name = f"{mat}_Hero"
        obj.data.name = obj.name
        _drop_hidden(obj)
        joined[mat] = obj
    return joined


def _drop_hidden(obj):
    """Delete faces nobody can see: backs against the wall line (normal +Y
    at y >= -0.3) and undersides on the floor. Halves the atlas area."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    dead = []
    for f in bm.faces:
        c, n = f.calc_center_median(), f.normal
        if (n.y > 0.9 and c.y > -0.3) or (n.z < -0.9 and c.z < 0.02):
            dead.append(f)
    bmesh.ops.delete(bm, geom=dead, context="FACES")
    bm.to_mesh(obj.data)
    bm.free()


if __name__ == "__main__":
    build()
