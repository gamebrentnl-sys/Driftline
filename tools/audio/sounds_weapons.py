"""Weapon sounds: Kestrel AR, Wisp SMG, Breaker shotgun, shared tails and mechanics."""

from __future__ import annotations

import numpy as np

from dsp import (
    seeded,
    bandpass, env_exp, fade, highpass, lowpass, mix, modal, n_samples, pad_to, pink, reverb_ir,
    convolve, saturate, saw_sweep, sine_sweep, slapback, white, brown, sweep_filter, sine,
)


def click(rng, length=0.004, hp=2000):
    x = white(length, rng) * env_exp(length, length / 4)
    return highpass(x, hp)


def metal_clack(rng, base=900.0, decay=0.05, length=0.18, bright=1.0):
    """Short metallic mechanism hit: noise burst into a few inharmonic modes."""
    exc = white(0.003, rng) * env_exp(0.003, 0.001)
    exc = pad_to(exc, n_samples(length))
    ratios = [1.0, 1.58, 2.31, 3.17, 4.43]
    modes = [(base * r * rng.uniform(0.97, 1.03), decay * rng.uniform(0.7, 1.2) / (1 + i * 0.4),
              (1.0 / (1 + i)) * (bright if i > 1 else 1.0)) for i, r in enumerate(ratios)]
    body = modal(exc, modes)
    return body / (np.max(np.abs(body)) + 1e-9) + highpass(exc, 3000) * 0.5


def gun_shot(rng, *, sub_f=(75, 42), sub_len=0.12, sub_gain=1.0, crack_band=(1400, 5000),
             crack_len=0.05, crack_gain=0.8, zap=(1600, 380), zap_gain=0.25, zap_len=0.06,
             mech_base=1100, mech_gain=0.35, mech_delay=0.028, drive=2.5, body_len=0.09,
             body_band=(250, 1400), body_gain=0.7, room=0.18):
    """Layered close-up gunshot: transient, sub thump, body, crack, sci-fi zap, mechanism, room."""
    transient = click(rng, 0.003, 1500) * 1.2
    sub = sine_sweep(sub_f[0], sub_f[1], sub_len) * env_exp(sub_len, sub_len / 3.5)
    body = bandpass(white(body_len, rng), *body_band) * env_exp(body_len, body_len / 4)
    crack = bandpass(white(crack_len, rng), *crack_band) * env_exp(crack_len, crack_len / 5)
    zapped = saw_sweep(zap[0] * rng.uniform(0.96, 1.04), zap[1], zap_len) * env_exp(zap_len, zap_len / 3)
    zapped = lowpass(zapped, 6000)
    mech = metal_clack(rng, mech_base * rng.uniform(0.95, 1.05), 0.03, 0.12)
    shot = mix(
        (transient, 1.0, 0),
        (sub, sub_gain, 0),
        (body * 3, body_gain, 0.0005),
        (crack * 3, crack_gain, 0.0),
        (zapped, zap_gain, 0.001),
        (mech, mech_gain, mech_delay),
    )
    shot = saturate(shot, drive)
    if room > 0:
        ir = reverb_ir(0.25, 0.05, rng, brightness=5000, predelay=0.004)
        shot = convolve(shot, ir, wet=room)
    return fade(shot, 0.0002, 0.02)


def distant(shot, rng, lp=900, echoes=((0.22, 0.35), (0.48, 0.18))):
    """Far-away version: dark, softer attack, with terrain echoes."""
    x = lowpass(shot, lp, 2)
    x = highpass(x, 80)
    x = slapback(x, list(echoes), lp=lp * 0.7)
    return fade(x, 0.004, 0.08)


def tail(rng, outdoor: bool):
    if outdoor:
        length = 2.2
        x = brown(length, rng) * 0.6 + pink(length, rng) * 0.4
        x = lowpass(x, 1200) * env_exp(length, 0.45, attack=0.03)
        x = slapback(x, [(0.3, 0.4), (0.62, 0.25), (1.05, 0.12)], lp=700)
    else:
        length = 1.1
        burst = bandpass(white(0.02, rng), 300, 5000) * env_exp(0.02, 0.006)
        ir = reverb_ir(length, 0.22, rng, brightness=4500, predelay=0.006, early=14)
        x = convolve(burst, ir, wet=1.0, dry=0.0)
    return fade(x, 0.01, 0.15)


def mag_out(rng):
    return mix((metal_clack(rng, 1500, 0.03, 0.1), 1.0, 0),
               (bandpass(white(0.12, rng), 1500, 6000) * env_exp(0.12, 0.04) * 0.4, 1.0, 0.01),
               (metal_clack(rng, 700, 0.05, 0.16), 0.6, 0.08))


def mag_in(rng):
    return mix((bandpass(white(0.08, rng), 1200, 5000) * env_exp(0.08, 0.03) * 0.3, 1.0, 0),
               (metal_clack(rng, 600, 0.06, 0.2), 1.0, 0.06),
               (metal_clack(rng, 2100, 0.02, 0.08), 0.7, 0.085))


def charge(rng, base=1300):
    pull = mix((metal_clack(rng, base, 0.025, 0.1), 1.0, 0),
               (bandpass(white(0.09, rng), 2000, 7000) * env_exp(0.09, 0.04) * 0.35, 1.0, 0.01))
    release = metal_clack(rng, base * 0.7, 0.04, 0.15)
    return mix((pull, 1.0, 0), (release, 1.1, 0.16))


