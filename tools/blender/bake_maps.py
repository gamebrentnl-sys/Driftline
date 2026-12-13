"""
bake_maps.py - HIGH -> LOW Cycles bakes for weapon pipeline v2
(spec 09 section 6.3).

Bakes, onto the LOW's shared UV sheet:
    normal   tangent space (OpenGL, +Y), from the HIGH incl. floaters
    ao       16 samples, distance 0.08 stud, then a 3 px edge-aware blur
    ids      R = mat_id / MAX_ID, G = under_id / MAX_ID, B = 1 (EMIT, 1 sample)
    pos      object-space (= design) position remapped by the gun bbox (EMIT)
    wnormal  object-space (= design) normal of the HIGH, encoded 0..1 (EMIT)
plus, rasterised in numpy from the LOW triangles (no bake needed):
    coverage texel centre inside a UV triangle
    weight   surface area (stud^2) each covered texel represents
Curvature is derived later in texture_composer.py from the normal map.

Mesh groups are exploded 5 studs apart on +X before baking (HIGH and LOW
together) so parts do not project onto each other, and moved back afterwards.
All LOW meshes of the texture set are baked in one selected-to-active pass
through a temporary joined copy, so bake margins of one object never paint
over another object's islands.

Everything stays in design coordinates during the bake (the up axis does not
matter to a bake); export converts to Blender space afterwards.
"""

import os
import time

import bpy
import numpy as np

import texture_composer as tc
import weapon_materials as wm

EXPLODE = 5.0
CAGE_EXTRUSION = 0.012
MAX_RAY = 0.03
MARGIN = 16


def _cycles(samples):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = False
    scene.cycles.use_adaptive_sampling = False
    return scene


def _bbox(objs):
    lo = np.full(3, 1e9)
    hi = np.full(3, -1e9)
    for o in objs:
        n = len(o.data.vertices)
        co = np.empty(n * 3, np.float32)
        o.data.vertices.foreach_get("co", co)
        co = co.reshape(-1, 3)
        lo = np.minimum(lo, co.min(0))
        hi = np.maximum(hi, co.max(0))
    return lo, hi


def _high_material(bmin, bmax):
    mat = bpy.data.materials.new("HS_BakeHigh")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    emit = nt.nodes.new("ShaderNodeEmission")
    emit.name = "EMIT"
    nt.links.new(emit.outputs["Emission"], out.inputs["Surface"])

    # ID: (mat_id, under_id, 1) / MAX_ID
    comb = nt.nodes.new("ShaderNodeCombineXYZ")
    comb.name = "ID"
    for ch, attr in (("X", "mat_id"), ("Y", "under_id")):
        a = nt.nodes.new("ShaderNodeAttribute")
        a.attribute_type = "GEOMETRY"
        a.attribute_name = attr
        div = nt.nodes.new("ShaderNodeMath")
        div.operation = "DIVIDE"
        div.inputs[1].default_value = wm.MAX_ID
        nt.links.new(a.outputs["Fac"], div.inputs[0])
        nt.links.new(div.outputs[0], comb.inputs[ch])
    comb.inputs["Z"].default_value = 1.0

    tex = nt.nodes.new("ShaderNodeTexCoord")
    # Position remapped by bbox.
    sub = nt.nodes.new("ShaderNodeVectorMath")
    sub.operation = "SUBTRACT"
    sub.inputs[1].default_value = tuple(float(v) for v in bmin)
    div = nt.nodes.new("ShaderNodeVectorMath")
    div.operation = "DIVIDE"
    div.inputs[1].default_value = tuple(float(v) for v in np.maximum(bmax - bmin, 1e-4))
    div.name = "POS"
    nt.links.new(tex.outputs["Object"], sub.inputs[0])
    nt.links.new(sub.outputs[0], div.inputs[0])
    # Normal encoded 0..1.
    mul = nt.nodes.new("ShaderNodeVectorMath")
    mul.operation = "MULTIPLY_ADD"
    mul.inputs[1].default_value = (0.5, 0.5, 0.5)
    mul.inputs[2].default_value = (0.5, 0.5, 0.5)
    mul.name = "WN"
    nt.links.new(tex.outputs["Normal"], mul.inputs[0])
    return mat


def _set_emit_source(mat, node_name):
    nt = mat.node_tree
    emit = nt.nodes["EMIT"]
    for link in list(emit.inputs["Color"].links):
        nt.links.remove(link)
    src = nt.nodes[node_name]
    nt.links.new(src.outputs[0], emit.inputs["Color"])


def _target_material(image):
    mat = bpy.data.materials.new("HS_BakeTarget")
    mat.use_nodes = True
    nt = mat.node_tree
    node = nt.nodes.new("ShaderNodeTexImage")
    node.name = "TARGET"
    node.image = image
    nt.nodes.active = node
    return mat


def _image(name, size):
    img = bpy.data.images.new(name, size, size, alpha=True, float_buffer=True)
    img.colorspace_settings.name = "Non-Color"
    return img


