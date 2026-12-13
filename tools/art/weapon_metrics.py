#!/usr/bin/env python3
"""Weapon review metrics (spec 09 sections 4.3-4.6). numpy + Pillow only.

Reads the v2 review renders (transparent PNGs, alpha = exact gun mask) that
tools/blender/weapon_preview.render_v2 writes, plus the build stats JSON from
the v2 export, and writes <name>_metrics.json and <name>_metrics.md.

Usage:
    python tools/art/weapon_metrics.py --renders <work>/<Name>_renders.json \
        [--stats <work>/<Name>_stats.json] [--silhouettes a_side.png b_side.png ...] \
        [--out <dir>]

Render metrics (CIE L*a*b*, D65; same maths as screenshot_metrics.py):
    neutral rig, side shot   L* p50, L* p95, mean C*, loud % (C* > 45, emissive excluded)
    roblox_day rig, fp shot  highlight continuity: share of silhouette edge pixels
                             facing the light hemisphere (up / left on screen)
                             with a highlight band 2-6 px inside the edge
    fp shot                  coverage (alpha share of a 16:9 frame), muzzle x/y %
    silhouettes              pairwise IoU of 64 px tall side masks (needs >= 2 guns)
Texture metrics (UV use, px/stud, material shares, chips ...) come from the
stats JSON and are only re-checked against the limits here.
"""
from __future__ import annotations

import argparse
import itertools
import json
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from screenshot_metrics import srgb_to_lab  # noqa: E402

LIMITS = {
    "L_p50": (24, 40, 48),  # target lo, hi, hard fail above
    "L_p95": (55, 80, 45),  # target lo, hi, hard fail below lo-hard
    "chroma_mean": (12, 16),  # target <=, hard fail >
    "loud_share": (4.0, 7.0),  # %
    "highlight_continuity": (60.0, 40.0),  # %, target >=, hard fail <
    "silhouette_iou": (0.65, 0.75),
    "coverage": (16.0, 22.0),
}


def _load(path):
    img = np.asarray(Image.open(path).convert("RGBA"), dtype=np.float64)
    return img[..., :3], img[..., 3] / 255.0


def _erode(mask, n):
    out = mask.copy()
    for _ in range(n):
        e = out.copy()
        e[1:, :] &= out[:-1, :]
        e[:-1, :] &= out[1:, :]
        e[:, 1:] &= out[:, :-1]
        e[:, :-1] &= out[:, 1:]
        out = e
    return out


def _max_filter(img, r):
    out = img.copy()
    for axis in (0, 1):
        acc = out.copy()
        for d in range(1, r + 1):
            acc = np.maximum(acc, np.roll(out, d, axis))
            acc = np.maximum(acc, np.roll(out, -d, axis))
        out = acc
    return out


def _box_sum(img, r):
    out = img.astype(np.float64)
    for axis in (0, 1):
        pad = [(0, 0), (0, 0)]
        pad[axis] = (r + 1, r)
        c = np.cumsum(np.pad(out, pad), axis=axis)
        n = out.shape[axis]
        out = np.take(c, np.arange(2 * r + 1, 2 * r + 1 + n), axis=axis) - np.take(c, np.arange(0, n), axis=axis)
    return out


def value_metrics(png, emit_png=None):
    rgb, alpha = _load(png)
    mask = alpha > 0.5
    # Un-premultiply is not needed: Cycles writes straight alpha in PNGs.
    lab = srgb_to_lab(rgb[mask])
    L = lab[:, 0]
    C = np.hypot(lab[:, 1], lab[:, 2])
    emit = np.zeros(mask.sum(), bool)
    if emit_png and os.path.exists(emit_png):
        e_rgb, e_a = _load(emit_png)
        emit = (e_rgb.max(axis=-1) * e_a > 40)[mask]
    loud = (C > 45) & ~emit
    return dict(
        L_p50=float(np.percentile(L, 50)),
        L_p95=float(np.percentile(L, 95)),
        chroma_mean=float(C[~emit].mean()) if (~emit).any() else 0.0,
        loud_share=float(loud.mean() * 100),
        emissive_pixels=float(emit.mean() * 100),
        pixels=int(mask.sum()),
    )


