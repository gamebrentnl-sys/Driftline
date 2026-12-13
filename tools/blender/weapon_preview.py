"""
weapon_preview.py - review renders for weapon viewmodels (Cycles, CPU).

Shots (written next to the FBX, <name>_<shot>.png):
    fp        first person, exactly like the game's hip pose
              (GunplayConfig.Viewmodel.HipOffset/HipRotation, 80 degree FOV)
    ads       first person aiming down sights (aim point on screen center)
    side      left side, orthographic-like long lens
    right     right side
    front     muzzle view
    rear      from behind the stock
    3q        three-quarter
    detail    close-up of the receiver markings and fasteners
Each shot is rendered with the Driftline "cool" rig (blue key, warm rim) and
the side shot also with a neutral grey studio rig (side_neutral) to check
materials without coloured light.
"""

import math
import os

import bpy
from mathutils import Matrix, Vector

import preview

D2B = Matrix.Rotation(math.radians(90), 4, "X")

HIP_OFFSET = (0.68, -0.66, -1.5)  # keep in sync with GunplayConfig.Viewmodel
HIP_ROTATION = (1, 3, -3)
ADS_DISTANCE = 1.35
FOV = 80


def _roblox_angles(rx, ry, rz):
    return (
        Matrix.Rotation(math.radians(rx), 4, "X")
        @ Matrix.Rotation(math.radians(ry), 4, "Y")
        @ Matrix.Rotation(math.radians(rz), 4, "Z")
    )


def _clear_rig():
    for obj in list(bpy.data.objects):
        if obj.type in {"LIGHT", "CAMERA"}:
            bpy.data.objects.remove(obj)


def _neutral_rig(scene):
    _clear_rig()
    world = scene.world
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.18, 0.18, 0.18, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.6
    d = preview._design
    preview._light("Key", "AREA", d(-2.5, 3.0, 1.5), d(0, 0, -0.6), 220, (1, 1, 1), 3)
    preview._light("Fill", "AREA", d(2.5, 1.0, 1.0), d(0, 0, -0.6), 80, (1, 1, 1), 3)
    preview._light("Top", "AREA", d(0, 4, -0.5), d(0, 0, -0.6), 120, (1, 1, 1), 4)


def _camera_matrix(scene, design_matrix, fov_deg):
    data = bpy.data.cameras.new("Cam")
    data.sensor_fit = "VERTICAL"
    data.angle_y = math.radians(fov_deg)
    data.clip_start = 0.02
    cam = bpy.data.objects.new("Cam", data)
    scene.collection.objects.link(cam)
    cam.matrix_world = D2B @ design_matrix
    scene.camera = cam


def _tint_arms(color=(0.11, 0.12, 0.16)):
    """Preview only: the baked arm maps are neutral grey and get the hero color
    in game (SurfaceAppearance.Color). Multiply a typical glove color in."""
    for mat in bpy.data.materials:
        if not mat.name.endswith("_Arms") or not mat.use_nodes:
            continue
        nt = mat.node_tree
        bsdf = nt.nodes.get("Principled BSDF")
        links = bsdf.inputs["Base Color"].links if bsdf else []
        if not links:
            continue
        src = links[0].from_socket
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs[0].default_value = 1.0
        nt.links.new(src, mix.inputs[6])
        mix.inputs[7].default_value = (*color, 1.0)
        nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])


