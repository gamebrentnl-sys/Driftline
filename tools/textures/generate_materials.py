"""
generate_materials.py - procedural, tileable PBR texture sets for Driftline's
material library (MaterialVariants in Studio).

Every material gets four 1024x1024 maps (Roblox SurfaceAppearance/MaterialVariant
conventions): <Name>_Color.png (sRGB base color), <Name>_Normal.png (tangent space,
OpenGL / Y+), <Name>_Roughness.png, <Name>_Metalness.png. All maps tile seamlessly:
every noise is made periodic (blurred white noise with wrap-around).

Run:  python tools/textures/generate_materials.py --out assets/textures [--size 1024] [--only Name]
Needs numpy, scipy, pillow.

The MATERIALS table at the bottom lists each material, the Roblox base material it
extends and how many studs one texture tile covers. tools/blender/build_material_swatches.py
turns these into one FBX for a single Studio import.
"""

import argparse
import json
import os

import numpy as np
from PIL import Image
from scipy import ndimage

RNG = np.random.default_rng(7)


# ---------------------------------------------------------------------------
# Tileable building blocks (all arrays are float32, shape (N, N), range ~0..1)
# ---------------------------------------------------------------------------


def noise(n, sigma, seed=None):
    rng = np.random.default_rng(seed) if seed is not None else RNG
    w = rng.standard_normal((n, n)).astype(np.float32)
    b = ndimage.gaussian_filter(w, sigma, mode="wrap")
    b -= b.min()
    return b / max(b.max(), 1e-6)


def fbm(n, base_sigma, octaves=4, seed=None, gain=0.5):
    total = np.zeros((n, n), np.float32)
    amp, norm = 1.0, 0.0
    for i in range(octaves):
        total += amp * noise(n, max(0.6, base_sigma / (2**i)), None if seed is None else seed + i)
        norm += amp
        amp *= gain
    return total / norm


def stretched_noise(n, sx, sy, seed=None):
    rng = np.random.default_rng(seed) if seed is not None else RNG
    w = rng.standard_normal((n, n)).astype(np.float32)
    b = ndimage.gaussian_filter(w, (sy, sx), mode="wrap")
    b -= b.min()
    return b / max(b.max(), 1e-6)


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def grid_distance(n, cells_x, cells_y, offset_rows=False):
    """Distance (pixels) to the nearest cell border of a grid of panels."""
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    cw, ch = n / cells_x, n / cells_y
    if offset_rows:
        row = np.floor(y / ch)
        x = x + (row % 2) * cw / 2
    fx = np.mod(x, cw)
    fy = np.mod(y, ch)
    dx = np.minimum(fx, cw - fx)
    dy = np.minimum(fy, ch - fy)
    return np.minimum(dx, dy), dx, dy


def scratches(n, count, length, seed):
    rng = np.random.default_rng(seed)
    img = np.zeros((n, n), np.float32)
    for _ in range(count):
        x0, y0 = rng.uniform(0, n, 2)
        angle = rng.uniform(0, np.pi)
        L = rng.uniform(length * 0.3, length)
        steps = int(L)
        xs = (x0 + np.cos(angle) * np.arange(steps)) % n
        ys = (y0 + np.sin(angle) * np.arange(steps)) % n
        img[ys.astype(int), xs.astype(int)] = rng.uniform(0.4, 1.0)
    return ndimage.gaussian_filter(img, 0.6, mode="wrap")


def rivets(n, cells_x, cells_y, inset, radius):
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    cw, ch = n / cells_x, n / cells_y
    fx = np.mod(x, cw)
    fy = np.mod(y, ch)
    h = np.zeros((n, n), np.float32)
    for cx in (inset, cw - inset):
        for cy in (inset, ch - inset):
            d = np.sqrt((fx - cx) ** 2 + (fy - cy) ** 2)
            h = np.maximum(h, np.clip(1 - (d / radius) ** 2, 0, 1) ** 0.5)
    return h


def normal_from_height(h, strength):
    # Periodic gradients; OpenGL convention (green = up in texture space).
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5
    nx = -dx * strength
    ny = dy * strength
    nz = np.ones_like(h)
    length = np.sqrt(nx * nx + ny * ny + nz * nz)
    return np.stack([nx / length, ny / length, nz / length], axis=-1)


def rgb(c):
    return np.array(c, np.float32) / 255.0


def mix(a, b, t):
    t = t[..., None] if a.ndim == 3 and t.ndim == 2 else t
    return a * (1 - t) + b * t


def solid(n, color):
    return np.broadcast_to(rgb(color), (n, n, 3)).copy()


