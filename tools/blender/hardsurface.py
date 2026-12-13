"""
hardsurface.py - weapon pipeline v2 shape library (spec 09 section 6.1, 6.2).

Every part is a *recipe*, defined once and built twice:

    HIGH  booleans applied, soft 4-segment bevels (harden normals), floaters
          (screws, text, knurl, grilles) and an integer material ID per face.
          Only used for baking; never exported.
    LOW   the game mesh: the same base shapes and the large cuts only,
          1-segment chamfers on large edges, weighted normals, hard edges
          marked sharp (and so UV seams), triangulated.

Design coordinates as everywhere else in tools/blender: studs, X right, Y up,
the gun points down -Z. 1 mm ~ 0.0036 stud (spec 09 section 4.1).

Typical use (see build_calibration.py):

    import hardsurface as hs
    hs.reset()
    p = hs.Part("receiver", group="Gun", material="GunmetalAnodised")
    p.two_view(side=[(z, y), ...], top=[(z, x), ...])
    p.chamfer_top(0.018)
    p.inset_panel(face="-x", rect=(z0, y0, z1, y1), depth=0.006, lip=0.004)
    p.cut(hs.slot_row(...))
    p.edges(radius=0.014, small=0.006)
    hs.floater(p, hs.screw_hex(r=0.016), at=(x, y, z), normal=(-1, 0, 0))
    lows, highs = hs.build_all()                 # dicts keyed by "<Group>_<Look>"
    hs.unwrap_and_pack(textured_lows)            # 4K sheet, density report

Material IDs come from weapon_materials.py and are written to the integer
face attribute "mat_id"; "under_id" is the material under a floater (used by
the composer to show what is beneath worn stencil paint).
"""

import math

import bmesh
import bpy
from mathutils import Matrix, Vector

import driftline_kit as kit
import weapon_materials as wm

HIGH = "HIGH"
LOW = "LOW"

# Cut features smaller than this are left out of the LOW (they come from the
# bake), spec 09 section 6.1.
LOW_MIN_WIDTH = 0.02
LOW_MIN_DEPTH = 0.012
# Bevel classes (section 4.4)
LOW_CHAMFER_MIN_RADIUS = 0.009
SHARP_ANGLE_LOW = 40.0
BEVEL_ANGLE = 30.0
# Hard edges between two sub-islands both larger than this (stud^2) are split
# into separate UV islands (rule C2); smaller pieces stay attached.
HARD_SPLIT_MIN_AREA = 0.02
# UV packing (bpy.ops.uv.pack_islands): rotation mode and shape method.
PACK_ROTATE_METHOD = "ANY"
PACK_SHAPE_METHOD = "CONCAVE"

_parts = []


def reset():
    """Forget all recipes (call after kit.reset_scene())."""
    _parts.clear()


# ---------------------------------------------------------------------------
# Low-level mesh helpers
# ---------------------------------------------------------------------------


def _link(obj):
    if obj.name not in bpy.context.scene.collection.objects:
        bpy.context.scene.collection.objects.link(obj)
    return obj


def _set_ids(obj, mat_id, under_id=None, only_missing=False):
    mesh = obj.data
    for name, value in (("mat_id", mat_id), ("under_id", under_id if under_id is not None else mat_id)):
        attr = mesh.attributes.get(name)
        if attr is None:
            attr = mesh.attributes.new(name, "INT", "FACE")
        elif only_missing:
            continue
        attr.data.foreach_set("value", [int(value)] * len(mesh.polygons))
    return obj


