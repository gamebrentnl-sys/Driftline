"""
pbr_families.py - calibrated PBR material families for the renderer
calibration room (docs/benchmark/CALIBRATION.md).

Pure numpy + Pillow. Unlike tools/benchmark/materials.py (v1), these are
authored to measured real-world values first and use noise only as a
quiet second layer:

- base colours are chosen in linear albedo (what a material really
  reflects) and written as sRGB: off-white paint 0.50 linear (sRGB ~186),
  never the 0.60+ of v1, so a lit white panel keeps its shading;
- metals use measured reflectance (steel ~0.56 linear) with metalness 1,
  dielectrics metalness 0;
- roughness is a narrow band per family (paint 0.42-0.52, rubber 0.88-0.94)
  with large, soft variation instead of per-pixel grain;
- normal detail is a structure that exists on the real surface (orange-peel
  paint, brushing direction, bead blast, weave, pores), at a small strength.

Each family writes <Name>_{Color,Normal,Roughness,Metalness}.png (2048 px)
to build/calibration/materials and a JSON with the target values, so the
in-engine panels can be checked against them.

Run:  python -I tools/calibration/pbr_families.py [--size 2048]
"""

import argparse
import json
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "benchmark"))

from materials import band_noise, blur, height_to_normal  # noqa: E402

OUT = os.path.join(ROOT, "build", "calibration", "materials")


def lin_to_srgb(x):
    x = np.clip(x, 0, 1)
    return np.where(x <= 0.0031308, 12.92 * x, 1.055 * np.power(x, 1 / 2.4) - 0.055)


def srgb8(lin_rgb):
    return np.clip(lin_to_srgb(lin_rgb) * 255 + 0.5, 0, 255).astype(np.uint8)


def grey8(v):
    return np.clip(v * 255 + 0.5, 0, 255).astype(np.uint8)


def soft(n, lo, hi, seed, aniso=(1.0, 1.0)):
    return band_noise(n, lo, hi, seed, aniso)


def colour_field(n, albedo, seed, amount=0.025, lo=1, hi=4):
    """Albedo (linear RGB) with very low-frequency mottling (+-amount)."""
    v = 1.0 + amount * soft(n, lo, hi, seed)
    return np.clip(np.asarray(albedo)[None, None, :] * v[..., None], 0, 1)


# --------------------------------------------------------------------------
# Families. Each returns (color_lin HxWx3, height 0..1, roughness, metal,
# normal strength, info). `studs` = real size of one tile.
# --------------------------------------------------------------------------


def painted_steel(n):
    """Matte off-white industrial paint over steel: fine orange peel, very
    soft roller/spray variation, slightly rougher in low spots."""
    albedo = (0.50, 0.505, 0.49)
    col = colour_field(n, albedo, 11, amount=0.02)
    peel = soft(n, 90, 260, 12)  # orange peel (~1.5 mm at 4 studs/tile)
    sway = soft(n, 1, 3, 13)
    h = 0.5 + 0.5 * (0.6 * peel * 0.15 + 0.4 * sway * 0.05)
    rough = 0.47 + 0.03 * sway + 0.015 * peel
    return col, h, rough, 0.0, 6.0, {"studs": 4, "albedo_lin": albedo, "roughness": "0.42-0.52", "metal": 0}


def brushed_steel(n):
    """Brushed stainless: brushing direction along U, roughness streaks,
    measured reflectance ~0.56 linear."""
    albedo = (0.56, 0.57, 0.58)
    streak = soft(n, 40, 400, 21, aniso=(1.0, 40.0))  # long along x
    coarse = soft(n, 2, 6, 22)
    col = colour_field(n, albedo, 23, amount=0.015) * (1.0 + 0.02 * streak[..., None])
    h = 0.5 + 0.5 * 0.2 * streak
    rough = 0.3 + 0.05 * streak + 0.025 * coarse
    return col, h, rough, 1.0, 3.0, {"studs": 4, "albedo_lin": albedo, "roughness": "0.22-0.38", "metal": 1}


def dark_anodized(n):
    """Dark anodized aluminium (weapon/equipment housings): metal with a
    dark tinted reflectance, satin bead-blast finish."""
    albedo = (0.07, 0.075, 0.085)
    blast = soft(n, 200, 500, 31)
    col = colour_field(n, albedo, 32, amount=0.04)
    h = 0.5 + 0.5 * 0.2 * blast
    rough = 0.42 + 0.02 * blast + 0.03 * soft(n, 1, 4, 33)
    return col, h, rough, 1.0, 2.5, {"studs": 2, "albedo_lin": albedo, "roughness": "0.38-0.48", "metal": 1}


