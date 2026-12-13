"""
bake_kestrel.py - lookdev, shared atlas and GPU bakes for kestrel_hero.py.

After kestrel_hero.build() + finish():
  groups = merge_groups(joined)        # one object per group (+ Glow objects)
  atlas(groups)                        # one shared "Atlas" UV over all baked groups
  bake_all(groups, out_dir)            # Color (albedo x AO), Normal, Roughness, Metalness
  export_kestrel(groups, out_dir)      # FBX with markers and embedded maps

Looks are procedural (no scans): base colour per spec 09 section 7, a roughness breakup per
surface type, edge wear from a convex-edge mask (Cycles AO node, inside mode) that exposes
bare metal or primer, and a fine noise bump. Edge rounding is real bevel geometry (a
Bevel-node normal fought the weighted custom normals and baked facet artefacts). Values in sRGB as in tools/blender/weapon_materials.py.
"""

import os

import bpy
import numpy as np

RES = 4096
SMALL_RES = 2048

# look: base sRGB, metal, rough lo..hi, breakup scale, bump, wear (amount, colour sRGB, metal, rough)
LOOKS = {
    # round 4 (in engine): v1 values read almost black in Roblox (weapon p50 4.7 in the
    # benchmark), so the dark materials sit at the top of spec 09's ranges and the anodised
    # metal is less metallic (a dark env turns metal black)
    "Gunmetal": ((96, 100, 106), 0.35, (0.3, 0.48), 260.0, 0.02, (0.55, (160, 162, 166), 1.0, 0.28)),
    "Polymer": ((46, 47, 50), 0.0, (0.58, 0.7), 900.0, 0.12, (0.25, (70, 71, 74), 0.0, 0.5)),
    "Steel": ((160, 162, 166), 1.0, (0.34, 0.48), 400.0, 0.02, (0.4, (196, 198, 202), 1.0, 0.25)),
    "Navy": ((44, 58, 88), 0.0, (0.48, 0.58), 500.0, 0.03, (0.3, (140, 142, 146), 1.0, 0.3)),
    "Gold": ((200, 154, 56), 0.0, (0.44, 0.54), 500.0, 0.03, (0.4, (140, 142, 146), 1.0, 0.3)),
    "Rubber": ((36, 36, 38), 0.0, (0.78, 0.88), 1400.0, 0.2, (0.0, (40, 40, 40), 0.0, 0.8)),
    "Stencil": ((200, 196, 186), 0.0, (0.55, 0.65), 600.0, 0.0, (0.5, (96, 100, 106), 0.35, 0.4)),
}
GROUP_MESH = {"Gun": "Gun_Body", "Guard": "Guard_Body", "Mag": "Mag_Body", "Bolt": "Bolt_Metal", "Charge": "Charge_Body", "Trigger": "Trigger_Body"}


def _lin(c):
    out = []
    for v in c:
        v = v / 255.0
        out.append(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4)
    return (*out, 1.0)