def _apply_modifiers(obj):
    """Bake the modifier stack into the mesh data (keeps custom normals and
    attributes)."""
    dg = bpy.context.evaluated_depsgraph_get()
    new = bpy.data.meshes.new_from_object(obj.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
    old = obj.data
    obj.modifiers.clear()
    obj.data = new
    bpy.data.meshes.remove(old)
    return obj


def _boolean(obj, other, operation):
    mod = obj.modifiers.new("Bool", "BOOLEAN")
    mod.operation = operation
    mod.solver = "EXACT"
    mod.object = other
    other.hide_render = True
    _apply_modifiers(obj)
    return obj


def _delete(obj):
    mesh = obj.data
    bpy.data.objects.remove(obj)
    if mesh and mesh.users == 0:
        bpy.data.meshes.remove(mesh)


def _from_bmesh(name, bm):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    return _link(bpy.data.objects.new(name, mesh))


def _frame(at, normal, up=None):
    """4x4 matrix whose local Z is `normal`, local Y roughly `up`, origin at."""
    n = Vector(normal).normalized()
    if up is None:
        up = Vector((0, 1, 0)) if abs(n.y) < 0.9 else Vector((0, 0, -1))
    x = Vector(up).cross(n).normalized()
    y = n.cross(x).normalized()
    m = Matrix(((x.x, y.x, n.x, 0), (x.y, y.y, n.y, 0), (x.z, y.z, n.z, 0), (0, 0, 0, 1)))
    return Matrix.Translation(Vector(at)) @ m


# ---------------------------------------------------------------------------
# Shapes: recipes that make a fresh object on demand (built twice)
# ---------------------------------------------------------------------------


class Shape:
    """A solid or cutter. make() returns a new object in design coordinates.
    min_width / depth decide whether a cutter also cuts the LOW."""

    def __init__(self, make, min_width=1.0, depth=1.0, material=None, low=None, name="shape"):
        self.make = make
        self.min_width = min_width
        self.depth = depth
        self.material = material
        self._low = low
        self.name = name

    def in_low(self):
        if self._low is not None:
            return self._low
        return self.min_width >= LOW_MIN_WIDTH and self.depth >= LOW_MIN_DEPTH

    def transformed(self, matrix):
        make = self.make

        def moved():
            obj = make()
            obj.data.transform(matrix)
            return obj

        return Shape(moved, self.min_width, self.depth, self.material, self._low, self.name)


def prism(points, axis, lo, hi, **kw):
    """Extruded outline (see driftline_kit.prism for the axis convention)."""
    return Shape(lambda: kit.prism("prism", points, axis, lo, hi), **kw)


def box(center, size, rotation=(0, 0, 0), **kw):
    kw.setdefault("min_width", min(size))
    kw.setdefault("depth", min(size))
    return Shape(lambda: kit.box("box", Vector(center), size, rotation), **kw)


def cylinder(p0, p1, r0, r1=None, segments=24, **kw):
    kw.setdefault("min_width", 2 * min(r0, r1 if r1 is not None else r0))
    kw.setdefault("depth", (Vector(p1) - Vector(p0)).length)
    return Shape(lambda: kit.cylinder("cyl", p0, p1, r0, r1, segments), **kw)


def two_view_shape(side, top, x_range=(-2.0, 2.0), y_range=(-2.0, 2.0)):
    """Side profile (z, y) extruded over X, intersected with top profile (z, x)
    extruded over Y: the 'two-view' block-out every hard-surface artist starts
    from, so the part has draft, taper and steps in both views."""

    def make():
        a = kit.prism("side", side, "x", x_range[0], x_range[1])
        b = kit.prism("top", [(x, z) for z, x in top], "y", y_range[0], y_range[1])
        _boolean(a, b, "INTERSECT")
        _delete(b)
        return a

    return Shape(make, name="two_view")


def revolve(profile, axis_start, axis_dir=(0, 0, -1), segments=32, **kw):
    """Lathe: profile [(r, t)] with t along axis_dir from axis_start. Closed at
    both ends if the first/last radius is 0."""

    def make():
        bm = bmesh.new()
        rings = []
        for r, t in profile:
            ring = []
            for i in range(segments):
                a = 2 * math.pi * i / segments
                if r <= 1e-6:
                    ring = [bm.verts.new((0.0, 0.0, t))]
                    break
                ring.append(bm.verts.new((r * math.cos(a), r * math.sin(a), t)))
            rings.append(ring)
        for ra, rb in zip(rings, rings[1:]):
            if len(ra) == 1 and len(rb) == 1:
                continue
            for i in range(segments):
                if len(ra) == 1:
                    bm.faces.new((ra[0], rb[i], rb[(i + 1) % segments]))
                elif len(rb) == 1:
                    bm.faces.new((ra[i], rb[0], ra[(i + 1) % segments]))
                else:
                    bm.faces.new((ra[i], rb[i], rb[(i + 1) % segments], ra[(i + 1) % segments]))
        if len(rings[0]) > 1:
            bm.faces.new(list(reversed(rings[0])))
        if len(rings[-1]) > 1:
            bm.faces.new(rings[-1])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        d = Vector(axis_dir).normalized()
        rot = Vector((0, 0, 1)).rotation_difference(d).to_matrix().to_4x4()
        bmesh.ops.transform(bm, matrix=Matrix.Translation(Vector(axis_start)) @ rot, verts=bm.verts)
        return _from_bmesh("revolve", bm)

    return Shape(make, name="revolve", **kw)


def rounded_rect_prism(center, size, radius, axis="x", segments=4, **kw):
    """Box whose outline (perpendicular to `axis`) has rounded corners."""
    cx, cy, cz = center
    sx, sy, sz = size
    if axis == "x":
        w, h, a0, a1 = sz, sy, cx - sx / 2, cx + sx / 2
        c0, c1 = cz, cy
    elif axis == "z":
        w, h, a0, a1 = sx, sy, cz - sz / 2, cz + sz / 2
        c0, c1 = cx, cy
    else:
        w, h, a0, a1 = sx, sz, cy - sy / 2, cy + sy / 2
        c0, c1 = cx, cz
    r = min(radius, w / 2 - 1e-4, h / 2 - 1e-4)
    pts = []
    for (qx, qy, start) in ((w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90), (-w / 2 + r, -h / 2 + r, 180), (w / 2 - r, -h / 2 + r, 270)):
        for i in range(segments + 1):
            a = math.radians(start + 90 * i / segments)
            pts.append((c0 + qx + r * math.cos(a), c1 + qy + r * math.sin(a)))
    kw.setdefault("min_width", min(w, h))
    kw.setdefault("depth", a1 - a0)
    return prism(pts, axis, a0, a1, **kw)


def chamfer_box(center, size, chamfer, **kw):
    """Box with 45-degree chamfers on the four edges parallel to Z."""
    sx, sy, sz = size
    c = min(chamfer, sx / 2 - 1e-4, sy / 2 - 1e-4)
    x, y, z = center
    pts = [
        (x - sx / 2 + c, y - sy / 2), (x + sx / 2 - c, y - sy / 2), (x + sx / 2, y - sy / 2 + c),
        (x + sx / 2, y + sy / 2 - c), (x + sx / 2 - c, y + sy / 2), (x - sx / 2 + c, y + sy / 2),
        (x - sx / 2, y + sy / 2 - c), (x - sx / 2, y - sy / 2 + c),
    ]
    kw.setdefault("min_width", min(sx, sy))
    kw.setdefault("depth", sz)
    return prism(pts, "z", z - sz / 2, z + sz / 2, **kw)


def slot_row(start, step, count, length, width, depth, face="-x", rotation=0.0, **kw):
    """A row of rounded slots sunk `depth` into the face. start/step in design
    coords; slots run along Z (face +-x) or along Z on top (face +y)."""
    shapes = []
    n = Vector(_FACE_NORMALS[face])
    for i in range(count):
        c = Vector(start) + Vector(step) * i
        if face in ("-x", "+x"):
            s = rounded_rect_prism((c.x, c.y, c.z), (depth * 2 + 0.04, width, length), width / 2, axis="x", segments=3)
        else:
            s = rounded_rect_prism((c.x, c.y, c.z), (width, depth * 2 + 0.04, length), width / 2, axis="y", segments=3)
        if rotation:
            m = Matrix.Translation(c) @ Matrix.Rotation(math.radians(rotation), 4, n) @ Matrix.Translation(-c)
            s = s.transformed(m)
        s.min_width, s.depth = width, depth
        s.material = kw.get("material")
        s._low = kw.get("low")
        shapes.append(s)
    return shapes


def hex_pocket(center, radius, depth, face="-x", **kw):
    n = Vector(_FACE_NORMALS[face])
    c = Vector(center)
    kw.setdefault("min_width", radius * 1.7)
    kw.setdefault("depth", depth)
    return cylinder(c - n * depth, c + n * 0.05, radius, segments=6, **kw)


_FACE_NORMALS = {"-x": (-1, 0, 0), "+x": (1, 0, 0), "+y": (0, 1, 0), "-y": (0, -1, 0), "-z": (0, 0, -1), "+z": (0, 0, 1)}


def rail(z0, z1, y, x=0.0, width=0.12, height=0.05, pitch=0.035, **kw):
    """Driftline T-rail (original profile): returns (solid, teeth cutters).
    The teeth (0.018 wide) are HIGH-only by size."""
    hw = width / 2
    neck = width * 0.55 / 2
    prof = [
        (x - neck, y), (x + neck, y), (x + neck, y + height * 0.35), (x + hw, y + height * 0.5),
        (x + hw, y + height * 0.8), (x + hw - 0.012, y + height), (x - hw + 0.012, y + height),
        (x - hw, y + height * 0.8), (x - hw, y + height * 0.5), (x - neck, y + height * 0.35),
    ]
    solid = prism(prof, "z", min(z0, z1), max(z0, z1), name="rail", **kw)
    teeth = []
    n = int(abs(z1 - z0) / pitch)
    for i in range(1, n):
        z = min(z0, z1) + i * pitch
        teeth.append(box((x, y + height * 0.95, z), (width + 0.02, height * 0.5, 0.018), min_width=0.018, depth=0.025))
    return solid, teeth


# ---------------------------------------------------------------------------
# Floaters (HIGH only, baked into the LOW's normal map)
# ---------------------------------------------------------------------------


def screw_hex(r=0.016, height=0.006):
    def make():
        head = kit.cylinder("screw", (0, 0, -height), (0, 0, height * 0.5), r, segments=24)
        kit.bevel(head, r * 0.18, 2, 30)
        _apply_modifiers(head)
        sock = kit.cylinder("sock", (0, 0, -height * 0.2), (0, 0, height * 2), r * 0.42, segments=6)
        _boolean(head, sock, "DIFFERENCE")
        _delete(sock)
        return head

    return Shape(make, name="screw_hex")


def screw_torx_like(r=0.016, height=0.006, lobes=6):
    """Original 6-lobe drive (rounded star socket)."""

    def make():
        head = kit.cylinder("screw", (0, 0, -height), (0, 0, height * 0.5), r, segments=24)
        kit.bevel(head, r * 0.18, 2, 30)
        _apply_modifiers(head)
        pts = []
        for i in range(lobes * 6):
            a = 2 * math.pi * i / (lobes * 6)
            rr = r * (0.42 + 0.1 * math.cos(lobes * a))
            pts.append((rr * math.cos(a), rr * math.sin(a)))
        sock = kit.prism("sock", pts, "z", -height * 0.2, height * 2)
        _boolean(head, sock, "DIFFERENCE")
        _delete(sock)
        return head

    return Shape(make, name="screw_torx_like")


def pin(r=0.008, length=0.01):
    def make():
        p = kit.cylinder("pin", (0, 0, -length), (0, 0, 0.0015), r, segments=16)
        kit.bevel(p, r * 0.3, 2, 30)
        _apply_modifiers(p)
        return p

    return Shape(make, name="pin")


def rivet(r=0.009):
    def make():
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=8, radius=r)
        bmesh.ops.scale(bm, vec=(1, 1, 0.45), verts=bm.verts)
        return _from_bmesh("rivet", bm)

    return Shape(make, name="rivet")


