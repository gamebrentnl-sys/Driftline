"""
bake_hero.py - texture a hero asset (built by wall_hero.py) on the art PC.

Per material mesh (Paint_White, Paint_Dark, Metal, Rubber):
1. two UV maps: "Tile" (box projection at real-world scale, for the scanned
   surface) and "Atlas" (unique, packed; what Roblox reads);
2. a look-dev material from Poly Haven CC0 scans (blue_metal_plate is the
   paint surface: its luminance drives the off-white / graphite paint via a
   colour ramp, its normal and roughness are kept), plus a convex-edge wear
   term (Cycles pointiness) and cavity darkening from baked AO;
3. GPU Cycles bakes into the Atlas: Color (emit), Roughness (emit),
   Normal (tangent, Atlas tangents), AO (with the neighbouring tiles and
   the floor as occluders, so contact shadows are real);
4. Color = albedo x AO^k, saved as 2048 PNGs; an export material with the
   four maps is wired so the FBX embeds them (Studio -> SurfaceAppearance).

Glow stays untextured (Neon in game). Run in Blender after wall_hero.build()
and finish() and preview_scene.setup() (it uses the tile copies as AO
occluders).
"""

import os

import bpy
import numpy as np

OUT = r"C:\Users\Zeldr\Driftline\art_source\hero"
RES = 2048
STUDS = 1.0  # 1 Blender unit = 1 stud; Poly Haven sizes are metres (1 stud = 0.28 m)
M_PER_STUD = 0.28

# scan, tile size (m), base colour ramp (dark, light) linear, roughness offset
# scan, tile (m), colour ramp (dark, light) linear, roughness range
LOOKS = {
    "Paint_White": ("blue_metal_plate", 2.5, ((0.38, 0.385, 0.37), (0.50, 0.505, 0.49)), (0.40, 0.62)),
    "Paint_Dark": ("blue_metal_plate", 2.5, ((0.028, 0.034, 0.044), (0.05, 0.06, 0.075)), (0.36, 0.56)),
    "Paint_Accent": ("blue_metal_plate", 2.5, ((0.42, 0.10, 0.018), (0.62, 0.17, 0.03)), (0.40, 0.60)),
    "Rubber": ("rubber_tiles", 2.0, ((0.018, 0.018, 0.019), (0.03, 0.03, 0.032)), (0.84, 0.95)),
}


def _img(name, kind):
    for img in bpy.data.images:
        if img.name.startswith(f"{name}_{kind}"):
            return img
    raise RuntimeError(f"scan image {name}_{kind} not loaded (import it with Blender MCP first)")


