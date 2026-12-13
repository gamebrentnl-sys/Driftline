"""
envkit.py - modular environment kit pipeline for the AAA visual benchmark.

Mid-poly hard-surface workflow (the one most current AAA environment teams
use for sci-fi kits), scripted in bpy:

  1. A module is modelled from many beveled primitives in design
     coordinates (X right, Y up, Z back, 1 unit = 1 stud). Every primitive
     has a library material from materials.py (PaintWhite, Graphite, ...),
     or a sign image, or a flat look (Glow / Glass).
  2. bake_module() merges the textured parts into one mesh, box-projects a
     "Tile" UV per material at real-world scale, smart-unwraps a unique
     "Atlas" UV and bakes with Cycles:
       Color      library base colour (EMIT bake, so metals don't go black)
       Normal     library normal + a Bevel shader node, so every edge is
                  rounded in the normal map on top of the real chamfers
       Roughness, Metalness
       Masks      R edge (from the Bevel node), G 3D noise, B painted flag
       AO         with ground / back-wall occluders, so contact shadows
                  appear where the module meets the floor and the wall
  3. numpy composes the final maps: AO contact darkening, paint chipped to
     bare steel along edges, slightly polished edges, grime in cavities.
  4. Export: FBX with embedded textures (Studio's 3D Importer creates the
     SurfaceAppearance), split under the 20k triangle MeshPart limit, with
     Marker_Root/Front/Top so the game can place it whatever the importer's
     scale. A .blend copy (Blender Z-up space) feeds the review renders.

Naming in the FBX: <Group>_<Look>. Look Baked = textured (SurfaceAppearance),
Glow = Neon (Group names the colour: Cool, White, Warm, Red, Amber),
Glass = glass. The game side is src/server/Benchmark/KitLibrary.luau.
"""

import json
import math
import os
import sys

import bpy  # noqa: I001  (bpy before bmesh)
import bmesh
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "blender"))
import driftline_kit as kit  # noqa: E402

MATERIALS = os.path.join(ROOT, "build", "benchmark", "materials")
BUILD = os.path.join(ROOT, "build", "benchmark")
EXPORT = os.path.join(ROOT, "assets", "models", "benchmark")
MAX_TRIS = 19000

GLOW_COLORS = {  # linear RGB for review renders; the game sets its own
    "Cool": (0.25, 0.62, 1.0),
    "White": (1.0, 0.96, 0.9),
    "Warm": (1.0, 0.55, 0.18),
    "Red": (1.0, 0.08, 0.04),
    "Amber": (1.0, 0.42, 0.05),
    "Screen": (0.2, 0.75, 0.9),
}

_parts = []  # dicts: obj, mat, look, group, sign


def reset():
    kit.reset_scene()
    _parts.clear()


# --------------------------------------------------------------------------
# Registration
# --------------------------------------------------------------------------


def part(obj, mat, look="Baked", group=None, sign=None):
    _parts.append({"obj": obj, "mat": mat, "look": look, "group": group, "sign": sign, "density": 100})
    return obj


def low_density(obj, percent=30):
    """Give a registered part less texture space (barely seen surfaces)."""
    for p in _parts:
        if p["obj"] is obj:
            p["density"] = percent
    return obj


def glow(obj, color="Cool"):
    return part(obj, None, "Glow", color)


def glass(obj):
    return part(obj, None, "Glass", "Window")


# --------------------------------------------------------------------------
# Shapes (design coordinates). bevel = chamfer width in studs (0 = none).
# --------------------------------------------------------------------------

_n = [0]


def _name(prefix):
    _n[0] += 1
    return f"{prefix}{_n[0]}"


def _chamfer(obj, width, segments=1, angle=40):
    if width > 0:
        kit.bevel(obj, width=width, segments=segments, angle=angle)
        mod = obj.modifiers[-1]
        mod.harden_normals = False
    return obj


def box(lo, hi, mat, bevel=0.06, look="Baked", segments=1, rot=None, pivot=None):
    """Axis-aligned box from corner lo to corner hi (optionally rotated by
    rot=(rx, ry, rz) degrees about pivot, default the centre)."""
    lo, hi = Vector(lo), Vector(hi)
    c = (lo + hi) / 2
    size = Vector([abs(h - l) for l, h in zip(lo, hi)])
    obj = kit.box(_name("box"), c, size)
    if rot:
        p = Vector(pivot) if pivot else c
        m = Matrix.Translation(p) @ _rot(rot) @ Matrix.Translation(-p)
        obj.data.transform(m)
    _chamfer(obj, min(bevel, min(size) * 0.3), segments)
    if look == "Baked":
        return part(obj, mat)
    return part(obj, None, look, mat)


def _rot(rot):
    rx, ry, rz = (math.radians(a) for a in rot)
    return Matrix.Rotation(ry, 4, "Y") @ Matrix.Rotation(rx, 4, "X") @ Matrix.Rotation(rz, 4, "Z")