def spring(radius=0.02, wire=0.004, length=0.12, turns=8):
    def make():
        pts = []
        for i in range(turns * 12 + 1):
            a = 2 * math.pi * i / 12
            pts.append((radius * math.cos(a), radius * math.sin(a), -length * i / (turns * 12)))
        return kit.tube("spring", pts, wire, sides=8)

    return Shape(make, name="spring")


def cable(points, radius=0.008):
    return Shape(lambda: kit.tube("cable", points, radius, sides=8), name="cable")


def knurl_patch(width, height, pitch=0.006, depth=0.0018):
    """Diamond knurl as a field of tiny pyramids on the local XY plane."""

    def make():
        bm = bmesh.new()
        nx = max(1, int(width / pitch))
        ny = max(1, int(height / pitch))
        for i in range(nx):
            for j in range(ny):
                cx = -width / 2 + (i + 0.5) * pitch
                cy = -height / 2 + (j + 0.5) * pitch
                h = pitch / 2
                a = bm.verts.new((cx - h, cy, 0))
                b = bm.verts.new((cx, cy - h, 0))
                c = bm.verts.new((cx + h, cy, 0))
                d = bm.verts.new((cx, cy + h, 0))
                t = bm.verts.new((cx, cy, depth))
                for f in ((a, b, t), (b, c, t), (c, d, t), (d, a, t)):
                    bm.faces.new(f)
        # Thin base so the patch reads as a plate.
        base = bmesh.ops.create_cube(bm, size=1.0)["verts"]
        bmesh.ops.scale(bm, vec=(width, height, 0.001), verts=base)
        bmesh.ops.translate(bm, vec=(0, 0, -0.0005), verts=base)
        return _from_bmesh("knurl", bm)

    return Shape(make, name="knurl_patch")


