"""
materials.py - tileable PBR material library for the AAA visual benchmark.

Pure numpy + Pillow (no Blender). Every material is a periodic 1024 x 1024
tile: Color (sRGB), Normal (tangent space, OpenGL / Y+ like Blender bakes),
Roughness and Metalness (linear greyscale). `studs` is how many studs one
tile covers; envkit.py box-projects each part with that scale before the
module bake, so the detail keeps a real-world size on every module.

Noise is built in the frequency domain, so it tiles by construction. The
patterns (tread plate, rubber studs, grate, hazard bands) are authored
shapes, not random noise: noise is only used for subtle value and
roughness breakup.

Run:  python -I tools/benchmark/materials.py [--out build/benchmark/materials] [--size 1024]
"""

import argparse
import json
import os

import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))

# --------------------------------------------------------------------------
# Periodic noise and helpers
# --------------------------------------------------------------------------


def _rng(seed):
    return np.random.default_rng(seed)


def band_noise(n, lo, hi, seed, aniso=(1.0, 1.0)):
    """Periodic noise with energy between `lo` and `hi` cycles per tile,
    normalised to zero mean / unit std. aniso stretches frequencies (x, y):
    (1, 8) gives streaks along x (brushed metal)."""
    f = np.fft.fftfreq(n) * n
    fx, fy = np.meshgrid(f * aniso[0], f * aniso[1])
    r = np.sqrt(fx * fx + fy * fy)
    mask = np.exp(-0.5 * ((np.log2(np.maximum(r, 1e-6)) - np.log2((lo * hi) ** 0.5)) / max(0.35, np.log2(hi / lo) / 2.2)) ** 2)
    mask[0, 0] = 0
    white = _rng(seed).standard_normal((n, n))
    out = np.real(np.fft.ifft2(np.fft.fft2(white) * mask))
    return (out - out.mean()) / (out.std() + 1e-9)


def fbm(n, seed, octaves=((2, 4, 0.5), (4, 16, 0.3), (16, 64, 0.2))):
    acc = np.zeros((n, n))
    for i, (lo, hi, w) in enumerate(octaves):
        acc += w * band_noise(n, lo, hi, seed + i * 17)
    return acc / (acc.std() + 1e-9)


def blur(img, radius):
    """Periodic gaussian blur through the FFT (radius in pixels)."""
    if radius <= 0:
        return img
    n = img.shape[0]
    f = np.fft.fftfreq(n)
    fx, fy = np.meshgrid(f, f)
    g = np.exp(-2 * (np.pi * radius) ** 2 * (fx * fx + fy * fy))
    return np.real(np.fft.ifft2(np.fft.fft2(img) * g))


def height_to_normal(h, strength):
    """h in [0, 1] (per tile), strength = studs of relief over the tile scale.
    Periodic central differences. Returns uint8 RGB normal (OpenGL, Y+)."""
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5
    nx = -dx * strength
    ny = dy * strength  # image rows go down, tangent V goes up
    nz = np.ones_like(h)
    length = np.sqrt(nx * nx + ny * ny + nz * nz)
    n = np.stack([nx / length, ny / length, nz / length], axis=-1)
    return np.clip((n * 0.5 + 0.5) * 255 + 0.5, 0, 255).astype(np.uint8)


def srgb(rgb):
    return np.array(rgb, dtype=np.float64) / 255.0


def to_u8(x):
    return np.clip(x * 255 + 0.5, 0, 255).astype(np.uint8)


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def coords(n):
    u = (np.arange(n) + 0.5) / n
    return np.meshgrid(u, u)  # x (columns), y (rows), both 0..1


# --------------------------------------------------------------------------
# Material recipes. Each returns (color float HxWx3 in sRGB 0..1,
# height 0..1, roughness 0..1, metalness 0..1, normal strength)
# --------------------------------------------------------------------------


def painted(n, seed, base, rough=0.44, peel=0.06):
    """Factory paint on metal: faint large mottling, very fine orange peel,
    roughness breakup from handling. Deliberately quiet."""
    big = fbm(n, seed, ((1, 3, 0.7), (3, 8, 0.3)))
    fine = band_noise(n, 90, 240, seed + 5)
    col = srgb(base)[None, None, :] * (1 + 0.025 * big[..., None])
    r = rough + 0.05 * band_noise(n, 2, 10, seed + 9) + 0.02 * fine
    h = 0.5 + peel * fine * 0.08
    return col, h, r, np.zeros((n, n)), 3.0


def graphite(n, seed):
    """Dark structural metal: powder-coated graphite over steel, slight
    directional finish."""
    streak = band_noise(n, 8, 120, seed, aniso=(1.0, 10.0))
    big = fbm(n, seed + 3, ((1, 4, 1.0),))
    col = srgb((50, 53, 58))[None, None, :] * (1 + 0.035 * big[..., None] + 0.02 * streak[..., None])
    r = 0.5 + 0.06 * streak + 0.04 * big
    return col, 0.5 + 0.02 * streak, r, np.full((n, n), 0.55), 2.0