def render(base_path, hidden, aim=(0, 0.355, 0), samples=64, shots=None):
    scene = bpy.context.scene
    _tint_arms()
    for obj in hidden:
        obj.hide_render = True
    preview._setup(scene)
    scene.cycles.samples = samples
    d = preview._design
    hip = Matrix.Translation(HIP_OFFSET) @ _roblox_angles(*HIP_ROTATION)
    ads = Matrix.Translation((0, 0, -ADS_DISTANCE)) @ Matrix.Translation(-Vector(aim))
    look = {
        "side": (d(-4.2, 0.1, -0.55), d(0, 0.0, -0.55), 32),
        "right": (d(4.2, 0.1, -0.55), d(0, 0.0, -0.55), 32),
        "front": (d(0.6, 0.4, -5.5), d(0, 0.0, -0.6), 30),
        "rear": (d(-0.5, 0.6, 4.5), d(0, 0.0, -0.4), 30),
        "3q": (d(-2.6, 1.4, -3.2), d(0, -0.1, -0.6), 45),
        "detail": (d(-1.3, 0.35, -0.9), d(0, 0.0, -0.55), 50),
    }
    wanted = shots or ["fp", "ads", "side", "right", "front", "rear", "3q", "detail", "side_neutral"]
    written = []
    for shot in wanted:
        if shot == "side_neutral":
            _neutral_rig(scene)
            location, target, lens = look["side"]
        else:
            location, target, lens = look.get(shot, (None, None, None))
        for obj in list(bpy.data.objects):
            if obj.type == "CAMERA":
                bpy.data.objects.remove(obj)
        if shot == "fp":
            _camera_matrix(scene, hip.inverted(), FOV)
        elif shot == "ads":
            _camera_matrix(scene, ads.inverted(), FOV / 1.25)
        else:
            preview._camera(scene, location, target, lens)
        path = os.path.abspath(f"{base_path}_{shot}.png")
        scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        written.append(path)
        print("Rendered", path)
    return written


# ===========================================================================
# Review renders v2 (spec 09 section 9). Used by pipeline v2 builds.
#   - framing read from the game config (no hard-coded copies)
#   - three rigs: neutral (metrics), roblox_day (firing range), interior
#   - transparent film (alpha = exact gun mask), Standard view transform
#   - JPG deliverables (<= 600 KB) + RGBA PNGs in a work dir for metrics
# ===========================================================================

import json  # noqa: E402
import re  # noqa: E402

REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
V2_SHOTS = ["fp", "ads", "inspect_left", "side", "top", "front", "3q", "detail_receiver", "detail_sight"]
V2_RIGS = ["neutral", "roblox_day", "interior"]
CONTACT_SHOTS = ["fp", "ads", "inspect_left"]


def _num(text, pattern, default=None):
    m = re.search(pattern, text)
    return float(m.group(1)) if m else default


def _vec3(text, key):
    m = re.search(key + r"\s*=\s*Vector3\.new\(\s*([-\d.]+)\s*,\s*([-\d.]+)\s*,\s*([-\d.]+)\s*\)", text)
    return tuple(float(v) for v in m.groups()) if m else None


def _color3(text, key):
    m = re.search(key + r"\s*=\s*Color3\.fromRGB\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*\)", text)
    return tuple(int(v) for v in m.groups()) if m else None


