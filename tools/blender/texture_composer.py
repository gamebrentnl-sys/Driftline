"""
texture_composer.py - layered material synthesis for weapon pipeline v2
(spec 09 section 6.4). Pure numpy: no bpy, so it runs (and is unit tested)
outside Blender.

Inputs are the maps that bake_maps.py bakes from the HIGH poly onto the LOW
poly's 4K UV sheet (all float32, rows bottom-up like Blender images):

    normal    (H, W, 3)  tangent-space normal, OpenGL, encoded 0..1
    ao        (H, W)     ambient occlusion 0..1 (1 = open)
    ids       (H, W, 3)  R = material id / MAX_ID, G = id of the surface under
                         a stencil floater / MAX_ID, B = 1 where baked
    pos       (H, W, 3)  object-space position remapped to 0..1 by `bbox`
    wnormal   (H, W, 3)  object-space normal encoded 0..1 (design axes)
    coverage  (H, W)     bool, texel centre lies inside a UV triangle
    weight    (H, W)     surface area (stud^2) each covered texel stands for

Positions and normals are in **design** coordinates (studs, X right, Y up,
gun points -Z). All noise is 3D noise on the world position, so it never
shows a UV seam.

Output (`compose`): dict with Color (uint8 sRGB, H x W x 3), Normal (uint8),
Roughness / Metalness / Emissive (uint8, half resolution) and a stats dict.

Layers, in order (spec 09 section 6.4):
    1 base + tone variation   2 material breakup   3 scratches
    4 edge wear (threshold searched to hit the chip target)
    5 cavity grime   6 dust   7 handling polish   8 stencils   9 emissive
"""

from __future__ import annotations

import numpy as np

import weapon_materials as wm

# ---------------------------------------------------------------------------
# 3D value noise (deterministic, seamless because it lives in world space)
# ---------------------------------------------------------------------------

_P1, _P2, _P3 = np.uint32(0x8DA6B343), np.uint32(0xD8163841), np.uint32(0xCB1AB31F)


def _hash(ix, iy, iz, seed):
    h = (ix.astype(np.uint32) * _P1) ^ (iy.astype(np.uint32) * _P2) ^ (iz.astype(np.uint32) * _P3)
    h = h ^ np.uint32((seed * 0x9E3779B1) & 0xFFFFFFFF)
    h ^= h >> np.uint32(15)
    h *= np.uint32(0x2C1B3C6D)
    h ^= h >> np.uint32(12)
    h *= np.uint32(0x297A2D39)
    h ^= h >> np.uint32(15)
    return (h & np.uint32(0xFFFFFF)).astype(np.float32) / np.float32(0xFFFFFF)


def value_noise3(p, scale=1.0, seed=0, stretch=(1.0, 1.0, 1.0)):
    """Smooth value noise in [0, 1]. p: (N, 3) studs. scale: cells per stud.
    stretch multiplies the frequency per axis (anisotropic, e.g. brushed)."""
    with np.errstate(over="ignore"):
        q = p.astype(np.float32) * (np.float32(scale) * np.asarray(stretch, np.float32))
        q = q + np.float32(1000.0)  # keep lattice coordinates positive
        i = np.floor(q)
        f = q - i
        f = f * f * (3.0 - 2.0 * f)
        i = i.astype(np.int64)
        ix, iy, iz = i[:, 0], i[:, 1], i[:, 2]
        fx, fy, fz = f[:, 0], f[:, 1], f[:, 2]
        out = np.zeros(len(p), np.float32)
        for dx in (0, 1):
            wx = fx if dx else 1.0 - fx
            for dy in (0, 1):
                wy = fy if dy else 1.0 - fy
                for dz in (0, 1):
                    wz = fz if dz else 1.0 - fz
                    out += wx * wy * wz * _hash(ix + dx, iy + dy, iz + dz, seed)
    return out


def fbm3(p, scale=1.0, octaves=3, seed=0, stretch=(1.0, 1.0, 1.0)):
    total = np.zeros(len(p), np.float32)
    amp, norm = 1.0, 0.0
    for o in range(octaves):
        total += amp * value_noise3(p, scale * (2.0**o), seed + 101 * o, stretch)
        norm += amp
        amp *= 0.5
    return total / norm


# ---------------------------------------------------------------------------
# Image helpers (numpy only)
# ---------------------------------------------------------------------------