def brushed_steel(n, seed):
    streak = band_noise(n, 6, 300, seed, aniso=(1.0, 24.0))
    blot = fbm(n, seed + 1, ((1, 4, 1.0),))
    col = srgb((168, 171, 175))[None, None, :] * (1 + 0.05 * streak[..., None] + 0.03 * blot[..., None])
    r = 0.3 + 0.07 * streak + 0.05 * blot
    return col, 0.5 + 0.06 * streak, r, np.ones((n, n)), 1.5


def polymer(n, seed):
    grain = band_noise(n, 120, 400, seed)
    big = fbm(n, seed + 4, ((1, 4, 1.0),))
    col = srgb((33, 35, 38))[None, None, :] * (1 + 0.04 * big[..., None])
    return col, 0.5 + 0.25 * grain * 0.2, 0.72 + 0.04 * grain, np.zeros((n, n)), 4.0


def rubber_studs(n, seed, cells=12):
    """Anti-slip rubber: raised round studs on a square grid, slightly worn
    on top (lighter, smoother)."""
    x, y = coords(n)
    gx = (x * cells) % 1 - 0.5
    gy = (y * cells) % 1 - 0.5
    d = np.sqrt(gx * gx + gy * gy)
    stud = 1 - smoothstep(0.24, 0.3, d)
    wear = stud * smoothstep(0.6, 1.4, fbm(n, seed))
    col = srgb((28, 29, 30))[None, None, :] * (1 + 0.35 * wear[..., None])
    r = 0.9 - 0.2 * wear
    return col, 0.5 + 0.4 * stud, r, np.zeros((n, n)), 6.0


def tread_plate(n, seed, cells=8):
    """Diamond tread plate: alternating lens-shaped bosses at +-45 degrees.
    Bosses polished by foot traffic."""
    x, y = coords(n)
    h = np.zeros((n, n))
    for ox, oy, ang in ((0.0, 0.0, 1), (0.5, 0.5, -1)):
        gx = ((x * cells + ox) % 1) - 0.5
        gy = ((y * cells + oy) % 1) - 0.5
        a = (gx + ang * gy) / np.sqrt(2)
        b = (gx - ang * gy) / np.sqrt(2)
        lens = 1 - (a / 0.33) ** 2 - (b / 0.07) ** 2
        h = np.maximum(h, np.clip(lens, 0, 1) ** 0.5)
    polish = h * (0.5 + 0.5 * smoothstep(-0.5, 1.0, fbm(n, seed)))
    big = fbm(n, seed + 2, ((1, 4, 1.0),))
    col = srgb((92, 97, 104))[None, None, :] * (1 + 0.06 * big[..., None] + 0.25 * polish[..., None])
    r = 0.46 - 0.16 * polish + 0.05 * big
    return col, 0.5 + 0.45 * h, r, np.full((n, n), 0.9), 7.0


def floor_paint(n, seed):
    """Dark painted floor: scuffs, faint lighter traffic wear, no stone."""
    big = fbm(n, seed, ((1, 3, 0.6), (3, 12, 0.4)))
    scuff = np.clip(band_noise(n, 10, 60, seed + 3, aniso=(1.0, 5.0)) - 1.3, 0, None)
    col = srgb((64, 69, 76))[None, None, :] * (1 + 0.04 * big[..., None] + 0.18 * scuff[..., None])
    r = 0.6 + 0.06 * big - 0.12 * np.clip(scuff, 0, 1)
    return col, 0.5 + 0.01 * big, r, np.full((n, n), 0.15), 2.0


def grate(n, seed, bars=16):
    """Bar grating: bars along y with cross ties; the gaps are dark (the
    void below), so it reads as a grate without alpha."""
    x, y = coords(n)
    bx = np.abs(((x * bars) % 1) - 0.5)
    bar = 1 - smoothstep(0.16, 0.22, bx)
    ty = np.abs(((y * bars / 4) % 1) - 0.5)
    tie = 1 - smoothstep(0.03, 0.06, ty)
    metal = np.maximum(bar, tie * 0.85)
    big = fbm(n, seed, ((1, 4, 1.0),))
    col_metal = srgb((70, 75, 82))[None, None, :] * (1 + 0.05 * big[..., None])
    col_gap = srgb((9, 10, 12))[None, None, :]
    m = metal[..., None]
    col = col_metal * m + col_gap * (1 - m)
    r = 0.5 * metal + 0.9 * (1 - metal)
    return col, 0.08 + 0.84 * metal, r, 0.8 * metal, 9.0


def hazard(n, seed, stripes=4):
    """Original hazard banding: orange and graphite diagonals."""
    x, y = coords(n)
    s = ((x + y) * stripes) % 1
    band = smoothstep(0.48, 0.52, s) * (1 - smoothstep(0.98, 1.0, s)) + (1 - smoothstep(0.0, 0.02, s)) * 0
    wear = smoothstep(0.9, 1.8, fbm(n, seed))
    orange = srgb((214, 112, 30))
    dark = srgb((38, 40, 43))
    col = orange[None, None, :] * (1 - band[..., None]) + dark[None, None, :] * band[..., None]
    col = col * (1 - 0.25 * wear[..., None]) + srgb((120, 120, 118))[None, None, :] * 0.25 * wear[..., None]
    r = 0.45 + 0.2 * wear
    return col, 0.5, r, 0.3 * wear, 1.0


