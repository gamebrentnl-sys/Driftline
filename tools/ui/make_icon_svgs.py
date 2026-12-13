#!/usr/bin/env python3
"""Writes the original Driftline HUD icon SVGs to assets/ui/icons/<id>.svg.

64-unit grid, 4 unit safe padding (live area 56), strokes 5 units with square
caps and miter joins, fills for silhouettes, one 45 degree cut as a motif.
All shapes are drawn here from scratch. Nothing is traced from another game.
Edit the shapes, run this, then run build_icon_atlas.py.
"""
import os

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "ui", "icons")


def S(d, w=5):
    return f'<path d="{d}" fill="none" stroke="#fff" stroke-width="{w}" stroke-linecap="square" stroke-linejoin="miter"/>'


def F(d):
    return f'<path d="{d}" fill="#fff"/>'


def C(cx, cy, r, w=5):
    return f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="none" stroke="#fff" stroke-width="{w}"/>'


def D(cx, cy, r):
    return f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="#fff"/>'


def R(x, y, w, h, sw=5):
    return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="none" stroke="#fff" stroke-width="{sw}" stroke-linejoin="miter"/>'


def FR(x, y, w, h):
    return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="#fff"/>'


ICONS = {
    # ── Abilities (one per ability id in Hud/Icons) ───────────────────────
    "Tailwind": S("M18 14 L34 32 L18 50") + S("M34 14 L50 32 L34 50") + S("M6 24 H16 M4 32 H14 M6 40 H16", 4),
    "CrosswindGate": S("M12 56 V20 L20 8 H44 L52 20 V56") + S("M20 36 C28 28 36 44 44 36", 4) + S("M6 46 H58 M50 38 L58 46 L50 54", 4),
    "Slipstream": S("M8 18 C20 10 28 26 40 18 C46 14 52 14 56 16") + S("M8 32 C20 24 28 40 40 32 C46 28 52 28 56 30") + S("M8 46 C20 38 28 54 40 46 C46 42 52 42 56 44"),
    "SonarDart": S("M8 56 L32 32") + S("M20 32 H32 V44") + C(36, 28, 10, 4) + C(36, 28, 20, 4),
    "Tideline": S("M6 22 C14 12 22 32 32 22 C42 12 50 32 58 22") + S("M6 42 C14 32 22 52 32 42 C42 32 50 52 58 42"),
    "LateralLine": S("M8 32 H56") + S("M16 20 L8 32 L16 44") + S("M28 20 V44 M42 20 V44", 4),
    "AnchorPost": S("M32 8 V50") + S("M20 18 H44") + S("M12 40 C12 52 24 56 32 56 C40 56 52 52 52 40") + S("M8 40 H16 M48 40 H56", 4),
    "Breakwall": FR(8, 36, 14, 20) + FR(25, 24, 14, 32) + FR(42, 12, 14, 44),
    "Ballast": F("M32 6 L52 24 V46 L44 56 H20 L12 46 V24 Z") + '<path d="M24 36 H40" stroke="#000" stroke-width="5"/>',
    "ability_unknown": S("M32 8 L56 32 L32 56 L8 32 Z"),
    # ── Weapons (original side silhouettes, muzzle to the right) ──────────
    "weapon_kestrel_ar": F("M4 26 H18 L22 22 H34 L38 26 H52 V30 H62 V34 H52 V38 H40 L36 52 H28 L30 40 H22 L18 46 H12 L14 38 H8 L4 34 Z"),
    "weapon_wisp_smg": F("M6 24 H24 L28 20 H40 L44 24 H56 V30 H62 V34 H56 V38 H46 L44 56 H36 L36 40 H26 L24 48 H16 L18 38 H10 Z"),
    "weapon_breaker_sg": F("M2 28 L10 24 H40 L44 28 H62 V34 H46 L40 38 H24 L18 46 H10 L14 36 L2 34 Z") + FR(30, 38, 8, 6),
    "weapon_fists": S("M18 26 H42 V42 H18 Z") + S("M24 26 V20 M32 26 V18 M40 26 V20", 4) + S("M42 34 H52", 4),
    "weapon_unknown": S("M8 36 H44 L52 28 H58") + S("M22 36 V50 H32 V36"),
    # ── Ammo ──────────────────────────────────────────────────────────────
    "ammo_light": F("M28 8 H36 V12 L38 16 V56 H26 V16 L28 12 Z"),
    "ammo_heavy": F("M26 8 H38 L40 16 V56 H24 V16 Z") + '<path d="M24 34 H40" stroke="#000" stroke-width="4"/>',
    "ammo_energy": F("M24 8 H40 V56 H24 Z") + '<path d="M36 16 L28 32 H36 L28 48" stroke="#000" stroke-width="4" fill="none" stroke-linejoin="miter"/>',
    "ammo_shell": F("M22 10 H42 V56 H22 Z") + '<path d="M22 44 H42" stroke="#000" stroke-width="4"/>',
    "ammo_long": F("M32 4 L40 18 V56 H24 V18 Z") + '<path d="M24 38 H40" stroke="#000" stroke-width="4"/>',
    # ── Consumables ───────────────────────────────────────────────────────
    "heal_patch": R(10, 14, 44, 36) + S("M32 22 V42 M22 32 H42"),
    "heal_fieldkit": R(8, 20, 48, 34) + S("M22 20 V12 H42 V20") + S("M32 28 V46 M23 37 H41"),
    "shield_cell": S("M32 6 L52 14 V32 C52 44 42 52 32 58 C22 52 12 44 12 32 V14 Z"),
    "shield_battery": F("M32 4 L56 14 V32 C56 46 44 54 32 60 C20 54 8 46 8 32 V14 Z") + '<path d="M36 16 L26 34 H38 L28 50" stroke="#000" stroke-width="5" fill="none"/>',
    "grenade_frag": S("M32 18 L44 24 V44 L32 56 L20 44 V24 Z") + S("M28 18 V10 H40") + S("M20 34 H44", 4),
    "grenade_generic": C(32, 38, 18) + S("M30 20 V10 H42") + S("M24 38 H40", 4),
    # ── Gear ──────────────────────────────────────────────────────────────
    "armor": S("M12 10 H24 L32 18 L40 10 H52 V34 L32 58 L12 34 Z"),
    "backpack": R(14, 18, 36, 38) + S("M22 18 V12 H42 V18") + S("M22 38 H42", 4),
    "tier_pip": F("M32 8 L56 32 L32 56 L8 32 Z"),
    # ── Status ────────────────────────────────────────────────────────────
    "kill": S("M14 14 L50 50 M50 14 L14 50") + S("M32 8 V16 M8 32 H16 M48 32 H56 M32 48 V56", 4),
    "knock": S("M10 32 H22 M42 32 H54 M32 10 V22 M32 42 V54", 5) + C(32, 32, 8, 5),
    "skull_squad": S("M14 30 C14 16 22 8 32 8 C42 8 50 16 50 30 V40 H42 V50 H22 V40 H14 Z") + D(24, 30, 4) + D(40, 30, 4),
    "downed": S("M8 44 H56") + S("M16 44 V30 L32 22 L48 30 V44") + D(32, 12, 4),
    "revive": S("M32 54 V22") + S("M20 34 L32 22 L44 34") + S("M16 12 H48", 4),
    "banner": FR(14, 6, 5, 52) + F("M19 10 H52 L44 22 L52 34 H19 Z"),
    "beacon": S("M32 54 V26") + C(32, 20, 6, 4) + S("M14 14 C10 24 14 34 20 38 M50 14 C54 24 50 34 44 38", 4) + S("M24 54 H40"),
    "disconnected": S("M8 48 H56") + S("M14 48 V36 M26 48 V28 M38 48 V20", 5) + S("M8 8 L56 56", 4),
    "ult_ready": F("M32 6 L58 32 L32 58 L6 32 Z") + '<path d="M32 18 L44 32 L32 46 L20 32 Z" fill="#000"/>',
    "shield_break": S("M32 6 L52 14 V32 C52 44 42 52 32 58 C22 52 12 44 12 32 V14 Z") + S("M32 14 L26 28 L38 36 L30 54", 4),
    "heal_incoming": S("M32 52 V18") + S("M18 30 L32 16 L46 30") + S("M16 56 H48", 4),
    # ── Match ─────────────────────────────────────────────────────────────
    "squads": D(18, 22, 6) + D(46, 22, 6) + D(32, 18, 7) + F("M8 52 V40 L16 32 H22 L26 36 H38 L42 32 H48 L56 40 V52 Z"),
    "players": D(32, 20, 9) + F("M12 56 V44 L22 34 H42 L52 44 V56 Z"),
    "ring": C(32, 32, 22) + S("M32 4 V12 M32 52 V60 M4 32 H12 M52 32 H60", 4),
    "ring_closing": C(32, 32, 24) + C(32, 32, 10, 4) + S("M8 8 L22 22 M56 8 L42 22", 4),
    "ring_damage": C(32, 32, 22) + S("M32 18 V36") + D(32, 46, 3),
    "dropship": F("M32 4 L50 24 L58 24 L58 32 L40 32 L40 44 L32 56 L24 44 L24 32 L6 32 L6 24 L14 24 Z"),
    "jumpmaster": F("M32 4 L40 26 H58 L44 40 L50 58 L32 46 L14 58 L20 40 L6 26 H24 Z"),
    "kill_leader": F("M8 46 L12 18 L24 30 L32 12 L40 30 L52 18 L56 46 Z") + FR(8, 50, 48, 6),
    # ── Pings ─────────────────────────────────────────────────────────────
    "ping_location": F("M32 4 C44 4 52 13 52 24 C52 38 32 60 32 60 C32 60 12 38 12 24 C12 13 20 4 32 4 Z") + '<circle cx="32" cy="24" r="7" fill="#000"/>',
    "ping_enemy": F("M32 6 L58 54 H6 Z") + '<path d="M32 22 V38" stroke="#000" stroke-width="5"/><circle cx="32" cy="46" r="3" fill="#000"/>',
    "ping_loot": R(10, 24, 44, 30) + S("M10 36 H54") + S("M24 24 V14 H40 V24"),
    "ping_danger": S("M32 6 L58 54 H6 Z") + S("M32 24 V38") + D(32, 46, 3),
    "ping_going": S("M10 32 H46") + S("M34 16 L50 32 L34 48"),
    "ping_defend": S("M32 6 L54 14 V32 C54 44 44 52 32 58 C20 52 10 44 10 32 V14 Z") + S("M22 32 L30 40 L44 24", 4),
    "ping_watch": S("M4 32 C14 16 24 12 32 12 C40 12 50 16 60 32 C50 48 40 52 32 52 C24 52 14 48 4 32 Z") + D(32, 32, 8),
    "ping_ack": S("M12 34 L26 48 L52 16"),
    # ── Input ─────────────────────────────────────────────────────────────
    "mouse_left": S("M16 6 H48 V40 C48 50 42 58 32 58 C22 58 16 50 16 40 Z") + F("M16 6 H32 V28 H16 Z"),
    "mouse_right": S("M16 6 H48 V40 C48 50 42 58 32 58 C22 58 16 50 16 40 Z") + F("M32 6 H48 V28 H32 Z"),
    "mouse_middle": S("M16 6 H48 V40 C48 50 42 58 32 58 C22 58 16 50 16 40 Z") + FR(28, 10, 8, 18),
    "mouse_wheel": S("M16 6 H48 V40 C48 50 42 58 32 58 C22 58 16 50 16 40 Z") + S("M32 12 V24", 5) + S("M26 20 L32 14 L38 20", 3),
    # ── UI ────────────────────────────────────────────────────────────────
    "chevron": S("M22 10 L44 32 L22 54"),
    "caret_down": S("M10 22 L32 44 L54 22"),
    "close": S("M12 12 L52 52 M52 12 L12 52"),
    "check": S("M10 34 L26 50 L54 14"),
    "lock": R(14, 28, 36, 28) + S("M22 28 V20 C22 12 42 12 42 20 V28"),
    # 9-slice source: a plate with a 8 px cut top-right corner (fill white; tint at runtime)
    "cut_corner_9slice": F("M4 4 H48 L60 16 V60 H4 Z"),
}


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, body in ICONS.items():
        svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64">{body}</svg>\n'
        with open(os.path.join(OUT, name + ".svg"), "w") as f:
            f.write(svg)
    print(len(ICONS), "icons written to", os.path.normpath(OUT))


if __name__ == "__main__":
    main()