# ---------------------------------------------------------------------------
# Materials. Each returns (color[N,N,3], height[N,N], roughness[N,N], metal[N,N])
# ---------------------------------------------------------------------------


def painted_panel(n, paint, seed, cells=(2, 2), wear_amount=1.0):
    """Painted steel wall panels: recessed seams, corner rivets, edge wear that
    exposes bare metal near seams, grime in the seams, fine scratches."""
    dist, _, _ = grid_distance(n, *cells)
    seam_w = n * 0.006
    seam = 1 - smoothstep(seam_w * 0.6, seam_w * 1.6, dist)  # 1 inside seam
    bevel = 1 - smoothstep(seam_w, seam_w * 4, dist)  # rounded panel edge
    riv = rivets(n, *cells, inset=n / cells[0] * 0.06, radius=n * 0.008)
    grain = fbm(n, 2, 3, seed)
    large = fbm(n, 60, 3, seed + 10)
    scr = scratches(n, 220, n * 0.05, seed + 20)

    height = 0.6 - seam * 0.6 - bevel * 0.08 + riv * 0.25 + grain * 0.02 + scr * -0.03

    # Wear: near panel edges, broken up by noise.
    edge_zone = 1 - smoothstep(seam_w * 1.2, seam_w * 7, dist)
    chip = fbm(n, 3, 3, seed + 30)
    wear = np.clip(smoothstep(0.55, 0.75, chip + edge_zone * 0.35) * edge_zone * wear_amount, 0, 1)
    wear = np.maximum(wear, scr * 0.8 * wear_amount)

    base = solid(n, paint)
    base = base * (0.94 + 0.08 * large[..., None]) * (0.98 + 0.04 * grain[..., None])
    metal_col = solid(n, (150, 154, 160)) * (0.85 + 0.2 * grain[..., None])
    color = mix(base, metal_col, wear)
    grime = smoothstep(0.0, 1.0, seam + bevel * 0.4) * (0.5 + 0.5 * large)
    color = color * (1 - 0.45 * grime[..., None])
    color = mix(color, solid(n, (90, 92, 98)), riv * 0.6)

    rough = 0.48 + 0.12 * large + 0.05 * grain - wear * 0.18 + grime * 0.15
    metal = np.clip(wear + riv * 0.8, 0, 1)
    return color, height, rough, metal


def brushed_aluminum(n, seed):
    streak = stretched_noise(n, 80, 0.7, seed)
    streak2 = stretched_noise(n, 25, 0.5, seed + 1)
    blotch = fbm(n, 40, 3, seed + 2)
    v = 0.62 + 0.1 * streak + 0.05 * streak2 - 0.04 * blotch
    color = np.stack([v * 0.97, v * 0.985, v], -1)
    height = streak * 0.3 + streak2 * 0.2
    rough = 0.32 + 0.1 * streak2 + 0.08 * blotch
    metal = np.ones((n, n), np.float32)
    return color, height, rough, metal


def raw_steel(n, seed):
    large = fbm(n, 50, 4, seed)
    grain = fbm(n, 1.5, 3, seed + 1)
    ox = smoothstep(0.55, 0.8, fbm(n, 18, 4, seed + 2))
    marks = stretched_noise(n, 60, 1.0, seed + 3)
    base = solid(n, (88, 90, 94)) * (0.8 + 0.35 * large[..., None])
    rust = solid(n, (92, 66, 50)) * (0.8 + 0.3 * grain[..., None])
    color = mix(base, rust, ox * 0.55)
    height = grain * 0.15 + marks * 0.2 + ox * 0.15
    rough = 0.45 + 0.15 * large + 0.3 * ox + 0.05 * marks
    metal = 1 - ox * 0.7
    return color, height, rough, metal


def tactical_polymer(n, seed):
    stipple = noise(n, 0.9, seed)
    large = fbm(n, 40, 3, seed + 1)
    color = solid(n, (40, 42, 46)) * (0.9 + 0.15 * large[..., None] + 0.06 * stipple[..., None])
    height = stipple * 0.6
    rough = 0.62 + 0.12 * stipple + 0.06 * large
    metal = np.zeros((n, n), np.float32)
    return color, height, rough, metal


def rubber(n, seed):
    fine = noise(n, 0.7, seed)
    large = fbm(n, 30, 3, seed + 1)
    color = solid(n, (30, 31, 33)) * (0.9 + 0.12 * large[..., None])
    height = fine * 0.4
    rough = 0.86 + 0.08 * fine
    return color, height, rough, np.zeros((n, n), np.float32)