def uv_maps(obj, tile_m):
    me = obj.data
    for uv in list(me.uv_layers):
        me.uv_layers.remove(uv)
    tile = me.uv_layers.new(name="Tile")
    atlas = me.uv_layers.new(name="Atlas")
    # Tile: box projection, 1 UV unit = one scan tile in real size
    scale = 1.0 / (tile_m / M_PER_STUD)
    for poly in me.polygons:
        n = poly.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        for li in poly.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            u, v = (co.y, co.z) if ax == 0 else (co.x, co.z) if ax == 1 else (co.x, co.y)
            tile.data[li].uv = (u * scale, v * scale)
    # Atlas: unique smart projection, packed
    me.uv_layers.active = atlas
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.004, area_weight=0.0, scale_to_bounds=False)
    bpy.ops.uv.pack_islands(margin=0.004, rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    atlas.active_render = True


def lookdev(mat_name, look):
    scan, tile_m, ramp, rough_range = look
    m = bpy.data.materials.new(f"Look_{mat_name}")
    m.use_nodes = True
    nt = m.node_tree
    nodes, links = nt.nodes, nt.links
    bsdf = nodes["Principled BSDF"]
    uv = nodes.new("ShaderNodeUVMap")
    uv.uv_map = "Tile"

    def tex(kind, non_color=True):
        t = nodes.new("ShaderNodeTexImage")
        t.image = _img(scan, kind)
        if non_color:
            t.image.colorspace_settings.name = "Non-Color"
        links.new(uv.outputs["UV"], t.inputs["Vector"])
        return t

    diff = tex("Diffuse", non_color=False)
    bw = nodes.new("ShaderNodeRGBToBW")
    links.new(diff.outputs["Color"], bw.inputs["Color"])
    # normalise the scan's luminance spread, then map it onto the paint ramp
    rng = nodes.new("ShaderNodeMapRange")
    rng.inputs["From Min"].default_value = 0.0
    rng.inputs["From Max"].default_value = 0.2
    links.new(bw.outputs["Val"], rng.inputs["Value"])
    cr = nodes.new("ShaderNodeValToRGB")
    cr.color_ramp.elements[0].color = (*ramp[0], 1)
    cr.color_ramp.elements[1].color = (*ramp[1], 1)
    links.new(rng.outputs["Result"], cr.inputs["Fac"])
    # convex edge wear (v4): an AO "inside" probe sees little at outer edges; a
    # low-frequency noise breaks the edge band into chips that show bare steel
    oc = nodes.new("ShaderNodeTexCoord")
    ao = nodes.new("ShaderNodeAmbientOcclusion")
    ao.inside = True
    ao.only_local = True
    ao.samples = 16
    ao.inputs["Distance"].default_value = 0.06
    edge = nodes.new("ShaderNodeMapRange")
    edge.inputs["From Min"].default_value = 0.7
    edge.inputs["From Max"].default_value = 0.35
    links.new(ao.outputs["AO"], edge.inputs["Value"])
    chipn = nodes.new("ShaderNodeTexNoise")
    chipn.inputs["Scale"].default_value = 3.0
    chipn.inputs["Detail"].default_value = 8.0
    links.new(oc.outputs["Object"], chipn.inputs["Vector"])
    gate = nodes.new("ShaderNodeMapRange")
    gate.inputs["From Min"].default_value = 0.44
    gate.inputs["From Max"].default_value = 0.58
    links.new(chipn.outputs["Fac"], gate.inputs["Value"])
    wear = nodes.new("ShaderNodeMath")
    wear.operation = "MULTIPLY"
    wear.use_clamp = True
    links.new(edge.outputs["Result"], wear.inputs[0])
    links.new(gate.outputs["Result"], wear.inputs[1])
    mix = nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    links.new(wear.outputs["Value"], mix.inputs["Factor"])
    links.new(cr.outputs["Color"], mix.inputs["A"])
    mix.inputs["B"].default_value = (0.42, 0.42, 0.43, 1)
    # grime: surfaces darken toward the floor (first 3 studs)
    sep = nodes.new("ShaderNodeSeparateXYZ")
    links.new(oc.outputs["Object"], sep.inputs["Vector"])
    gz = nodes.new("ShaderNodeMapRange")
    gz.inputs["From Min"].default_value = 0.0
    gz.inputs["From Max"].default_value = 3.0
    gz.inputs["To Min"].default_value = 0.7
    gz.inputs["To Max"].default_value = 1.0
    links.new(sep.outputs["Z"], gz.inputs["Value"])
    grime = nodes.new("ShaderNodeMix")
    grime.data_type = "RGBA"
    grime.blend_type = "MULTIPLY"
    grime.inputs["Factor"].default_value = 1.0
    links.new(mix.outputs["Result"], grime.inputs["A"])
    links.new(gz.outputs["Result"], grime.inputs["B"])
    links.new(grime.outputs["Result"], bsdf.inputs["Base Color"])
    rough = tex("Rough")
    # the scan is semi-gloss; remap it into the family's calibrated range
    radd = nodes.new("ShaderNodeMapRange")
    radd.inputs["To Min"].default_value = rough_range[0]
    radd.inputs["To Max"].default_value = rough_range[1]
    links.new(rough.outputs["Color"], radd.inputs["Value"])
    # chipped edges are bare, smoother steel
    rmix = nodes.new("ShaderNodeMix")
    rmix.data_type = "FLOAT"
    links.new(wear.outputs["Value"], rmix.inputs["Factor"])
    links.new(radd.outputs["Result"], rmix.inputs["A"])
    rmix.inputs["B"].default_value = 0.3
    links.new(rmix.outputs["Result"], bsdf.inputs["Roughness"])
    nrm = tex("nor_gl")
    nm = nodes.new("ShaderNodeNormalMap")
    nm.uv_map = "Tile"
    nm.inputs["Strength"].default_value = 0.45
    links.new(nrm.outputs["Color"], nm.inputs["Color"])
    links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    bsdf.inputs["Metallic"].default_value = 0.0
    return m, grime, rmix


def metal_lookdev():
    """Bare/brushed steel for small parts: procedural stretched noise (the
    parts are small; no suitable clean scan on Poly Haven)."""
    m = bpy.data.materials.new("Look_Metal")
    m.use_nodes = True
    nt = m.node_tree
    nodes, links = nt.nodes, nt.links
    bsdf = nodes["Principled BSDF"]
    tc = nodes.new("ShaderNodeTexCoord")
    mp = nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (40.0, 2.0, 2.0)
    links.new(tc.outputs["Object"], mp.inputs["Vector"])
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 6.0
    noise.inputs["Detail"].default_value = 8.0
    links.new(mp.outputs["Vector"], noise.inputs["Vector"])
    rr = nodes.new("ShaderNodeMapRange")
    rr.inputs["To Min"].default_value = 0.26
    rr.inputs["To Max"].default_value = 0.40
    links.new(noise.outputs["Fac"], rr.inputs["Value"])
    links.new(rr.outputs["Result"], bsdf.inputs["Roughness"])
    bsdf.inputs["Base Color"].default_value = (0.6, 0.6, 0.62, 1)
    # 0.8, not 1: in a dark room full metal mirrors the dark and merges with the dark paint
    bsdf.inputs["Metallic"].default_value = 0.8
    return m, None, rr


def _target(nt, name, non_color):
    img = bpy.data.images.new(name, RES, RES, alpha=False, float_buffer=False)
    if non_color:
        img.colorspace_settings.name = "Non-Color"
    node = nt.nodes.new("ShaderNodeTexImage")
    node.image = img
    for n in nt.nodes:
        n.select = False
    node.select = True
    nt.nodes.active = node
    return img, node


def _emit_bake(obj, nt, source_socket, img_name, non_color):
    """Bake any socket by routing it to an emission output temporarily."""
    out = nt.nodes["Material Output"]
    orig = out.inputs["Surface"].links[0].from_socket if out.inputs["Surface"].links else None
    em = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(source_socket, em.inputs["Color"])
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    img, _ = _target(nt, img_name, non_color)
    bpy.ops.object.bake(type="EMIT", margin=8, use_clear=True)
    if orig:
        nt.links.new(orig, out.inputs["Surface"])
    nt.nodes.remove(em)
    return img


def bake(joined, samples=256, ao_power=1.4):
    os.makedirs(OUT, exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "GPU"
    sc.cycles.samples = samples
    results = {}
    for mat_name, obj in joined.items():
        if mat_name == "Glow":
            continue
        if mat_name == "Metal":
            m, col_src, rough_src = metal_lookdev()
            tile_m = 1.0
        else:
            m, col_src, rough_src = lookdev(mat_name, LOOKS[mat_name])
            tile_m = LOOKS[mat_name][1]
        uv_maps(obj, tile_m)
        obj.data.materials.clear()
        obj.data.materials.append(m)
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        nt = m.node_tree
        bsdf = nt.nodes["Principled BSDF"]
        base = col_src.outputs["Result"] if col_src else bsdf.inputs["Base Color"]
        if col_src is None:
            rgb = nt.nodes.new("ShaderNodeRGB")
            rgb.outputs[0].default_value = bsdf.inputs["Base Color"].default_value
            base = rgb.outputs[0]
        color = _emit_bake(obj, nt, base, f"{obj.name}_Albedo", False)
        rough = _emit_bake(obj, nt, rough_src.outputs[0], f"{obj.name}_Roughness", True)
        normal, _ = _target(nt, f"{obj.name}_Normal", True)
        bpy.ops.object.bake(type="NORMAL", normal_space="TANGENT", margin=8, use_clear=True)
        ao, _ = _target(nt, f"{obj.name}_AO", True)
        sc.cycles.samples = 128
        bpy.ops.object.bake(type="AO", margin=8, use_clear=True)
        sc.cycles.samples = samples
        # compose: albedo x AO^k (contact shadows the engine cannot compute)
        a = np.empty(RES * RES * 4, dtype=np.float32)
        o = np.empty(RES * RES * 4, dtype=np.float32)
        color.pixels.foreach_get(a)
        ao.pixels.foreach_get(o)
        k = np.repeat(o[0::4] ** ao_power, 4)
        k[3::4] = 1.0
        final = bpy.data.images.new(f"{obj.name}_Color", RES, RES, alpha=False)
        final.pixels.foreach_set(a * k)
        metal = bpy.data.images.new(f"{obj.name}_Metalness", 64, 64, alpha=False)
        metal.colorspace_settings.name = "Non-Color"
        v = 0.8 if mat_name == "Metal" else 0.0
        metal.pixels = [v, v, v, 1.0] * (64 * 64)
        for img in (final, rough, normal, metal, ao):
            img.filepath_raw = os.path.join(OUT, f"{img.name}.png")
            img.file_format = "PNG"
            img.save()
        results[mat_name] = (obj, final, normal, rough, metal)
        print(f"[bake] {obj.name}: done")
    return results


def export_material(obj, final, normal, rough, metal):
    m = bpy.data.materials.new(f"Export_{obj.name}")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    uv = nt.nodes.new("ShaderNodeUVMap")
    uv.uv_map = "Atlas"

    def t(img):
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = img
        nt.links.new(uv.outputs["UV"], n.inputs["Vector"])
        return n

    nt.links.new(t(final).outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(t(rough).outputs["Color"], bsdf.inputs["Roughness"])
    nt.links.new(t(metal).outputs["Color"], bsdf.inputs["Metallic"])
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nm.uv_map = "Atlas"
    nt.links.new(t(normal).outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    obj.data.materials.clear()
    obj.data.materials.append(m)
    # Roblox reads the first UV channel: keep only the Atlas
    me = obj.data
    me.uv_layers.remove(me.uv_layers["Tile"])