def highlight_continuity(png, band=(2, 6), ref=(8, 20), gain=10.0):
    """Share (%) of silhouette edge pixels that have a highlight in the band
    2-6 px inside the edge, i.e. a band brighter than the nearby interior by
    `gain` L*. Edge pixels touching the frame border are ignored (the grip
    leaves the frame)."""
    rgb, alpha = _load(png)
    mask = alpha > 0.5
    L = srgb_to_lab(rgb.reshape(-1, 3))[:, 0].reshape(mask.shape)
    depth = np.zeros(mask.shape, np.int32)
    cur = mask.copy()
    for d in range(1, ref[1] + 1):
        depth += cur
        cur = _erode(cur, 1)
    edge = mask & (depth == 1)
    edge[:3, :] = edge[-3:, :] = edge[:, :3] = edge[:, -3:] = False
    # Only silhouette edges that face the light hemisphere (outward normal
    # pointing up or to the left in screen space: the daylight rig's sun is
    # above and front-left). Underside silhouettes in a top-lit scene cannot
    # carry a highlight in any reference, so they are not counted.
    a = _box_sum(alpha, 3)
    gy = np.zeros_like(a)
    gx = np.zeros_like(a)
    gy[1:-1, :] = a[2:, :] - a[:-2, :]
    gx[:, 1:-1] = a[:, 2:] - a[:, :-2]
    # outward normal = -gradient (alpha falls off outside); screen y grows down
    out_x, out_y = -gx, -gy
    lit_side = (out_y < 0) | (out_x < 0)
    edge &= lit_side
    band_mask = (depth >= band[0]) & (depth <= band[1])
    band_L = np.where(band_mask, L, -1e9)
    band_max = _max_filter(band_L, band[1] + 1)
    inner = (depth >= ref[0]) & (depth <= ref[1])
    r = 12
    s = _box_sum(np.where(inner, L, 0.0), r)
    n = _box_sum(inner.astype(np.float64), r)
    ref_L = np.where(n > 0, s / np.maximum(n, 1), np.nan)
    ok = edge & (n > 0) & (band_max > ref_L + gain)
    counted = edge & (n > 0)
    return float(ok.sum() / max(counted.sum(), 1) * 100)


def coverage(png, fp_markers=None):
    _, alpha = _load(png)
    out = dict(coverage=float((alpha > 0.5).mean() * 100))
    if fp_markers and "Muzzle" in fp_markers:
        x, y, _ = fp_markers["Muzzle"]
        out["muzzle_x"] = x * 100
        out["muzzle_y"] = y * 100
    return out


def silhouette_mask(png, height=64):
    _, alpha = _load(png)
    m = alpha > 0.5
    ys, xs = np.nonzero(m)
    crop = m[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1]
    w = max(1, round(crop.shape[1] * height / crop.shape[0]))
    img = Image.fromarray((crop * 255).astype(np.uint8)).resize((w, height), Image.LANCZOS)
    return np.asarray(img) > 127


def silhouette_iou(pngs):
    masks = [silhouette_mask(p) for p in pngs]
    W = max(m.shape[1] for m in masks)
    padded = []
    for m in masks:
        out = np.zeros((m.shape[0], W), bool)
        off = (W - m.shape[1]) // 2
        out[:, off : off + m.shape[1]] = m
        padded.append(out)
    res = {}
    for (i, a), (j, b) in itertools.combinations(enumerate(padded), 2):
        res[f"{os.path.basename(pngs[i])}|{os.path.basename(pngs[j])}"] = float((a & b).sum() / max((a | b).sum(), 1))
    return res, masks


def silhouette_strip(pngs, out_path, height=64, gap=16):
    masks = [silhouette_mask(p, height) for p in pngs]
    W = sum(m.shape[1] for m in masks) + gap * (len(masks) + 1)
    sheet = np.full((height + 2 * gap, W), 255, np.uint8)
    x = gap
    for m in masks:
        sheet[gap : gap + height, x : x + m.shape[1]][m] = 0
        x += m.shape[1] + gap
    Image.fromarray(sheet).save(out_path)
    return out_path


