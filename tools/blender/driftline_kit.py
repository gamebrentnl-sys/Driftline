"""
driftline_kit.py - shared helpers for Driftline's Blender build scripts.

Everything is modelled in Roblox "design" coordinates: X right, Y up, Z back
(the gun points down -Z), 1 unit = 1 stud. `finish_scene` rotates the result
into Blender's Z-up space so that the FBX exporter's default Y-up conversion
hands Roblox exactly the design coordinates again.

Object naming, read by the game code (src/client/Gunplay/ImportedViewmodel.luau):
    <Group>_<Look>        e.g. Gun_Body, Mag_Accent, LeftArm_Glove
    Marker_<Name>         tiny cubes the game uses to find the root, scale,
                          aim point, muzzle and so on; hidden in game.
"""

import math

import bmesh
import bpy
from mathutils import Matrix, Vector

DESIGN_TO_BLENDER = Matrix.Rotation(math.radians(90), 4, "X")


# --------------------------------------------------------------------------
# Scene
# --------------------------------------------------------------------------


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def _new_object(name, mesh):
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def _from_bmesh(name, bm):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    return _new_object(name, mesh)


# --------------------------------------------------------------------------
# Primitives (all in design coordinates)
# --------------------------------------------------------------------------


def prism(name, points, axis, lo, hi):
    """Extrude a 2D outline. axis "x": points are (z, y), extruded over x in
    [lo, hi] (a side profile). axis "z": points are (x, y), extruded over z.
    axis "y": points are (x, z), extruded over y."""
    bm = bmesh.new()
    verts = []
    for a, b in points:
        if axis == "x":
            co = (lo, b, a)
        elif axis == "z":
            co = (a, b, lo)
        else:
            co = (a, lo, b)
        verts.append(bm.verts.new(co))
    face = bm.faces.new(verts)
    offset = {"x": (hi - lo, 0, 0), "z": (0, 0, hi - lo), "y": (0, hi - lo, 0)}[axis]
    result = bmesh.ops.extrude_face_region(bm, geom=[face])
    moved = [e for e in result["geom"] if isinstance(e, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, vec=offset, verts=moved)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _from_bmesh(name, bm)


def box(name, center, size, rotation=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=size, verts=bm.verts)
    rot = (
        Matrix.Rotation(math.radians(rotation[1]), 4, "Y")
        @ Matrix.Rotation(math.radians(rotation[0]), 4, "X")
        @ Matrix.Rotation(math.radians(rotation[2]), 4, "Z")
    )
    bmesh.ops.transform(bm, matrix=Matrix.Translation(center) @ rot, verts=bm.verts)
    return _from_bmesh(name, bm)


def _align_z(direction):
    return Vector((0, 0, 1)).rotation_difference(direction.normalized()).to_matrix().to_4x4()


def cylinder(name, p0, p1, r0, r1=None, segments=16):
    """Cylinder or cone from p0 to p1."""
    p0, p1 = Vector(p0), Vector(p1)
    r1 = r0 if r1 is None else r1
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        segments=segments,
        radius1=r0,
        radius2=r1,
        depth=(p1 - p0).length,
    )
    matrix = Matrix.Translation((p0 + p1) / 2) @ _align_z(p1 - p0)
    bmesh.ops.transform(bm, matrix=matrix, verts=bm.verts)
    return _from_bmesh(name, bm)


def ring(name, center, axis, major, minor, segments=24, minor_segments=8):
    bm = bmesh.new()
    rows = []
    for i in range(segments):
        a = 2 * math.pi * i / segments
        row = []
        for j in range(minor_segments):
            b = 2 * math.pi * j / minor_segments
            r = major + minor * math.cos(b)
            row.append(bm.verts.new((r * math.cos(a), r * math.sin(a), minor * math.sin(b))))
        rows.append(row)
    for i in range(segments):
        for j in range(minor_segments):
            a, b = rows[i][j], rows[(i + 1) % segments][j]
            c, d = rows[(i + 1) % segments][(j + 1) % minor_segments], rows[i][(j + 1) % minor_segments]
            bm.faces.new((a, b, c, d))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    matrix = Matrix.Translation(center) @ _align_z(Vector(axis))
    bmesh.ops.transform(bm, matrix=matrix, verts=bm.verts)
    return _from_bmesh(name, bm)


def tube(name, points, radius, sides=8, taper=None):
    """A rounded tube along a polyline (fingers, cables). taper: end radius scale."""
    curve = bpy.data.curves.new(name, "CURVE")
    curve.dimensions = "3D"
    curve.bevel_depth = radius
    curve.bevel_resolution = max(1, sides // 4 - 1)
    curve.use_fill_caps = True
    spline = curve.splines.new("NURBS")
    spline.points.add(len(points) - 1)
    for point, co in zip(spline.points, points):
        point.co = (co[0], co[1], co[2], 1.0)
    spline.use_endpoint_u = True
    spline.order_u = min(4, len(points))
    spline.resolution_u = 6
    if taper is not None:
        n = len(points)
        for i, point in enumerate(spline.points):
            point.radius = 1.0 + (taper - 1.0) * i / max(1, n - 1)
    obj = bpy.data.objects.new(name, curve)
    bpy.context.scene.collection.objects.link(obj)
    depsgraph = bpy.context.evaluated_depsgraph_get()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(depsgraph))
    bpy.data.objects.remove(obj)
    result = _new_object(name, mesh)
    # Close the end caps properly so the mesh stays watertight.
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.to_mesh(mesh)
    bm.free()
    for poly in mesh.polygons:
        poly.use_smooth = True
    return result


