"""
signs.py - original signage for the benchmark facility (Pillow only).

Every sign is an RGBA PNG: alpha = printed ink, so the plate's own paint
shows around the print. Designs are original (no real-world brand, no
reference-game marks): the facility is "KELVIN-9", a flux research and
energy station run by the fictional "Halvard Grid Authority".
"""

import math
import os

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "build", "benchmark", "signs")

FONTS = [
    "/usr/share/fonts/truetype/dejavu/DejaVuSansCondensed-Bold.ttf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
    "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf",
]

INK = (24, 25, 28, 255)
ORANGE = (232, 118, 26, 255)
RED = (196, 38, 30, 255)
WHITE = (236, 238, 236, 255)
YELLOW = (240, 186, 30, 255)


def font(size):
    for f in FONTS:
        if os.path.exists(f):
            return ImageFont.truetype(f, size)
    return ImageFont.load_default()


def path(name):
    return os.path.join(OUT, f"{name}.png")


def _text(d, xy, s, size, fill, anchor="mm"):
    d.text(xy, s, font=font(size), fill=fill, anchor=anchor)


def warn_power(n=512):
    im = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    m = n * 0.06
    d.rectangle([m, m, n - m, n - m], outline=INK, width=int(n * 0.018))
    cx, top, base = n / 2, n * 0.14, n * 0.62
    w = (base - top) * 1.15
    d.polygon([(cx, top), (cx + w / 2, base), (cx - w / 2, base)], fill=YELLOW, outline=INK)
    d.line([(cx, top), (cx + w / 2, base), (cx - w / 2, base), (cx, top)], fill=INK, width=int(n * 0.022), joint="curve")
    s = n * 0.0011
    bolt = [(0, -95), (-40, 10), (-5, 10), (-25, 90), (40, -20), (5, -20), (25, -95)]
    d.polygon([(cx + x * s * 1.0, (top + base) / 2 + 20 * s + y * s) for x, y in bolt], fill=INK)
    _text(d, (cx, n * 0.73), "HIGH FLUX", int(n * 0.1), INK)
    _text(d, (cx, n * 0.85), "AUTHORISED CREW ONLY", int(n * 0.052), INK)
    return im


def warn_pressure(n=512):
    im = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    m = n * 0.06
    d.rectangle([m, m, n - m, n - m], outline=INK, width=int(n * 0.018))
    cx, cy, r = n / 2, n * 0.38, n * 0.22
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=RED)
    d.ellipse([cx - r * 0.72, cy - r * 0.72, cx + r * 0.72, cy + r * 0.72], fill=WHITE)
    for i in range(7):
        a = math.radians(210 - i * 40)
        d.line([(cx + math.cos(a) * r * 0.55, cy - math.sin(a) * r * 0.55), (cx + math.cos(a) * r * 0.68, cy - math.sin(a) * r * 0.68)], fill=INK, width=int(n * 0.012))
    a = math.radians(20)
    d.line([(cx, cy), (cx + math.cos(a) * r * 0.6, cy - math.sin(a) * r * 0.6)], fill=INK, width=int(n * 0.02))
    _text(d, (cx, n * 0.73), "PRESSURISED", int(n * 0.095), INK)
    _text(d, (cx, n * 0.85), "VENT BEFORE SERVICE", int(n * 0.055), INK)
    return im


def label(text, sub=None, w=1024, h=192, fg=WHITE, accent=ORANGE):
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, int(h * 0.18), h], fill=accent)
    _text(d, (int(h * 0.35), h * (0.42 if sub else 0.5)), text, int(h * (0.42 if sub else 0.55)), fg, anchor="lm")
    if sub:
        _text(d, (int(h * 0.35), h * 0.78), sub, int(h * 0.18), fg, anchor="lm")
    return im


def floor_arrow(n=512):
    im = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    col = (226, 214, 190, 235)
    for k in range(2):
        y0 = n * (0.22 + 0.3 * k)
        d.polygon([(n * 0.18, y0 + n * 0.22), (n * 0.5, y0), (n * 0.82, y0 + n * 0.22), (n * 0.82, y0 + n * 0.34), (n * 0.5, y0 + n * 0.12), (n * 0.18, y0 + n * 0.34)], fill=col)
    return im


def big_marking(text, w=1024, h=512, fg=WHITE):
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    _text(d, (w / 2, h / 2), text, int(h * 0.7), fg)
    return im


def stencil_band(text, w=2048, h=256):
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    _text(d, (w * 0.04, h / 2), text, int(h * 0.5), INK, anchor="lm")
    return im


SIGNS = {
    "warn_power": warn_power,
    "warn_pressure": warn_pressure,
    "label_aux": lambda: label("AUX POWER  C-2", "HALVARD GRID AUTHORITY  /  BUS 14"),
    "label_line": lambda: label("COOLANT L-04", "SUPPLY  >>  CORE 03", accent=(60, 150, 230, 255)),
    "label_core": lambda: label("CORE 03", "KELVIN-9 FLUX HALL", w=1024, h=256),
    "label_maint": lambda: label("MAINTENANCE", "BAY 2  /  SERVICE CREW", w=1024, h=256),
    "label_obs": lambda: label("OBSERVATION", "DECK 1", w=1024, h=256, accent=(60, 150, 230, 255)),
    "floor_arrow": floor_arrow,
    "mark_c3": lambda: big_marking("C3"),
    "mark_k9": lambda: big_marking("K-9"),
    "mark_02": lambda: big_marking("02", fg=(232, 118, 26, 255)),
    "stencil_core": lambda: stencil_band("RADIANT FIELD  -  KEEP 4 m CLEAR  -  CORE 03"),
}


def build_all():
    os.makedirs(OUT, exist_ok=True)
    for name, fn in SIGNS.items():
        p = path(name)
        if not os.path.exists(p):
            fn().save(p)


if __name__ == "__main__":
    for name in SIGNS:
        if os.path.exists(path(name)):
            os.remove(path(name))
    build_all()
    print("signs in", OUT)