def lookdev(name):
    base, metal, (r0, r1), scale, bump, (wear, wcol, wmetal, wrough) = LOOKS[name]
    m = bpy.data.materials.new(f"KLook_{name}")
    m.use_nodes = True
    nt = m.node_tree
    N, L = nt.nodes, nt.links
    bsdf = N["Principled BSDF"]
    tc = N.new("ShaderNodeTexCoord")
    noise = N.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = scale
    noise.inputs["Detail"].default_value = 6.0
    L.new(tc.outputs["Object"], noise.inputs["Vector"])
    big = N.new("ShaderNodeTexNoise")
    big.inputs["Scale"].default_value = 18.0
    big.inputs["Detail"].default_value = 4.0
    L.new(tc.outputs["Object"], big.inputs["Vector"])
    # convex-edge mask: AO "inside" sees little at sharp outer edges
    ao = N.new("ShaderNodeAmbientOcclusion")
    ao.inside = True
    ao.only_local = True
    ao.samples = 16
    ao.inputs["Distance"].default_value = 0.006
    edge = N.new("ShaderNodeMapRange")
    edge.inputs["From Min"].default_value = 0.62
    edge.inputs["From Max"].default_value = 0.3
    L.new(ao.outputs["AO"], edge.inputs["Value"])
    # break the edge mask into chips with the big noise
    chips = N.new("ShaderNodeMath")
    chips.operation = "MULTIPLY"
    L.new(edge.outputs["Result"], chips.inputs[0])
    gate = N.new("ShaderNodeMapRange")
    gate.inputs["From Min"].default_value = 0.42
    gate.inputs["From Max"].default_value = 0.6
    L.new(big.outputs["Fac"], gate.inputs["Value"])
    L.new(gate.outputs["Result"], chips.inputs[1])
    amt = N.new("ShaderNodeMath")
    amt.operation = "MULTIPLY"
    amt.use_clamp = True
    amt.inputs[1].default_value = wear
    L.new(chips.outputs["Value"], amt.inputs[0])
    # base colour with a gentle low-frequency value breakup (+-6 %)
    vary = N.new("ShaderNodeMapRange")
    vary.inputs["To Min"].default_value = 0.9
    vary.inputs["To Max"].default_value = 1.1
    L.new(big.outputs["Fac"], vary.inputs["Value"])
    tint = N.new("ShaderNodeMix")
    tint.data_type = "RGBA"
    tint.blend_type = "MULTIPLY"
    tint.inputs["Factor"].default_value = 1.0
    tint.inputs["A"].default_value = _lin(base)
    L.new(vary.outputs["Result"], tint.inputs["B"])
    col = N.new("ShaderNodeMix")
    col.data_type = "RGBA"
    L.new(amt.outputs["Value"], col.inputs["Factor"])
    L.new(tint.outputs["Result"], col.inputs["A"])
    col.inputs["B"].default_value = _lin(wcol)
    L.new(col.outputs["Result"], bsdf.inputs["Base Color"])
    rr = N.new("ShaderNodeMapRange")
    rr.inputs["To Min"].default_value = r0
    rr.inputs["To Max"].default_value = r1
    L.new(noise.outputs["Fac"], rr.inputs["Value"])
    rough = N.new("ShaderNodeMix")
    rough.data_type = "FLOAT"
    L.new(amt.outputs["Value"], rough.inputs["Factor"])
    L.new(rr.outputs["Result"], rough.inputs["A"])
    rough.inputs["B"].default_value = wrough
    L.new(rough.outputs["Result"], bsdf.inputs["Roughness"])
    met = N.new("ShaderNodeMix")
    met.data_type = "FLOAT"
    L.new(amt.outputs["Value"], met.inputs["Factor"])
    met.inputs["A"].default_value = metal
    met.inputs["B"].default_value = wmetal
    L.new(met.outputs["Result"], bsdf.inputs["Metallic"])
    bmp = N.new("ShaderNodeBump")
    bmp.inputs["Strength"].default_value = bump
    bmp.inputs["Distance"].default_value = 0.002
    L.new(noise.outputs["Fac"], bmp.inputs["Height"])
    L.new(bmp.outputs["Normal"], bsdf.inputs["Normal"])
    m["sockets"] = 1
    return m, col, rough, met


def merge_groups(joined):
    """{(group, look): obj} -> {mesh name: obj}; each group's looks become material slots."""
    mats = {k: lookdev(k) for k in LOOKS}
    by_group = {}
    out = {}
    for (group, look), ob in joined.items():
        if look == "Glow":
            ob.name = ob.data.name = f"{group}_Glow"
            out[ob.name] = ob
            continue
        ob.data.materials.clear()
        ob.data.materials.append(mats[look][0])
        by_group.setdefault(group, []).append(ob)
    for group, objs in by_group.items():
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        bpy.ops.object.join()
        ob = bpy.context.view_layer.objects.active
        ob.name = ob.data.name = GROUP_MESH[group]
        out[ob.name] = ob
    return out, mats


def atlas(groups, margin=0.002):
    baked = [o for n, o in groups.items() if not n.endswith("_Glow")]
    for o in baked:
        me = o.data
        while me.uv_layers:
            me.uv_layers.remove(me.uv_layers[0])
        me.uv_layers.new(name="Atlas")
    bpy.ops.object.select_all(action="DESELECT")
    for o in baked:
        o.select_set(True)
    bpy.context.view_layer.objects.active = baked[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=0.87, island_margin=margin, area_weight=0.0, scale_to_bounds=False)
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(margin=margin, rotate=True, shape_method="CONCAVE")
    bpy.ops.object.mode_set(mode="OBJECT")
    return baked


def _image(name, size, non_color):
    img = bpy.data.images.get(name)
    if img:
        bpy.data.images.remove(img)
    img = bpy.data.images.new(name, size, size, alpha=False)
    if non_color:
        img.colorspace_settings.name = "Non-Color"
    return img


def _set_target(mats, img):
    for m, *_ in mats.values():
        nt = m.node_tree
        node = nt.nodes.get("BakeTarget") or nt.nodes.new("ShaderNodeTexImage")
        node.name = "BakeTarget"
        node.image = img
        for n in nt.nodes:
            n.select = False
        node.select = True
        nt.nodes.active = node