def read_config(weapon_id=None, preset="Frontier"):
    """Live framing and lighting values from the game's Luau config.
    Viewmodel framing: GunplayConfig.Viewmodel (HipOffset, HipRotation,
    AdsDistance, ViewmodelFov if the hands spec has added it, else 70).
    Daylight: LightingPresets.<preset> (the firing range uses the default
    preset, Frontier)."""
    gp = open(os.path.join(REPO, "src/shared/Gunplay/GunplayConfig.luau")).read()
    vm = gp[gp.index("GunplayConfig.Viewmodel = {") :]
    cfg = dict(
        hip_offset=_vec3(vm, "HipOffset") or HIP_OFFSET,
        hip_rotation=_vec3(vm, "HipRotation") or HIP_ROTATION,
        ads_distance=_num(vm, r"AdsDistance\s*=\s*([-\d.]+)", ADS_DISTANCE),
        fov=_num(gp, r"ViewmodelFov\s*=\s*([-\d.]+)", 70.0),
        fov_source="GunplayConfig.ViewmodelFov" if re.search(r"ViewmodelFov\s*=", gp) else "default 70 (spec 09 / hands spec)",
        ads_zoom=1.25,
    )
    if weapon_id:
        m = re.search(r"Weapons\." + weapon_id + r"\s*=\s*\{(.*?)\n\}", gp, re.S)
        block = m.group(1) if m else ""
        cfg["ads_zoom"] = _num(block, r"AdsZoom\s*=\s*([-\d.]+)", 1.25)
    lp = open(os.path.join(REPO, "src/shared/Graphics/LightingPresets.luau")).read()
    start = lp.index("\t" + preset + " = {")
    block = lp[start : start + 3000]
    cfg["light"] = dict(
        preset=preset,
        clock=_num(block, r"ClockTime\s*=\s*([-\d.]+)", 14.0),
        latitude=_num(block, r"GeographicLatitude\s*=\s*([-\d.]+)", 38.0),
        brightness=_num(block, r"Brightness\s*=\s*([-\d.]+)", 2.0),
        exposure=_num(block, r"ExposureCompensation\s*=\s*([-\d.]+)", 0.0),
        outdoor_ambient=_color3(block, "OutdoorAmbient") or (90, 95, 105),
        shift_top=_color3(block, "ColorShiftTop") or (255, 255, 255),
        sky=_color3(block[block.find("Atmosphere") :], "Color") or (196, 206, 220),
        env_diffuse=_num(block, r"EnvironmentDiffuseScale\s*=\s*([-\d.]+)", 0.7),
    )
    return cfg


def _lin(c):
    return tuple((v / 255.0) ** 2.2 for v in c)


def sun_direction(clock, latitude):
    """Sun elevation from ClockTime/GeographicLatitude (equinox: declination 0).
    Azimuth is put front-left of the camera: the player turns, so the sun's
    compass direction relative to the gun is arbitrary; its height is not."""
    h = math.radians((clock - 12.0) * 15.0)
    lat = math.radians(latitude)
    elevation = math.asin(max(-1.0, min(1.0, math.cos(lat) * math.cos(h))))
    az = math.radians(-50.0)  # from -Z (camera forward) toward -X (left)
    # design direction *toward* the sun
    return Vector((math.sin(az) * math.cos(elevation), math.sin(elevation), -math.cos(az) * math.cos(elevation))), math.degrees(elevation)


def _setup_v2(scene, width, height, samples):
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.render.resolution_x = width
    scene.render.resolution_y = height
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = True
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = 0.0
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    if scene.world is None:
        scene.world = bpy.data.worlds.new("World")
    scene.world.use_nodes = True


def _world(scene, color, strength):
    nt = scene.world.node_tree
    bg = nt.nodes.get("Background")
    for link in list(bg.inputs["Color"].links):
        nt.links.remove(link)
    bg.inputs["Color"].default_value = (*color, 1)
    bg.inputs["Strength"].default_value = strength


