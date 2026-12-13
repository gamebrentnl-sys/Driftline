"""
weapon_materials.py - material library, weapon palettes and wear profiles for
weapon pipeline v2 (spec 09 section 7).

Pure Python (no bpy, no numpy): imported by hardsurface.py / bake_maps.py
inside Blender and by texture_composer.py / weapon_metrics.py outside it.

Colours are sRGB 8-bit, exactly what ends up in the Color map. Metalness and
roughness are 0-1 (linear maps).

Every material has a small integer ID. The ID is baked from the HIGH poly
(bake_maps.py) and decoded per texel by the composer, so the low poly needs no
material slots: one texture set ("Gun") covers every textured part.

Fields
    id         integer ID baked into the ID map (1..31; 0 = nothing)
    base       base colour (sRGB 8-bit)
    metal      metalness 0-1
    rough      roughness 0-1
    breakup    "brushed" | "orange_peel" | "stipple" | "knurl" | "none"
    category   "neutral" | "accent" | "signal" | "emit" | "other"
               (used for the share targets of spec 09 section 4.5)
    paint      True if the surface is a paint/coating that can chip
    primer     colour revealed under chips/scratches (paint only)
    scratch    scratch density multiplier (paint high, anodised medium ...)
"""

# ---------------------------------------------------------------------------
# 7.1 Shared material library
# ---------------------------------------------------------------------------

LIBRARY = {
    "GunmetalAnodised": dict(
        base=(96, 100, 106), metal=0.5, rough=0.34, breakup="brushed", category="neutral",
        paint=True, primer=(92, 94, 98), scratch=0.6,
    ),
    "GraphitePaint": dict(
        base=(40, 42, 46), metal=0.0, rough=0.58, breakup="orange_peel", category="neutral",
        paint=True, primer=(70, 72, 74), scratch=1.0,
    ),
    "BlackPolymer": dict(
        base=(30, 31, 33), metal=0.0, rough=0.66, breakup="stipple", category="neutral",
        paint=False, primer=None, scratch=0.3,
    ),
    "Rubber": dict(
        base=(28, 28, 29), metal=0.0, rough=0.82, breakup="knurl", category="neutral",
        paint=False, primer=None, scratch=0.0,
    ),
    "BareSteel": dict(
        base=(170, 172, 176), metal=1.0, rough=0.32, breakup="brushed", category="neutral",
        paint=False, primer=None, scratch=0.8,
    ),
    "DarkSteel": dict(
        base=(88, 90, 92), metal=1.0, rough=0.55, breakup="stipple", category="neutral",
        paint=False, primer=None, scratch=0.6,
    ),
    "Brass": dict(
        base=(196, 160, 98), metal=1.0, rough=0.35, breakup="none", category="other",
        paint=False, primer=None, scratch=0.2,
    ),
    "StencilOffWhite": dict(
        base=(196, 192, 182), metal=0.0, rough=0.6, breakup="orange_peel", category="signal",
        paint=True, primer=None, scratch=0.5, stencil=True, stencil_wear=0.15,
    ),
    "Emit": dict(
        base=(230, 236, 240), metal=0.0, rough=0.4, breakup="none", category="emit",
        paint=False, primer=None, scratch=0.0, emissive=True,
    ),
    # Brand and signal paints (section 7.2). Kept in the shared table so every
    # weapon can reference them by name and IDs stay stable across guns.
    "VantaNavy": dict(
        base=(34, 44, 66), metal=0.0, rough=0.55, breakup="orange_peel", category="accent",
        paint=True, primer=(70, 72, 74), scratch=1.0,
    ),
    "VantaGold": dict(
        base=(196, 150, 52), metal=0.0, rough=0.5, breakup="orange_peel", category="signal",
        paint=True, primer=(70, 72, 74), scratch=1.0,
    ),
    "HalcyonBone": dict(
        base=(178, 174, 164), metal=0.0, rough=0.5, breakup="orange_peel", category="accent",
        paint=True, primer=(110, 108, 104), scratch=0.8,
    ),
    "HalcyonTeal": dict(
        base=(40, 120, 122), metal=0.0, rough=0.5, breakup="orange_peel", category="signal",
        paint=True, primer=(70, 72, 74), scratch=0.8,
    ),
    "HalcyonOrange": dict(
        base=(204, 96, 34), metal=0.0, rough=0.5, breakup="orange_peel", category="signal",
        paint=True, primer=(70, 72, 74), scratch=0.8,
    ),
    "BraskOxide": dict(
        base=(62, 60, 56), metal=0.9, rough=0.6, breakup="stipple", category="neutral",
        paint=False, primer=None, scratch=0.8,
    ),
    "BraskBronze": dict(
        base=(92, 66, 44), metal=0.0, rough=0.6, breakup="orange_peel", category="accent",
        paint=True, primer=(70, 66, 60), scratch=1.2,
    ),
    "BraskSafety": dict(
        base=(190, 150, 40), metal=0.0, rough=0.6, breakup="orange_peel", category="signal",
        paint=True, primer=(70, 66, 60), scratch=1.2,
    ),
    "BraskShellRed": dict(
        base=(120, 38, 30), metal=0.0, rough=0.55, breakup="stipple", category="signal",
        paint=False, primer=None, scratch=0.4,
    ),
}

