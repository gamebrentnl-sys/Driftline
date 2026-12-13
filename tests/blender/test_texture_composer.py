"""Unit tests for tools/blender/texture_composer.py (pure numpy, no bpy).

Run: python -m pytest tests/blender   or   python tools/blender/selftest.py
"""

import os
import sys

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "tools", "blender"))

import texture_composer as tc  # noqa: E402
import weapon_materials as wm  # noqa: E402


def synthetic_maps(size=192, seed=3):
    """A fake bake: a 0.6 x 0.3 stud plate split into material stripes with
    raised ridges (convex edges) and grooves (concave), plus a stencil and an
    emissive strip."""
    rng = np.random.default_rng(seed)
    H = W = size
    v, u = np.mgrid[0:H, 0:W].astype(np.float32)
    u = (u + 0.5) / W
    v = (v + 0.5) / H
    coverage = np.zeros((H, W), bool)
    coverage[8:-8, 8:-8] = True

    mats = ["GunmetalAnodised", "VantaNavy", "BlackPolymer", "BareSteel", "Rubber", "DarkSteel"]
    band = np.minimum((u * len(mats)).astype(int), len(mats) - 1)
    mid = np.array([wm.id_of(m) for m in mats])[band]
    under = mid.copy()
    stencil = (v > 0.7) & (v < 0.78) & (u > 0.1) & (u < 0.3)
    mid = np.where(stencil, wm.id_of("StencilOffWhite"), mid)
    emit = (v > 0.85) & (v < 0.88) & (u > 0.5) & (u < 0.62)
    mid = np.where(emit, wm.id_of("Emit"), mid)
    ids = np.zeros((H, W, 3), np.float32)
    ids[..., 0] = mid / wm.MAX_ID
    ids[..., 1] = under / wm.MAX_ID
    ids[..., 2] = 1.0
    ids[~coverage] = 0.0

    # Normal map: ridges along v (bumps in nx) every 24 px.
    phase = np.sin(u * W / 24.0 * 2 * np.pi)
    nx = 0.6 * np.cos(u * W / 24.0 * 2 * np.pi) * (np.abs(phase) > 0.0)
    ny = 0.15 * np.sin(v * H / 40.0 * 2 * np.pi)
    n = np.stack([nx, ny, np.ones_like(nx)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    normal = n * 0.5 + 0.5

    pos = np.stack([u, v, np.full_like(u, 0.5)], -1).astype(np.float32)
    wn = np.zeros((H, W, 3), np.float32)
    wn[..., 1] = np.where(v > 0.5, 1.0, 0.0)  # top half faces up
    wn[..., 2] = np.where(v > 0.5, 0.0, 1.0)
    ao = np.clip(0.85 + 0.15 * phase + rng.normal(0, 0.01, (H, W)), 0, 1).astype(np.float32)
    weight = coverage.astype(np.float32) * (0.6 * 0.3 / coverage.sum())
    return dict(
        normal=normal.astype(np.float32),
        ao=ao,
        ids=ids,
        pos=pos,
        wnormal=(wn * 0.5 + 0.5).astype(np.float32),
        coverage=coverage,
        weight=weight.astype(np.float32),
        bbox=((0.0, 0.0, 0.0), (0.6, 0.3, 0.1)),
    )


def test_id_decode_exact():
    maps = synthetic_maps(64)
    mid, under = tc.decode_ids(maps["ids"])
    expect = np.rint(maps["ids"][..., 0] * wm.MAX_ID).astype(int)
    assert np.array_equal(mid[maps["coverage"]], expect[maps["coverage"]])
    assert (mid[~maps["coverage"]] == 0).all()
    # Small float noise (antialiasing) still decodes to the nearest ID.
    noisy = maps["ids"].copy()
    noisy[..., 0] += 0.3 / wm.MAX_ID
    mid2, _ = tc.decode_ids(noisy)
    assert np.array_equal(mid2, mid)
    # Out-of-library levels snap to the nearest valid ID.
    junk = maps["ids"].copy()
    junk[..., 0] = np.where(maps["coverage"], 30 / wm.MAX_ID, 0)
    mid3, _ = tc.decode_ids(junk)
    assert set(np.unique(mid3[maps["coverage"]])) == {max(wm.BY_ID)}


def test_noise_is_seamless_across_uv_seam():
    # Two texels on different UV islands sharing one world position must get
    # exactly the same noise (noise is a function of WorldPos only).
    p = np.array([[0.1234, 0.5, -0.75], [0.9, 0.2, 0.3], [0.1234, 0.5, -0.75]], np.float32)
    for f in (lambda q: tc.value_noise3(q, 12.0, 4), lambda q: tc.fbm3(q, 240.0, 2, 9, (1, 1, 1 / 30))):
        out = f(p)
        assert out[0] == out[2]
        assert out[0] != out[1]


def test_noise_range_and_determinism():
    p = np.random.default_rng(1).uniform(-2, 2, (5000, 3)).astype(np.float32)
    a = tc.fbm3(p, 7.0, 3, 5)
    b = tc.fbm3(p, 7.0, 3, 5)
    c = tc.fbm3(p, 7.0, 3, 6)
    assert np.array_equal(a, b)
    assert not np.array_equal(a, c)
    assert a.min() >= 0.0 and a.max() <= 1.0
    assert 0.35 < a.mean() < 0.65


def test_threshold_hits_chip_target():
    rng = np.random.default_rng(2)
    values = rng.random(20000).astype(np.float32)
    weights = rng.uniform(0.5, 1.5, 20000)
    for target in (0.02, 0.03, 0.07):
        t = tc.threshold_for_share(values, weights, target)
        share = weights[values > t].sum() / weights.sum()
        assert abs(share - target) <= 0.005, (target, share)


def test_compose_hits_chip_target_and_ranges():
    maps = synthetic_maps(192)
    for palette, (lo, hi) in (("Calibration", wm.CHIP_TARGETS["medium"]), ("Breaker", wm.CHIP_TARGETS["heavy"])):
        out = tc.compose(maps, palette)
        s = out["stats"]
        assert abs(s["chip_share"] - s["chip_target"]) <= 0.005, s["chip_share"]
        assert lo <= s["chip_share"] <= hi
        assert 0.2 <= s["chip_core_share"] <= 0.4
        # Section 4.5 floors / ceilings.
        assert s["dielectric_albedo_min"] >= wm.LIMITS["dielectric_floor"][1]
        assert s["dielectric_albedo_max"] <= wm.LIMITS["dielectric_ceiling"][1]
        assert s["bare_metal_min"] >= wm.LIMITS["raw_metal"][2]
        assert out["Color"].dtype == np.uint8 and out["Color"].shape == (192, 192, 3)
        assert out["Roughness"].shape == (96, 96)
        assert out["Normal"].shape == (192, 192, 3)


def test_compose_is_deterministic():
    maps = synthetic_maps(96)
    a = tc.compose(maps, "Calibration", seed=11)
    b = tc.compose(maps, "Calibration", seed=11)
    c = tc.compose(maps, "Calibration", seed=12)
    for key in ("Color", "Normal", "Roughness", "Metalness", "Emissive"):
        assert np.array_equal(a[key], b[key]), key
    assert not np.array_equal(a["Color"], c["Color"])


def test_emissive_mask_and_neutral_share():
    maps = synthetic_maps(128)
    out = tc.compose(maps, "Calibration")
    mid, _ = tc.decode_ids(maps["ids"])
    emit = tc.downsample2((mid == wm.id_of("Emit")).astype(np.float32)) > 0.99
    assert (out["Emissive"][emit] == 255).all()
    far = ~tc.dilate(tc.downsample2((mid == wm.id_of("Emit")).astype(np.float32)) > 0, 2)
    assert (out["Emissive"][far] == 0).all()
    s = out["stats"]
    assert abs(sum(s["area_by_material"].values()) - 1.0) < 1e-6
    assert s["neutral_share"] + s["accent_share"] + s["signal_share"] + s["emissive_share"] <= 1.0 + 1e-6


def test_curvature_sign():
    # A dome: normals point away from the centre -> convex (> 0.5) in the middle.
    H = W = 64
    v, u = np.mgrid[0:H, 0:W].astype(np.float32)
    x = (u - W / 2) / (W / 2)
    y = (v - H / 2) / (H / 2)
    n = np.stack([x * 0.5, y * 0.5, np.ones_like(x)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    cov = np.ones((H, W), bool)
    k = tc.curvature_from_normal(n * 0.5 + 0.5, cov, px_per_stud=1000)
    assert k[H // 2, W // 2] > 0.6
    k2 = tc.curvature_from_normal((n * [-1, -1, 1]) * 0.5 + 0.5, cov, px_per_stud=1000)
    assert k2[H // 2, W // 2] < 0.4