def vent_grille(width, height, bars=6, bar=0.006, depth=0.004):
    """Raised bar grille (floater). Real cuts on the LOW belong in Part.cut."""

    def make():
        bm = bmesh.new()
        step = height / bars
        for i in range(bars):
            v = bmesh.ops.create_cube(bm, size=1.0)["verts"]
            bmesh.ops.scale(bm, vec=(width, bar, depth), verts=v)
            bmesh.ops.translate(bm, vec=(0, -height / 2 + (i + 0.5) * step, depth / 2), verts=v)
        frame = [(width, 0.004, -height / 2), (width, 0.004, height / 2)]
        for w, h, yy in frame:
            v = bmesh.ops.create_cube(bm, size=1.0)["verts"]
            bmesh.ops.scale(bm, vec=(w, h, depth), verts=v)
            bmesh.ops.translate(bm, vec=(0, yy, depth / 2), verts=v)
        return _from_bmesh("grille", bm)

    return Shape(make, name="vent_grille")


def label_plate(width, height, thickness=0.0025, corner=0.006):
    def make():
        obj = rounded_rect_prism((0, 0, 0), (width, height, thickness), corner, axis="z", segments=3).make()
        obj.data.transform(Matrix.Translation((0, 0, thickness / 2)))
        return obj

    return Shape(make, name="label_plate")


def stencil_text(text, size=0.04, raise_by=0.0015, font=None):
    """Raised text (HIGH floater). Lies on local XY, reads along +X."""

    def make():
        curve = bpy.data.curves.new("txt", "FONT")
        curve.body = text
        curve.size = size
        curve.extrude = raise_by
        curve.align_x = "CENTER"
        curve.align_y = "CENTER"
        curve.resolution_u = 3
        if font:
            curve.font = bpy.data.fonts.load(font)
        obj = _link(bpy.data.objects.new("txt", curve))
        dg = bpy.context.evaluated_depsgraph_get()
        mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(dg))
        bpy.data.objects.remove(obj)
        bpy.data.curves.remove(curve)
        mesh.transform(Matrix.Translation((0, 0, raise_by)))
        return _link(bpy.data.objects.new("txt", mesh))

    return Shape(make, name="stencil_text")


def chevron_mark(size=0.04, thickness=0.0015, stroke=0.012):
    def make():
        s, t = size / 2, stroke
        pts = [(-s, -s * 0.5), (0, s * 0.5), (s, -s * 0.5), (s, -s * 0.5 + t), (0, s * 0.5 + t), (-s, -s * 0.5 + t)]
        obj = kit.prism("chev", pts, "z", 0, thickness)
        return obj

    return Shape(make, name="chevron_mark")


def bolt_face(r=0.03, depth=0.004):
    def make():
        face = kit.cylinder("boltface", (0, 0, -depth), (0, 0, 0.0005), r, segments=32)
        ring = kit.cylinder("rim", (0, 0, -depth * 0.5), (0, 0, 0.002), r * 0.62, segments=32)
        _boolean(face, ring, "DIFFERENCE")
        _delete(ring)
        return face

    return Shape(make, name="bolt_face")


# ---------------------------------------------------------------------------
# Part recipe
# ---------------------------------------------------------------------------