def concrete(n, seed):
    large = fbm(n, 90, 4, seed)
    mid = fbm(n, 12, 4, seed + 1)
    fine = noise(n, 0.8, seed + 2)
    pores = smoothstep(0.78, 0.9, noise(n, 1.4, seed + 3))
    stains = smoothstep(0.6, 0.9, stretched_noise(n, 10, 40, seed + 4))  # faint vertical streaks
    base = solid(n, (150, 150, 146)) * (0.82 + 0.25 * large[..., None] + 0.08 * mid[..., None])
    color = base * (1 - 0.12 * stains[..., None]) * (1 - 0.35 * pores[..., None])
    color *= 0.96 + 0.08 * fine[..., None]
    height = mid * 0.4 + fine * 0.15 - pores * 0.5
    rough = 0.82 + 0.1 * fine - 0.05 * stains
    return color, height, rough, np.zeros((n, n), np.float32)


def tech_fabric(n, seed):
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    threads = 128
    wx = np.sin(x / n * threads * 2 * np.pi)
    wy = np.sin(y / n * threads * 2 * np.pi)
    checker = np.sign(np.sin(x / n * threads * np.pi) * np.sin(y / n * threads * np.pi))
    weave = np.where(checker > 0, np.abs(wx), np.abs(wy))
    dirt = fbm(n, 50, 3, seed)
    color = solid(n, (214, 216, 222)) * (0.82 + 0.2 * weave[..., None])  # neutral: tinted by Part.Color * (0.9 + 0.12 * dirt[..., None])
    height = weave
    rough = 0.82 + 0.08 * dirt
    return color, height, rough, np.zeros((n, n), np.float32)


def floor_plate(n, seed):
    """Sci-fi floor tiles: 2x2 tiles with bevelled edges, a grip pattern of
    raised short bars, worn paint on the bars, darker grime at the seams."""
    dist, _, _ = grid_distance(n, 2, 2)
    seam = 1 - smoothstep(n * 0.004, n * 0.008, dist)
    bevel = 1 - smoothstep(n * 0.008, n * 0.02, dist)
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    period = n / 32
    # alternating oriented short bars (classic grip plate, our own layout)
    cell = (np.floor(x / period) + np.floor(y / period)) % 2
    fx = np.mod(x, period) / period - 0.5
    fy = np.mod(y, period) / period - 0.5
    bar_a = (np.abs(fx) < 0.36) & (np.abs(fy) < 0.1)
    bar_b = (np.abs(fy) < 0.36) & (np.abs(fx) < 0.1)
    bars = np.where(cell > 0, bar_a, bar_b).astype(np.float32)
    bars = ndimage.gaussian_filter(bars, 0.8, mode="wrap")
    inner = smoothstep(n * 0.03, n * 0.04, dist)
    bars *= inner
    grain = fbm(n, 2, 3, seed)
    large = fbm(n, 70, 3, seed + 1)
    height = 0.6 - seam * 0.6 - bevel * 0.1 + bars * 0.35 + grain * 0.03
    base = solid(n, (70, 78, 98)) * (0.9 + 0.15 * large[..., None])
    worn = smoothstep(0.4, 0.8, bars * (0.6 + 0.6 * fbm(n, 4, 3, seed + 2)))
    color = mix(base, solid(n, (150, 156, 166)), worn * 0.8)
    color = color * (1 - 0.5 * seam[..., None] - 0.15 * bevel[..., None])
    rough = 0.55 + 0.15 * large - worn * 0.2 + seam * 0.2
    metal = np.clip(0.2 + worn * 0.7, 0, 1)
    return color, height, rough, metal


def rusted_metal(n, seed, paint=(46, 92, 150)):
    """Corrugated sheet metal, paint flaking into rust (weathered coastal)."""
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    ribs = 16
    corr = 0.5 + 0.5 * np.sin(x / n * ribs * 2 * np.pi)
    rust_mask = smoothstep(0.52, 0.66, fbm(n, 14, 5, seed) + 0.12 * stretched_noise(n, 3, 40, seed + 5))
    streaks = smoothstep(0.45, 0.9, stretched_noise(n, 2.5, 70, seed + 1))
    fine = noise(n, 0.8, seed + 2)
    large = fbm(n, 60, 3, seed + 3)
    paint_col = solid(n, paint) * (0.85 + 0.25 * large[..., None])
    paint_col = mix(paint_col, solid(n, (110, 72, 48)), streaks * 0.35)
    rust_col = mix(solid(n, (122, 62, 34)), solid(n, (70, 40, 28)), fbm(n, 3, 3, seed + 4)) * (0.85 + 0.25 * fine[..., None])
    color = mix(paint_col, rust_col, rust_mask)
    color *= (0.85 + 0.15 * corr)[..., None]
    height = corr * 0.8 + rust_mask * 0.08 + fine * 0.05
    rough = 0.5 + 0.4 * rust_mask + 0.05 * fine
    metal = np.zeros((n, n), np.float32)
    return color, height, rough, metal


