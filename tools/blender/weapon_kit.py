"""
weapon_kit.py - weapon-specific modelling helpers on top of driftline_kit.

Everything is in design coordinates (studs, X right, Y up, gun points -Z).

    engrave(...)      text cutter for manufacturer marks and serials
    fastener(...)     recessed hex screw: counterbore cutter + head with socket
    slots(...)        a row of rounded vent/lightening slot cutters
    texture_sets(...) group the baked meshes into PBR texture sets
    export_weapon(...) bake, UV, PBR-bake, export FBX + textures, report

Mesh naming stays <Group>_<Look> (see driftline_kit). Groups the viewmodel
animates: Gun, Mag, Bolt, Charge, Trigger, Pump, LeftArm, RightArm.
"""

import math
import os

import bpy
from mathutils import Matrix, Vector

import driftline_kit as kit
import driftline_pbr as pbr

# ---------------------------------------------------------------------------
# Shared look library (linear RGB). One family so every Driftline weapon looks
# like it came from the same manufacturing ecosystem.
# ---------------------------------------------------------------------------


def define_standard_looks(body, accent, wear=0.45):
    """body/accent: linear RGB paint colors for this weapon."""
    pbr.define_look("Body", body, metallic=0.15, roughness=0.42, wear=wear, bare=(0.42, 0.44, 0.47), bevel=0.012)
    pbr.define_look("Accent", accent, metallic=0.1, roughness=0.38, wear=wear * 1.2, bare=(0.45, 0.46, 0.48), bevel=0.01)
    pbr.define_look("Dark", (0.018, 0.02, 0.024), metallic=0.75, roughness=0.36, wear=wear * 0.6, bare=(0.5, 0.5, 0.52), grime=0.5)
    pbr.define_look("Polymer", (0.022, 0.024, 0.028), metallic=0.0, roughness=0.62, wear=0.0, grime=0.45, grain=0.6)
    pbr.define_look(
        "Metal", (0.32, 0.33, 0.35), metallic=1.0, roughness=0.3, wear=0.0, grime=0.6, pattern="brushed", pattern_scale=40
    )
    pbr.define_look(
        "Rubber", (0.016, 0.016, 0.018), metallic=0.0, roughness=0.85, grime=0.2, pattern="knurl", pattern_scale=160, pattern_strength=0.4
    )
    pbr.define_look("Brass", (0.6, 0.38, 0.1), metallic=1.0, roughness=0.3, grime=0.5)


def define_arm_looks():
    """Arms are baked light and neutral; the game tints them per hero through
    SurfaceAppearance.Color (multiplies the color map)."""
    pbr.define_look("Glove", (0.62, 0.62, 0.62), roughness=0.78, grime=0.4, pattern="weave", pattern_scale=420, pattern_strength=0.25)
    pbr.define_look("Sleeve", (0.62, 0.62, 0.62), roughness=0.85, grime=0.3, pattern="weave", pattern_scale=260, pattern_strength=0.3)
    pbr.define_look("Armor", (0.62, 0.62, 0.62), metallic=0.1, roughness=0.45, wear=0.35, bare=(0.75, 0.75, 0.75), bevel=0.012)


# ---------------------------------------------------------------------------
# Detail helpers
# ---------------------------------------------------------------------------

_FACE_FRAMES = {
    # text x, text y, text normal  -> design axes
    "-x": ((0, 0, 1), (0, 1, 0), (-1, 0, 0)),
    "+x": ((0, 0, -1), (0, 1, 0), (1, 0, 0)),
    "+y": ((1, 0, 0), (0, 0, -1), (0, 1, 0)),
}


def engrave(name, text, center, size, face="-x", depth=0.008, rotation=0.0):
    """A text-shaped cutter, centered on `center`, sunk `depth` into the face."""
    curve = bpy.data.curves.new(name, "FONT")
    curve.body = text
    curve.size = size
    curve.extrude = depth * 2
    curve.align_x = "CENTER"
    curve.align_y = "CENTER"
    curve.resolution_u = 2
    obj = bpy.data.objects.new(name, curve)
    bpy.context.scene.collection.objects.link(obj)
    depsgraph = bpy.context.evaluated_depsgraph_get()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(depsgraph))
    bpy.data.objects.remove(obj)
    bpy.data.curves.remove(curve)
    tx, ty, tn = (Vector(v) for v in _FACE_FRAMES[face])
    rot = Matrix(((tx.x, ty.x, tn.x, 0), (tx.y, ty.y, tn.y, 0), (tx.z, ty.z, tn.z, 0), (0, 0, 0, 1)))
    spin = Matrix.Rotation(math.radians(rotation), 4, "Z")
    mesh.transform(Matrix.Translation(Vector(center)) @ rot @ spin)
    result = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(result)
    return result