# --------------------------------------------------------------------------
# Modifiers
# --------------------------------------------------------------------------


def cut(obj, *cutters):
    """Boolean-subtract cutters from obj (applied later by bake)."""
    for cutter in cutters:
        mod = obj.modifiers.new("Cut", "BOOLEAN")
        mod.operation = "DIFFERENCE"
        mod.solver = "EXACT"
        mod.object = cutter
        cutter.display_type = "WIRE"
        cutter.hide_render = True
        cutter["is_cutter"] = True
    return obj


def bevel(obj, width=0.012, segments=1, angle=35):
    mod = obj.modifiers.new("Bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    mod.angle_limit = math.radians(angle)
    mod.use_clamp_overlap = True
    mod.miter_outer = "MITER_ARC"
    return obj


def smooth(obj):
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj


# --------------------------------------------------------------------------
# Baking into final, grouped meshes
# --------------------------------------------------------------------------

_groups = {}


def add(group_name, obj):
    """Queue obj to be merged into the final object `group_name`."""
    _groups.setdefault(group_name, []).append(obj)
    return obj


def _sharp_split(mesh, angle=32):
    bm = bmesh.new()
    bm.from_mesh(mesh)
    sharp = [
        e
        for e in bm.edges
        if len(e.link_faces) == 2 and e.calc_face_angle(0) > math.radians(angle)
    ]
    bmesh.ops.split_edges(bm, edges=sharp)
    bm.to_mesh(mesh)
    bm.free()
    for poly in mesh.polygons:
        poly.use_smooth = True


def bake_groups(materials):
    """Apply modifiers, merge each group into one object, split hard edges,
    UV-unwrap, assign its material. Returns the final objects."""
    depsgraph = bpy.context.evaluated_depsgraph_get()
    finals = []
    for group_name, objs in _groups.items():
        bm = bmesh.new()
        for obj in objs:
            evaluated = obj.evaluated_get(depsgraph)
            mesh = bpy.data.meshes.new_from_object(evaluated)
            mesh.transform(obj.matrix_world)
            if not all(p.use_smooth for p in mesh.polygons):
                _sharp_split(mesh)
            bm.from_mesh(mesh)
            bpy.data.meshes.remove(mesh)
        bmesh.ops.triangulate(bm, faces=bm.faces, quad_method="BEAUTY", ngon_method="BEAUTY")
        mesh = bpy.data.meshes.new(group_name)
        bm.to_mesh(mesh)
        bm.free()
        final = bpy.data.objects.new(group_name, mesh)
        bpy.context.scene.collection.objects.link(final)
        look = group_name.split("_")[1] if "_" in group_name else group_name
        if look in materials:
            mesh.materials.append(materials[look])
        finals.append(final)
    # Remove the source objects and cutters.
    for objs in _groups.values():
        for obj in objs:
            for mod in obj.modifiers:
                if mod.type == "BOOLEAN" and mod.object and mod.object.name in bpy.data.objects:
                    bpy.data.objects.remove(mod.object)
            bpy.data.objects.remove(obj)
    for obj in list(bpy.data.objects):
        if obj.get("is_cutter"):
            bpy.data.objects.remove(obj)
    _groups.clear()
    return finals


def smart_uv(objects):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.01)
        bpy.ops.object.mode_set(mode="OBJECT")
        obj.select_set(False)


def marker(name, position):
    obj = box("Marker_" + name, Vector(position), (0.03, 0.03, 0.03))
    return obj


def material(name, color, metallic=0.0, roughness=0.5, emission=None):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*emission[0], 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission[1]
    return mat


def to_blender_space(objects):
    """Rotate design coordinates (Y up) into Blender's Z-up world."""
    for obj in objects:
        obj.data.transform(DESIGN_TO_BLENDER)
        obj.data.update()


def export_fbx(path, objects):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.ops.export_scene.fbx(
        filepath=path,
        use_selection=True,
        object_types={"MESH"},
        apply_unit_scale=True,
        apply_scale_options="FBX_SCALE_ALL",
        axis_forward="-Z",
        axis_up="Y",
        mesh_smooth_type="FACE",
        use_mesh_modifiers=True,
        add_leaf_bones=False,
        bake_anim=False,
        path_mode="STRIP",
    )


def triangle_report(objects):
    lines = []
    for obj in objects:
        tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
        lines.append(f"  {obj.name:<22} {tris:>6} tris")
    return "\n".join(lines)
