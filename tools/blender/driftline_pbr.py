"""
driftline_pbr.py - procedural hard-surface materials and PBR texture baking
for Driftline's Blender build scripts.

How it works
------------
1. Every look (painted metal, bare metal, polymer, rubber, fabric ...) is a
   procedural Cycles node graph: base paint, edge wear that reveals bare metal
   (Bevel-node edge mask broken up by noise), cavity grime (AO node), fine paint
   grain and roughness breakup, plus pattern bumps such as grip knurling.
2. All meshes of one texture set share one non-overlapping UV atlas.
3. The graphs are baked (Cycles, CPU) into four maps that Roblox's
   SurfaceAppearance understands:
       <Set>_Color.png      base color, sRGB
       <Set>_Normal.png     tangent-space normal (OpenGL / +Y, like Roblox)
       <Set>_Roughness.png  linear
       <Set>_Metalness.png  linear
4. The meshes get one simple textured material per set that points at those
   PNGs. The FBX exporter copies them next to the FBX, and Studio's 3D Importer
   uploads them and creates a SurfaceAppearance on each MeshPart.

Glow (Neon) parts are kept out of texture sets on purpose: they stay plain so
the game can drive their color (energy indicators) and Neon bloom.
"""

import math
import os

import bpy

# ---------------------------------------------------------------------------
# Look presets. color is linear RGB. wear: how much paint is chipped off edges.
# ---------------------------------------------------------------------------

LOOKS = {}


def define_look(
    name,
    color,
    metallic=0.0,
    roughness=0.5,
    wear=0.0,
    bare=(0.55, 0.56, 0.58),
    grime=0.35,
    grain=0.35,
    pattern=None,
    pattern_scale=60.0,
    pattern_strength=0.35,
    bevel=0.01,
):
    LOOKS[name] = dict(
        color=color,
        metallic=metallic,
        roughness=roughness,
        wear=wear,
        bare=bare,
        grime=grime,
        grain=grain,
        pattern=pattern,
        pattern_scale=pattern_scale,
        pattern_strength=pattern_strength,
        bevel=bevel,
    )


# ---------------------------------------------------------------------------
# Node helpers
# ---------------------------------------------------------------------------


class _G:
    def __init__(self, mat):
        self.nt = mat.node_tree
        self.nodes = self.nt.nodes
        self.links = self.nt.links
        self.x = -1600

    def node(self, kind, **inputs):
        n = self.nodes.new(kind)
        n.location = (self.x, 0)
        self.x += 180
        for key, value in inputs.items():
            if hasattr(n, key) and not key[0].isupper():
                setattr(n, key, value)
            else:
                self.set(n, key, value)
        return n

    def set(self, n, key, value):
        sock = n.inputs[key]
        if isinstance(value, bpy.types.NodeSocket):
            self.links.new(value, sock)
        else:
            sock.default_value = value

    def math(self, op, a, b=0.0, clamp=False):
        n = self.node("ShaderNodeMath", operation=op)
        n.use_clamp = clamp
        for i, v in enumerate((a, b)):
            if isinstance(v, bpy.types.NodeSocket):
                self.links.new(v, n.inputs[i])
            else:
                n.inputs[i].default_value = v
        return n.outputs[0]

    def mix_color(self, fac, a, b):
        n = self.node("ShaderNodeMix", data_type="RGBA")
        self.set(n, 0, fac)  # Factor
        for idx, v in ((6, a), (7, b)):
            if isinstance(v, bpy.types.NodeSocket):
                self.links.new(v, n.inputs[idx])
            else:
                n.inputs[idx].default_value = (*v, 1.0) if len(v) == 3 else v
        return n.outputs[2]

    def mix_float(self, fac, a, b):
        n = self.node("ShaderNodeMix", data_type="FLOAT")
        self.set(n, 0, fac)
        for idx, v in ((2, a), (3, b)):
            if isinstance(v, bpy.types.NodeSocket):
                self.links.new(v, n.inputs[idx])
            else:
                n.inputs[idx].default_value = v
        return n.outputs[0]

    def noise(self, scale, detail=6.0, roughness=0.6, coord=None):
        n = self.node("ShaderNodeTexNoise", Scale=scale, Detail=detail, Roughness=roughness)
        if coord is not None:
            self.links.new(coord, n.inputs["Vector"])
        return n.outputs["Fac"]


