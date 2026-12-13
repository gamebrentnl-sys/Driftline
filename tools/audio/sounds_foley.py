"""Footsteps per surface, movement foley, combat feedback and interface sounds."""

from __future__ import annotations

import numpy as np

from dsp import (
    bandpass, env_exp, env_adsr, fade, highpass, lowpass, mix, modal, n_samples, pad_to, pink,
    brown, seeded, sine, sine_sweep, saturate, white, reverb_ir, convolve, fm, make_loop,
    sweep_filter, t_axis,
)


# ── footsteps ───────────────────────────────────────────────────────────────

def thud(rng, f=(110, 60), length=0.09, decay=0.025):
    return sine_sweep(f[0], f[1], length) * env_exp(length, decay)


def grit(rng, band, length, decay, density=1.0):
    x = bandpass(white(length, rng), *band) * env_exp(length, decay)
    if density < 1.0:
        mask = rng.random(len(x)) < density
        x = x * mask
    return x


def step_concrete(rng):
    heel = mix((thud(rng, (120, 70), 0.08, 0.018), 0.9, 0), (grit(rng, (900, 5000), 0.06, 0.012), 0.6, 0))
    toe = mix((thud(rng, (150, 90), 0.05, 0.01), 0.4, 0), (grit(rng, (1500, 7000), 0.08, 0.02, 0.4), 0.5, 0))
    return mix((heel, 1.0, 0), (toe, 0.8, rng.uniform(0.03, 0.05)))


def step_rock(rng):
    heel = mix((thud(rng, (100, 55), 0.08, 0.02), 0.9, 0), (grit(rng, (600, 4000), 0.09, 0.02, 0.6), 0.8, 0))
    return mix((heel, 1.0, 0), (grit(rng, (2000, 8000), 0.1, 0.03, 0.15), 0.6, 0.03))


def step_metal(rng):
    exc = pad_to(white(0.004, rng) * env_exp(0.004, 0.001), n_samples(0.3))
    base = rng.uniform(280, 360)
    ring = modal(exc, [(base, 0.09, 1.0), (base * 2.7, 0.06, 0.6), (base * 4.1, 0.04, 0.4),
                       (base * 6.3, 0.03, 0.25)])
    ring /= np.max(np.abs(ring)) + 1e-9
    heel = mix((thud(rng, (140, 80), 0.07, 0.015), 0.8, 0), (ring, 0.45, 0), (grit(rng, (2000, 7000), 0.03, 0.006), 0.4, 0))
    return mix((heel, 1.0, 0), (ring * 0.4, 0.5, rng.uniform(0.035, 0.05)))


def step_grating(rng):
    s = step_metal(rng)
    rattle = sum(pad_to(np.concatenate([np.zeros(n_samples(d)), grit(rng, (1500, 6000), 0.02, 0.004)]), n_samples(0.2))
                 for d in rng.uniform(0.005, 0.09, 6))
    return mix((s, 1.0, 0), (rattle, 0.5, 0)) * 1.0


def step_glass(rng):
    exc = pad_to(white(0.002, rng) * env_exp(0.002, 0.0005), n_samples(0.25))
    base = rng.uniform(1900, 2400)
    ring = modal(exc, [(base, 0.05, 1.0), (base * 1.93, 0.04, 0.6), (base * 2.87, 0.03, 0.4)])
    ring /= np.max(np.abs(ring)) + 1e-9
    return mix((thud(rng, (160, 100), 0.05, 0.01), 0.6, 0), (ring, 0.35, 0), (grit(rng, (3000, 10000), 0.02, 0.004), 0.5, 0),
               (ring * 0.6, 0.25, 0.04))


def step_dirt(rng):
    crunch = grit(rng, (400, 3500), 0.12, 0.035, 0.35)
    return mix((thud(rng, (90, 50), 0.08, 0.02), 0.7, 0), (crunch, 1.0, 0), (grit(rng, (300, 2500), 0.09, 0.03, 0.25), 0.7, 0.035))


def step_grass(rng):
    swish = bandpass(pink(0.18, rng), 1800, 7000) * env_adsr(0.18, 0.03, 0.05, 0.4, 0.1)
    return mix((thud(rng, (85, 50), 0.07, 0.02), 0.5, 0), (swish, 0.9, 0), (grit(rng, (500, 3000), 0.1, 0.03, 0.2), 0.4, 0.02))


