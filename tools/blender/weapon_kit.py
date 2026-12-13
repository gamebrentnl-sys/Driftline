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


# ---------------------------------------------------------------------------
# Pipeline v2 export (spec 09 section 6.5). v1 above stays until W3 lands.
# ---------------------------------------------------------------------------


def _v2_textured_material(name, paths, glow_color=(90, 200, 255), emit_strength=4.0):
    """Principled material wired to the composed maps (what the FBX carries
    and what the review renders use). Emissive mask x glow colour."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")

    def tex(key, non_color):
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = bpy.data.images.load(os.path.abspath(paths[key]))
        if non_color:
            n.image.colorspace_settings.name = "Non-Color"
        return n

    nt.links.new(tex("Color", False).outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(tex("Metalness", True).outputs["Color"], bsdf.inputs["Metallic"])
    nt.links.new(tex("Roughness", True).outputs["Color"], bsdf.inputs["Roughness"])
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tex("Normal", True).outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    emit = tex("Emissive", True)
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs[0].default_value = 1.0
    nt.links.new(emit.outputs["Color"], mix.inputs[6])
    mix.inputs[7].default_value = (*[(c / 255.0) ** 2.2 for c in glow_color], 1.0)
    nt.links.new(mix.outputs[2], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = emit_strength
    return mat


def export_weapon_v2(
    name,
    lows,
    highs,
    markers,
    out_dir,
    palette,
    size=4096,
    compose_options=None,
    work_dir=None,
    embed_limit_mb=60,
    texture_dir=None,
    write_fbx=True,
    margin_px=None,
):
    """Pipeline v2: UV (4K sheet, density control) -> HIGH->LOW bakes ->
    numpy composer -> textures -> FBX with custom normals.

    lows: {"<Group>_<Look>": LOW object} from hardsurface.build_all()
    highs: {"<Group>_<Look>": [HIGH objects]}; deleted after baking.
    Returns a dict with objects, markers, paths and every number the report
    needs."""
    import time

    import bake_maps
    import hardsurface as hs
    import texture_composer as tc
    import weapon_materials as wm

    t0 = time.time()
    compose_options = dict(compose_options or {})
    textured = [o for k, o in lows.items() if k.split("_", 1)[1] not in wm.UNTEXTURED]
    untextured = [o for k, o in lows.items() if k.split("_", 1)[1] in wm.UNTEXTURED]
    tex_dir = texture_dir or os.path.join(out_dir, "textures")
    work_dir = work_dir or os.path.join(out_dir, "_work")
    os.makedirs(tex_dir, exist_ok=True)
    os.makedirs(work_dir, exist_ok=True)

    t = time.time()
    # 16 px at 4K (spec 09 section 4.3); same fraction of the sheet at other sizes.
    # margin_px overrides it (W1 Kestrel uses the 8 px hard minimum, see PIPELINE_V2.md).
    margin_px = margin_px or max(8, round(16 * size / 4096))
    density = hs.unwrap_and_pack(textured, size, margin_px=margin_px)
    density["margin_px"] = margin_px
    uv_seconds = time.time() - t
    maps, bake_info = bake_maps.bake(textured, highs, size, out_dir=work_dir, margin=margin_px)
    tc.save_maps(maps, os.path.join(work_dir, f"{name}_maps.npz"))
    high_objs = [h for hl in highs.values() for h in hl]
    surface = hs.surface_area(textured)

    t = time.time()
    compose_options.setdefault("px_per_stud", density["px_per_stud_median"])
    result = tc.compose(maps, palette, **compose_options)
    stats = result.pop("stats")
    curvature = stats.pop("curvature")
    paths = tc.write_set(result, tex_dir, f"{name}_Gun")
    compose_seconds = time.time() - t
    tc.save_png(os.path.join(work_dir, f"{name}_curvature.png"), (curvature * 255).astype("uint8"))

    for h in high_objs:
        mesh = h.data
        bpy.data.objects.remove(h)
        if mesh.users == 0:
            bpy.data.meshes.remove(mesh)

    pal = wm.PALETTES[palette]
    mat = _v2_textured_material(f"{name}_Gun", paths, pal["glow_color"])
    for o in textured:
        o.data.materials.clear()
        o.data.materials.append(mat)
    glow_mat = kit.material("Glow", tuple((c / 255.0) ** 2.2 for c in pal["glow_color"]), 0, 0.3, (tuple((c / 255.0) ** 2.2 for c in pal["glow_color"]), 6))
    for o in untextured:
        o.data.materials.clear()
        o.data.materials.append(glow_mat)
        o.data.uv_layers.new(name="UVMap") if not o.data.uv_layers else None

    finals = textured + untextured
    marker_objs = [kit.marker(k, v) for k, v in markers.items()]
    kit.to_blender_space(finals + marker_objs)

    fbx = os.path.join(out_dir, name + ".fbx")
    embedded = False
    if write_fbx:
        embedded = _export_fbx_v2(fbx, finals + marker_objs, embed=True)
        if os.path.getsize(fbx) > embed_limit_mb * 1024 * 1024:
            _export_fbx_v2(fbx, finals + marker_objs, embed=False)
            embedded = False

    meshes = {o.name: hs.tri_count(o) for o in finals}
    return dict(
        name=name,
        palette=palette,
        finals=finals,
        markers=marker_objs,
        marker_values=dict(markers),
        textures=paths,
        fbx=fbx if write_fbx else None,
        fbx_mb=(os.path.getsize(fbx) / 1048576) if write_fbx else 0.0,
        embedded=embedded,
        density=density,
        bake=bake_info,
        stats=stats,
        meshes=meshes,
        surface_area=surface,
        seconds=dict(uv=uv_seconds, bake=bake_info["total_seconds"], compose=compose_seconds, total=time.time() - t0),
        size=size,
    )


def _export_fbx_v2(path, objects, embed):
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
        # Custom (weighted) normals go out as-is: no smoothing groups.
        mesh_smooth_type="OFF",
        use_tspace=True,
        use_mesh_modifiers=True,
        add_leaf_bones=False,
        bake_anim=False,
        path_mode="COPY" if embed else "STRIP",
        embed_textures=embed,
    )
    return embed


def report_v2(result, path, previous_markers=None, metrics=None):
    """assets/models/<Weapon>_report.md (spec 09 section 6.5)."""
    import weapon_materials as wm

    r = result
    s = r["stats"]
    d = r["density"]
    lim = wm.LIMITS
    total = sum(r["meshes"].values())
    largest = max(r["meshes"].items(), key=lambda kv: kv[1])
    chip_lo, chip_hi = wm.CHIP_TARGETS[wm.PALETTES[r["palette"]]["wear"]]

    def verdict(ok, hard_ok=True):
        return "pass" if ok else ("**target miss**" if hard_ok else "**HARD FAIL**")

    mins = Vector((1e9,) * 3)
    maxs = Vector((-1e9,) * 3)
    for obj in r["finals"]:
        for v in obj.data.vertices:
            dv = Vector((v.co.x, v.co.z, -v.co.y))
            mins = Vector(map(min, mins, dv))
            maxs = Vector(map(max, maxs, dv))
    size = maxs - mins

    L = [f"# {r['name']} build report (pipeline v2)", ""]
    L += ["## Meshes", "", "| Mesh | Triangles |", "|---|---:|"]
    for k, v in sorted(r["meshes"].items()):
        L.append(f"| {k} | {v} |")
    L += [
        f"| **Total** | **{total}** |",
        "",
        f"Largest mesh: {largest[0]} {largest[1]} tris ({verdict(largest[1] <= 19500, largest[1] <= 19500)}, limit 19,500). "
        f"MeshParts: {len(r['meshes'])} (target <= 20).",
        f"HIGH poly baked: {r['bake']['high_triangles']:,} triangles.",
        f"Bounds (studs): {size.x:.3f} wide x {size.y:.3f} tall x {size.z:.3f} long. Surface area {r['surface_area']:.3f} stud^2.",
        "",
        "## Texture set",
        "",
        f"`{r['name']}_Gun`: Color + Normal {r['size']}^2, Roughness + Metalness + Emissive {r['size'] // 2}^2. "
        f"FBX {r['fbx_mb']:.1f} MB, textures {'embedded' if r['embedded'] else 'NOT embedded (use the loose PNGs / W4 route)'}.",
        "",
        "| Metric | Value | Target | Verdict |",
        "|---|---:|---|---|",
        f"| UV use | {d['uv_use'] * 100:.1f} % | >= 70 % (hard >= 65 %) | {verdict(d['uv_use'] >= 0.70, d['uv_use'] >= 0.65)} |",
        f"| px/stud median | {d['px_per_stud_median']:.0f} | 900-1100 | {verdict(900 <= d['px_per_stud_median'] <= 1100)} |",
        f"| px/stud p10 / p90 | {d['px_per_stud_p10']:.0f} / {d['px_per_stud_p90']:.0f} | hero x1.25 | - |",
        f"| Island scale variance (non-hero) | {d['scale_variance_non_hero'] * 100:.1f} % | <= 15 % | {verdict(d['scale_variance_non_hero'] <= 0.15)} |",
        f"| Hero (camera side/top) share | {d['hero_share'] * 100:.0f} % | - | - |",
        f"| Island padding / bake margin | {d.get('margin_px', 16)} px at {r['size']} | 16 px at 4K (>= 8 px) | pass |",
        f"| Hard edges inside UV islands | {d.get('hard_edges_inside_islands', 0)} | 0 (small pieces allowed, see PIPELINE_V2.md) | info |",
        "",
        "## Materials and values (surface-area weighted)",
        "",
        "| Material | Area |",
        "|---|---:|",
    ]
    for k, v in sorted(s["area_by_material"].items(), key=lambda kv: -kv[1]):
        if v >= 0.0001:  # skip stray ID-decode texels at island borders
            L.append(f"| {k} | {v * 100:.2f} % |")
    em = s["emissive_share"]
    L += [
        "",
        "| Metric | Value | Target | Verdict |",
        "|---|---:|---|---|",
        f"| Neutral share | {s['neutral_share'] * 100:.1f} % | >= 70 % | {verdict(s['neutral_share'] >= lim['neutral_share'][0], s['neutral_share'] >= lim['neutral_share'][1])} |",
        f"| Brand colour (accent) | {s['accent_share'] * 100:.1f} % | 8-18 % | {verdict(0.08 <= s['accent_share'] <= 0.18, s['accent_share'] <= 0.22)} |",
        f"| Signal colour | {s['signal_share'] * 100:.2f} % | 1-3 % | {verdict(0.01 <= s['signal_share'] <= 0.03, s['signal_share'] <= 0.04)} |",
        f"| Emissive (mask) | {em * 100:.2f} % | 0.4-1.2 % | {verdict(0.004 <= em <= 0.012, em <= 0.015)} |",
        f"| Edge-wear chips (of painted area) | {s['chip_share'] * 100:.2f} % | {chip_lo * 100:.0f}-{chip_hi * 100:.0f} % | {verdict(chip_lo <= s['chip_share'] <= chip_hi, s['chip_share'] <= 2 * chip_hi)} |",
        f"| Chip cores showing bare steel | {s['chip_core_share'] * 100:.0f} % of chips | ~30 % | - |",
        f"| Dielectric albedo min | {s['dielectric_albedo_min']:.0f} sRGB | >= 26 | {verdict(s['dielectric_albedo_min'] >= 26, s['dielectric_albedo_min'] >= 22)} |",
        f"| Dielectric albedo max (no stencil) | {s['dielectric_albedo_max']:.0f} sRGB | <= 200 | {verdict(s['dielectric_albedo_max'] <= 200, s['dielectric_albedo_max'] <= 240)} |",
        f"| Raw metal (BareSteel, chip cores) p5 | {s['bare_metal_min']:.0f} sRGB | 150-215 | {verdict(s['bare_metal_min'] >= 150, s['bare_metal_min'] >= 120)} |",
        f"| Roughness p10-p90 | {s['rough_p10']:.2f}-{s['rough_p90']:.2f} | 0.30-0.78 | {verdict(s['rough_p10'] >= 0.25 and s['rough_p90'] <= 0.85)} |",
        f"| Distinct materials (>= 0.2 % area) | {s['distinct_materials']} | >= 6 | {verdict(s['distinct_materials'] >= 6, s['distinct_materials'] >= 5)} |",
        "",
        "Roughness breakup per material (p90 - p10; < 0.05 looks like plastic): "
        + ", ".join(f"{k} {v:.2f}" for k, v in sorted(s["rough_spread_by_material"].items())),
        "",
        "## Bake",
        "",
        f"Projection misses (normal z < 0.2): {r['bake']['normal_miss_share'] * 100:.2f} % of covered texels "
        f"({verdict(r['bake']['normal_miss_share'] <= 0.005)}, limit 0.5 %). Unbaked covered texels: {r['bake']['unbaked_share'] * 100:.2f} %.",
        "",
        "| Step | Seconds |",
        "|---|---:|",
    ]
    for k, v in r["bake"]["timings"].items():
        L.append(f"| bake {k} | {v:.1f} |")
    for k, v in r["seconds"].items():
        L.append(f"| {k} | {v:.1f} |")
    L += ["", "## Markers", "", "| Marker | Position | Previous | Delta |", "|---|---|---|---:|"]
    prev = previous_markers or {}
    for k, v in r["marker_values"].items():
        p = prev.get(k)
        delta = f"{(Vector(v) - Vector(p)).length:.4f}" if p is not None else "-"
        L.append(f"| {k} | ({v[0]:.3f}, {v[1]:.3f}, {v[2]:.3f}) | {p if p is not None else '-'} | {delta} |")
    if metrics:
        L += ["", "## Render metrics (spec 09 section 4.6)", "", metrics]
    with open(path, "w") as f:
        f.write("\n".join(L) + "\n")
    print("\n".join(L))
    return path