class Part:
    def __init__(self, name, group="Gun", material="GunmetalAnodised", look="Body", detail_side="-x", hero=False, organic=False):
        self.name = name
        self.group = group
        self.material = material
        self.look = look  # mesh name <Group>_<Look>; Glow/Glass stay untextured
        self.detail_side = detail_side
        self.hero = hero
        self.organic = organic
        self.base = []  # unioned solids
        self.cuts = []
        self.unions = []  # extra solids after the cuts (lips, bosses)
        self.floaters = []  # (shape, matrix, material)
        self.radius = 0.012
        self.small = 0.006
        self.small_below = 0.06
        self.chamfers = []
        _parts.append(self)

    # -- base shapes ---------------------------------------------------------
    def two_view(self, side, top, x_range=(-2.0, 2.0), y_range=(-2.0, 2.0)):
        self.base.append(two_view_shape(side, top, x_range, y_range))
        return self

    def solid(self, *shapes):
        self.base.extend(shapes)
        return self

    def revolve(self, profile, axis_start, axis_dir=(0, 0, -1), segments=32):
        self.base.append(revolve(profile, axis_start, axis_dir, segments))
        return self

    # -- modelling operations ------------------------------------------------
    def chamfer_top(self, size, top_y=None, x_half=None, z_range=(-5, 5)):
        """45-degree chamfer along both top long edges (cut on HIGH and LOW).
        top_y / x_half default to the part's bounds."""
        self.chamfers.append((size, top_y, x_half, z_range))
        return self

    def cut(self, *shapes):
        for s in shapes:
            if isinstance(s, (list, tuple)):
                self.cuts.extend(s)
            else:
                self.cuts.append(s)
        return self

    def union(self, *shapes):
        self.unions.extend(shapes)
        return self

    def inset_panel(self, face, rect, depth=0.006, lip=0.004, material=None, surface=None, corner=0.008):
        """Recessed panel on a side face with a raised lip around it.
        face "-x"/"+x": rect = (z0, y0, z1, y1), `surface` = the face's x.
        face "+y": rect = (x0, z0, x1, z1), `surface` = the face's y.
        The recess floor takes `material` (default: the part's)."""
        a0, b0, a1, b1 = rect
        w, h = abs(a1 - a0), abs(b1 - b0)
        n = Vector(_FACE_NORMALS[face])
        if face in ("-x", "+x"):
            c = Vector((surface, (b0 + b1) / 2, (a0 + a1) / 2))
            cutter = rounded_rect_prism((c.x, c.y, c.z), (depth * 2, h, w), corner, axis="x")
            outer = rounded_rect_prism((c.x + n.x * lip / 2, c.y, c.z), (lip, h + 0.02, w + 0.02), corner + 0.01, axis="x")
            inner = rounded_rect_prism((c.x + n.x * lip / 2, c.y, c.z), (lip * 3, h, w), corner, axis="x")
        else:
            c = Vector(((a0 + a1) / 2, surface, (b0 + b1) / 2))
            cutter = rounded_rect_prism((c.x, c.y, c.z), (w, depth * 2, h), corner, axis="y")
            outer = rounded_rect_prism((c.x, c.y + lip / 2, c.z), (w + 0.02, lip, h + 0.02), corner + 0.01, axis="y")
            inner = rounded_rect_prism((c.x, c.y + lip / 2, c.z), (w, lip * 3, h), corner, axis="y")
        cutter.min_width, cutter.depth = min(w, h), depth
        cutter.material = material
        self.cuts.append(cutter)
        if lip > 0:
            make_outer, make_inner = outer.make, inner.make

            def frame():
                o = make_outer()
                i = make_inner()
                _boolean(o, i, "DIFFERENCE")
                _delete(i)
                return o

            self.unions.append(Shape(frame, min_width=0.01, depth=lip, low=False, name="lip"))
        return self

    def edges(self, radius=0.012, small=None, small_below=0.06):
        """HIGH bevel radius for long edges; `small` for short edge chains
        (shorter than small_below studs)."""
        self.radius = radius
        self.small = small if small is not None else radius * 0.5
        self.small_below = small_below
        return self

    # -- building ------------------------------------------------------------
    def _make_base(self):
        objs = [s.make() for s in self.base]
        for o in objs:
            _set_ids(o, wm.id_of(self.material))
        main = objs[0]
        for o in objs[1:]:
            _boolean(main, o, "UNION")
            _delete(o)
        return main

    def _apply_chamfers(self, obj):
        for size, top_y, x_half, (z0, z1) in self.chamfers:
            bb = [Vector(v) for v in obj.bound_box]
            ty = top_y if top_y is not None else max(v.y for v in bb)
            xh = x_half if x_half is not None else max(abs(v.x) for v in bb)
            for s in (-1, 1):
                pts = [(s * (xh - size), ty + 0.5), (s * (xh - size), ty), (s * xh, ty - size), (s * (xh + 0.5), ty - size), (s * (xh + 0.5), ty + 0.5)]
                if s < 0:
                    pts = list(reversed(pts))
                c = kit.prism("chamfer", pts, "z", z0, z1)
                _set_ids(c, wm.id_of(self.material))
                _boolean(obj, c, "DIFFERENCE")
                _delete(c)

    def build(self, level):
        obj = self._make_base()
        self._apply_chamfers(obj)
        part_id = wm.id_of(self.material)
        for s in self.cuts:
            if level == LOW and not s.in_low():
                continue
            c = s.make()
            _set_ids(c, wm.id_of(s.material or self.material), part_id)
            _boolean(obj, c, "DIFFERENCE")
            _delete(c)
        for s in self.unions:
            if level == LOW and not s.in_low():
                continue
            u = s.make()
            _set_ids(u, wm.id_of(s.material or self.material), part_id)
            _boolean(obj, u, "UNION")
            _delete(u)
        obj.data.shade_smooth()  # before the normal edits; never after (it resets them)
        _classify_edges(obj, self, level)
        if level == HIGH:
            _bevel(obj, self.radius, segments=4, profile=0.6, harden=True)
            # Flat faces keep their exact normal (no smoothing gradients across
            # big n-gons); the bevel segments carry the rounding.
            wn = obj.modifiers.new("WN", "WEIGHTED_NORMAL")
            wn.mode = "FACE_AREA"
            wn.keep_sharp = True
            wn.use_face_influence = True
            wn.weight = 50
            _apply_modifiers(obj)
            if self.organic:
                sub = obj.modifiers.new("Sub", "SUBSURF")
                sub.levels = sub.render_levels = 1
                _apply_modifiers(obj)
        else:
            _bevel(obj, self.radius, segments=1, profile=0.5, harden=True)
            wn = obj.modifiers.new("WN", "WEIGHTED_NORMAL")
            wn.mode = "FACE_AREA"
            wn.keep_sharp = True
            wn.weight = 50
            # Bevel marked original faces "strong": flat faces keep exactly
            # their face normal, the chamfers take the gradient.
            wn.use_face_influence = True
            tri = obj.modifiers.new("Tri", "TRIANGULATE")
            tri.quad_method = "BEAUTY"
            tri.ngon_method = "BEAUTY"
            tri.keep_custom_normals = True
            _apply_modifiers(obj)
        obj.name = f"{self.name}_{level}"
        obj["hs_part"] = self.name
        obj["hs_group"] = self.group
        obj["hs_look"] = self.look
        obj["hs_hero"] = bool(self.hero)
        return obj

    def build_floaters(self):
        out = []
        part_id = wm.id_of(self.material)
        for shape, matrix, material, under in self.floaters:
            o = shape.make()
            o.data.transform(matrix)
            _set_ids(o, wm.id_of(material), wm.id_of(under) if under else part_id)
            o.data.shade_smooth()
            o.name = f"{self.name}_float"
            o["hs_floater"] = True
            out.append(o)
        return out