def procedural_material(look_name):
    """Build the procedural (bake source) material for a look."""
    look = LOOKS[look_name]
    mat = bpy.data.materials.new("SRC_" + look_name)
    mat.use_nodes = True
    g = _G(mat)
    for n in list(g.nodes):
        g.nodes.remove(n)

    coord = g.node("ShaderNodeTexCoord").outputs["Object"]
    geo = g.node("ShaderNodeNewGeometry")

    # Edge mask: a Bevel-node normal differs from the true normal near edges.
    bev = g.node("ShaderNodeBevel", samples=8, Radius=look["bevel"])
    dot = g.node("ShaderNodeVectorMath", operation="DOT_PRODUCT")
    g.links.new(bev.outputs["Normal"], dot.inputs[0])
    g.links.new(geo.outputs["Normal"], dot.inputs[1])
    edge = g.math("SUBTRACT", 1.0, dot.outputs["Value"])
    edge = g.math("MULTIPLY", edge, 14.0, clamp=True)

    # Wear: edges + broad noise, thresholded into chips.
    chips = g.noise(28.0, 8.0, 0.7, coord)
    broad = g.noise(3.0, 3.0, 0.5, coord)
    wear_amount = g.math("MULTIPLY", g.math("ADD", g.math("MULTIPLY", edge, 1.3), g.math("MULTIPLY", broad, 0.25)), chips)
    wear = g.math("GREATER_THAN", wear_amount, 0.62 - 0.32 * look["wear"]) if look["wear"] > 0 else None
    if wear is not None:
        # Soften the chip edge a little.
        wear = g.math("MULTIPLY", wear, g.math("MINIMUM", g.math("MULTIPLY", edge, 4.0), 1.0))

    # Cavity grime from short-range AO.
    ao = g.node("ShaderNodeAmbientOcclusion", samples=12, only_local=True, Distance=0.06)
    grime = g.math("MULTIPLY", g.math("SUBTRACT", 1.0, ao.outputs["AO"]), look["grime"], clamp=True)

    # Paint grain.
    grain = g.noise(220.0, 4.0, 0.5, coord)
    grain_c = g.math("ADD", 0.93, g.math("MULTIPLY", grain, 0.14 * look["grain"] / 0.35))

    base = look["color"]
    tinted = g.node("ShaderNodeMix", data_type="RGBA", blend_type="MULTIPLY")
    g.set(tinted, 0, 1.0)
    tinted.inputs[6].default_value = (*base, 1.0)
    g.links.new(grain_c, tinted.inputs[7])
    color = tinted.outputs[2]
    if wear is not None:
        color = g.mix_color(wear, color, look["bare"])
    grime_col = g.mix_color(grime, color, (0.015, 0.014, 0.013))
    color = grime_col

    # Roughness: base + breakup, worn spots polished, grime rougher.
    rough_noise = g.noise(9.0, 6.0, 0.6, coord)
    rough = g.math("ADD", look["roughness"] - 0.06, g.math("MULTIPLY", rough_noise, 0.12))
    if wear is not None:
        rough = g.mix_float(wear, rough, 0.32)
    rough = g.math("ADD", rough, g.math("MULTIPLY", grime, 0.25), clamp=True)

    metal = look["metallic"]
    metal_sock = g.math("ADD", metal, 0.0)
    if wear is not None:
        metal_sock = g.mix_float(wear, metal_sock, 1.0)

    # Height: grain + optional pattern (knurl, ribs, weave).
    height = g.math("MULTIPLY", grain, 0.15)
    if look["pattern"] == "knurl":
        vor = g.node("ShaderNodeTexVoronoi", feature="F1", Scale=look["pattern_scale"])
        g.links.new(coord, vor.inputs["Vector"])
        height = g.math("ADD", height, g.math("MULTIPLY", vor.outputs["Distance"], look["pattern_strength"] * 3))
    elif look["pattern"] == "weave":
        w1 = g.node("ShaderNodeTexWave", wave_type="BANDS", bands_direction="X", Scale=look["pattern_scale"])
        w2 = g.node("ShaderNodeTexWave", wave_type="BANDS", bands_direction="Y", Scale=look["pattern_scale"])
        g.links.new(coord, w1.inputs["Vector"])
        g.links.new(coord, w2.inputs["Vector"])
        wv = g.math("MULTIPLY", w1.outputs["Fac"], w2.outputs["Fac"])
        height = g.math("ADD", height, g.math("MULTIPLY", wv, look["pattern_strength"] * 2))
    elif look["pattern"] == "brushed":
        brush = g.node("ShaderNodeTexNoise", Scale=look["pattern_scale"], Detail=2.0)
        mapping = g.node("ShaderNodeMapping")
        mapping.inputs["Scale"].default_value = (1.0, 1.0, 40.0)
        g.links.new(coord, mapping.inputs["Vector"])
        g.links.new(mapping.outputs["Vector"], brush.inputs["Vector"])
        height = g.math("ADD", height, g.math("MULTIPLY", brush.outputs["Fac"], look["pattern_strength"]))
    bump = g.node("ShaderNodeBump", Strength=0.35, Distance=0.002)
    g.links.new(height, bump.inputs["Height"])
    g.links.new(bev.outputs["Normal"], bump.inputs["Normal"])

    bsdf = g.node("ShaderNodeBsdfPrincipled")
    g.links.new(color, bsdf.inputs["Base Color"])
    g.links.new(rough, bsdf.inputs["Roughness"])
    g.links.new(metal_sock, bsdf.inputs["Metallic"])
    g.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    out = g.node("ShaderNodeOutputMaterial")
    g.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    # Remember the channel sockets so the baker can route them to an Emission.
    mat["_channels"] = True
    emit = g.node("ShaderNodeEmission")
    emit.name = "BAKE_EMIT"
    emit.inputs["Strength"].default_value = 1.0
    g.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    _channel_sockets[mat.name] = {"Color": color, "Roughness": rough, "Metalness": metal_sock}
    return mat