def cbox(center, size, mat, bevel=0.06, look="Baked", rot=None):
    c, s = Vector(center), Vector(size)
    return box(c - s / 2, c + s / 2, mat, bevel, look, rot=rot, pivot=c)


def cyl(p0, p1, r, mat, segments=24, bevel=0.04, look="Baked", r1=None):
    obj = kit.cylinder(_name("cyl"), p0, p1, r, r1, segments)
    _chamfer(obj, min(bevel, r * 0.3), 1, angle=50)
    if look == "Baked":
        return part(obj, mat)
    return part(obj, None, look, mat)


def ring(center, axis, major, minor, mat, segments=48, minor_segments=8, look="Baked"):
    obj = kit.ring(_name("ring"), center, axis, major, minor, segments, minor_segments)
    kit.smooth(obj)
    if look == "Baked":
        return part(obj, mat)
    return part(obj, None, look, mat)


def tube(points, radius, mat, sides=12, look="Baked"):
    obj = kit.tube(_name("tube"), points, radius, sides)
    if look == "Baked":
        return part(obj, mat)
    return part(obj, None, look, mat)


def lathe(profile, mat, center=(0, 0, 0), segments=48, bevel=0.0, look="Baked", axis="y", a0=0.0, a1=360.0):
    """Revolve (r, y) profile points around the Y axis (closed if a full turn)."""
    bm = bmesh.new()
    full = abs(a1 - a0) >= 359.9
    steps = segments if full else max(2, int(segments * abs(a1 - a0) / 360))
    rows = []
    for i in range(steps if full else steps + 1):
        a = math.radians(a0 + (a1 - a0) * i / steps)
        rows.append([bm.verts.new((r * math.cos(a), y, -r * math.sin(a))) for r, y in profile])
    count = len(rows) if full else len(rows) - 1
    for i in range(count):
        ra, rb = rows[i], rows[(i + 1) % len(rows)]
        for j in range(len(profile) - 1):
            try:
                bm.faces.new((ra[j], rb[j], rb[j + 1], ra[j + 1]))
            except ValueError:
                pass
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    if not full:
        for row in (rows[0], rows[-1]):
            try:
                bm.faces.new(row)
            except ValueError:
                pass
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    m = Matrix.Translation(center)
    if axis == "x":
        m = m @ Matrix.Rotation(math.radians(-90), 4, "Z")
    elif axis == "z":
        m = m @ Matrix.Rotation(math.radians(90), 4, "X")
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)
    mesh = bpy.data.meshes.new(_name("lathe"))
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(mesh.name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    for poly in mesh.polygons:
        poly.use_smooth = True
    obj["smooth_angle"] = 50
    _chamfer(obj, bevel)
    if look == "Baked":
        return part(obj, mat)
    return part(obj, None, look, mat)


def prism(points, axis, lo, hi, mat, bevel=0.05, look="Baked"):
    """Extruded outline, see driftline_kit.prism (axis x: points (z, y))."""
    obj = kit.prism(_name("prism"), points, axis, lo, hi)
    _chamfer(obj, bevel)
    if look == "Baked":
        return part(obj, mat)
    return part(obj, None, look, mat)


def sign_plate(center, size, normal, image, frame_mat="Graphite", thickness=0.06):
    """A printed plate: thin box; the face pointing along `normal` carries the
    image (normal: one of +x -x +y -y +z -z)."""
    c = Vector(center)
    obj = kit.box(_name("sign"), c, Vector(size))
    _chamfer(obj, min(0.015, min(size) * 0.3))
    part(obj, frame_mat, sign={"image": image, "normal": normal})
    return obj


def cut(obj, *cutters):
    """Boolean difference; cutters are plain kit boxes/cylinders (not registered)."""
    # Boolean before the chamfer, so cut edges are chamfered too.
    bevels = [m for m in obj.modifiers if m.type == "BEVEL"]
    kit.cut(obj, *cutters)
    for m in bevels:
        # move bevel to the end of the stack
        while obj.modifiers[-1] != m:
            bpy.context.view_layer.objects.active = obj
            with bpy.context.temp_override(object=obj):
                bpy.ops.object.modifier_move_down(modifier=m.name)
    return obj


def cutter_box(lo, hi):
    lo, hi = Vector(lo), Vector(hi)
    return kit.box(_name("cutter"), (lo + hi) / 2, Vector([abs(h - l) for l, h in zip(lo, hi)]))


def cutter_cyl(p0, p1, r, segments=24):
    return kit.cylinder(_name("cutterc"), p0, p1, r, None, segments)


# Repeated detail -----------------------------------------------------------


def bolts(points, normal, mat="Steel", r=0.09, h=0.05, segments=8):
    n = Vector(normal)
    for p in points:
        p = Vector(p)
        cyl(p, p + n * h, r, mat, segments=segments, bevel=0.015)


def bolt_row(a, b, count, normal, **kw):
    a, b = Vector(a), Vector(b)
    pts = [a.lerp(b, i / max(1, count - 1)) for i in range(count)]
    bolts(pts, normal, **kw)


# --------------------------------------------------------------------------
# Materials for the bake
# --------------------------------------------------------------------------


def _library():
    with open(os.path.join(MATERIALS, "materials.json")) as f:
        return {m["name"]: m for m in json.load(f)}


def _load(path, non_color):
    img = bpy.data.images.load(os.path.abspath(path), check_existing=True)
    if non_color:
        img.colorspace_settings.name = "Non-Color"
    return img


def _bake_material(key, lib, sign_image=None):
    """Node material: Tile-UV textures + bevel + mask outputs."""
    mat = bpy.data.materials.new("L_" + key)
    mat.use_nodes = True
    nt = mat.node_tree
    nodes, links = nt.nodes, nt.links
    bsdf = nodes["Principled BSDF"]
    uv = nodes.new("ShaderNodeUVMap")
    uv.uv_map = "Tile"
    name = key.split("|")[0]

    def tex(kind, non_color):
        node = nodes.new("ShaderNodeTexImage")
        node.image = _load(os.path.join(MATERIALS, name, f"{name}_{kind}.png"), non_color)
        links.new(uv.outputs["UV"], node.inputs["Vector"])
        return node

    color = tex("Color", False)
    rough = tex("Roughness", True)
    metal = tex("Metalness", True)
    normal_tex = tex("Normal", True)
    base_out = color.outputs["Color"]
    if sign_image:
        uv2 = nodes.new("ShaderNodeUVMap")
        uv2.uv_map = "Sign"
        stex = nodes.new("ShaderNodeTexImage")
        stex.image = _load(sign_image, False)
        stex.extension = "CLIP"
        links.new(uv2.outputs["UV"], stex.inputs["Vector"])
        mix = nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        links.new(stex.outputs["Alpha"], mix.inputs["Factor"])
        links.new(color.outputs["Color"], mix.inputs["A"])
        links.new(stex.outputs["Color"], mix.inputs["B"])
        base_out = mix.outputs["Result"]
        # printed ink is a little rougher and never metallic
        rmix = nodes.new("ShaderNodeMix")
        rmix.data_type = "FLOAT"
        links.new(stex.outputs["Alpha"], rmix.inputs["Factor"])
        links.new(rough.outputs["Color"], rmix.inputs["A"])
        rmix.inputs["B"].default_value = 0.55
        rough_out = rmix.outputs["Result"]
        mmix = nodes.new("ShaderNodeMix")
        mmix.data_type = "FLOAT"
        links.new(stex.outputs["Alpha"], mmix.inputs["Factor"])
        links.new(metal.outputs["Color"], mmix.inputs["A"])
        mmix.inputs["B"].default_value = 0.0
        metal_out = mmix.outputs["Result"]
    else:
        rough_out = rough.outputs["Color"]
        metal_out = metal.outputs["Color"]
    links.new(base_out, bsdf.inputs["Base Color"])
    links.new(rough_out, bsdf.inputs["Roughness"])
    links.new(metal_out, bsdf.inputs["Metallic"])

    nmap = nodes.new("ShaderNodeNormalMap")
    nmap.uv_map = "Tile"
    links.new(normal_tex.outputs["Color"], nmap.inputs["Color"])
    bev = nodes.new("ShaderNodeBevel")
    bev.samples = 16
    bev.inputs["Radius"].default_value = 0.035
    links.new(nmap.outputs["Normal"], bev.inputs["Normal"])
    links.new(bev.outputs["Normal"], bsdf.inputs["Normal"])

    # Masks: R edge, G noise, B painted
    bev2 = nodes.new("ShaderNodeBevel")
    bev2.samples = 16
    bev2.inputs["Radius"].default_value = 0.05
    geo = nodes.new("ShaderNodeNewGeometry")
    dot = nodes.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    links.new(bev2.outputs["Normal"], dot.inputs[0])
    links.new(geo.outputs["True Normal"], dot.inputs[1])
    absdot = nodes.new("ShaderNodeMath")
    absdot.operation = "ABSOLUTE"
    links.new(dot.outputs["Value"], absdot.inputs[0])
    edge = nodes.new("ShaderNodeMath")
    edge.operation = "MULTIPLY_ADD"  # (dot * -8) + 8 -> 0 flat, 1 at ~7 deg bend
    edge.use_clamp = True
    links.new(absdot.outputs["Value"], edge.inputs[0])
    edge.inputs[1].default_value = -6.0
    edge.inputs[2].default_value = 6.0
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 0.9
    noise.inputs["Detail"].default_value = 6.0
    noise.inputs["Roughness"].default_value = 0.6
    links.new(geo.outputs["Position"], noise.inputs["Vector"])
    comb = nodes.new("ShaderNodeCombineColor")
    links.new(edge.outputs["Value"], comb.inputs[0])
    links.new(noise.outputs["Fac"], comb.inputs[1])
    comb.inputs[2].default_value = 1.0 if lib.get(name, {}).get("painted") else 0.0
    mat["masks"] = comb.name
    mat["metal_out"] = (metal_out.node.name, metal_out.name)
    mat["base_out"] = (base_out.node.name, base_out.name)
    return mat


def flat_material(look, group):
    if look == "Glow":
        c = GLOW_COLORS.get(group, (0.4, 0.75, 1.0))
        return kit.material(f"Glow_{group}", c, 0, 0.3, (c, 12))
    if look == "Glass":
        mat = kit.material("Glass", (0.55, 0.7, 0.85), 0, 0.03)
        bsdf = mat.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Transmission Weight"].default_value = 0.85
        return mat
    return kit.material(look, (0.5, 0.5, 0.5), 0, 0.5)


# --------------------------------------------------------------------------
# Bake
# --------------------------------------------------------------------------


def _sharp_split(mesh, angle):
    bm = bmesh.new()
    bm.from_mesh(mesh)
    sharp = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > math.radians(angle)]
    bmesh.ops.split_edges(bm, edges=sharp)
    bm.to_mesh(mesh)
    bm.free()
    for poly in mesh.polygons:
        poly.use_smooth = True