# Stable IDs (never renumber: IDs end up in baked maps and reports).
_ORDER = [
    "GunmetalAnodised", "GraphitePaint", "BlackPolymer", "Rubber", "BareSteel", "DarkSteel",
    "Brass", "StencilOffWhite", "Emit", "VantaNavy", "VantaGold", "HalcyonBone", "HalcyonTeal",
    "HalcyonOrange", "BraskOxide", "BraskBronze", "BraskSafety", "BraskShellRed",
]
for _i, _name in enumerate(_ORDER, start=1):
    LIBRARY[_name]["id"] = _i
    LIBRARY[_name]["name"] = _name
    LIBRARY[_name].setdefault("stencil", False)
    LIBRARY[_name].setdefault("emissive", False)
    LIBRARY[_name].setdefault("stencil_wear", 0.0)
assert set(_ORDER) == set(LIBRARY), "every material needs a stable ID"

MAX_ID = 31  # IDs are baked as id / MAX_ID in a float channel
BY_ID = {m["id"]: m for m in LIBRARY.values()}

# Untextured looks (kept as flat Roblox materials, game drives colour).
UNTEXTURED = {"Glow", "Glass", "Lens"}


def material(name):
    return LIBRARY[name]


def id_of(name):
    return LIBRARY[name]["id"]


# ---------------------------------------------------------------------------
# Wear profiles (section 4.5 / 6.4). Chip targets are % of the painted area.
# ---------------------------------------------------------------------------

WEAR_PROFILES = {
    # Vanta Arms: maintained service rifle.
    "medium": dict(chip=0.03, dust=1.0, grime=1.0, scratch=1.0, polish=1.0),
    # Halcyon: clean, premium.
    "low": dict(chip=0.02, dust=0.5, grime=0.8, scratch=0.6, polish=0.8),
    # Brask: heavy, field-worn.
    "heavy": dict(chip=0.07, dust=2.0, grime=1.5, scratch=1.4, polish=1.2),
}

# Chip target window per profile (for the report: pass if inside, hard fail
# if above 2x the upper target, spec 09 section 4.5).
CHIP_TARGETS = {"medium": (0.02, 0.04), "low": (0.01, 0.03), "heavy": (0.05, 0.09)}

# ---------------------------------------------------------------------------
# 7.2 Weapon palettes. Builders map their parts onto these names.
# ---------------------------------------------------------------------------

PALETTES = {
    "Kestrel": dict(
        manufacturer="Vanta Arms",
        wear="medium",
        neutral=["GunmetalAnodised", "BlackPolymer", "DarkSteel", "Rubber", "BareSteel", "GraphitePaint"],
        accent=["VantaNavy"],
        signal=["VantaGold", "StencilOffWhite"],
        glow_color=(90, 200, 255),
    ),
    "Wisp": dict(
        manufacturer="Halcyon Dynamics",
        wear="low",
        neutral=["GraphitePaint", "BlackPolymer", "BareSteel", "Rubber", "GunmetalAnodised"],
        accent=["HalcyonBone"],
        signal=["HalcyonTeal", "HalcyonOrange", "StencilOffWhite"],
        glow_color=(150, 225, 240),
    ),
    "Breaker": dict(
        manufacturer="Brask Heavy Industries",
        wear="heavy",
        neutral=["BraskOxide", "BlackPolymer", "Rubber", "DarkSteel", "BareSteel"],
        accent=["BraskBronze"],
        signal=["BraskSafety", "BraskShellRed", "StencilOffWhite"],
        glow_color=(90, 200, 255),
    ),
    # Calibration receiver used to prove the pipeline (spec 09 section 6.6).
    "Calibration": dict(
        manufacturer="Vanta Arms",
        wear="medium",
        neutral=["GunmetalAnodised", "BlackPolymer", "DarkSteel", "Rubber", "BareSteel"],
        accent=["VantaNavy"],
        signal=["VantaGold", "StencilOffWhite"],
        glow_color=(90, 200, 255),
    ),
}

# Section 4.5 limits used by weapon_metrics.py and the build report.
LIMITS = dict(
    dielectric_floor=(26, 22),  # (target >=, hard fail <)
    dielectric_ceiling=(200, 240),  # (target <=, hard fail >), stencil paint exempt
    raw_metal=(150, 215, 120),  # (low, high, hard fail <) for metalness >= 0.9 bare metal
    neutral_share=(0.70, 0.60),
    accent_share=(0.08, 0.18, 0.22),
    signal_share=(0.01, 0.03, 0.04),
    emissive_share=(0.004, 0.012, 0.015),
    rough_spread=(0.30, 0.78),
    rough_material_min=0.05,
    distinct_materials=(6, 5),
)


def category_of(material_id):
    m = BY_ID.get(int(material_id))
    return m["category"] if m else None