_channel_sockets = {}


# ---------------------------------------------------------------------------
# UV atlas
# ---------------------------------------------------------------------------


def atlas_uv(objects, margin=0.004):
    """One shared, non-overlapping UV layout for all objects (multi-object edit)."""
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(55), island_margin=margin, scale_to_bounds=False)
    bpy.ops.uv.pack_islands(rotate=True, margin=margin)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.select_all(action="DESELECT")


# ---------------------------------------------------------------------------
# Baking
# ---------------------------------------------------------------------------


def _image(name, size, non_color):
    img = bpy.data.images.new(name, size, size, alpha=False, float_buffer=False)
    img.colorspace_settings.name = "Non-Color" if non_color else "sRGB"
    return img


def _setup_cycles(samples):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = False
    scene.render.bake.margin = 8
    scene.render.bake.use_clear = True


def bake_set(set_name, objects, look_of, out_dir, size=2048, samples=24):
    """Bake a texture set.

    objects: meshes that share this set (already atlas-UV'd).
    look_of: function(obj) -> look name for that object.
    Returns the final textured material, already assigned to the objects.
    """
    _setup_cycles(samples)
    images = {
        "Color": _image(set_name + "_Color", size, False),
        "Normal": _image(set_name + "_Normal", size, True),
        "Roughness": _image(set_name + "_Roughness", size, True),
        "Metalness": _image(set_name + "_Metalness", size, True),
    }
    src = {}
    for obj in objects:
        look = look_of(obj)
        if look not in src:
            src[look] = procedural_material(look)
        obj.data.materials.clear()
        obj.data.materials.append(src[look])
    # Every source material gets one Image Texture node (the bake target).
    targets = {}
    for mat in src.values():
        node = mat.node_tree.nodes.new("ShaderNodeTexImage")
        node.name = "BAKE_TARGET"
        targets[mat.name] = node

    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]

    for channel, img in images.items():
        for mat in src.values():
            nt = mat.node_tree
            target = targets[mat.name]
            target.image = img
            nt.nodes.active = target
            out = nt.nodes["Material Output"] if "Material Output" in nt.nodes else [
                n for n in nt.nodes if n.bl_idname == "ShaderNodeOutputMaterial"
            ][0]
            bsdf = [n for n in nt.nodes if n.bl_idname == "ShaderNodeBsdfPrincipled"][0]
            emit = nt.nodes["BAKE_EMIT"]
            if channel == "Normal":
                nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
            else:
                sock = _channel_sockets[mat.name][channel]
                for link in list(emit.inputs["Color"].links):
                    nt.links.remove(link)
                nt.links.new(sock, emit.inputs["Color"])
                nt.links.new(emit.outputs["Emission"], out.inputs["Surface"])
        if channel == "Normal":
            bpy.ops.object.bake(type="NORMAL", normal_space="TANGENT")
        else:
            bpy.ops.object.bake(type="EMIT")
        path = os.path.join(out_dir, img.name + ".png")
        img.filepath_raw = os.path.abspath(path)
        img.file_format = "PNG"
        img.save()
        print("  baked", path)

    # Final material: plain Principled with the four maps (what the FBX carries).
    final = bpy.data.materials.new(set_name)
    final.use_nodes = True
    nt = final.node_tree
    bsdf = nt.nodes.get("Principled BSDF")

    def tex(channel, non_color):
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = bpy.data.images.load(os.path.abspath(os.path.join(out_dir, set_name + "_" + channel + ".png")))
        if non_color:
            n.image.colorspace_settings.name = "Non-Color"
        return n

    nt.links.new(tex("Color", False).outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(tex("Metalness", True).outputs["Color"], bsdf.inputs["Metallic"])
    nt.links.new(tex("Roughness", True).outputs["Color"], bsdf.inputs["Roughness"])
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tex("Normal", True).outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    for obj in objects:
        obj.data.materials.clear()
        obj.data.materials.append(final)
    for mat in src.values():
        bpy.data.materials.remove(mat)
    for img in images.values():
        bpy.data.images.remove(img)
    return final