def _pixels(img):
    w, h = img.size
    buf = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(buf)
    return buf.reshape(h, w, 4)


def rasterize(obj, size):
    """Coverage (bool) and surface-area weight per texel from obj's UVs."""
    mesh = obj.data
    mesh.calc_loop_triangles()
    uv = mesh.uv_layers.active.data
    n = len(mesh.loop_triangles)
    loops = np.empty(n * 3, np.int64)
    mesh.loop_triangles.foreach_get("loops", loops)
    verts = np.empty(n * 3, np.int64)
    mesh.loop_triangles.foreach_get("vertices", verts)
    uvs = np.empty(len(uv) * 2, np.float32)
    uv.foreach_get("uv", uvs)
    uvs = uvs.reshape(-1, 2)[loops].reshape(n, 3, 2) * size
    co = np.empty(len(mesh.vertices) * 3, np.float32)
    mesh.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)[verts].reshape(n, 3, 3)
    area3 = 0.5 * np.linalg.norm(np.cross(co[:, 1] - co[:, 0], co[:, 2] - co[:, 0]), axis=1)
    coverage = np.zeros((size, size), bool)
    weight = np.zeros((size, size), np.float32)
    for t in range(n):
        p = uvs[t]
        x0, y0 = np.floor(p.min(0)).astype(int)
        x1, y1 = np.ceil(p.max(0)).astype(int)
        x0, y0 = max(x0, 0), max(y0, 0)
        x1, y1 = min(x1, size - 1), min(y1, size - 1)
        if x1 < x0 or y1 < y0:
            continue
        ys, xs = np.mgrid[y0 : y1 + 1, x0 : x1 + 1]
        px = xs + 0.5
        py = ys + 0.5
        (ax, ay), (bx, by), (cx, cy) = p
        den = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
        if abs(den) < 1e-12:
            continue
        l0 = ((by - cy) * (px - cx) + (cx - bx) * (py - cy)) / den
        l1 = ((cy - ay) * (px - cx) + (ax - cx) * (py - cy)) / den
        l2 = 1 - l0 - l1
        eps = -1e-4
        inside = (l0 >= eps) & (l1 >= eps) & (l2 >= eps)
        if not inside.any():
            continue
        uv_area_px = abs(den) / 2
        w = area3[t] / uv_area_px
        coverage[ys[inside], xs[inside]] = True
        weight[ys[inside], xs[inside]] = w
    return coverage, weight


def _joined_copy(lows, offsets):
    """A temporary single object = all LOWs (exploded), for one bake pass."""
    copies = []
    for obj in lows:
        c = obj.copy()
        c.data = obj.data.copy()
        bpy.context.scene.collection.objects.link(c)
        c.location = (0, 0, 0)
        c.data.transform(__import__("mathutils").Matrix.Translation(offsets[obj.name]))
        copies.append(c)
    bpy.ops.object.select_all(action="DESELECT")
    for c in copies:
        c.select_set(True)
    bpy.context.view_layer.objects.active = copies[0]
    if len(copies) > 1:
        bpy.ops.object.join()
    joined = copies[0]
    joined.name = "HS_BakeLow"
    return joined