def box_blur(img, r):
    """Separable box blur with edge clamping (2D or 3D array)."""
    if r <= 0:
        return img
    out = img.astype(np.float32)
    for axis in (0, 1):
        pad = [(0, 0)] * out.ndim
        pad[axis] = (r + 1, r)
        c = np.cumsum(np.pad(out, pad, mode="edge"), axis=axis, dtype=np.float64)
        n = out.shape[axis]
        hi = np.take(c, np.arange(2 * r + 1, 2 * r + 1 + n), axis=axis)
        lo = np.take(c, np.arange(0, n), axis=axis)
        out = ((hi - lo) / (2 * r + 1)).astype(np.float32)
    return out


def dilate(mask, r):
    out = mask.copy()
    for _ in range(r):
        grown = out.copy()
        grown[1:, :] |= out[:-1, :]
        grown[:-1, :] |= out[1:, :]
        grown[:, 1:] |= out[:, :-1]
        grown[:, :-1] |= out[:, 1:]
        out = grown
    return out


def downsample2(img):
    h, w = img.shape[:2]
    return img.reshape(h // 2, 2, w // 2, 2, *img.shape[2:]).mean(axis=(1, 3))


def decode_ids(ids, valid=None):
    """Nearest valid material ID per texel from the baked ID map.
    Returns (material_id, under_id) int arrays; 0 where nothing was baked."""
    valid = np.array(sorted(valid if valid is not None else wm.BY_ID), np.int32)
    # Integer level -> nearest valid ID (exact nearest-colour decode per channel).
    levels = np.arange(wm.MAX_ID + 1)
    to_valid = valid[np.abs(levels[:, None] - valid[None, :]).argmin(axis=1)]
    out = []
    for ch in (0, 1):
        raw = np.clip(np.rint(ids[..., ch] * wm.MAX_ID), 0, wm.MAX_ID).astype(np.int32)
        nearest = np.where(ids[..., 2] > 0.5, to_valid[raw], 0)
        out.append(nearest.astype(np.int32))
    return out[0], out[1]


def curvature_from_normal(normal, coverage, px_per_stud, radii=(2, 6)):
    """Curvature 0..1 (0.5 flat, > 0.5 convex, < 0.5 concave) from the tangent
    normal map: k = dnx/du + dny/dv at two radii, in 1/stud. Texels whose
    derivative stencil leaves the covered area get 0.5 (no false seam edges)."""
    n = normal.astype(np.float32) * 2.0 - 1.0
    cov = coverage.astype(np.float32)
    ks = []
    for r in radii:
        nb = box_blur(n[..., :2] * cov[..., None], max(1, r // 2))
        cb = box_blur(cov, max(1, r // 2))
        safe = np.where(cb > 1e-3, cb, 1.0)
        nb = nb / safe[..., None]
        dx = np.zeros(nb.shape[:2], np.float32)
        dy = np.zeros(nb.shape[:2], np.float32)
        dx[:, r:-r] = (nb[:, 2 * r :, 0] - nb[:, : -2 * r, 0]) / (2 * r)
        dy[r:-r, :] = (nb[2 * r :, :, 1] - nb[: -2 * r, :, 1]) / (2 * r)
        k = (dx + dy) * px_per_stud
        inside = cb > 0.999
        inside[:, :r] = inside[:, -r:] = inside[:r, :] = inside[-r:, :] = False
        # The whole stencil must be covered.
        ok = inside & np.roll(inside, r, 1) & np.roll(inside, -r, 1) & np.roll(inside, r, 0) & np.roll(inside, -r, 0)
        ks.append(np.where(ok, k, 0.0))
    k = 0.6 * ks[0] + 0.4 * ks[1]
    return (0.5 + 0.5 * np.tanh(k / 60.0)).astype(np.float32)


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def threshold_for_share(values, weights, share):
    """Smallest threshold t such that the weighted share of values > t is
    `share` (exact weighted quantile; the 'threshold search' of 6.4)."""
    if len(values) == 0 or share <= 0:
        return np.inf
    order = np.argsort(values)[::-1]
    cw = np.cumsum(weights[order])
    k = np.searchsorted(cw, share * cw[-1])
    k = min(k, len(order) - 1)
    return float(values[order[k]])


# ---------------------------------------------------------------------------
# Composer
# ---------------------------------------------------------------------------

DEFAULTS = dict(
    seed=7,
    px_per_stud=1000.0,
    contacts=(),  # [((x, y, z) design studs, radius)] handling polish zones
    exposure_points=(),  # [((x, y, z), radius)] extra wear (mag base, muzzle, heel)
    long_axis=(0.0, 0.0, 1.0),  # brushed direction (design axis)
    grime_color=(20, 19, 17),
    dust_color=(150, 145, 134),
    stencil_under="GraphitePaint",
)


def compose(maps, palette="Calibration", **options):
    """Compose the texture set. maps: dict with normal, ao, ids, pos, wnormal,
    coverage, weight (see module doc) and bbox ((min xyz), (max xyz))."""
    opt = dict(DEFAULTS)
    opt.update(options)
    pal = wm.PALETTES[palette]
    profile = dict(wm.WEAR_PROFILES[pal["wear"]])
    profile.update(opt.get("profile_override") or {})
    seed = int(opt["seed"])

    normal = maps["normal"].astype(np.float32)
    H, W = normal.shape[:2]
    coverage = maps["coverage"].astype(bool)
    weight = maps.get("weight")
    if weight is None:
        weight = coverage.astype(np.float32)
    mat_id, under_id = decode_ids(maps["ids"])
    work = mat_id > 0  # covered + bake margin
    idx = np.flatnonzero(work)
    n_work = len(idx)

    bmin = np.asarray(maps["bbox"][0], np.float32)
    bmax = np.asarray(maps["bbox"][1], np.float32)
    pos = maps["pos"].reshape(-1, 3)[idx] * (bmax - bmin) + bmin
    wn = maps["wnormal"].reshape(-1, 3)[idx] * 2.0 - 1.0
    ao = maps["ao"].reshape(-1)[idx]
    mid = mat_id.reshape(-1)[idx]
    uid = under_id.reshape(-1)[idx]
    curv_img = curvature_from_normal(normal, coverage, opt["px_per_stud"])
    curv = curv_img.reshape(-1)[idx]
    convex = np.clip((curv - 0.5) * 2.0, 0.0, 1.0)
    concave = np.clip((0.5 - curv) * 2.0, 0.0, 1.0)
    cov_w = (weight * coverage).reshape(-1)[idx].astype(np.float64)

    # Per-texel material table lookups.
    ids_sorted = sorted(wm.BY_ID)
    lut_len = max(ids_sorted) + 1

    def lut(field, default=0.0, dims=None):
        shape = (lut_len,) if dims is None else (lut_len, dims)
        t = np.full(shape, default, np.float32)
        for i in ids_sorted:
            v = wm.BY_ID[i][field]
            if v is None:
                v = wm.BY_ID[i]["base"] if field == "primer" else default
            if isinstance(v, bool):
                v = float(v)
            t[i] = v
        return t

    base = lut("base", dims=3)[mid] / 255.0
    primer = lut("primer", dims=3)[mid] / 255.0
    rough = lut("rough")[mid].copy()
    metal = lut("metal")[mid].copy()
    paint = lut("paint")[mid] > 0.5
    stencil = lut("stencil")[mid] > 0.5
    emissive_mat = lut("emissive")[mid] > 0.5
    scratch_density = lut("scratch")[mid]
    breakup = np.array([wm.BY_ID[i]["breakup"] if i in wm.BY_ID else "none" for i in range(lut_len)])[mid]
    color = base.copy()
    height = np.zeros(n_work, np.float32)  # extra height detail for the normal map

    # 1. Tone variation (3/stud, +-3 % value).
    tone = value_noise3(pos, 3.0, seed + 1) * 2 - 1
    color *= (1.0 + 0.03 * tone)[:, None]

    # 2. Material breakup.
    la = np.abs(np.asarray(opt["long_axis"], np.float32))
    brushed_stretch = tuple(1.0 if a < 0.5 else 1.0 / 30.0 for a in la)
    for kind, mask in (
        ("brushed", breakup == "brushed"),
        ("orange_peel", breakup == "orange_peel"),
        ("stipple", breakup == "stipple"),
        ("knurl", breakup == "knurl"),
    ):
        if not mask.any():
            continue
        p = pos[mask]
        if kind == "brushed":
            n = fbm3(p, 240.0, 2, seed + 11, brushed_stretch) * 2 - 1
            rough[mask] += 0.06 * n
            color[mask] *= (1.0 + 0.03 * n)[:, None]
        elif kind == "orange_peel":
            n = fbm3(p, 180.0, 2, seed + 12) * 2 - 1
            rough[mask] += 0.04 * n + 0.03 * (value_noise3(p, 8.0, seed + 13) * 2 - 1)
            height[mask] += 0.15 * n
        elif kind == "stipple":
            n = value_noise3(p, 420.0, seed + 14) * 2 - 1
            rough[mask] += 0.06 * n
            color[mask] *= (1.0 + 0.02 * n)[:, None]
        elif kind == "knurl":
            n = value_noise3(p, 60.0, seed + 15) * 2 - 1
            rough[mask] += 0.03 * n

    # 3. Scratches: thin world-space lines along each axis, weighted by how
    # much that axis lies in the surface (lines must run *on* the face; an
    # axis along the normal would give cell-like blobs instead of lines).
    scr = np.zeros(n_work, np.float32)
    for k, axis in enumerate(range(3)):
        in_plane = np.clip(1.0 - np.abs(wn[:, axis]) * 1.4, 0.0, 1.0)
        if not in_plane.any():
            continue
        stretch = [1.0, 1.0, 1.0]
        stretch[axis] = 1.0 / 25.0
        ridge = 1.0 - np.abs(value_noise3(pos, 140.0, seed + 21 + k, tuple(stretch)) * 2 - 1)
        lines = smoothstep(0.955, 0.99, ridge)
        density = smoothstep(0.6, 0.85, value_noise3(pos, 5.0, seed + 31 + k))
        scr = np.maximum(scr, lines * density * in_plane)
    scr *= np.clip(scratch_density * profile["scratch"], 0.0, 1.5)
    scr = np.clip(scr, 0.0, 1.0) * (1.0 - concave)  # recesses are protected
    painted_scr = scr * paint
    color = color * (1 - painted_scr[:, None]) + primer * painted_scr[:, None]
    bare = (~paint) & (metal > 0.8)
    color[bare] *= (1.0 + 0.06 * scr[bare])[:, None]
    rough[bare] -= 0.08 * scr[bare]
    height -= 0.6 * scr

    # 4. Edge wear (chips) on painted surfaces.
    exposure = smoothstep(0.55, 0.9, ao)  # 0 inside recesses
    span = np.maximum(bmax - bmin, 1e-3)
    rel = (pos - bmin) / span
    near_bounds = np.clip(1.0 - np.min(np.minimum(rel, 1.0 - rel) * span / 0.12, axis=1), 0.0, 1.0)
    exposure = exposure * (1.0 + 0.6 * near_bounds)
    for point, radius in opt["exposure_points"]:
        d = np.linalg.norm(pos - np.asarray(point, np.float32), axis=1)
        exposure = exposure * (1.0 + 0.8 * smoothstep(radius, 0.0, d))
    noise12 = fbm3(pos, 12.0, 3, seed + 41)
    wear_v = convex * (0.25 + 0.75 * noise12) * exposure
    chip_target = profile["chip"]
    pmask = paint & (~stencil) & (cov_w > 0)
    t_chip = threshold_for_share(wear_v[pmask], cov_w[pmask], chip_target)
    # Chip mask: drop single-texel specks (they read as jagged dashes up close)
    # by requiring the chip value to survive a small blur, then threshold.
    wv_img = np.zeros(H * W, np.float32)
    wv_img[idx] = wear_v
    wv_img = box_blur(wv_img.reshape(H, W), 1).reshape(-1)[idx]
    wear_v = 0.5 * wear_v + 0.5 * wv_img
    t_chip = threshold_for_share(wear_v[pmask], cov_w[pmask], chip_target)
    chips = paint & (~stencil) & (wear_v > t_chip) & (wear_v > 1e-4)
    t_core = threshold_for_share(wear_v[chips & (cov_w > 0)], cov_w[chips & (cov_w > 0)], 0.30)
    core = chips & (wear_v > t_core)
    steel = np.asarray(wm.LIBRARY["BareSteel"]["base"], np.float32) / 255.0
    color[chips] = primer[chips]
    rough[chips] = 0.5
    metal[chips] = 0.0
    color[core] = steel * 0.92
    rough[core] = 0.36
    metal[core] = 1.0
    height[chips] -= 0.5

    # 5. Cavity grime.
    grime = np.clip((1.0 - ao) * (0.4 + 1.6 * concave), 0.0, 1.0) * 0.35 * profile["grime"]
    grime = np.minimum(grime, 0.35)
    gcol = np.asarray(opt["grime_color"], np.float32) / 255.0
    color = color * (1 - grime[:, None]) + gcol * grime[:, None]
    rough += 0.15 * grime / 0.35

    # 6. Dust on top-facing surfaces.
    dust = smoothstep(0.6, 0.85, wn[:, 1]) * smoothstep(0.45, 0.75, fbm3(pos, 4.0, 3, seed + 51))
    dust = dust * 0.12 * profile["dust"]
    dcol = np.asarray(opt["dust_color"], np.float32) / 255.0
    color = color * (1 - dust[:, None]) + dcol * dust[:, None]
    rough += 0.1 * dust / 0.12

    # 7. Handling polish.
    pol = np.zeros(n_work, np.float32)
    for point, radius in opt["contacts"]:
        d = np.linalg.norm(pos - np.asarray(point, np.float32), axis=1)
        pol = np.maximum(pol, smoothstep(radius, radius * 0.35, d))
    pol *= profile["polish"]
    rough -= 0.12 * pol
    color *= (1.0 - 0.06 * pol)[:, None]

    # 8. Stencils: paint with 10-20 % wear showing the surface underneath.
    if stencil.any():
        sw = lut("stencil_wear")[mid]
        wear_n = fbm3(pos[stencil], 90.0, 3, seed + 61)
        share = float(np.clip(np.mean(sw[stencil]), 0.10, 0.20))
        t = np.quantile(wear_n, 1.0 - share)
        worn = wear_n > t
        under = uid[stencil]
        under = np.where(np.isin(under, ids_sorted) & (under != mid[stencil]), under, wm.id_of(opt["stencil_under"]))
        ucol = lut("base", dims=3)[under] / 255.0
        sc = color[stencil]
        sc[worn] = ucol[worn]
        color[stencil] = sc
        height[stencil] += 0.3

    # 9. Emissive mask.
    emit = emissive_mat.astype(np.float32)

    # Clamp to physically sane ranges (section 4.5 floors/ceilings).
    rough = np.clip(rough, 0.04, 1.0)
    metal = np.clip(metal, 0.0, 1.0)
    color = np.clip(color, 0.0, 1.0)
    dielectric = metal < 0.5
    floor = wm.LIMITS["dielectric_floor"][0] / 255.0
    ceil = wm.LIMITS["dielectric_ceiling"][0] / 255.0
    lum = color.max(axis=1)
    lift = dielectric & (lum < floor) & ~emissive_mat
    color[lift] *= (floor / np.maximum(lum[lift], 1e-4))[:, None]
    cap = dielectric & (lum > ceil) & ~stencil & ~emissive_mat
    color[cap] *= (ceil / lum[cap])[:, None]

    # ---- Assemble images ---------------------------------------------------
    def scatter(values, channels=None, fill=0.0):
        shape = (H * W,) if channels is None else (H * W, channels)
        img = np.full(shape, fill, np.float32)
        img[idx] = values
        return img.reshape((H, W) if channels is None else (H, W, channels))

    color_img = scatter(color, 3, 0.15)
    rough_img = scatter(rough, None, 0.6)
    metal_img = scatter(metal, None, 0.0)
    emit_img = scatter(emit, None, 0.0)
    emit_img = np.maximum(emit_img, box_blur(emit_img, 1) * 0.999)  # soften 1 px outward

    # Height detail into the normal map (tangent space perturbation).
    h_img = scatter(height, None, 0.0)
    h_img = box_blur(h_img, 1)
    gx = np.zeros_like(h_img)
    gy = np.zeros_like(h_img)
    gx[:, 1:-1] = (h_img[:, 2:] - h_img[:, :-2]) * 0.5
    gy[1:-1, :] = (h_img[2:, :] - h_img[:-2, :]) * 0.5
    n = normal * 2.0 - 1.0
    strength = 0.35
    n[..., 0] -= gx * strength
    n[..., 1] -= gy * strength
    n /= np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-6)
    n = np.where(work[..., None], n, np.array([0.0, 0.0, 1.0], np.float32))
    normal_out = n * 0.5 + 0.5

    # ---- Stats (surface-area weighted over covered texels) ------------------
    w = cov_w
    wsum = max(float(w.sum()), 1e-9)
    cat = np.array([wm.BY_ID[i]["category"] if i in wm.BY_ID else "other" for i in range(lut_len)])[mid]
    area_by_mat = {}
    for i in np.unique(mid):
        share = float(w[mid == i].sum() / wsum)
        if share > 0:
            area_by_mat[wm.BY_ID[int(i)]["name"]] = share
    paint_w = float(w[pmask].sum())
    stats = dict(
        texels_covered=int(coverage.sum()),
        uv_use=float(coverage.mean()),
        area_by_material=area_by_mat,
        neutral_share=float(w[cat == "neutral"].sum() / wsum),
        accent_share=float(w[cat == "accent"].sum() / wsum),
        signal_share=float(w[cat == "signal"].sum() / wsum),
        emissive_share=float(w[emit > 0.5].sum() / wsum),
        chip_share=float(w[chips & pmask].sum() / paint_w) if paint_w > 0 else 0.0,
        chip_target=chip_target,
        chip_core_share=float(w[core].sum() / max(float(w[chips].sum()), 1e-9)) if chips.any() else 0.0,
        rough_p10=float(_wq(rough, w, 0.10)),
        rough_p90=float(_wq(rough, w, 0.90)),
        rough_spread_by_material={
            wm.BY_ID[int(i)]["name"]: float(_wq(rough[mid == i], w[mid == i], 0.9) - _wq(rough[mid == i], w[mid == i], 0.1))
            for i in np.unique(mid)
            if w[mid == i].sum() > 0
        },
        distinct_materials=int(sum(1 for v in area_by_mat.values() if v >= 0.002)),
        dielectric_albedo_min=float(np.min((color * 255).max(axis=1)[dielectric & ~emissive_mat & (w > 0)], initial=255)),
        dielectric_albedo_max=float(
            np.max((color * 255).max(axis=1)[dielectric & ~stencil & ~emissive_mat & (w > 0)], initial=0)
        ),
        # "Raw metal" (section 4.5) = BareSteel and chip cores. DarkSteel
        # (parkerised, 88 sRGB in section 7.1) is a finish, not raw metal.
        # p5 so cavity grime in screw recesses does not count as the base colour.
        bare_metal_min=_wq(
            (color * 255).mean(axis=1)[((mid == wm.id_of("BareSteel")) | core) & (w > 0)],
            w[((mid == wm.id_of("BareSteel")) | core) & (w > 0)],
            0.05,
        ),
        curvature=curv_img,
    )
    return dict(
        Color=_to_u8(color_img),
        Normal=_to_u8(normal_out),
        Roughness=_to_u8(downsample2(rough_img)),
        Metalness=_to_u8(downsample2(metal_img)),
        Emissive=_to_u8(downsample2(emit_img)),
        stats=stats,
        chips_mask=scatter(chips.astype(np.float32)),
    )


def _wq(values, weights, q):
    if len(values) == 0:
        return 255.0 if q < 0.5 else 0.0
    order = np.argsort(values)
    cw = np.cumsum(weights[order])
    if cw[-1] <= 0:
        return float(np.quantile(values, q))
    k = min(np.searchsorted(cw, q * cw[-1]), len(order) - 1)
    return float(values[order[k]])


def _to_u8(img):
    return (np.clip(img, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)


def save_png(path, img):
    """Save a bottom-up (Blender) array as a normal top-down PNG."""
    from PIL import Image

    arr = np.flipud(img)
    mode = "RGB" if arr.ndim == 3 else "L"
    Image.fromarray(np.ascontiguousarray(arr), mode).save(path, optimize=False, compress_level=6)


def write_set(result, out_dir, name):
    """Write <name>_{Color,Normal}.png (full res) and _{Roughness,Metalness,
    Emissive}.png (half res). Returns the paths."""
    import os

    os.makedirs(out_dir, exist_ok=True)
    paths = {}
    for key in ("Color", "Normal", "Roughness", "Metalness", "Emissive"):
        path = os.path.join(out_dir, f"{name}_{key}.png")
        save_png(path, result[key])
        paths[key] = path
    return paths


def save_maps(maps, path):
    """Store baked maps (npz) so the composer can be re-run without Blender."""
    np.savez(path, **{k: v for k, v in maps.items() if k != "bbox"}, bbox=np.array(maps["bbox"]))


def load_maps(path):
    d = np.load(path)
    maps = {k: d[k] for k in d.files if k != "bbox"}
    maps["bbox"] = (tuple(d["bbox"][0]), tuple(d["bbox"][1]))
    return maps