def _sky_world(scene, zenith, horizon, ground):
    nt = scene.world.node_tree
    for n in list(nt.nodes):
        if n.name not in ("Background", "World Output"):
            nt.nodes.remove(n)
    bg = nt.nodes["Background"]
    tex = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tex.outputs["Generated"], sep.inputs[0])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.45
    ramp.color_ramp.elements[0].color = (*ground, 1)
    ramp.color_ramp.elements[1].position = 0.75
    ramp.color_ramp.elements[1].color = (*zenith, 1)
    mid = ramp.color_ramp.elements.new(0.52)
    mid.color = (*horizon, 1)
    # Generated world coords: z from -1 (down) to 1 (up) -> 0..1
    remap = nt.nodes.new("ShaderNodeMapRange")
    remap.inputs["From Min"].default_value = -1.0
    remap.inputs["From Max"].default_value = 1.0
    nt.links.new(sep.outputs["Z"], remap.inputs["Value"])
    nt.links.new(remap.outputs["Result"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bg.inputs["Color"])
    bg.inputs["Strength"].default_value = 1.0


def _clear_lights():
    for obj in list(bpy.data.objects):
        if obj.type == "LIGHT":
            bpy.data.objects.remove(obj)


def _area(name, design_pos, design_target, energy, color=(1, 1, 1), size=1.5):
    return preview._light(name, "AREA", D2B @ Vector(design_pos), D2B @ Vector(design_target), energy, color, size)


def apply_rig(scene, rig, cfg, center):
    """center: design-space centre of the gun (lights aim at it)."""
    _clear_lights()
    c = Vector(center)
    scene.view_settings.exposure = 0.0
    if rig == "neutral":
        _world(scene, (1, 1, 1), 0.35)
        _area("Key", c + Vector((-2.2, 2.2, 0.6)), c, 160, (1, 1, 1), 2.0)  # 45 deg left-top
        _area("Fill", c + Vector((2.4, 0.6, 1.2)), c, 40, (1, 1, 1), 3.0)  # 25 %
        _area("Rim", c + Vector((0.8, 1.2, -3.0)), c, 64, (1, 1, 1), 1.5)  # 40 %
    elif rig == "roblox_day":
        light = cfg["light"]
        direction, _ = sun_direction(light["clock"], light["latitude"])
        sun = bpy.data.lights.new("Sun", "SUN")
        # Roblox Brightness 1 ~ a clear-sky sun; 2.6 is the preset's value.
        sun.energy = 1.6 * light["brightness"]
        sun.color = tuple(min(1.0, v) for v in _lin(light["shift_top"]))
        sun.angle = math.radians(1.5)
        obj = bpy.data.objects.new("Sun", sun)
        scene.collection.objects.link(obj)
        obj.rotation_euler = (D2B @ (-direction)).to_track_quat("-Z", "Y").to_euler()
        # Roblox fills shadows with OutdoorAmbient plus the sky's environment
        # diffuse (EnvironmentDiffuseScale x sky colour); approximated as a
        # uniform world of their sum.
        amb = _lin(light["outdoor_ambient"])
        sky = _lin(light["sky"])
        zenith = tuple(a + light["env_diffuse"] * s for a, s in zip(amb, sky))
        # A sky dome, not a flat colour: bright above, darker ground below.
        # Upward-facing bevels then reflect the bright sky (the edge
        # highlights the game shows on metal), downward ones the ground.
        _sky_world(scene, zenith, tuple(1.3 * v for v in zenith), tuple(0.55 * v for v in zenith))
        scene.view_settings.exposure = light["exposure"]
    elif rig == "interior":
        _world(scene, (1, 1, 1), 0.05)
        _area("Warm", c + Vector((-1.8, 1.6, 1.2)), c, 120, (1.0, 0.72, 0.45), 1.2)
        _area("Cool", c + Vector((1.6, 0.8, -2.0)), c, 140, (0.45, 0.7, 1.0), 1.2)
    else:
        raise ValueError(rig)


def _camera_v2(scene, matrix_design=None, fov=None, location=None, target=None, lens=None, ortho=None):
    for obj in list(bpy.data.objects):
        if obj.type == "CAMERA":
            bpy.data.objects.remove(obj)
    data = bpy.data.cameras.new("Cam")
    data.clip_start = 0.02
    data.sensor_fit = "VERTICAL"
    cam = bpy.data.objects.new("Cam", data)
    scene.collection.objects.link(cam)
    if matrix_design is not None:
        data.angle_y = math.radians(fov)
        cam.matrix_world = D2B @ matrix_design
    else:
        if ortho:
            data.type = "ORTHO"
            data.ortho_scale = ortho
        elif fov:
            data.angle_y = math.radians(fov)
        else:
            data.lens = lens
        loc = D2B @ Vector(location)
        cam.location = loc
        cam.rotation_euler = (D2B @ Vector(target) - loc).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    return cam


def _design_bounds(objects):
    lo = Vector((1e9,) * 3)
    hi = Vector((-1e9,) * 3)
    inv = D2B.inverted()
    for o in objects:
        for v in o.data.vertices:
            d = inv @ (o.matrix_world @ v.co)
            lo = Vector(map(min, lo, d))
            hi = Vector(map(max, hi, d))
    return lo, hi


def shot_cameras(cfg, lo, hi, aim):
    """Design-space camera for every v2 shot."""
    c = (lo + hi) / 2
    ext = hi - lo
    length = max(ext.z, 0.5)
    hip = Matrix.Translation(cfg["hip_offset"]) @ _roblox_angles(*cfg["hip_rotation"])
    ads = Matrix.Translation((0, 0, -cfg["ads_distance"])) @ Matrix.Translation(-Vector(aim))
    rec = Vector((0.0, c.y, lo.z + ext.z * 0.62))  # receiver area: rear 40 %
    a = math.radians(35.0)
    inspect_dir = Vector((-math.cos(a), 0.28, math.sin(a))).normalized()
    return {
        "fp": dict(matrix_design=hip.inverted(), fov=cfg["fov"]),
        "ads": dict(matrix_design=ads.inverted(), fov=cfg["fov"] / cfg["ads_zoom"]),
        "inspect_left": dict(location=rec + inspect_dir * 0.9, target=rec, fov=cfg["fov"]),
        "side": dict(location=Vector((lo.x - 4.0, c.y, c.z)), target=c, ortho=max(length, ext.y * 16 / 9) * 1.12),
        "top": dict(location=Vector((c.x, hi.y + 4.0, c.z)) + Vector((0, 0, 0.0001)), target=c, ortho=max(length, ext.x * 16 / 9) * 1.12),
        "front": dict(location=Vector((c.x, c.y, lo.z - 4.0)), target=c, ortho=max(ext.y, ext.x) * 1.6),
        "3q": dict(location=c + Vector((-1.0, 0.55, -1.25)).normalized() * (length * 1.45 + 0.6), target=c, lens=45),
        "detail_receiver": dict(location=rec + Vector((-1.0, 0.18, 0.1)), target=rec + Vector((0, -0.02, 0)), lens=50),
        "detail_sight": dict(location=Vector(aim) + Vector((-0.45, 0.32, 0.55)), target=Vector(aim) + Vector((0, -0.04, -0.12)), lens=50),
    }


def _emit_only(scene, on, saved):
    """Render only emissive surfaces (for the metrics' emissive exclusion)."""
    if on:
        saved["lights"] = [(o, o.hide_render) for o in bpy.data.objects if o.type == "LIGHT"]
        for o, _ in saved["lights"]:
            o.hide_render = True
        bg = scene.world.node_tree.nodes.get("Background")
        saved["world"] = bg.inputs["Strength"].default_value
        bg.inputs["Strength"].default_value = 0.0
    else:
        for o, h in saved.get("lights", []):
            o.hide_render = h
        scene.world.node_tree.nodes.get("Background").inputs["Strength"].default_value = saved.get("world", 1.0)


def _to_jpg(png_path, jpg_path, bg):
    from PIL import Image

    img = Image.open(png_path).convert("RGBA")
    base = Image.new("RGBA", img.size, (*bg, 255))
    base.alpha_composite(img)
    out = base.convert("RGB")
    quality = 90
    while True:
        out.save(jpg_path, quality=quality, optimize=True)
        if os.path.getsize(jpg_path) <= 600 * 1024 or quality <= 60:
            break
        quality -= 5
    return jpg_path


BG = {"neutral": (128, 130, 134), "roblox_day": (150, 170, 196), "interior": (24, 26, 30)}


def render_v2(name, out_dir, work_dir, hidden=(), aim=(0, 0.355, 0), markers=None, weapon_id=None, rigs=None,
              shots=None, samples=64, width=1920, height=1080, extra_rig_shots=None):
    """Render the v2 review set. Returns {"pngs": {(rig, shot): path},
    "jpgs": [...], "fp_markers": {...}, "config": cfg}."""
    from bpy_extras.object_utils import world_to_camera_view

    scene = bpy.context.scene
    cfg = read_config(weapon_id)
    _setup_v2(scene, width, height, samples)
    for obj in hidden:
        obj.hide_render = True
    visible = [o for o in scene.objects if o.type == "MESH" and not o.hide_render]
    lo, hi = _design_bounds(visible)
    cams = shot_cameras(cfg, lo, hi, aim)
    rigs = rigs or V2_RIGS
    shots = shots or V2_SHOTS
    plan = [(rig, shot) for rig in rigs for shot in (shots if rig == "neutral" else (extra_rig_shots or CONTACT_SHOTS))]
    os.makedirs(out_dir, exist_ok=True)
    os.makedirs(work_dir, exist_ok=True)
    pngs, jpgs = {}, []
    fp_markers = {}
    current = None
    for rig, shot in plan:
        if rig != current:
            apply_rig(scene, rig, cfg, (lo + hi) / 2)
            current = rig
        cam = _camera_v2(scene, **cams[shot])
        png = os.path.join(work_dir, f"{name}_{rig}_{shot}.png")
        scene.render.filepath = os.path.abspath(png)
        bpy.ops.render.render(write_still=True)
        pngs[(rig, shot)] = png
        jpg = os.path.join(out_dir, f"{name}_{shot}.jpg" if rig == "neutral" else f"{name}_{rig}_{shot}.jpg")
        _to_jpg(png, jpg, BG[rig])
        jpgs.append(jpg)
        print("Rendered", jpg)
        if shot == "fp" and markers:
            scene.update_tag()
            bpy.context.view_layer.update()
            for key, pos in markers.items():
                v = world_to_camera_view(scene, cam, D2B @ Vector(pos))
                fp_markers[key] = (float(v.x), float(1.0 - v.y), float(v.z))
    # Emissive-only passes for the metrics (neutral side, roblox_day fp).
    saved = {}
    scene.cycles.samples = max(4, samples // 8)
    for rig, shot in (("neutral", "side"), ("roblox_day", "fp")):
        if (rig, shot) not in pngs:
            continue
        apply_rig(scene, rig, cfg, (lo + hi) / 2)
        _camera_v2(scene, **cams[shot])
        _emit_only(scene, True, saved)
        png = os.path.join(work_dir, f"{name}_{rig}_{shot}_emit.png")
        scene.render.filepath = os.path.abspath(png)
        bpy.ops.render.render(write_still=True)
        _emit_only(scene, False, saved)
        pngs[(rig, shot + "_emit")] = png
    scene.cycles.samples = samples
    for obj in hidden:
        obj.hide_render = False
    meta = dict(config={k: v for k, v in cfg.items()}, fp_markers=fp_markers, bounds=[tuple(lo), tuple(hi)])
    with open(os.path.join(work_dir, f"{name}_renders.json"), "w") as f:
        json.dump(dict(meta, pngs={f"{r}/{s}": p for (r, s), p in pngs.items()}), f, indent=2, default=str)
    return dict(pngs=pngs, jpgs=jpgs, fp_markers=fp_markers, config=cfg)


def contact_sheet(name, pngs, out_path, rigs=None, shots=None, cell=(640, 360)):
    """fp / ads / inspect_left x 3 rigs in one JPG."""
    from PIL import Image, ImageDraw

    rigs = rigs or V2_RIGS
    shots = shots or CONTACT_SHOTS
    w, h = cell
    sheet = Image.new("RGB", (w * len(shots), h * len(rigs)), (20, 20, 22))
    draw = ImageDraw.Draw(sheet)
    for r, rig in enumerate(rigs):
        for s, shot in enumerate(shots):
            p = pngs.get((rig, shot))
            if not p:
                continue
            img = Image.open(p).convert("RGBA")
            base = Image.new("RGBA", img.size, (*BG[rig], 255))
            base.alpha_composite(img)
            sheet.paste(base.convert("RGB").resize((w, h), Image.LANCZOS), (s * w, r * h))
            draw.text((s * w + 8, r * h + 6), f"{rig} / {shot}", fill=(255, 255, 255))
    sheet.save(out_path, quality=88, optimize=True)
    return out_path