def _route_emit(mats, which):
    """Send a lookdev socket (index 1 colour, 2 rough, 3 metal) to the output as emission."""
    saved = []
    for m, col, rough, met in mats.values():
        nt = m.node_tree
        out = nt.nodes["Material Output"]
        prev = out.inputs["Surface"].links[0].from_socket
        em = nt.nodes.new("ShaderNodeEmission")
        src = {1: col.outputs["Result"], 2: rough.outputs["Result"], 3: met.outputs["Result"]}[which]
        nt.links.new(src, em.inputs["Color"])
        nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
        saved.append((nt, prev, em))
    return saved


def _restore(saved):
    for nt, prev, em in saved:
        nt.links.new(prev, nt.nodes["Material Output"].inputs["Surface"])
        nt.nodes.remove(em)


def bake_all(groups, mats, out_dir, samples=32, ao_power=1.25):
    os.makedirs(out_dir, exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "GPU" if os.name == "nt" else "CPU"
    sc.cycles.samples = samples
    sc.render.bake.margin = 16
    baked = [o for n, o in groups.items() if not n.endswith("_Glow")]
    bpy.ops.object.select_all(action="DESELECT")
    for o in baked:
        o.select_set(True)
    bpy.context.view_layer.objects.active = baked[0]
    imgs = {}
    for key, which, nc in (("Albedo", 1, False), ("Roughness", 2, True), ("Metalness", 3, True)):
        img = _image(f"Kestrel_{key}", RES, nc)
        _set_target(mats, img)
        saved = _route_emit(mats, which)
        bpy.ops.object.bake(type="EMIT", use_clear=True)
        _restore(saved)
        imgs[key] = img
    img = _image("Kestrel_Normal", RES, True)
    _set_target(mats, img)
    bpy.ops.object.bake(type="NORMAL", normal_space="TANGENT", use_clear=True)
    imgs["Normal"] = img
    img = _image("Kestrel_AO", RES, True)
    _set_target(mats, img)
    sc.cycles.samples = 128
    bpy.ops.object.bake(type="AO", use_clear=True)
    imgs["AO"] = img
    n = RES * RES * 4
    a = np.empty(n, dtype=np.float32)
    o = np.empty(n, dtype=np.float32)
    imgs["Albedo"].pixels.foreach_get(a)
    imgs["AO"].pixels.foreach_get(o)
    k = np.repeat(o[0::4] ** ao_power, 4)
    k[3::4] = 1.0
    color = _image("Kestrel_Color", RES, False)
    color.pixels.foreach_set(a * k)
    imgs["Color"] = color
    for key in ("Roughness", "Metalness"):
        imgs[key].scale(SMALL_RES, SMALL_RES)
    for key in ("Color", "Normal", "Roughness", "Metalness", "AO"):
        im = imgs[key]
        im.filepath_raw = os.path.join(out_dir, f"{im.name}.png")
        im.file_format = "PNG"
        im.save()
    return imgs


def export_material(imgs):
    m = bpy.data.materials.new("Kestrel_Export")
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

    nt.links.new(t(imgs["Color"]).outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(t(imgs["Roughness"]).outputs["Color"], bsdf.inputs["Roughness"])
    nt.links.new(t(imgs["Metalness"]).outputs["Color"], bsdf.inputs["Metallic"])
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nm.uv_map = "Atlas"
    nt.links.new(t(imgs["Normal"]).outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    return m


def export_kestrel(groups, imgs, markers, path):
    m = export_material(imgs)
    glow = bpy.data.materials.get("KGlow") or bpy.data.materials.new("KGlow")
    for name, o in groups.items():
        o.data.materials.clear()
        o.data.materials.append(glow if name.endswith("_Glow") else m)
    bpy.ops.object.select_all(action="DESELECT")
    for o in list(groups.values()) + markers:
        o.select_set(True)
    bpy.context.view_layer.objects.active = next(iter(groups.values()))
    bpy.ops.export_scene.fbx(
        filepath=path, use_selection=True, object_types={"MESH"}, axis_forward="-Z", axis_up="Y",
        path_mode="COPY", embed_textures=True, mesh_smooth_type="OFF", use_tspace=True,
        # studs = metres in Blender; FBX_SCALE_ALL writes them so Roblox imports 1:1
        # (round 4: without it the import came in 100x too large)
        apply_unit_scale=True, apply_scale_options="FBX_SCALE_ALL",
        add_leaf_bones=False, bake_anim=False, use_triangles=True,
    )
    return os.path.getsize(path)