def _keep_uv(mesh, keep):
    # Remove by name one at a time: Python references to UV layers go stale
    # after a removal (removing from a pre-built list deletes the wrong ones).
    for nm in [u.name for u in mesh.uv_layers if u.name not in keep]:
        mesh.uv_layers.remove(mesh.uv_layers[nm])


def _orient_outward(mesh):
    """Closed parts must have outward normals (Roblox culls back faces)."""
    bm = bmesh.new()
    bm.from_mesh(mesh)
    if bm.calc_volume(signed=True) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
        bm.to_mesh(mesh)
    bm.free()


def _hidden_faces(bm, occluders, eps=0.01):
    """Faces that can never be seen: centre inside an occluder, or lying on an
    occluder's surface and facing into it (wall backs, undersides on the floor)."""
    out = []
    for f in bm.faces:
        c = f.calc_center_median()
        n = f.normal
        for lo, hi in occluders:
            inside = all(lo[i] + eps < c[i] < hi[i] - eps for i in range(3))
            if inside:
                out.append(f)
                break
            within = all(lo[i] - eps <= c[i] <= hi[i] + eps for i in range(3))
            if not within:
                continue
            touching = False
            for i in range(3):
                if abs(c[i] - lo[i]) < eps and n[i] > 0.9:
                    touching = True
                if abs(c[i] - hi[i]) < eps and n[i] < -0.9:
                    touching = True
            if touching:
                out.append(f)
                break
    return out