def matte_polymer(n):
    """Glass-filled tactical polymer: dark charcoal, fine stipple texture
    (moulded), rough but not chalky."""
    albedo = (0.035, 0.037, 0.04)
    stip = soft(n, 120, 360, 41)
    col = colour_field(n, albedo, 42, amount=0.05)
    h = 0.5 + 0.5 * 0.25 * stip
    rough = 0.68 + 0.04 * stip + 0.02 * soft(n, 1, 3, 43)
    return col, h, rough, 0.0, 4.0, {"studs": 2, "albedo_lin": albedo, "roughness": "0.62-0.74", "metal": 0}


def rubber(n):
    """Industrial rubber: near black, very rough, faint mould grain."""
    albedo = (0.022, 0.022, 0.024)
    grain = soft(n, 60, 200, 51)
    col = colour_field(n, albedo, 52, amount=0.06)
    h = 0.5 + 0.5 * 0.2 * grain
    rough = 0.9 + 0.025 * grain
    return col, h, rough, 0.0, 3.0, {"studs": 2, "albedo_lin": albedo, "roughness": "0.86-0.95", "metal": 0}


def tech_fabric(n):
    """Technical nylon (glove backs, straps): a real 2/2 twill weave in the
    height, slight colour from fibre direction, rough."""
    albedo = (0.06, 0.065, 0.06)
    y, x = np.mgrid[0:n, 0:n] / n
    threads = 96  # threads per tile
    u, v = x * threads, y * threads
    warp = np.sin(np.pi * u) ** 2
    weft = np.sin(np.pi * v) ** 2
    phase = (np.floor(u) + np.floor(v)) % 4 < 2  # twill offset
    h = np.where(phase, 0.55 + 0.4 * warp * 0.5, 0.45 + 0.4 * weft * 0.5)
    h = blur(h, 0.6)
    fuzz = soft(n, 40, 200, 61)
    col = colour_field(n, albedo, 62, amount=0.05) * (0.9 + 0.2 * h[..., None])
    rough = 0.84 + 0.04 * (1 - h) + 0.02 * fuzz
    return col, h, rough, 0.0, 5.0, {"studs": 1, "albedo_lin": albedo, "roughness": "0.80-0.90", "metal": 0}


def concrete(n):
    """Cast concrete: mid grey, aggregate pores and soft stains."""
    albedo = (0.24, 0.235, 0.225)
    stains = soft(n, 1, 5, 71)
    agg = soft(n, 30, 120, 72)
    pores = np.clip(soft(n, 150, 400, 73) - 2.2, 0, None)
    col = colour_field(n, albedo, 74, amount=0.04) * (1.0 + 0.05 * stains[..., None] + 0.03 * agg[..., None] - 0.25 * np.clip(pores, 0, 1)[..., None])
    h = 0.5 + 0.5 * (0.15 * agg - 0.6 * np.clip(pores, 0, 1))
    rough = 0.88 + 0.03 * agg
    return col, h, rough, 0.0, 5.0, {"studs": 8, "albedo_lin": albedo, "roughness": "0.82-0.95", "metal": 0}


# --------------------------------------------------------------------------
# Scanned families (Poly Haven, CC0). The scans bring real surface data
# (paint wear, rubber grain, weave, cast concrete) that noise cannot fake;
# their albedo is re-levelled to the calibrated value so every family sits
# at a physically sensible brightness under the same light.
# Source files: art_source/polyhaven/<id>_{Diffuse,nor_gl,Rough}.png
# (downloaded by Blender MCP on the art PC, not committed: see CALIBRATION.md).
# --------------------------------------------------------------------------

SCANS = os.environ.get("DL_SCANS", "/mnt/user-data/uploads/art_source/polyhaven")


def _load(scan, kind, n):
    im = Image.open(os.path.join(SCANS, f"{scan}_{kind}.png"))
    if im.mode in ("I;16", "I"):
        a = np.asarray(im, dtype=np.float64) / 65535.0
        im = Image.fromarray(np.clip(a * 255 + 0.5, 0, 255).astype(np.uint8), "L")
    elif kind != "Rough":
        im = im.convert("RGB")
    im = im.resize((n, n), Image.LANCZOS)
    return np.asarray(im, dtype=np.float64) / 255.0


def srgb_to_lin(x):
    return np.where(x <= 0.04045, x / 12.92, ((x + 0.055) / 1.055) ** 2.4)