def step_wood(rng):
    exc = pad_to(white(0.003, rng) * env_exp(0.003, 0.001), n_samples(0.2))
    base = rng.uniform(180, 230)
    body = modal(exc, [(base, 0.05, 1.0), (base * 2.3, 0.03, 0.5), (base * 3.9, 0.02, 0.3)])
    body /= np.max(np.abs(body)) + 1e-9
    return mix((body, 0.8, 0), (thud(rng, (120, 70), 0.06, 0.015), 0.6, 0), (body * 0.5, 0.6, 0.04))


def step_water(rng):
    splash = bandpass(white(0.25, rng), 600, 6000) * env_exp(0.25, 0.06, attack=0.01)
    bubbles = sum(pad_to(np.concatenate([np.zeros(n_samples(d)),
                                         sine_sweep(f, f * 1.6, 0.03) * env_exp(0.03, 0.01)]), n_samples(0.3))
                  for d, f in zip(rng.uniform(0.01, 0.2, 7), rng.uniform(500, 1400, 7)))
    return mix((splash, 1.0, 0), (bubbles, 0.25, 0), (thud(rng, (80, 50), 0.06, 0.02), 0.4, 0))


def step_rubber(rng):
    squeak = sine_sweep(1100, 1400, 0.04) * env_exp(0.04, 0.012) * 0.15
    return mix((thud(rng, (100, 65), 0.07, 0.02), 1.0, 0), (lowpass(grit(rng, (300, 2000), 0.05, 0.015), 1500), 0.4, 0),
               (squeak, 1.0, 0.02))


SURFACES = {
    "concrete": (step_concrete, 3, 1),
    "metal": (step_metal, 3, 1),
    "grating": (step_grating, 3, 1),
    "dirt": (step_dirt, 3, 1),
    "rock": (step_rock, 2, 2),
    "grass": (step_grass, 2, 1),
    "wood": (step_wood, 2, 2),
    "glass": (step_glass, 2, 2),
    "water": (step_water, 2, 2),
    "rubber": (step_rubber, 2, 2),
}


def jump(rng):
    push = mix((grit(rng, (400, 3000), 0.1, 0.03), 0.8, 0), (bandpass(pink(0.2, rng), 500, 3000) * env_adsr(0.2, 0.02, 0.05, 0.3, 0.12), 0.6, 0.01))
    gear = sum(pad_to(np.concatenate([np.zeros(n_samples(d)), grit(rng, (2500, 8000), 0.015, 0.003)]), n_samples(0.25))
               for d in rng.uniform(0.02, 0.18, 5))
    return mix((push, 1.0, 0), (gear, 0.3, 0))


def land(rng, hard: bool):
    if hard:
        body = mix((sine_sweep(90, 40, 0.25) * env_exp(0.25, 0.06), 1.0, 0), (grit(rng, (300, 4000), 0.2, 0.05), 0.8, 0))
        gear = sum(pad_to(np.concatenate([np.zeros(n_samples(d)), grit(rng, (2000, 7000), 0.02, 0.004)]), n_samples(0.35))
                   for d in rng.uniform(0.02, 0.25, 8))
        return saturate(mix((body, 1.0, 0), (gear, 0.4, 0.01)), 1.5)
    return mix((thud(rng, (110, 55), 0.12, 0.03), 1.0, 0), (grit(rng, (500, 4000), 0.1, 0.025), 0.6, 0))


def slide_loop(rng):
    x = bandpass(brown(4.0, rng) * 0.5 + pink(4.0, rng) * 0.5, 300, 4500)
    grain = grit(rng, (1500, 7000), 4.0, 100.0, 0.02)
    x = x + grain * 0.6
    x *= 1 + 0.15 * np.sin(2 * np.pi * 3.1 * t_axis(4.0))
    return make_loop(x, 0.6)


def mantle(rng):
    grab = mix((grit(rng, (600, 4000), 0.08, 0.02), 1.0, 0), (thud(rng, (130, 80), 0.05, 0.012), 0.6, 0))
    scuff = bandpass(pink(0.25, rng), 700, 5000) * env_adsr(0.25, 0.04, 0.05, 0.5, 0.12)
    return mix((grab, 1.0, 0), (scuff, 0.6, 0.08), (grab, 0.6, 0.22))


# ── combat feedback ─────────────────────────────────────────────────────────

def tone(freq, length, decay, rng=None, harm=((1, 1.0),)):
    t = t_axis(length)
    x = sum(np.sin(2 * np.pi * freq * h * t) * g for h, g in harm)
    return x * env_exp(length, decay, attack=0.001)