def floater(part, shape, at, normal=(-1, 0, 0), up=None, material=None, under=None, spin=0.0):
    """Place a HIGH-only detail on `part`'s surface at `at`, facing `normal`.
    Floaters sit on (not in) the surface; the bake projects them onto the LOW."""
    m = _frame(at, normal, up)
    if spin:
        m = m @ Matrix.Rotation(math.radians(spin), 4, "Z")
    part.floaters.append((shape, m, material or part.material, under))
    return part


# ---------------------------------------------------------------------------
# Edge classes, bevels
# ---------------------------------------------------------------------------


def _edge_chains(bm, sharp):
    """Group sharp edges into chains through vertices where exactly two sharp,
    nearly collinear edges meet. Returns {edge_index: chain_length}."""
    parent = {e.index: e.index for e in sharp}

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    sharp_set = {e.index for e in sharp}
    for v in bm.verts:
        es = [e for e in v.link_edges if e.index in sharp_set]
        if len(es) != 2:
            continue
        d0 = (es[0].other_vert(v).co - v.co).normalized()
        d1 = (es[1].other_vert(v).co - v.co).normalized()
        if d0.dot(d1) < -0.94:  # nearly straight through v
            parent[find(es[0].index)] = find(es[1].index)
    length = {}
    for e in sharp:
        r = find(e.index)
        length[r] = length.get(r, 0.0) + e.calc_length()
    return {e.index: length[find(e.index)] for e in sharp}


def _classify_edges(obj, part, level):
    """Write bevel weights (and sharp edges on the LOW) for the bevel modifier."""
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.edges.ensure_lookup_table()
    sharp = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > math.radians(BEVEL_ANGLE)]
    chains = _edge_chains(bm, sharp)
    weights = [0.0] * len(bm.edges)
    hard = [False] * len(bm.edges)
    small_ratio = min(1.0, part.small / part.radius) if part.radius > 0 else 0.0
    for e in sharp:
        long_edge = chains[e.index] >= part.small_below
        if level == HIGH:
            weights[e.index] = 1.0 if long_edge else small_ratio
        else:
            if long_edge and part.radius >= LOW_CHAMFER_MIN_RADIUS:
                weights[e.index] = 1.0
            elif e.calc_face_angle(0) > math.radians(SHARP_ANGLE_LOW):
                hard[e.index] = True
    # Non-manifold / open edges are always hard on the LOW.
    if level == LOW:
        for e in bm.edges:
            if len(e.link_faces) != 2:
                hard[e.index] = True
    bm.free()
    attr = mesh.attributes.get("bevel_weight_edge") or mesh.attributes.new("bevel_weight_edge", "FLOAT", "EDGE")
    attr.data.foreach_set("value", weights)
    sh = mesh.attributes.get("sharp_edge") or mesh.attributes.new("sharp_edge", "BOOLEAN", "EDGE")
    sh.data.foreach_set("value", hard)