def _box_uv(bm, layer, scale_by_index):
    for face in bm.faces:
        n = face.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        s = 1.0 / scale_by_index.get(face.material_index, 8)
        for loop in face.loops:
            co = loop.vert.co
            if ax == 0:
                u, v = co.z * (-1 if n.x > 0 else 1), co.y
            elif ax == 1:
                u, v = co.x, co.z
            else:
                u, v = co.x * (1 if n.z > 0 else -1), co.y
            loop[layer].uv = (u * s, v * s)


_AXES = {"+x": (0, 1), "-x": (0, -1), "+y": (1, 1), "-y": (1, -1), "+z": (2, 1), "-z": (2, -1)}


def _sign_uv(bm, layer, faces_info):
    """faces_info: {face index: (axis, sign, lo, hi)}; maps the face to 0..1
    over the part's bounds as seen from outside."""
    for face in bm.faces:
        info = faces_info.get(face.index)
        if not info:
            continue
        ax, sgn, lo, hi = info
        for loop in face.loops:
            co = loop.vert.co
            if ax == 2:  # facing +z: u = x ; facing -z: u = -x
                u = (co.x - lo.x) / (hi.x - lo.x)
                u = u if sgn > 0 else 1 - u
                v = (co.y - lo.y) / (hi.y - lo.y)
            elif ax == 0:  # facing +x: u = -z ; -x: u = z
                u = (co.z - lo.z) / (hi.z - lo.z)
                u = 1 - u if sgn > 0 else u
                v = (co.y - lo.y) / (hi.y - lo.y)
            else:  # facing +y: u = x, v = -z
                u = (co.x - lo.x) / (hi.x - lo.x)
                v = (co.z - lo.z) / (hi.z - lo.z)
                v = 1 - v if sgn > 0 else v
            loop[layer].uv = (u, v)


def _pixels(img):
    a = np.empty(img.size[0] * img.size[1] * 4, dtype=np.float32)
    img.pixels.foreach_get(a)
    return a.reshape(img.size[1], img.size[0], 4)


def _set_pixels(img, arr):
    img.pixels.foreach_set(np.ascontiguousarray(arr, dtype=np.float32).ravel())