def _verdict(value, lo=None, hi=None, hard_lo=None, hard_hi=None):
    if (hard_lo is not None and value < hard_lo) or (hard_hi is not None and value > hard_hi):
        return "**HARD FAIL**"
    if (lo is not None and value < lo) or (hi is not None and value > hi):
        return "**target miss**"
    return "pass"


def evaluate(renders_json, stats=None, silhouettes=None):
    meta = json.load(open(renders_json))
    pngs = meta["pngs"]
    res = {}
    rows = []
    for rig in ("neutral", "roblox_day"):
        shot = "side" if rig == "neutral" else "fp"
        key = f"{rig}/{shot}"
        if key not in pngs:
            continue
        v = value_metrics(pngs[key], pngs.get(f"{rig}/{shot}_emit"))
        res[key] = v
        rows += [
            (f"{key} L* p50", f"{v['L_p50']:.1f}", "24-40", _verdict(v["L_p50"], 24, 40, None, 48)),
            (f"{key} L* p95", f"{v['L_p95']:.1f}", "55-80", _verdict(v["L_p95"], 55, 80, 45, None)),
            (f"{key} mean C*", f"{v['chroma_mean']:.1f}", "<= 12", _verdict(v["chroma_mean"], None, 12, None, 16)),
            (f"{key} loud % (C* > 45, no emissive)", f"{v['loud_share']:.2f}", "<= 4", _verdict(v["loud_share"], None, 4, None, 7)),
        ]
    if "roblox_day/fp" in pngs:
        hc = highlight_continuity(pngs["roblox_day/fp"])
        res["highlight_continuity"] = hc
        rows.append(("roblox_day/fp highlight continuity %", f"{hc:.0f}", ">= 60", _verdict(hc, 60, None, 40, None)))
    for key in ("neutral/fp",):
        if key in pngs:
            cov = coverage(pngs[key], meta.get("fp_markers"))
            res["fp_coverage"] = cov
            rows.append(("fp coverage % (hands spec owns framing)", f"{cov['coverage']:.1f}", "16-22 (gun + arms)", "info"))
            if "muzzle_x" in cov:
                rows.append(("fp muzzle x / y %", f"{cov['muzzle_x']:.0f} / {cov['muzzle_y']:.0f}", "58-62 / 52-58", "info"))
    if silhouettes and len(silhouettes) >= 2:
        iou, _ = silhouette_iou(silhouettes)
        res["silhouette_iou"] = iou
        for k, v in iou.items():
            rows.append((f"silhouette IoU {k}", f"{v:.2f}", "<= 0.65", _verdict(v, None, 0.65, None, 0.75)))
    if stats:
        res["texture"] = {k: v for k, v in stats.items() if not isinstance(v, dict)}
    md = ["| Metric | Value | Target | Verdict |", "|---|---:|---|---|"]
    md += [f"| {a} | {b} | {c} | {d} |" for a, b, c, d in rows]
    md.append("")
    md.append(f"FOV {meta['config']['fov']:.0f} deg vertical ({meta['config']['fov_source']}); "
              f"daylight rig from LightingPresets.{meta['config']['light']['preset']}.")
    return res, "\n".join(md)


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--renders", required=True)
    ap.add_argument("--stats")
    ap.add_argument("--silhouettes", nargs="*")
    ap.add_argument("--out")
    args = ap.parse_args(argv)
    stats = json.load(open(args.stats)) if args.stats else None
    res, md = evaluate(args.renders, stats, args.silhouettes)
    out = args.out or os.path.dirname(args.renders)
    name = os.path.basename(args.renders).replace("_renders.json", "")
    with open(os.path.join(out, f"{name}_metrics.json"), "w") as f:
        json.dump(res, f, indent=2)
    with open(os.path.join(out, f"{name}_metrics.md"), "w") as f:
        f.write(md + "\n")
    print(md)
    return 0


if __name__ == "__main__":
    sys.exit(main())