def _scan(scan, n, albedo, detail=1.0, rough_range=None, recolour=False):
    """Scanned maps, albedo re-levelled to `albedo` (linear RGB mean).
    recolour: keep only the scan's luminance detail (relative to a blurred
    copy) on a flat target colour - used to turn a blue painted plate into
    off-white paint with the same wear pattern."""
    col = srgb_to_lin(_load(scan, "Diffuse", n))
    nrm = _load(scan, "nor_gl", n)
    rough = _load(scan, "Rough", n)
    if rough.ndim == 3:
        rough = rough[..., 0]
    lum = col @ np.array([0.2126, 0.7152, 0.0722])
    if recolour:
        rel = lum / (blur(lum, n / 64) + 1e-4)
        rel = 1.0 + detail * (np.clip(rel, 0.4, 1.6) - 1.0)
        out = np.asarray(albedo)[None, None, :] * rel[..., None]
    else:
        out = col * (np.asarray(albedo) / (col.reshape(-1, 3).mean(axis=0) + 1e-6))[None, None, :]
    if rough_range:
        lo, hi = rough_range
        r0, r1 = np.percentile(rough, 2), np.percentile(rough, 98)
        rough = lo + (np.clip(rough, r0, r1) - r0) / max(r1 - r0, 1e-6) * (hi - lo)
    return np.clip(out, 0, 1), nrm, rough


def painted_steel_scan(n):
    """Off-white paint with the real scuffs, abrasion and seam detail of
    Poly Haven 'blue_metal_plate' (Rob Tuytel, CC0), 2.5 m tile."""
    col, nrm, rough = _scan("blue_metal_plate", n, (0.50, 0.505, 0.49), detail=0.8, rough_range=(0.38, 0.62), recolour=True)
    return col, nrm, rough, 0.0, None, {"studs": 9, "albedo_lin": (0.50, 0.505, 0.49), "roughness": "0.38-0.62", "metal": 0, "source": "polyhaven:blue_metal_plate"}


def rubber_scan(n):
    col, nrm, rough = _scan("rubber_tiles", n, (0.025, 0.025, 0.027), rough_range=(0.82, 0.95))
    return col, nrm, rough, 0.0, None, {"studs": 7, "albedo_lin": (0.025, 0.025, 0.027), "roughness": "0.82-0.95", "metal": 0, "source": "polyhaven:rubber_tiles"}


def fabric_scan(n):
    col, nrm, rough = _scan("denim_fabric_05", n, (0.055, 0.058, 0.06), rough_range=(0.78, 0.92))
    return col, nrm, rough, 0.0, None, {"studs": 1, "albedo_lin": (0.055, 0.058, 0.06), "roughness": "0.78-0.92", "metal": 0, "source": "polyhaven:denim_fabric_05"}


def concrete_scan(n):
    col, nrm, rough = _scan("hangar_concrete_floor", n, (0.22, 0.215, 0.205), rough_range=(0.72, 0.95))
    return col, nrm, rough, 0.0, None, {"studs": 7, "albedo_lin": (0.22, 0.215, 0.205), "roughness": "0.72-0.95", "metal": 0, "source": "polyhaven:hangar_concrete_floor"}


FAMILIES = {
    "PaintedSteel": painted_steel_scan,
    "BrushedSteel": brushed_steel,
    "DarkAnodized": dark_anodized,
    "MattePolymer": matte_polymer,
    "Rubber": rubber_scan,
    "TechFabric": fabric_scan,
    "Concrete": concrete_scan,
}


def build(size):
    os.makedirs(OUT, exist_ok=True)
    meta = {}
    for name, fn in FAMILIES.items():
        col, h, rough, metal, strength, info = fn(size)
        if strength is not None:
            h = np.clip(h, 0, 1)
        Image.fromarray(srgb8(col), "RGB").save(os.path.join(OUT, f"{name}_Color.png"))
        normal = height_to_normal(h, strength) if strength is not None else grey8(h)
        Image.fromarray(normal, "RGB").save(os.path.join(OUT, f"{name}_Normal.png"))
        # roughness at half size and a tiny constant metalness map: they carry
        # little detail and keep the FBX (textures embedded) small
        rimg = Image.fromarray(grey8(np.clip(rough, 0, 1)), "L").resize((size // 2, size // 2), Image.LANCZOS)
        rimg.save(os.path.join(OUT, f"{name}_Roughness.png"))
        Image.fromarray(np.full((64, 64), grey8(np.float64(metal)), dtype=np.uint8), "L").save(os.path.join(OUT, f"{name}_Metalness.png"))
        c8 = srgb8(col).reshape(-1, 3)
        info = dict(info)
        info["srgb_mean"] = [round(float(v), 1) for v in c8.mean(axis=0)]
        info["roughness_mean"] = round(float(np.mean(rough)), 3)
        meta[name] = info
        print(f"[pbr] {name}: sRGB mean {info['srgb_mean']}, roughness {info['roughness_mean']}")
    with open(os.path.join(OUT, "families.json"), "w") as f:
        json.dump(meta, f, indent=2)
    return meta


if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("--size", type=int, default=2048)
    a = p.parse_args()
    build(a.size)