def _smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def bake_module(
    name,
    res=1024,
    occluders=(),
    ao_strength=0.75,
    chip=1.0,
    ao_distance=2.5,
    render=None,
    notes="",
):
    """Bake and export the registered parts as module `name`.
    occluders: list of (lo, hi) boxes in design space that cast AO onto the
    module during the bake (the floor it stands on, the wall behind it) but
    are not exported."""
    t0 = __import__("time").time()
    lib = _library()
    depsgraph = bpy.context.evaluated_depsgraph_get()
    textured = [p for p in _parts if p["look"] == "Baked"]
    flats = [p for p in _parts if p["look"] != "Baked"]

    # ---- merge textured parts --------------------------------------------
    bm = bmesh.new()
    mats, index, scales = [], {}, {}
    sign_faces = {}
    chunk_layer = bm.faces.layers.int.new("chunk")
    dens_layer = bm.faces.layers.int.new("density")
    chunk, chunk_tris = 0, 0
    for p in textured:
        obj = p["obj"]
        key = p["mat"] + (f"|{os.path.basename(p['sign']['image'])}|{p['sign']['normal']}" if p["sign"] else "")
        if key not in index:
            index[key] = len(mats)
            scales[index[key]] = lib[p["mat"]]["studsPerTile"]
            mats.append(_bake_material(key, lib, p["sign"]["image"] if p["sign"] else None))
        mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(depsgraph))
        mesh.transform(obj.matrix_world)
        _orient_outward(mesh)
        angle = obj.get("smooth_angle", 35)
        _sharp_split(mesh, angle)
        tris = sum(len(f.vertices) - 2 for f in mesh.polygons)
        if chunk_tris + tris > MAX_TRIS and chunk_tris > 0:
            chunk, chunk_tris = chunk + 1, 0
        chunk_tris += tris
        first = len(bm.faces)
        for poly in mesh.polygons:
            poly.material_index = index[key]
        bm.from_mesh(mesh)
        bm.faces.ensure_lookup_table()
        if p["sign"]:
            ax, sgn = _AXES[p["sign"]["normal"]]
            lo = Vector([min(v.co[i] for v in mesh.vertices) for i in range(3)])
            hi = Vector([max(v.co[i] for v in mesh.vertices) for i in range(3)])
        for f in bm.faces[first:]:
            f[chunk_layer] = chunk
            f[dens_layer] = int(p.get("density", 100))
            if p["sign"]:
                n = f.normal
                if n[ax] * sgn > 0.95:
                    sign_faces[f.index] = (ax, sgn, lo, hi)
        bpy.data.meshes.remove(mesh)

    occ = [(Vector(lo), Vector(hi)) for lo, hi in occluders]
    hidden = _hidden_faces(bm, occ)
    if hidden:
        bmesh.ops.delete(bm, geom=hidden, context="FACES_ONLY")
    density_layer = bm.faces.layers.int.get("density")
    bmesh.ops.triangulate(bm, faces=bm.faces, quad_method="BEAUTY", ngon_method="BEAUTY")
    # triangulate keeps face order for untouched faces but splits n-gons; redo sign
    # faces by normal + material instead of index.
    bm.faces.ensure_lookup_table()
    tile = bm.loops.layers.uv.new("Tile")
    sign_layer = bm.loops.layers.uv.new("Sign")
    bm.loops.layers.uv.new("Atlas")
    _box_uv(bm, tile, scales)
    sign_index = {}
    for key, i in index.items():
        if "|" in key:
            sign_index[i] = key
    if sign_index:
        # recompute: faces of a sign material that face its print direction
        infos = {}
        bounds = {}
        for f in bm.faces:
            if f.material_index in sign_index:
                bounds.setdefault(f.material_index, []).extend(v.co.copy() for v in f.verts)
        signs_by_mat = {}
        for p in textured:
            if p["sign"]:
                key = p["mat"] + f"|{os.path.basename(p['sign']['image'])}|{p['sign']['normal']}"
                signs_by_mat[index[key]] = p["sign"]
        # each sign plate is its own island; group faces by connected sign plate
        for f in bm.faces:
            mi = f.material_index
            if mi not in sign_index:
                continue
            ax, sgn = _AXES[signs_by_mat[mi]["normal"]]
            if f.normal[ax] * sgn > 0.95:
                infos.setdefault(mi, []).append(f)
        faces_info = {}
        for mi, faces in infos.items():
            # split into plates by connectivity of the print faces
            remaining = set(faces)
            while remaining:
                seed = remaining.pop()
                group, stack = [seed], [seed]
                while stack:
                    cur = stack.pop()
                    for e in cur.edges:
                        for g in e.link_faces:
                            if g in remaining:
                                remaining.discard(g)
                                group.append(g)
                                stack.append(g)
                pts = [v.co for g in group for v in g.verts]
                lo = Vector([min(c[i] for c in pts) for i in range(3)])
                hi = Vector([max(c[i] for c in pts) for i in range(3)])
                for i in range(3):
                    if hi[i] - lo[i] < 1e-4:
                        hi[i] = lo[i] + 1e-4
                ax, sgn = _AXES[signs_by_mat[mi]["normal"]]
                for g in group:
                    faces_info[g.index] = (ax, sgn, lo, hi)
        _sign_uv(bm, sign_layer, faces_info)
        # everything else on the sign layer: far outside so CLIP shows the base
        for f in bm.faces:
            if f.index not in faces_info:
                for loop in f.loops:
                    loop[sign_layer].uv = (-5.0, -5.0)
    else:
        for f in bm.faces:
            for loop in f.loops:
                loop[sign_layer].uv = (-5.0, -5.0)

    mesh = bpy.data.meshes.new(name + "_Baked")
    bm.to_mesh(mesh)
    bm.free()
    for m in mats:
        mesh.materials.append(m)
    _keep_uv(mesh, ("Tile", "Atlas", "Sign"))
    body = bpy.data.objects.new(name + "_Baked", mesh)
    bpy.context.scene.collection.objects.link(body)

    # remove source objects
    for p in _parts:
        o = p["obj"]
        for mod in o.modifiers:
            if mod.type == "BOOLEAN" and mod.object and mod.object.name in bpy.data.objects:
                bpy.data.objects.remove(mod.object)
    for p in textured:
        bpy.data.objects.remove(p["obj"])
    for o in list(bpy.data.objects):
        if o.get("is_cutter"):
            bpy.data.objects.remove(o)

    # ---- atlas unwrap ---------------------------------------------------------
    mesh.uv_layers.active = mesh.uv_layers["Atlas"]
    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(50), island_margin=0.0, area_weight=0.0, scale_to_bounds=False)
    ebm = bmesh.from_edit_mesh(mesh)
    dl = ebm.faces.layers.int.get("density")
    al = ebm.loops.layers.uv["Atlas"]
    if dl is not None:
        for f in ebm.faces:
            d = f[dl]
            if d and d != 100:
                k = d / 100.0
                for loop in f.loops:
                    loop[al].uv = loop[al].uv * k
    bmesh.update_edit_mesh(mesh)
    bpy.ops.uv.pack_islands(margin=4.0 / res, rotate=True, shape_method="AABB")
    bpy.ops.object.mode_set(mode="OBJECT")

    # ---- occluders --------------------------------------------------------------
    occ_objs = []
    for lo, hi in occluders:
        lo, hi = Vector(lo), Vector(hi)
        o = kit.box(_name("occ"), (lo + hi) / 2, Vector([abs(h - l) for l, h in zip(lo, hi)]))
        o.data.materials.append(kit.material("Occ", (0.3, 0.3, 0.3), 0, 0.8))
        occ_objs.append(o)

    # ---- bakes -----------------------------------------------------------------
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.render.bake.margin = 8
    scene.render.bake.margin_type = "EXTEND"
    images = {}
    for kind, non_color in (("Color", False), ("Roughness", True), ("Metalness", True), ("Normal", True), ("Masks", True), ("AO", True)):
        img = bpy.data.images.new(f"{name}_{kind}", res, res, alpha=False, float_buffer=kind in ("Masks", "AO"))
        if non_color:
            img.colorspace_settings.name = "Non-Color"
        images[kind] = img

    def target(img):
        for m in mats:
            nodes = m.node_tree.nodes
            node = nodes.get("BakeTarget") or nodes.new("ShaderNodeTexImage")
            node.name = "BakeTarget"
            node.image = img
            nodes.active = node

    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    bpy.context.view_layer.objects.active = body

    def bake(kind, btype, **kw):
        target(images[kind])
        bpy.ops.object.bake(type=btype, uv_layer="Atlas", **kw)

    def emit(kind, socket_of):
        saved = []
        for m in mats:
            nodes, links = m.node_tree.nodes, m.node_tree.links
            bsdf = nodes["Principled BSDF"]
            saved.append(links.new(socket_of(m), bsdf.inputs["Emission Color"]))
            bsdf.inputs["Emission Strength"].default_value = 1.0
        bake(kind, "EMIT")
        for m, link in zip(mats, saved):
            m.node_tree.links.remove(link)
            m.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = 0.0

    def out(m, key):
        node, sock = m[key]
        return m.node_tree.nodes[node].outputs[sock]

    scene.cycles.samples = 1
    bake("Roughness", "ROUGHNESS")
    emit("Color", lambda m: out(m, "base_out"))
    emit("Metalness", lambda m: out(m, "metal_out"))
    scene.cycles.samples = 12
    emit("Masks", lambda m: m.node_tree.nodes[m["masks"]].outputs["Color"])
    bake("Normal", "NORMAL", normal_space="TANGENT")
    scene.world = scene.world or bpy.data.worlds.new("W")
    scene.world.light_settings.distance = ao_distance
    scene.cycles.samples = 48
    bake("AO", "AO")
    for o in occ_objs:
        bpy.data.objects.remove(o)

    # ---- compose --------------------------------------------------------------
    dbg = os.path.join(BUILD, "maps")
    os.makedirs(dbg, exist_ok=True)
    for kind in ("Color", "AO", "Masks"):
        img = images[kind]
        img.filepath_raw = os.path.join(dbg, f"{name}_{kind}_raw.png")
        img.file_format = "PNG"
        img.save()
    col = _pixels(images["Color"])
    rough = _pixels(images["Roughness"])[..., 0]
    metal = _pixels(images["Metalness"])[..., 0]
    masks = _pixels(images["Masks"])
    ao = _pixels(images["AO"])[..., 0]
    edge, noise, painted = masks[..., 0], masks[..., 1], masks[..., 2]
    # contact darkening
    occl = 1.0 - ao
    c = col[..., :3] * (1.0 - ao_strength * occl)[..., None]
    # chipped paint on exposed edges, broken up by 3D noise
    chips = painted * _smoothstep(0.62, 0.8, edge * (0.45 + 0.9 * noise)) * chip
    steel = np.array([0.42, 0.43, 0.45], dtype=np.float32)  # byte sRGB image -> stored as sRGB/255
    c = c * (1 - chips[..., None]) + steel * chips[..., None]
    # soft edge highlight (handled paint is slightly lighter/smoother)
    lift = edge * (1 - chips) * 0.1
    c = c + (1 - c) * lift[..., None] * 0.6
    # grime in cavities: darker, rougher
    grime = _smoothstep(0.15, 0.6, occl) * (0.5 + noise)
    c = c * (1 - 0.18 * grime[..., None])
    rough = np.clip(rough + 0.18 * grime - 0.12 * chips - 0.08 * lift, 0.05, 1)
    metal = np.clip(metal * (1 - chips) + chips * 0.95, 0, 1)
    col[..., :3] = np.clip(c, 0, 1)
    _set_pixels(images["Color"], col)
    r4 = np.stack([rough, rough, rough, np.ones_like(rough)], -1)
    _set_pixels(images["Roughness"], r4)
    _set_pixels(images["Metalness"], np.stack([metal, metal, metal, np.ones_like(metal)], -1))

    tex_dir = os.path.join(EXPORT, "textures")
    os.makedirs(tex_dir, exist_ok=True)
    for kind in ("Color", "Normal", "Roughness", "Metalness"):
        img = images[kind]
        img.filepath_raw = os.path.join(tex_dir, f"{name}_{kind}.png")
        img.file_format = "PNG"
        img.save()
    preview = os.path.join(BUILD, "maps")
    os.makedirs(preview, exist_ok=True)

    # ---- final material ---------------------------------------------------------
    final = bpy.data.materials.new(name + "_Baked")
    final.use_nodes = True
    nodes, links = final.node_tree.nodes, final.node_tree.links
    bsdf = nodes["Principled BSDF"]

    def use(kind, socket):
        node = nodes.new("ShaderNodeTexImage")
        node.image = images[kind]
        links.new(node.outputs["Color"], socket)

    use("Color", bsdf.inputs["Base Color"])
    use("Roughness", bsdf.inputs["Roughness"])
    use("Metalness", bsdf.inputs["Metallic"])
    nm = nodes.new("ShaderNodeNormalMap")
    use("Normal", nm.inputs["Color"])
    links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    mesh.materials.clear()
    mesh.materials.append(final)
    for poly in mesh.polygons:
        poly.material_index = 0
    _keep_uv(mesh, ("Atlas",))
    mesh.uv_layers.active = mesh.uv_layers["Atlas"]
    mesh.uv_layers["Atlas"].active_render = True

    # ---- split into chunks under the MeshPart limit -------------------------------
    bodies = _split_chunks(body, name)

    # ---- flat looks -----------------------------------------------------------------
    flat_objs = []
    groups = {}
    for p in flats:
        groups.setdefault((p["group"], p["look"]), []).append(p["obj"])
    for (group, look), objs in groups.items():
        bm = bmesh.new()
        for o in objs:
            me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
            me.transform(o.matrix_world)
            _sharp_split(me, o.get("smooth_angle", 35))
            bm.from_mesh(me)
            bpy.data.meshes.remove(me)
            bpy.data.objects.remove(o)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        me = bpy.data.meshes.new(f"{group}_{look}")
        bm.to_mesh(me)
        bm.free()
        _keep_uv(me, ())
        me.uv_layers.new(name="UVMap")
        me.materials.append(flat_material(look, group))
        o = bpy.data.objects.new(f"{group}_{look}", me)
        bpy.context.scene.collection.objects.link(o)
        flat_objs.append(o)
    _parts.clear()

    markers = [kit.marker("Root", (0, 0, 0)), kit.marker("Front", (0, 0, -1)), kit.marker("Top", (0, 1, 0))]
    meshes = bodies + flat_objs
    lo = Vector([min((o.matrix_world @ v.co)[i] for o in meshes for v in o.data.vertices) for i in range(3)])
    hi = Vector([max((o.matrix_world @ v.co)[i] for o in meshes for v in o.data.vertices) for i in range(3)])
    objects = meshes + markers
    kit.to_blender_space(objects)
    os.makedirs(EXPORT, exist_ok=True)
    fbx = os.path.join(EXPORT, f"{name}.fbx")
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
    bpy.ops.export_scene.fbx(
        filepath=fbx,
        use_selection=True,
        object_types={"MESH"},
        axis_forward="-Z",
        axis_up="Y",
        path_mode="COPY",
        embed_textures=True,
        mesh_smooth_type="FACE",
        add_leaf_bones=False,
        bake_anim=False,
    )
    for o in markers:
        bpy.data.objects.remove(o)
    tris = {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in meshes}
    info = {
        "name": name,
        "tris": tris,
        "totalTris": sum(tris.values()),
        "texture": res,
        "boundsMin": [round(v, 3) for v in lo],
        "boundsMax": [round(v, 3) for v in hi],
        "seconds": round(__import__("time").time() - t0, 1),
        "notes": notes,
    }
    mod_dir = os.path.join(BUILD, "modules")
    os.makedirs(mod_dir, exist_ok=True)
    with open(os.path.join(mod_dir, f"{name}.json"), "w") as f:
        json.dump(info, f, indent=2)
    # images must be file-backed for the .blend (they are, above, except AO/Masks)
    for kind in ("Masks", "AO"):
        bpy.data.images.remove(images[kind])
    for m in mats:
        bpy.data.materials.remove(m)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(mod_dir, f"{name}.blend"))
    print(f"[envkit] {name}: {info['totalTris']} tris {tris} tex {res} bounds {info['boundsMin']}..{info['boundsMax']} in {info['seconds']} s")
    if render:
        render_module(name, lo, hi, render)
    return info