def louver(n, seed, slats=10):
    """Vent louvers: angled slats with dark gaps (used on grilles)."""
    x, y = coords(n)
    s = (y * slats) % 1
    slat = smoothstep(0.08, 0.2, s) * (1 - smoothstep(0.62, 0.72, s))
    h = np.where(s < 0.7, s / 0.7, 0) * slat
    col = srgb((58, 62, 68))[None, None, :] * (0.25 + 0.75 * slat[..., None]) * (1 + 0.4 * h[..., None])
    return col, h, 0.5 + 0.3 * (1 - slat), 0.7 * slat, 6.0


def concrete_dark(n, seed):
    """Only for hidden structure / sub-floor: dark, quiet."""
    big = fbm(n, seed)
    col = srgb((54, 56, 58))[None, None, :] * (1 + 0.08 * big[..., None])
    return col, 0.5 + 0.05 * big, 0.85, np.zeros((n, n)), 2.0


LIBRARY = {
    # name: (recipe, studs per tile)
    "PaintWhite": (lambda n: painted(n, 11, (204, 206, 202), rough=0.42), 8),
    "PaintLightGrey": (lambda n: painted(n, 12, (156, 161, 166), rough=0.46), 8),
    "PaintBlueGrey": (lambda n: painted(n, 13, (86, 100, 118), rough=0.48), 8),
    "PaintNavy": (lambda n: painted(n, 14, (42, 52, 72), rough=0.46), 8),
    "PaintOrange": (lambda n: painted(n, 15, (226, 116, 30), rough=0.42), 6),
    "PaintRed": (lambda n: painted(n, 16, (176, 40, 34), rough=0.44), 6),
    "Graphite": (lambda n: graphite(n, 21), 6),
    "Steel": (lambda n: brushed_steel(n, 31), 4),
    "Polymer": (lambda n: polymer(n, 41), 2),
    "Rubber": (lambda n: rubber_studs(n, 51), 3),
    "TreadPlate": (lambda n: tread_plate(n, 61), 4),
    "FloorPaint": (lambda n: floor_paint(n, 71), 8),
    "Grate": (lambda n: grate(n, 81), 4),
    "Hazard": (lambda n: hazard(n, 91), 4),
    "Louver": (lambda n: louver(n, 95), 2),
    "Underlay": (lambda n: concrete_dark(n, 99), 12),
}

# Materials whose top coat can chip to bare steel on edges.
PAINTED = {"PaintWhite", "PaintLightGrey", "PaintBlueGrey", "PaintNavy", "PaintOrange", "PaintRed", "Hazard", "Graphite"}


def build(out, size):
    os.makedirs(out, exist_ok=True)
    meta = []
    for name, (recipe, studs) in LIBRARY.items():
        col, h, r, m, strength = recipe(size)
        h, r, m = (np.broadcast_to(np.asarray(v, dtype=np.float64), (size, size)) for v in (h, r, m))
        d = os.path.join(out, name)
        os.makedirs(d, exist_ok=True)
        Image.fromarray(to_u8(np.clip(col, 0, 1))).save(os.path.join(d, f"{name}_Color.png"))
        Image.fromarray(height_to_normal(h, strength * size / 1024)).save(os.path.join(d, f"{name}_Normal.png"))
        Image.fromarray(to_u8(np.clip(r, 0.02, 1))).save(os.path.join(d, f"{name}_Roughness.png"))
        Image.fromarray(to_u8(np.clip(m, 0, 1))).save(os.path.join(d, f"{name}_Metalness.png"))
        meta.append({"name": name, "studsPerTile": studs, "painted": name in PAINTED})
        print(f"{name:<15} {studs:>3} studs/tile  color mean {np.mean(col) * 255:5.1f}  rough {np.mean(r):.2f}  metal {np.mean(m):.2f}")
    with open(os.path.join(out, "materials.json"), "w") as f:
        json.dump(meta, f, indent=2)


def contact_sheet(out, path):
    names = list(LIBRARY)
    tile = 192
    sheet = Image.new("RGB", (tile * 4, tile * len(names)), (20, 20, 20))
    for i, name in enumerate(names):
        for j, kind in enumerate(("Color", "Normal", "Roughness", "Metalness")):
            img = Image.open(os.path.join(out, name, f"{name}_{kind}.png")).convert("RGB").resize((tile, tile))
            sheet.paste(img, (j * tile, i * tile))
    sheet.save(path, quality=88)


if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("--out", default=os.path.join(ROOT, "build", "benchmark", "materials"))
    p.add_argument("--size", type=int, default=1024)
    p.add_argument("--sheet")
    a = p.parse_args()
    build(a.out, a.size)
    if a.sheet:
        contact_sheet(a.out, a.sheet)