def hit_body(rng):
    return mix((tone(2300, 0.08, 0.018, harm=((1, 1), (2.01, 0.3))), 1.0, 0), (grit(rng, (3000, 9000), 0.01, 0.002), 0.4, 0))


def hit_head(rng):
    return mix((tone(3100, 0.16, 0.04, harm=((1, 1), (1.5, 0.5), (2.76, 0.3))), 1.0, 0),
               (tone(4650, 0.12, 0.03), 0.4, 0.01), (grit(rng, (4000, 12000), 0.01, 0.002), 0.5, 0))


def hit_shield(rng):
    sizzle = bandpass(white(0.09, rng), 3000, 9000) * env_exp(0.09, 0.02)
    return mix((tone(1700, 0.09, 0.02, harm=((1, 1), (2.4, 0.5))), 0.8, 0), (sizzle, 0.7, 0),
               (fm(1700, 3.5, 2.0, 0.06) * env_exp(0.06, 0.015), 0.3, 0))


def shield_break(rng):
    shards = sum(pad_to(np.concatenate([np.zeros(n_samples(d)), tone(f, 0.25, 0.05, harm=((1, 1), (2.3, 0.4)))]), n_samples(0.6))
                 for d, f in zip(rng.uniform(0, 0.12, 9), rng.uniform(2500, 6000, 9)))
    sweep = sine_sweep(1800, 220, 0.35) * env_exp(0.35, 0.12)
    burst = bandpass(white(0.3, rng), 2000, 10000) * env_exp(0.3, 0.06)
    return mix((burst, 0.6, 0), (shards, 0.25, 0), (sweep, 0.7, 0), (sine_sweep(120, 50, 0.2) * env_exp(0.2, 0.05), 0.6, 0))


def kill_confirm(rng):
    thump = sine_sweep(140, 45, 0.3) * env_exp(0.3, 0.08)
    chime = mix((tone(1320, 0.5, 0.15, harm=((1, 1), (2, 0.3))), 0.6, 0.02), (tone(1980, 0.5, 0.15), 0.5, 0.07))
    return mix((saturate(thump, 2), 1.0, 0), (chime, 0.7, 0), (grit(rng, (2000, 8000), 0.03, 0.006), 0.5, 0))


def damage_taken(rng):
    thud_ = sine_sweep(110, 45, 0.25) * env_exp(0.25, 0.06)
    whoosh = lowpass(pink(0.25, rng), 900) * env_exp(0.25, 0.07, attack=0.01)
    return mix((thud_, 1.0, 0), (whoosh, 0.7, 0), (grit(rng, (800, 3000), 0.03, 0.008), 0.4, 0))


def shield_break_self(rng):
    s = lowpass(shield_break(rng), 3500)
    drop = sine_sweep(600, 80, 0.5) * env_exp(0.5, 0.15)
    return mix((s, 0.9, 0), (drop, 0.6, 0))


def low_health_loop(rng):
    beat = mix((sine_sweep(70, 45, 0.15) * env_exp(0.15, 0.04), 1.0, 0), (sine_sweep(65, 42, 0.15) * env_exp(0.15, 0.04), 0.7, 0.22))
    bar = pad_to(beat, n_samples(1.0))
    loop = np.concatenate([bar, bar])
    return lowpass(loop, 300)


def denied(rng):
    return mix((tone(220, 0.09, 0.05, harm=((1, 1), (3, 0.3), (5, 0.15))), 1.0, 0),
               (tone(185, 0.12, 0.06, harm=((1, 1), (3, 0.3), (5, 0.15))), 1.0, 0.1))


# ── interface ───────────────────────────────────────────────────────────────

def ui_tick(freq, length=0.03, decay=0.006, rng=None):
    return mix((tone(freq, length, decay, harm=((1, 1), (2, 0.2))), 1.0, 0))


def ui_two(f1, f2, gap=0.06, decay=0.05):
    return mix((tone(f1, 0.18, decay, harm=((1, 1), (2, 0.25), (3, 0.1))), 1.0, 0),
               (tone(f2, 0.22, decay * 1.3, harm=((1, 1), (2, 0.25), (3, 0.1))), 1.0, gap))


def ui_whoosh(rng, length=0.35, up=True):
    x = pink(length, rng)
    x = sweep_filter(x, 400 if up else 3000, 3000 if up else 400, q=3)
    return x * np.sin(np.linspace(0, np.pi, len(x))) ** 2