def fastener(cutters, group, center, normal, radius=0.018, depth=0.012):
    """Recessed hex-socket screw. Appends the counterbore cutter to `cutters`
    and queues the screw head into `group`."""
    c = Vector(center)
    n = Vector(normal).normalized()
    cutters.append(kit.cylinder("cbore", c - n * depth, c + n * 0.05, radius * 1.35, segments=12))
    head = kit.cylinder("head", c - n * (depth + 0.004), c - n * 0.003, radius, segments=12)
    kit.cut(head, kit.cylinder("hex", c - n * 0.008, c + n * 0.02, radius * 0.45, segments=6))
    kit.add(group, head)


def slots(prefix, start, step, count, size, rotation=(0, 0, 0)):
    """A row of slot cutters (rounded by the bevel of the part they cut)."""
    start, step = Vector(start), Vector(step)
    return [kit.box(prefix, start + step * i, size, rotation) for i in range(count)]


def hex_slots(prefix, start, step, count, axis, length, width):
    """Elongated hex lightening slots (an original take on accessory slots)."""
    out = []
    start, step = Vector(start), Vector(step)
    for i in range(count):
        c = start + step * i
        if axis == "x":
            pts = [(-length / 2, 0), (-length / 2 + width / 2, width / 2), (length / 2 - width / 2, width / 2), (length / 2, 0), (length / 2 - width / 2, -width / 2), (-length / 2 + width / 2, -width / 2)]
            pts = [(c.z + a, c.y + b) for a, b in pts]
            out.append(kit.prism(prefix, pts, "x", c.x - 0.05, c.x + 0.05))
    return out


# ---------------------------------------------------------------------------
# Export
# ---------------------------------------------------------------------------

GLOW_LOOKS = {"Glow", "Glass"}  # kept untextured: Neon / Glass in game
ARM_LOOKS = {"Glove", "Sleeve", "Armor"}


def export_weapon(name, materials_fallback, markers, out_dir, gun_texture=2048, arm_texture=1024, samples=24, bake=True):
    """Merge groups, atlas-UV, bake PBR sets, export FBX (+ textures).

    Texture sets: <Name>_Gun for every non-glow, non-arm mesh; <Name>_Arms for
    arms. Glow meshes keep a plain emissive material (Neon in game)."""
    finals = kit.bake_groups(materials_fallback)
    marker_objs = [kit.marker(k, v) for k, v in markers.items()]
    kit.to_blender_space(finals + marker_objs)

    def look_of(obj):
        return obj.name.split("_", 1)[1] if "_" in obj.name else "Body"

    gun = [o for o in finals if look_of(o) not in GLOW_LOOKS and look_of(o) not in ARM_LOOKS]
    arms = [o for o in finals if look_of(o) in ARM_LOOKS]
    glow = [o for o in finals if look_of(o) in GLOW_LOOKS]
    tex_dir = os.path.join(out_dir, "textures")
    os.makedirs(tex_dir, exist_ok=True)
    if gun:
        pbr.atlas_uv(gun)
    if arms:
        pbr.atlas_uv(arms)
    if glow:
        kit.smart_uv(glow)
    if bake:
        if gun:
            pbr.bake_set(name + "_Gun", gun, look_of, tex_dir, gun_texture, samples)
        if arms:
            pbr.bake_set(name + "_Arms", arms, look_of, tex_dir, arm_texture, samples)

    fbx = os.path.join(out_dir, name + ".fbx")
    objects = finals + marker_objs
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.ops.export_scene.fbx(
        filepath=fbx,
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
        # Textures are embedded so the FBX is self-contained for Studio's 3D
        # Importer; the loose PNGs in textures/ are for manual SurfaceAppearance
        # setup if an import ever drops them.
        path_mode="COPY",
        embed_textures=True,
    )
    return finals, marker_objs, fbx