def _bevel(obj, width, segments, profile, harden):
    mod = obj.modifiers.new("Bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.profile = profile
    mod.limit_method = "WEIGHT"
    mod.use_clamp_overlap = True
    mod.miter_outer = "MITER_ARC"
    mod.harden_normals = harden
    mod.face_strength_mode = "FSTR_ALL"
    _apply_modifiers(obj)
    return obj


# ---------------------------------------------------------------------------
# Build all parts
# ---------------------------------------------------------------------------


def build_all(low_only=False):
    """Build HIGH and LOW for every recipe. LOW parts are joined per
    <Group>_<Look> (custom normals survive the join). Returns
    (lows {name: obj}, highs {name: [objs]}). low_only=True skips the HIGH
    (blockout renders, silhouette checks): highs comes back empty."""
    lows, highs = {}, {}
    for part in _parts:
        key = f"{part.group}_{part.look}"
        if not low_only:
            hi = part.build(HIGH)
            highs.setdefault(key, []).append(hi)
            highs[key].extend(part.build_floaters())
        lo = part.build(LOW)
        lows.setdefault(key, []).append(lo)
    all_lows = [o for objs in lows.values() for o in objs]
    removed = remove_buried_faces(all_lows)
    if removed:
        print(f"  removed {removed} buried LOW faces (inside other parts)")
    joined = {}
    for key, objs in lows.items():
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        if len(objs) > 1:
            bpy.ops.object.join()
        final = objs[0]
        final.name = key
        final.data.name = key
        final["hs_group"] = key.split("_", 1)[0]
        final["hs_look"] = key.split("_", 1)[1]
        joined[key] = final
    bpy.ops.object.select_all(action="DESELECT")
    return joined, highs


def _inside(bvh, point, max_hits=64):
    """Point-in-closed-mesh test by ray parity along a slightly skewed ray."""
    direction = Vector((0.5773, 0.5774, 0.5775)).normalized()
    hits = 0
    origin = Vector(point)
    for _ in range(max_hits):
        loc, _n, _i, _d = bvh.ray_cast(origin, direction)
        if loc is None:
            break
        hits += 1
        origin = loc + direction * 1e-5
    return hits % 2 == 1


def remove_buried_faces(lows, eps=0.002):
    """Delete LOW faces that lie completely inside another part (a barrel end
    sunk into the receiver, a pin inside a block). They can never be seen,
    and baking them only produces projection misses and wasted texels."""
    from mathutils.bvhtree import BVHTree

    trees = []
    for o in lows:
        bm = bmesh.new()
        bm.from_mesh(o.data)
        trees.append(BVHTree.FromBMesh(bm))
        bm.free()
    removed = 0
    for i, o in enumerate(lows):
        bm = bmesh.new()
        bm.from_mesh(o.data)
        dead = []
        for f in bm.faces:
            c = f.calc_center_median()
            pts = [v.co + (c - v.co) * 0.1 + f.normal * eps for v in f.verts] + [c + f.normal * eps]
            for j, tree in enumerate(trees):
                if j != i and all(_inside(tree, p) for p in pts):
                    dead.append(f)
                    break
        dead_idx = {f.index for f in dead}
        bm.free()
        if dead_idx:
            # Delete in edit mode (keeps the custom normals; a bmesh round trip
            # would not).
            for p in o.data.polygons:
                p.select = p.index in dead_idx
            bpy.ops.object.select_all(action="DESELECT")
            o.select_set(True)
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.mode_set(mode="EDIT")
            bpy.ops.mesh.select_mode(type="FACE")
            bpy.ops.mesh.delete(type="FACE")
            bpy.ops.object.mode_set(mode="OBJECT")
            removed += len(dead_idx)
    return removed


def tri_count(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


# ---------------------------------------------------------------------------
# UVs (spec 09 section 6.2)
# ---------------------------------------------------------------------------


def _uv_islands(bm, uv_layer):
    """Face islands: faces connected through edges whose two loops share UVs."""
    bm.faces.ensure_lookup_table()
    parent = list(range(len(bm.faces)))

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    for e in bm.edges:
        if len(e.link_faces) != 2:
            continue
        if _uv_connected(e, uv_layer):
            f0, f1 = e.link_faces
            parent[find(f0.index)] = find(f1.index)
    islands = {}
    for f in bm.faces:
        islands.setdefault(find(f.index), []).append(f)
    return list(islands.values())


def sharp_edges_inside_islands(objects):
    """Count hard edges that are not UV borders (rule C2 says every hard edge
    is a seam). Smart project splits at > 66 degrees and LOW hard edges are
    mostly ~90 degrees, so this is normally 0; the report lists it."""
    count = 0
    for obj in objects:
        mesh = obj.data
        sharp_attr = mesh.attributes.get("sharp_edge")
        if sharp_attr is None:
            continue
        bm = bmesh.new()
        bm.from_mesh(mesh)
        uv = bm.loops.layers.uv.active
        bm.edges.ensure_lookup_table()
        sharp = [False] * len(bm.edges)
        sharp_attr.data.foreach_get("value", sharp)
        for e in bm.edges:
            if sharp[e.index] and len(e.link_faces) == 2 and _uv_connected(e, uv):
                count += 1
        bm.free()
    return count


def _split_islands_at_hard_edges(objects):
    """Rule C2: hard edges must be UV borders. Smart project can keep two
    faces meeting at a hard edge in one island (both within `angle` of the
    projection axis). Split such islands into the sub-islands bounded by hard
    edges: each sub-island's UVs get a small unique offset, so it becomes its
    own island and the packer places it separately. Projection (and so the
    density) is unchanged. A hard edge whose two sides are still connected
    around its ends (a slit) cannot be split this way; those are counted."""
    for obj in objects:
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        uv = bm.loops.layers.uv.active
        sharp_attr = obj.data.attributes.get("sharp_edge")
        sharp = [False] * len(bm.edges)
        if sharp_attr:
            sharp_attr.data.foreach_get("value", sharp)
        bm.faces.ensure_lookup_table()
        bm.edges.ensure_lookup_table()
        parent = list(range(len(bm.faces)))

        def find(i):
            while parent[i] != i:
                parent[i] = parent[parent[i]]
                i = parent[i]
            return i

        for e in bm.edges:
            if len(e.link_faces) == 2 and not sharp[e.index] and _uv_connected(e, uv):
                f0, f1 = e.link_faces
                parent[find(f0.index)] = find(f1.index)
        # Small pieces (slot walls, caps, short steps) stay attached: splitting
        # them would cost far more sheet (margins) than the bake gains.
        area = {}
        for f in bm.faces:
            r = find(f.index)
            area[r] = area.get(r, 0.0) + f.calc_area()
        for e in bm.edges:
            if len(e.link_faces) == 2 and sharp[e.index] and _uv_connected(e, uv):
                f0, f1 = e.link_faces
                r0, r1 = find(f0.index), find(f1.index)
                if r0 != r1 and min(area[r0], area[r1]) < HARD_SPLIT_MIN_AREA:
                    parent[r0] = r1
                    area[r1] += area[r0]
        roots = {}
        for f in bm.faces:
            roots.setdefault(find(f.index), []).append(f)
        for k, faces in enumerate(roots.values()):
            off = Vector(((k % 97) * 1e-3, (k // 97) * 1e-3))
            for f in faces:
                for lp in f.loops:
                    lp[uv].uv = lp[uv].uv + off
        bm.to_mesh(obj.data)
        bm.free()


def _uv_connected(e, uv):
    f0, f1 = e.link_faces
    l0 = [lp for lp in e.link_loops if lp.face == f0][0]
    l1 = [lp for lp in e.link_loops if lp.face == f1][0]
    a0, b0 = l0[uv].uv, l0.link_loop_next[uv].uv
    a1, b1 = l1.link_loop_next[uv].uv, l1[uv].uv
    return (a0 - a1).length < 1e-6 and (b0 - b1).length < 1e-6


def unwrap_and_pack(objects, size=4096, margin_px=16, hero_scale=1.25, angle=66.0):
    """One shared UV sheet for `objects` (the texture set):
    smart-project islands split at hard edges (see
    _split_islands_at_hard_edges), equal texel density (x hero_scale on camera-facing islands), packed with a
    margin of margin_px. Returns a density report dict."""

    for obj in objects:
        mesh = obj.data
        while len(mesh.uv_layers) > 1:
            mesh.uv_layers.remove(mesh.uv_layers[-1])
        if not mesh.uv_layers:
            mesh.uv_layers.new(name="UVMap")
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(angle), island_margin=0.0, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")

    # Islands = smart project's (it splits at > `angle`; LOW hard edges are
    # ~90 degrees so they already lie on island borders, see
    # sharp_edges_inside_islands for the check).
    _split_islands_at_hard_edges(objects)
    hard_inside = sharp_edges_inside_islands(objects)

    # Equal density, hero islands x hero_scale (done here, not with
    # average_islands_scale, so the hero factor is exact).
    for obj in objects:
        hero_part = bool(obj.get("hs_hero", False))
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        uv = bm.loops.layers.uv.active
        for isl in _uv_islands(bm, uv):
            area3 = sum(f.calc_area() for f in isl)
            area2 = 0.0
            nsum = Vector((0, 0, 0))
            for f in isl:
                pts = [lp[uv].uv for lp in f.loops]
                for i in range(1, len(pts) - 1):
                    area2 += abs((pts[i] - pts[0]).cross(pts[i + 1] - pts[0])) / 2
                nsum += f.normal * f.calc_area()
            if area2 <= 1e-12 or area3 <= 1e-12:
                continue
            n = nsum.normalized() if nsum.length > 0 else Vector((0, 0, 1))
            hero = hero_part or n.dot(Vector((-1, 0, 0))) > 0.5 or n.dot(Vector((0, 1, 0))) > 0.5
            s = math.sqrt(area3 / area2) * (hero_scale if hero else 1.0)
            loops = [lp for f in isl for lp in f.loops]
            c = sum((lp[uv].uv for lp in loops), Vector((0, 0))) / len(loops)
            for lp in loops:
                lp[uv].uv = c + (lp[uv].uv - c) * s
        bm.to_mesh(obj.data)
        bm.free()

    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(
        rotate=True,
        rotate_method=PACK_ROTATE_METHOD,
        scale=True,
        margin_method="FRACTION",  # exact margin in final pixels
        margin=margin_px / size,
        shape_method=PACK_SHAPE_METHOD,
    )
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.select_all(action="DESELECT")
    rep = density_report(objects, size)
    rep["hard_edges_inside_islands"] = hard_inside
    return rep


def density_report(objects, size=4096):
    """UV use (% of the sheet) and texel density (px/stud) per island."""
    import numpy as np

    dens, weights = [], []
    uv_area = 0.0
    for obj in objects:
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        uv = bm.loops.layers.uv.active
        for isl in _uv_islands(bm, uv):
            a3 = sum(f.calc_area() for f in isl)
            a2 = 0.0
            for f in isl:
                pts = [lp[uv].uv for lp in f.loops]
                for i in range(1, len(pts) - 1):
                    a2 += abs((pts[i] - pts[0]).cross(pts[i + 1] - pts[0])) / 2
            if a3 <= 1e-9:
                continue
            uv_area += a2
            dens.append(size * math.sqrt(a2 / a3))
            weights.append(a3)
        bm.free()
    dens = np.array(dens)
    w = np.array(weights)
    order = np.argsort(dens)
    cw = np.cumsum(w[order]) / w.sum()

    def q(p):
        return float(dens[order][min(np.searchsorted(cw, p), len(order) - 1)])

    base = q(0.25)  # most of the non-hero area
    normal = dens[dens < base * 1.12]
    variance = float((normal.max() - normal.min()) / normal.mean()) if len(normal) else 0.0
    return dict(
        uv_use=uv_area,
        px_per_stud_median=q(0.5),
        px_per_stud_p10=q(0.1),
        px_per_stud_p90=q(0.9),
        islands=len(dens),
        scale_variance_non_hero=variance,
        hero_share=float(w[dens >= base * 1.12].sum() / w.sum()),
        surface_area=float(w.sum()),
    )


def surface_area(objects):
    return sum(p.area for o in objects for p in o.data.polygons)