def hazard(n, seed):
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    stripes = (np.mod((x + y) / n * 8, 1.0) < 0.5).astype(np.float32)
    stripes = ndimage.gaussian_filter(stripes, 0.8, mode="wrap")
    yellow = solid(n, (236, 178, 30))
    black = solid(n, (26, 26, 28))
    color = mix(black, yellow, stripes)
    wear = smoothstep(0.62, 0.8, fbm(n, 4, 4, seed))
    color = mix(color, solid(n, (120, 122, 126)), wear * 0.8)
    grime = fbm(n, 50, 3, seed + 1)
    color *= (0.85 + 0.15 * grime)[..., None]
    height = 0.5 + wear * -0.1 + noise(n, 1, seed + 2) * 0.05
    rough = 0.5 + 0.2 * grime - wear * 0.15
    metal = wear * 0.8
    return color, height, rough, metal


MATERIALS = {
    # name: (builder, base Roblox material, studs per tile, normal strength)
    "PaintedPanel": (lambda n: painted_panel(n, (232, 234, 238), 100), "Metal", 8, 6.0),  # near-white: tinted by Part.Color
    "PaintedPanelDark": (lambda n: painted_panel(n, (44, 52, 74), 200), "Metal", 8, 6.0),
    "PaintedPanelRed": (lambda n: painted_panel(n, (176, 52, 44), 300, (4, 1)), "Metal", 8, 6.0),
    "BrushedAluminum": (brushed_aluminum, "Metal", 4, 1.5),
    "RawSteel": (raw_steel, "Metal", 6, 2.0),
    "TacticalPolymer": (tactical_polymer, "Plastic", 2, 1.5),
    "Rubber": (rubber, "Plastic", 2, 1.0),
    "Concrete": (concrete, "Concrete", 12, 2.5),
    "TechFabric": (tech_fabric, "Fabric", 2, 1.5),
    "FloorPlate": (floor_plate, "DiamondPlate", 8, 7.0),
    "RustedMetal": (rusted_metal, "CorrodedMetal", 8, 6.0),
    "Hazard": (hazard, "Plastic", 4, 1.0),
}

# Per-material seeds keep builders deterministic.
_SEEDS = {name: i * 97 + 11 for i, name in enumerate(MATERIALS)}


def save(path, array, mode):
    if mode == "RGB":
        data = (np.clip(array, 0, 1) ** (1 / 1.0) * 255 + 0.5).astype(np.uint8)
        Image.fromarray(data, "RGB").save(path, optimize=True)
    else:
        data = (np.clip(array, 0, 1) * 255 + 0.5).astype(np.uint8)
        Image.fromarray(data, "L").save(path, optimize=True)


def build(name, n, out_dir):
    builder, base, studs, strength = MATERIALS[name]
    if builder in (brushed_aluminum, raw_steel, tactical_polymer, rubber, concrete, tech_fabric, floor_plate, rusted_metal, hazard):
        color, height, rough, metal = builder(n, _SEEDS[name])
    else:
        color, height, rough, metal = builder(n)
    normal = normal_from_height(height, strength * n / 1024 * 4)
    folder = os.path.join(out_dir, name)
    os.makedirs(folder, exist_ok=True)
    save(os.path.join(folder, f"{name}_Color.png"), color, "RGB")
    save(os.path.join(folder, f"{name}_Normal.png"), normal * 0.5 + 0.5, "RGB")
    save(os.path.join(folder, f"{name}_Roughness.png"), rough, "L")
    save(os.path.join(folder, f"{name}_Metalness.png"), metal, "L")
    return {"name": name, "baseMaterial": base, "studsPerTile": studs}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default="assets/textures")
    parser.add_argument("--size", type=int, default=1024)
    parser.add_argument("--only", default=None)
    args = parser.parse_args()
    manifest = []
    for name in MATERIALS:
        if args.only and name != args.only:
            continue
        manifest.append(build(name, args.size, args.out))
        print("built", name)
    if not args.only:
        with open(os.path.join(args.out, "materials.json"), "w") as f:
            json.dump(manifest, f, indent=2)


if __name__ == "__main__":
    main()