def legend_select(rng):
    chord = sum(tone(f, 0.9, 0.3, harm=((1, 1), (2, 0.2))) for f in (293.7, 440.0, 587.3, 740.0)) / 3
    return mix((ui_whoosh(rng, 0.3), 0.6, 0), (chord, 0.9, 0.18), (grit(rng, (2000, 9000), 0.02, 0.004), 0.5, 0.18))


def match_start(rng):
    riser = sweep_filter(pink(1.2, rng), 200, 6000, q=4) * np.linspace(0, 1, n_samples(1.2)) ** 2
    hit = mix((sine_sweep(90, 35, 0.8) * env_exp(0.8, 0.2), 1.0, 0), (bandpass(white(0.4, rng), 200, 6000) * env_exp(0.4, 0.08), 0.5, 0))
    chord = sum(tone(f, 1.4, 0.5) for f in (146.8, 220.0, 293.7, 349.2)) / 3
    out = mix((riser, 0.5, 0), (saturate(hit, 2), 1.0, 1.2), (chord, 0.6, 1.2))
    ir = reverb_ir(1.5, 0.4, rng, brightness=6000)
    return convolve(out, ir, wet=0.3)


def build(add):
    for surface, (fn, count, tier) in SURFACES.items():
        for i in range(count):
            add(f"fs_{surface}_{i + 1:02d}", "Footsteps", fn(seeded("fs", surface, i)), tier=tier, target_db=-16)
    add("mv_jump", "Footsteps", jump(seeded("jump")), tier=1, target_db=-20)
    add("mv_land_soft", "Footsteps", land(seeded("land", 0), False), tier=1, target_db=-16)
    add("mv_land_hard", "Footsteps", land(seeded("land", 1), True), tier=1, target_db=-13)
    add("mv_slide_loop", "Footsteps", slide_loop(seeded("slide")), tier=1, target_db=-20, loop=True)
    add("mv_mantle", "Footsteps", mantle(seeded("mantle")), tier=2, target_db=-18)

    add("cb_hit_body", "Combat", hit_body(seeded("hb")), tier=1, target_db=-15)
    add("cb_hit_head", "Combat", hit_head(seeded("hh")), tier=1, target_db=-14)
    add("cb_hit_shield", "Combat", hit_shield(seeded("hs")), tier=1, target_db=-15)
    add("cb_shield_break", "Combat", shield_break(seeded("sb")), tier=1, target_db=-12)
    add("cb_kill", "Combat", kill_confirm(seeded("kill")), tier=1, target_db=-11)
    add("cb_damage_taken", "Combat", damage_taken(seeded("dmg")), tier=1, target_db=-14)
    add("cb_shield_break_self", "Combat", shield_break_self(seeded("sbs")), tier=2, target_db=-13)
    add("cb_low_health_loop", "Combat", low_health_loop(seeded("lh")), tier=2, target_db=-20, loop=True)
    add("cb_denied", "Combat", denied(seeded("deny")), tier=1, target_db=-18)

    add("ui_hover", "Interface", ui_tick(3400, 0.03, 0.005), tier=1, target_db=-26)
    add("ui_select", "Interface", mix((ui_tick(2200, 0.05, 0.01), 1.0, 0), (ui_tick(3300, 0.04, 0.008), 0.5, 0.012)), tier=1, target_db=-22)
    add("ui_confirm", "Interface", ui_two(880, 1318.5), tier=1, target_db=-21)
    add("ui_back", "Interface", ui_two(1046.5, 698.5), tier=1, target_db=-22)
    add("ui_tab", "Interface", mix((ui_tick(1600, 0.05, 0.012), 1.0, 0), (ui_whoosh(seeded("tab"), 0.12), 0.3, 0)), tier=2, target_db=-24)
    add("ui_slider", "Interface", ui_tick(2600, 0.02, 0.003), tier=2, target_db=-28)
    add("ui_legend_select", "Interface", legend_select(seeded("legend")), tier=1, target_db=-18, stereo=True)
    add("ui_weapon_select", "Interface", mix((ui_tick(1800, 0.06, 0.015), 1.0, 0), (ui_tick(900, 0.08, 0.02), 0.8, 0.03)), tier=2, target_db=-22)
    add("ui_notify", "Interface", ui_two(1174.7, 1568, gap=0.09, decay=0.12), tier=1, target_db=-22)
    add("ui_match_start", "Interface", match_start(seeded("ms")), tier=1, target_db=-15, stereo=True)
    add("ui_countdown", "Interface", tone(1046.5, 0.15, 0.05, harm=((1, 1), (2, 0.3))), tier=1, target_db=-20)
    add("ui_error", "Interface", denied(seeded("err")), tier=2, target_db=-22)
