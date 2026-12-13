#!/usr/bin/env python3
"""Screenshot metrics for the visual art pass (docs/specs/visual-art-pass.md).

Measures value structure and saturation of a Studio screenshot so "does it look
more like the target" becomes numbers we can compare before/after.

Usage:
    python tools/art/screenshot_metrics.py shot1.png [shot2.jpg ...] [--region=NAME] [--sky] [--json]

Regions (fractions of the frame, chosen for the Driftline HUD layout at 16:9):
    hud     x 4%-78%,  y 9%-82%   (default: everything except HUD corners/bottom)
    world   x 4%-50%,  y 9%-60%   (environment only, left of and above the viewmodel)
    weapon  x 53%-80%, y 58%-98%  (first-person weapon)
    full    the whole frame (photo-mode captures with the HUD hidden)

Metrics (CIE L*a*b*, D65, from sRGB):
    L_p5 / L_p50 / L_p95   lightness percentiles (0-100)
    dark_share             % of pixels with L* < 20  (real shadow)
    bright_share           % of pixels with L* > 80  (highlights / lamps)
    mid_flat_share         % of pixels with 45 <= L* <= 75 (the "evenly lit" band)
    chroma_mean            mean C* (saturation-ish)
    loud_share             % of pixels with C* > 45 (loud colour)
    accent_hues            hue buckets (30 deg) that hold > 2% of loud pixels
    sky_share              (only with --sky) % of the whole frame that is bright blue-ish sky:
                           top half, L* > 60, chroma > 5, Lab hue 180-285, wide enough for saturated blue sky (Proving Yard target <= 35)
Requires Pillow and numpy.
"""
from __future__ import annotations

import json
import sys

import numpy as np
from PIL import Image


def srgb_to_lab(rgb: np.ndarray) -> np.ndarray:
    c = rgb / 255.0
    lin = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    m = np.array(
        [[0.4124564, 0.3575761, 0.1804375], [0.2126729, 0.7151522, 0.0721750], [0.0193339, 0.1191920, 0.9503041]]
    )
    xyz = lin @ m.T
    xyz /= np.array([0.95047, 1.0, 1.08883])
    e = 216 / 24389
    k = 24389 / 27
    f = np.where(xyz > e, np.cbrt(xyz), (k * xyz + 16) / 116)
    L = 116 * f[..., 1] - 16
    a = 500 * (f[..., 0] - f[..., 1])
    b = 200 * (f[..., 1] - f[..., 2])
    return np.stack([L, a, b], axis=-1)


REGIONS = {
    "hud": (0.04, 0.09, 0.78, 0.82),
    "world": (0.04, 0.09, 0.50, 0.60),
    "weapon": (0.53, 0.58, 0.80, 0.98),
    "full": (0.0, 0.0, 1.0, 1.0),
}


def measure(path: str, region: str = "hud", sky: bool = False) -> dict:
    img = Image.open(path).convert("RGB")
    w, h = img.size
    x0, y0, x1, y1 = REGIONS[region]
    img = img.crop((int(w * x0), int(h * y0), int(w * x1), int(h * y1)))
    img.thumbnail((640, 640))
    lab = srgb_to_lab(np.asarray(img, dtype=np.float64).reshape(-1, 3))
    L = lab[:, 0]
    C = np.hypot(lab[:, 1], lab[:, 2])
    hue = (np.degrees(np.arctan2(lab[:, 2], lab[:, 1])) + 360) % 360
    loud = C > 45
    buckets = {}
    if loud.any():
        counts = np.bincount((hue[loud] // 30).astype(int), minlength=12)
        for i, n in enumerate(counts):
            share = n / L.size * 100
            if share > 2:
                buckets[f"{i * 30}-{i * 30 + 30}"] = round(float(share), 1)
    result = {
        "file": path,
        "region": region,
        "L_p5": round(float(np.percentile(L, 5)), 1),
        "L_p50": round(float(np.percentile(L, 50)), 1),
        "L_p95": round(float(np.percentile(L, 95)), 1),
        "dark_share": round(float((L < 20).mean() * 100), 1),
        "bright_share": round(float((L > 80).mean() * 100), 1),
        "mid_flat_share": round(float(((L >= 45) & (L <= 75)).mean() * 100), 1),
        "chroma_mean": round(float(C.mean()), 1),
        "loud_share": round(float(loud.mean() * 100), 1),
        "accent_hues": buckets,
    }
    if sky:
        rows = int(np.ceil(img.size[1] / 2))
        top = np.zeros(L.size, dtype=bool)
        top[: rows * img.size[0]] = True
        is_sky = top & (L > 60) & (C > 5) & (hue >= 180) & (hue <= 285)
        result["sky_share"] = round(float(is_sky.mean() * 100), 1)
    return result


def main(argv: list[str]) -> int:
    files = [a for a in argv if not a.startswith("--")]
    if not files:
        print(__doc__)
        return 1
    region = "hud"
    for a in argv:
        if a.startswith("--region="):
            region = a.split("=", 1)[1]
    if region not in REGIONS:
        print(f"unknown region {region!r}; use one of {', '.join(REGIONS)}")
        return 1
    results = [measure(f, region, "--sky" in argv) for f in files]
    if "--json" in argv:
        print(json.dumps(results, indent=2))
    else:
        for r in results:
            print(r["file"])
            for k, v in r.items():
                if k != "file":
                    print(f"  {k:15} {v}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