def pump(rng):
    back = mix((metal_clack(rng, 520, 0.06, 0.2), 1.0, 0),
               (bandpass(white(0.12, rng), 800, 4000) * env_exp(0.12, 0.05) * 0.5, 1.0, 0.0))
    fwd = mix((metal_clack(rng, 640, 0.05, 0.2), 1.1, 0),
              (sine_sweep(160, 90, 0.08) * env_exp(0.08, 0.02) * 0.4, 1.0, 0))
    return mix((back, 1.0, 0), (fwd, 1.0, 0.2))


def shell_insert(rng):
    return mix((metal_clack(rng, 1800, 0.015, 0.06), 0.5, 0),
               (metal_clack(rng, 480, 0.04, 0.15), 1.0, 0.04),
               (sine_sweep(220, 120, 0.05) * env_exp(0.05, 0.015) * 0.3, 1.0, 0.04))


def equip(rng):
    rustle = bandpass(pink(0.3, rng), 600, 4000) * np.sin(np.linspace(0, np.pi, n_samples(0.3))) ** 2
    return mix((rustle * 0.5, 1.0, 0), (metal_clack(rng, 900, 0.04, 0.18), 0.8, 0.12),
               (metal_clack(rng, 1700, 0.02, 0.1), 0.6, 0.2))


def dry_fire(rng):
    return mix((metal_clack(rng, 2600, 0.01, 0.06), 1.0, 0), (metal_clack(rng, 1100, 0.02, 0.08), 0.5, 0.004))


def fire_mode(rng):
    return mix((metal_clack(rng, 3000, 0.008, 0.05), 0.8, 0), (metal_clack(rng, 2200, 0.01, 0.05), 0.6, 0.05))


def kestrel_shot(rng):
    # Kestrel: mid-weight energy-assisted rifle. Punchy body, a clear rising-then-falling
    # coil "zap" as its signature, crisp mechanism.
    return gun_shot(rng, sub_f=(80, 44), sub_len=0.11, crack_band=(1600, 5200), zap=(1900, 420),
                    zap_gain=0.32, mech_base=1250, drive=2.4, body_band=(260, 1500))


def wisp_shot(rng):
    # Wisp: light SMG. Less low end, snappy top, short bright chirp, fast bolt.
    return gun_shot(rng, sub_f=(110, 70), sub_len=0.06, sub_gain=0.6, crack_band=(2500, 8000),
                    crack_len=0.035, crack_gain=1.0, zap=(3200, 1200), zap_gain=0.22, zap_len=0.035,
                    mech_base=2000, mech_gain=0.3, mech_delay=0.018, drive=2.0, body_len=0.05,
                    body_band=(400, 2200), body_gain=0.5, room=0.14)


def breaker_shot(rng):
    # Breaker: heavy pump shotgun. Long sub boom, wide noise blast, saturated, no zap.
    blast = gun_shot(rng, sub_f=(62, 34), sub_len=0.28, sub_gain=1.3, crack_band=(900, 4500),
                     crack_len=0.09, crack_gain=1.0, zap=(600, 200), zap_gain=0.05, zap_len=0.05,
                     mech_base=500, mech_gain=0.0, drive=3.5, body_len=0.18, body_band=(150, 1800),
                     body_gain=1.0, room=0.24)
    return blast


WEAPONS = {
    "Kestrel": {"shot": kestrel_shot, "reload": ["MagOut", "MagIn", "Charge"]},
    "Wisp": {"shot": wisp_shot, "reload": ["MagOut", "MagIn", "Charge"]},
    "Breaker": {"shot": breaker_shot, "reload": ["ShellInsert", "Pump"]},
}


def build(add):
    """add(name, category, signal, *, tier, target_db, loop=False, stereo=False)"""
    for weapon, spec in WEAPONS.items():
        variants = []
        for i in range(3):
            rng = seeded(weapon, "fire", i)
            shot = spec["shot"](rng)
            variants.append(shot)
            add(f"wpn_{weapon.lower()}_fire_{i + 1:02d}", "Weapons", shot, tier=1, target_db=-9)
        rng = seeded(weapon, "far")
        far_lp = 700 if weapon == "Breaker" else (1100 if weapon == "Wisp" else 900)
        add(f"wpn_{weapon.lower()}_far_01", "Weapons", distant(variants[0], rng, lp=far_lp), tier=1, target_db=-14)
        for part in spec["reload"]:
            rng = seeded(weapon, part)
            fn = {"MagOut": mag_out, "MagIn": mag_in, "Charge": charge, "ShellInsert": shell_insert,
                  "Pump": pump}[part]
            sig = charge(rng, 1300 if weapon == "Kestrel" else 1700) if part == "Charge" else fn(rng)
            add(f"wpn_{weapon.lower()}_{part.lower()}", "Weapons", sig, tier=1, target_db=-16)
    rng = np.random.default_rng(11)
    add("wpn_tail_outdoor", "Weapons", tail(rng, True), tier=1, target_db=-20)
    add("wpn_tail_indoor", "Weapons", tail(rng, False), tier=1, target_db=-20)
    add("wpn_equip", "Weapons", equip(rng), tier=1, target_db=-18)
    add("wpn_dryfire", "Weapons", dry_fire(rng), tier=1, target_db=-16)
    add("wpn_firemode", "Weapons", fire_mode(rng), tier=2, target_db=-18)