def bake(lows, highs, size=4096, out_dir=None, ao_samples=16, ao_distance=0.08, groups_order=None, margin=MARGIN):
    """lows: list of LOW objects sharing one UV sheet; highs: {low.name: [HIGH
    objects]}. Returns (maps dict for texture_composer.compose, info dict)."""
    t_start = time.time()
    scene = _cycles(1)
    all_high = [h for low in lows for h in highs.get(low.name, [])]
    bmin, bmax = _bbox(all_high)

    # Explode by group.
    groups = groups_order or sorted({low.name.split("_", 1)[0] for low in lows})
    gindex = {g: i for i, g in enumerate(groups)}
    offsets = {}
    for low in lows:
        off = (gindex[low.name.split("_", 1)[0]] * EXPLODE, 0.0, 0.0)
        offsets[low.name] = off
        for h in highs.get(low.name, []):
            h.location = off
    bake_low = _joined_copy(lows, offsets)
    # The LOW must not shadow/occlude the HIGH during the AO bake.
    for attr in ("visible_diffuse", "visible_glossy", "visible_shadow", "visible_transmission", "visible_volume_scatter"):
        setattr(bake_low, attr, False)
    for low in lows:
        low.hide_render = True

    high_mat = _high_material(bmin, bmax)
    saved_mats = {}
    for h in all_high:
        saved_mats[h.name] = [m for m in h.data.materials]
        h.data.materials.clear()
        h.data.materials.append(high_mat)

    bake_settings = scene.render.bake
    bake_settings.use_selected_to_active = True
    bake_settings.cage_extrusion = CAGE_EXTRUSION
    bake_settings.max_ray_distance = MAX_RAY
    bake_settings.margin = margin
    bake_settings.margin_type = "EXTEND"
    bake_settings.use_clear = True
    bake_settings.normal_space = "TANGENT"
    bake_settings.normal_r, bake_settings.normal_g, bake_settings.normal_b = "POS_X", "POS_Y", "POS_Z"

    def run(kind, image, samples=1, emit_source=None):
        t0 = time.time()
        scene.cycles.samples = samples
        if emit_source:
            _set_emit_source(high_mat, emit_source)
        target = _target_material(image)
        bake_low.data.materials.clear()
        bake_low.data.materials.append(target)
        bpy.ops.object.select_all(action="DESELECT")
        for h in all_high:
            h.select_set(True)
        bake_low.select_set(True)
        bpy.context.view_layer.objects.active = bake_low
        if kind == "AO":
            scene.world = scene.world or bpy.data.worlds.new("World")
            scene.world.light_settings.distance = ao_distance
        bpy.ops.object.bake(type=kind)
        arr = _pixels(image)
        bpy.data.materials.remove(target)
        print(f"  baked {image.name} ({kind}) in {time.time() - t0:.1f}s")
        return arr, time.time() - t0

    timings = {}
    maps = {}
    img = _image("HS_Normal", size)
    arr, timings["normal"] = run("NORMAL", img)
    maps["normal"] = arr[..., :3].copy()
    bpy.data.images.remove(img)

    img = _image("HS_ID", size)
    arr, timings["ids"] = run("EMIT", img, emit_source="ID")
    maps["ids"] = arr[..., :3].copy()
    bpy.data.images.remove(img)

    img = _image("HS_Pos", size)
    arr, timings["pos"] = run("EMIT", img, emit_source="POS")
    maps["pos"] = arr[..., :3].copy()
    bpy.data.images.remove(img)

    img = _image("HS_WNormal", size)
    arr, timings["wnormal"] = run("EMIT", img, emit_source="WN")
    maps["wnormal"] = arr[..., :3].copy()
    bpy.data.images.remove(img)

    img = _image("HS_AO", size)
    arr, timings["ao"] = run("AO", img, samples=ao_samples)
    ao = arr[..., 0].copy()
    bpy.data.images.remove(img)

    t0 = time.time()
    coverage, weight = rasterize(bake_low, size)
    timings["raster"] = time.time() - t0
    baked = maps["ids"][..., 2] > 0.5
    ao = np.where(baked, ao, 1.0)
    maps["ao"] = _edge_aware_blur(ao, maps["ids"][..., 0], baked, 3)
    maps["coverage"] = coverage
    maps["weight"] = weight
    maps["bbox"] = (tuple(float(v) for v in bmin), tuple(float(v) for v in bmax))

    # Sanity: projection misses show up as normals bent past z < 0.2.
    nz = maps["normal"][..., 2] * 2 - 1
    bad = coverage & (nz < 0.2)
    miss_share = float(bad.sum() / max(coverage.sum(), 1))
    missing = coverage & ~baked
    debug_path = None
    if out_dir:
        os.makedirs(out_dir, exist_ok=True)
        debug = np.zeros((size, size, 3), np.uint8)
        debug[coverage] = (60, 60, 60)
        debug[bad] = (255, 0, 255)
        debug[missing] = (255, 200, 0)
        debug_path = os.path.join(out_dir, "bake_debug.png")
        tc.save_png(debug_path, debug[:: max(1, size // 2048), :: max(1, size // 2048)])

    # Restore the scene.
    for h in all_high:
        h.location = (0, 0, 0)
        h.data.materials.clear()
        for m in saved_mats[h.name]:
            h.data.materials.append(m)
    for low in lows:
        low.hide_render = False
    bpy.data.objects.remove(bake_low)
    bpy.data.materials.remove(high_mat)

    info = dict(
        size=size,
        timings=timings,
        total_seconds=time.time() - t_start,
        normal_miss_share=miss_share,
        unbaked_share=float(missing.sum() / max(coverage.sum(), 1)),
        debug_image=debug_path,
        high_triangles=int(sum(sum(len(p.vertices) - 2 for p in h.data.polygons) for h in all_high)),
    )
    return maps, info


def _edge_aware_blur(ao, ids, mask, r):
    """Box blur of radius r that only mixes texels of the same material ID
    and inside the baked area."""
    out = np.zeros_like(ao)
    wsum = np.zeros_like(ao)
    for dy in range(-r, r + 1):
        for dx in range(-r, r + 1):
            sa = np.roll(np.roll(ao, dy, 0), dx, 1)
            si = np.roll(np.roll(ids, dy, 0), dx, 1)
            sm = np.roll(np.roll(mask, dy, 0), dx, 1)
            w = (np.abs(si - ids) < 0.5 / wm.MAX_ID) & sm
            out += np.where(w, sa, 0)
            wsum += w
    return np.where(wsum > 0, out / np.maximum(wsum, 1), ao).astype(np.float32)


def save_maps(maps, path):
    tc.save_maps(maps, path)


def load_maps(path):
    return tc.load_maps(path)