def _split_chunks(body, name):
    mesh = body.data
    attr = mesh.attributes.get("chunk")
    values = set()
    if attr:
        arr = np.empty(len(mesh.polygons), dtype=np.int32)
        attr.data.foreach_get("value", arr)
        values = set(arr.tolist())
    if mesh.attributes.get("density"):
        mesh.attributes.remove(mesh.attributes["density"])
    if len(values) <= 1:
        if attr:
            mesh.attributes.remove(attr)
        body.name = "Body_Baked"
        mesh.name = "Body_Baked"
        return [body]
    out = []
    for i, v in enumerate(sorted(values)):
        bm = bmesh.new()
        bm.from_mesh(mesh)
        layer = bm.faces.layers.int.get("chunk")
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f[layer] != v], context="FACES")
        nm = f"Body{'' if i == 0 else i + 1}_Baked"
        me = bpy.data.meshes.new(nm)
        bm.to_mesh(me)
        bm.free()
        for a in ("chunk", "density"):
            if me.attributes.get(a):
                me.attributes.remove(me.attributes[a])
        me.materials.append(mesh.materials[0])
        o = bpy.data.objects.new(nm, me)
        bpy.context.scene.collection.objects.link(o)
        out.append(o)
    bpy.data.objects.remove(body)
    return out