def report(name, finals, path):
    lines = [f"# {name} build report", "", "| Mesh | Triangles | Material |", "|---|---:|---|"]
    total = 0
    for obj in sorted(finals, key=lambda o: o.name):
        tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
        total += tris
        mat = obj.data.materials[0].name if obj.data.materials else "-"
        lines.append(f"| {obj.name} | {tris} | {mat} |")
    lines.append(f"| **Total** | **{total}** | |")
    mins = Vector((1e9,) * 3)
    maxs = Vector((-1e9,) * 3)
    for obj in finals:
        if obj.name.split("_", 1)[-1] in ARM_LOOKS:
            continue
        for v in obj.data.vertices:
            # back to design coords: blender (x, y, z) = design (x, -z, y)
            d = Vector((v.co.x, v.co.z, -v.co.y))
            mins = Vector(map(min, mins, d))
            maxs = Vector(map(max, maxs, d))
    size = maxs - mins
    lines += ["", f"Weapon bounds (studs, without arms): {size.x:.2f} wide x {size.y:.2f} tall x {size.z:.2f} long"]
    with open(path, "w") as f:
        f.write("\n".join(lines) + "\n")
    print("\n".join(lines))
    return total


# ---------------------------------------------------------------------------
# Shared furniture: every Driftline weapon uses the same grip ergonomics so
# the right hand pose (viewmodel_arms.right_hand) fits all of them.
# ---------------------------------------------------------------------------


def pistol_grip(group_rubber="Gun_Rubber", group_back="Gun_Polymer", group_cap="Gun_Dark"):
    grip = kit.prism(
        "grip",
        [(0.0, -0.24), (0.21, -0.24), (0.32, -0.6), (0.3, -0.665), (0.14, -0.665), (0.1, -0.6), (0.085, -0.53), (0.095, -0.47), (0.07, -0.42), (0.06, -0.35)],
        "x",
        -0.085,
        0.085,
    )
    grooves = [kit.box("groove", Vector((s * 0.085, -0.33 - i * 0.075, 0.15 + i * 0.022)), (0.02, 0.012, 0.22), (-17, 0, 0)) for s in (-1, 1) for i in range(4)]
    kit.cut(grip, *grooves)
    kit.bevel(grip, 0.022, 3, 30)
    kit.add(group_rubber, grip)
    back = kit.prism("backstrap", [(0.2, -0.25), (0.235, -0.25), (0.345, -0.6), (0.325, -0.672), (0.3, -0.672), (0.32, -0.6)], "x", -0.07, 0.07)
    kit.bevel(back, 0.01, 2)
    kit.add(group_back, back)
    kit.add(group_cap, kit.bevel(kit.box("gripcap", Vector((0, -0.675, 0.22)), (0.16, 0.025, 0.2), (-17, 0, 0)), 0.008))


def trigger_group(top_y=-0.26):
    """Trigger guard (Gun_Dark) and trigger (Trigger_Accent, pivot at (0, top_y, -0.09))."""
    d = top_y + 0.26
    guard = kit.prism(
        "guard",
        [(0.0, -0.26 + d), (0.0, -0.42), (-0.22, -0.42), (-0.27, -0.3), (-0.21, -0.3), (-0.18, -0.385), (-0.03, -0.385), (-0.03, -0.26 + d)],
        "x",
        -0.032,
        0.032,
    )
    kit.bevel(guard, 0.008, 2)
    kit.add("Gun_Dark", guard)
    trigger = kit.prism(
        "trigger",
        [(-0.07, top_y), (-0.075, -0.3), (-0.09, -0.34), (-0.12, -0.37), (-0.115, -0.33), (-0.105, -0.29), (-0.105, top_y)],
        "x",
        -0.017,
        0.017,
    )
    kit.bevel(trigger, 0.005)
    kit.add("Trigger_Accent", trigger)


def counter_bezel(x_side, center_y, center_z, group="Gun_Dark"):
    """Recessed bezel for the live ammo screen (the game adds the screen at Marker_Counter)."""
    bezel = kit.box("bezel", Vector((x_side - 0.012, center_y, center_z)), (0.024, 0.115, 0.22))
    kit.cut(bezel, kit.box("screen", Vector((x_side - 0.026, center_y, center_z)), (0.02, 0.08, 0.17)))
    kit.bevel(bezel, 0.006, 2)
    kit.add(group, bezel)
    return (x_side - 0.018, center_y, center_z)