# --------------------------------------------------------------------------
# Review render of one module (Cycles, neutral interior light)
# --------------------------------------------------------------------------


def render_module(name, lo, hi, path, samples=48):
    import preview as pv

    scene = bpy.context.scene
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 1280, 720
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    world = bpy.data.worlds.new("RW")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.05, 0.06, 0.08, 1)
    scene.world = world
    size = max(hi.x - lo.x, hi.y - lo.y, hi.z - lo.z)
    c = (lo + hi) / 2
    target = pv._design(c.x, c.y, c.z)
    e = size**2
    pv._light("Key", "AREA", pv._design(c.x - size, c.y + size, c.z - size * 1.2), target, 120 * e, (1.0, 0.97, 0.92), size)
    pv._light("Rim", "AREA", pv._design(c.x + size, c.y + size * 0.6, c.z + size * 0.5), target, 25 * e, (0.45, 0.65, 1.0), size)
    pv._light("Fill", "AREA", pv._design(c.x + size, c.y, c.z - size), target, 30 * e, (0.8, 0.85, 1.0), size * 2)
    floor = kit.box("Floor", (c.x, lo.y - 0.05, c.z), (size * 6, 0.1, size * 6))
    kit.to_blender_space([floor])
    floor.data.materials.append(kit.material("FloorMat", (0.04, 0.045, 0.05), 0.2, 0.6))
    loc = pv._design(c.x - size * 1.0, c.y + size * 0.3, c.z - size * 1.6)
    pv._camera(scene, loc, target, 35)
    scene.render.filepath = os.path.abspath(path)
    bpy.ops.render.render(write_still=True)
    print("[envkit] rendered", path)
