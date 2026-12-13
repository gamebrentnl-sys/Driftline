"""Ability sounds, environment soundscapes and original music cues."""

from __future__ import annotations

import numpy as np

from dsp import (
    SR, bandpass, brown, convolve, env_adsr, env_exp, fade, fm, highpass, lowpass, make_loop, mix,
    modal, n_samples, pad_to, pink, reverb_ir, saturate, seeded, sine, sine_sweep, sweep_filter,
    t_axis, to_stereo, white, saw_sweep,
)
from sounds_weapons import metal_clack


# ── abilities ───────────────────────────────────────────────────────────────
# Kestrel's identity: controlled air. Every Kestrel sound is moving air shaped by
# filters, with a thin bright "turbine" tone underneath.

def air_whoosh(rng, length, f0, f1, q=2.5, swell=2.0):
    x = sweep_filter(pink(length, rng), f0, f1, q=q)
    shape = np.sin(np.linspace(0, np.pi, n_samples(length))) ** swell
    return x * shape


def turbine(length, f0, f1, gain=1.0):
    x = sine_sweep(f0, f1, length) + 0.4 * sine_sweep(f0 * 2.01, f1 * 2.01, length)
    return x * gain


def tailwind(rng):
    # Activation click, a short intake, then a fast directional push of air.
    intake = air_whoosh(rng, 0.12, 3000, 900, q=3, swell=1)
    push = air_whoosh(rng, 0.55, 500, 4200, q=1.8, swell=1.2)
    thump = sine_sweep(120, 55, 0.15) * env_exp(0.15, 0.04)
    whine = turbine(0.5, 900, 2600) * env_adsr(0.5, 0.05, 0.1, 0.4, 0.3) * 0.08
    click = metal_clack(rng, 2400, 0.01, 0.05)
    return mix((click, 0.5, 0), (intake, 0.6, 0), (thump, 0.8, 0.1), (push, 1.0, 0.08), (whine, 1.0, 0.1))


def crosswind_deploy(rng):
    unfold = mix((metal_clack(rng, 700, 0.04, 0.15), 1.0, 0), (metal_clack(rng, 950, 0.04, 0.15), 0.8, 0.12),
                 (metal_clack(rng, 1300, 0.03, 0.12), 0.7, 0.22))
    spin = air_whoosh(rng, 1.0, 300, 2400, q=3, swell=0.7) * np.linspace(0.2, 1, n_samples(1.0))
    rise = turbine(1.0, 200, 700) * np.linspace(0, 1, n_samples(1.0)) ** 2 * 0.12
    return mix((unfold, 1.0, 0), (spin, 0.8, 0.25), (rise, 1.0, 0.25))


def crosswind_loop(rng):
    length = 6.0
    t = t_axis(length)
    air = bandpass(pink(length, rng), 400, 3000)
    air *= 0.7 + 0.3 * np.sin(2 * np.pi * 2.0 * t)  # rotating vanes (2 Hz in a 6 s loop)
    hum = (np.sin(2 * np.pi * 90 * t) + 0.5 * np.sin(2 * np.pi * 180 * t) + 0.2 * np.sin(2 * np.pi * 271 * t)) * 0.15
    return make_loop(air + hum, 0.5)


def crosswind_pass(rng):
    return mix((air_whoosh(rng, 0.7, 250, 3500, q=1.5, swell=1.0), 1.0, 0),
               (sine_sweep(80, 160, 0.4) * env_adsr(0.4, 0.05, 0.1, 0.5, 0.2), 0.5, 0))


def sonar_throw(rng):
    return mix((air_whoosh(rng, 0.3, 1500, 600, q=2.5), 1.0, 0), (metal_clack(rng, 1900, 0.015, 0.06), 0.4, 0))


def sonar_ping(rng):
    ping = fm(1250, 1.5, 0.8, 1.4) * env_exp(1.4, 0.35, attack=0.002)
    ping = mix((ping, 1.0, 0), (ping * 0.5, 0.5, 0.25), (ping * 0.25, 0.4, 0.5))
    stick = metal_clack(rng, 1100, 0.03, 0.1)
    ir = reverb_ir(1.2, 0.3, rng, brightness=4000)
    return convolve(mix((stick, 0.6, 0), (ping, 0.6, 0.12)), ir, wet=0.25)


def tideline(rng):
    length = 3.0
    rumble = lowpass(brown(length, rng), 160) * env_adsr(length, 0.6, 0.5, 0.7, 1.4)
    wave = sweep_filter(pink(length, rng), 200, 2600, q=1.4) * env_adsr(length, 1.0, 0.4, 0.6, 1.3)
    tone_ = fm(220, 1.5, 0.6, length) * env_adsr(length, 0.8, 0.5, 0.4, 1.4) * 0.25
    return mix((rumble, 1.0, 0), (wave, 0.8, 0), (tone_, 1.0, 0))


def anchor_deploy(rng):
    slam = mix((sine_sweep(85, 38, 0.4) * env_exp(0.4, 0.1), 1.0, 0), (metal_clack(rng, 320, 0.12, 0.5), 0.8, 0),
               (bandpass(white(0.15, rng), 300, 3000) * env_exp(0.15, 0.04), 0.6, 0))
    servo = sine_sweep(300, 900, 0.5) * env_adsr(0.5, 0.05, 0.1, 0.6, 0.2) * 0.15
    return mix((saturate(slam, 2), 1.0, 0), (servo, 1.0, 0.3), (metal_clack(rng, 1400, 0.02, 0.08), 0.6, 0.78))


def anchor_loop(rng):
    length = 5.0
    t = t_axis(length)
    hum = sum(np.sin(2 * np.pi * f * t) * g for f, g in ((60, 1), (120, 0.6), (180, 0.3), (241, 0.15)))
    hum *= 0.9 + 0.1 * np.sin(2 * np.pi * 0.8 * t)
    return make_loop(hum * 0.3 + bandpass(pink(length, rng), 800, 2500) * 0.05, 0.5)


def breakwall_deploy(rng):
    rise = sweep_filter(pink(0.8, rng), 150, 2000, q=2) * np.linspace(0, 1, n_samples(0.8)) ** 1.5
    tone_ = saw_sweep(80, 160, 0.8) * np.linspace(0, 1, n_samples(0.8)) * 0.15
    slam = mix((sine_sweep(70, 32, 0.6) * env_exp(0.6, 0.15), 1.0, 0), (bandpass(white(0.3, rng), 200, 4000) * env_exp(0.3, 0.07), 0.7, 0))
    return mix((rise, 0.7, 0), (lowpass(tone_, 1200), 1.0, 0), (saturate(slam, 2.5), 1.0, 0.75))


def deployable_destroyed(rng):
    crunch = mix((bandpass(white(0.4, rng), 400, 7000) * env_exp(0.4, 0.08), 1.0, 0),
                 (metal_clack(rng, 600, 0.08, 0.3), 0.7, 0.02), (metal_clack(rng, 1100, 0.05, 0.2), 0.6, 0.07))
    power_down = sine_sweep(600, 60, 0.6) * env_exp(0.6, 0.2)
    return mix((saturate(crunch, 2), 1.0, 0), (power_down, 0.5, 0.03))


def ability_ready(rng):
    t1 = sine(1318.5, 0.25) * env_exp(0.25, 0.08)
    t2 = sine(1975.5, 0.35) * env_exp(0.35, 0.1)
    return mix((t1, 1.0, 0), (t2, 0.8, 0.07), (air_whoosh(rng, 0.2, 2000, 5000), 0.2, 0))


def ult_ready(rng):
    notes = (587.3, 880.0, 1174.7)
    out = mix(*[(fm(f, 2.0, 0.4, 0.7) * env_exp(0.7, 0.22, attack=0.003), 0.8, i * 0.09) for i, f in enumerate(notes)])
    ir = reverb_ir(1.2, 0.3, rng, brightness=6000)
    return convolve(out, ir, wet=0.3)


# ── environment ─────────────────────────────────────────────────────────────

def slow_lfo(length, rate, rng, depth=0.5):
    t = t_axis(length)
    return 1 - depth + depth * 0.5 * (1 + np.sin(2 * np.pi * rate * t + rng.uniform(0, 6.28)))


def surf(length, rng):
    # Waves every ~7-9 s: low noise swells.
    t = t_axis(length)
    x = lowpass(brown(length, rng) * 0.6 + pink(length, rng) * 0.4, 700)
    env = np.zeros_like(t)
    pos = 0.0
    while pos < length:
        period = rng.uniform(6.5, 9.0)
        center = pos + period * 0.4
        env += np.exp(-((t - center) ** 2) / (2 * (period * 0.2) ** 2))
        pos += period
    return x * (0.35 + env)


def wind(length, rng, lo=250, hi=1800, depth=0.6):
    x = bandpass(pink(length, rng), lo, hi)
    return x * slow_lfo(length, 0.07, rng, depth) * slow_lfo(length, 0.19, rng, 0.3)


def machine_hum(length, base, rng, harmonics=6, rough=0.0):
    t = t_axis(length)
    x = sum(np.sin(2 * np.pi * base * h * t * (1 + rng.uniform(-0.002, 0.002))) / h ** 1.2 for h in range(1, harmonics + 1))
    if rough > 0:
        x += bandpass(pink(length, rng), base * 2, base * 12) * rough
    return x * slow_lfo(length, 0.05, rng, 0.15)


def vent(length, rng):
    return bandpass(pink(length, rng), 300, 2500) * 0.8 + machine_hum(length, 120, rng, 4) * 0.15


def water_trickle(length, rng):
    out = np.zeros(n_samples(length))
    for _ in range(int(length * 60)):
        start = rng.integers(0, len(out) - n_samples(0.05))
        f = rng.uniform(700, 2200)
        b = sine_sweep(f, f * rng.uniform(1.3, 1.9), 0.03) * env_exp(0.03, 0.008) * rng.uniform(0.2, 1.0)
        out[start : start + len(b)] += b
    return bandpass(out, 500, 5000) + bandpass(pink(length, rng), 1500, 6000) * 0.15


def leaves(length, rng):
    x = bandpass(pink(length, rng), 2500, 9000)
    return x * slow_lfo(length, 0.11, rng, 0.8) ** 2


def bed(name, layers, rng, length=24.0):
    mono = sum(layer * gain for layer, gain in layers)
    st = to_stereo(mono, 0.7, rng)
    return make_loop(st, 2.0)


def soundscapes(add):
    L = 24.0
    r = seeded("tidewall")
    add("amb_tidewall_bed", "Environment", bed("tidewall", [
        (surf(L, r), 1.0), (wind(L, r, 300, 2200), 0.45), (machine_hum(L, 55, r, 8, 0.2), 0.12),
        (lowpass(brown(L, r), 90), 0.3)], r), tier=1, target_db=-28, loop=True, stereo=True)
    r = seeded("observatory")
    add("amb_observatory_bed", "Environment", bed("observatory", [
        (vent(L, r), 0.6), (machine_hum(L, 47, r, 5, 0.1), 0.18), (wind(L, r, 150, 900, 0.8), 0.25)], r),
        tier=1, target_db=-30, loop=True, stereo=True)
    r = seeded("glasshouse")
    add("amb_glasshouse_bed", "Environment", bed("glasshouse", [
        (machine_hum(L, 100, r, 4, 0.05), 0.12), (water_trickle(L, r), 0.35), (leaves(L, r), 0.18),
        (bandpass(pink(L, r), 200, 1200), 0.25)], r), tier=1, target_db=-30, loop=True, stereo=True)
    r = seeded("outdoor")
    add("amb_outdoor_bed", "Environment", bed("outdoor", [(wind(L, r, 200, 1500, 0.7), 1.0), (leaves(L, r), 0.15)], r),
        tier=1, target_db=-31, loop=True, stereo=True)
    r = seeded("interior")
    add("amb_interior_bed", "Environment", bed("interior", [(machine_hum(L, 60, r, 6, 0.05), 0.3),
        (bandpass(pink(L, r), 100, 600), 0.4)], r), tier=2, target_db=-33, loop=True, stereo=True)

    # Positional machine loops (mono, emitted from tagged parts).
    S = 8.0
    r = seeded("pump")
    t = t_axis(S)
    stroke = np.zeros(n_samples(S))
    for k in range(4):  # one pump stroke every 2 s
        hit = mix((sine_sweep(70, 40, 0.5) * env_exp(0.5, 0.12), 1.0, 0), (metal_clack(r, 260, 0.15, 0.6), 0.4, 0.02),
                  (bandpass(white(0.9, r), 300, 1500) * env_adsr(0.9, 0.2, 0.2, 0.4, 0.4), 0.25, 0.4))
        s0 = n_samples(k * 2.0)
        stroke[s0 : s0 + len(hit)] += hit[: len(stroke) - s0]
    add("amb_pump_loop", "Environment", make_loop(stroke + machine_hum(S, 50, r, 4) * 0.1, 0.3), tier=1, target_db=-20, loop=True)
    r = seeded("turbine")
    tur = machine_hum(S, 38, r, 10, 0.3) + bandpass(pink(S, r), 800, 3000) * 0.3 * (0.6 + 0.4 * np.sin(2 * np.pi * 1.5 * t))
    add("amb_turbine_loop", "Environment", make_loop(tur, 0.5), tier=1, target_db=-22, loop=True)
    r = seeded("vent")
    add("amb_vent_loop", "Environment", make_loop(vent(S, r), 0.5), tier=2, target_db=-24, loop=True)
    r = seeded("waterflow")
    add("amb_waterflow_loop", "Environment", make_loop(water_trickle(S, r) + bandpass(pink(S, r), 300, 3000) * 0.3, 0.5),
        tier=2, target_db=-24, loop=True)
    r = seeded("climate")
    add("amb_climate_loop", "Environment", make_loop(machine_hum(S, 75, r, 5, 0.25) + bandpass(pink(S, r), 600, 2500) * 0.2, 0.5),
        tier=2, target_db=-24, loop=True)
    r = seeded("generator")
    add("amb_generator_loop", "Environment", make_loop(saturate(machine_hum(S, 30, r, 12, 0.4), 1.5), 0.5),
        tier=2, target_db=-23, loop=True)

    # One-shot sweeteners played now and then at random spots around the listener.
    for i in range(2):
        r = seeded("creak", i)
        length = 1.4
        creak = sweep_filter(saw_sweep(rng_f := r.uniform(70, 110), rng_f * r.uniform(1.2, 1.6), length), 400, 1800, q=6)
        creak *= env_adsr(length, 0.2, 0.3, 0.6, 0.6)
        add(f"amb_creak_{i + 1:02d}", "Environment", creak, tier=2, target_db=-24)
    for i in range(2):
        r = seeded("clank", i)
        clank = mix((metal_clack(r, r.uniform(200, 350), 0.3, 1.2), 1.0, 0), (metal_clack(r, r.uniform(400, 600), 0.2, 0.8), 0.6, 0.25))
        add(f"amb_clank_{i + 1:02d}", "Environment", slap := lowpass(clank, 2500), tier=2, target_db=-24)
    r = seeded("gull-free-wave")
    add("amb_wave_crash", "Environment", lowpass(pink(3.0, r), 1500) * env_adsr(3.0, 0.4, 0.6, 0.5, 1.5), tier=2, target_db=-24)


# ── music (original, procedural) ────────────────────────────────────────────

def note_freq(midi):
    return 440.0 * 2 ** ((midi - 69) / 12)


def pad_voice(freq, length, rng, cutoff=1800):
    t = t_axis(length)
    x = np.zeros_like(t)
    for detune in (-0.006, 0.0, 0.0065):
        ph = (t * freq * (1 + detune) + rng.uniform(0, 1)) % 1.0
        x += 2 * ph - 1
    return lowpass(x / 3, cutoff, 2)


def chord_pad(chords, bar, rng, cutoff=1800):
    out = []
    for chord in chords:
        seg = sum(pad_voice(note_freq(n), bar, rng, cutoff) for n in chord) / len(chord)
        seg *= env_adsr(bar, 0.6, 0.4, 0.85, 0.7)
        out.append(seg)
    return np.concatenate(out)


def pluck(freq, length, decay=0.25):
    return fm(freq, 2.0, 1.2, length) * env_exp(length, decay, attack=0.002)


def arp(chords, bar, steps=8, octave=12):
    step = bar / steps
    out = []
    for chord in chords:
        for i in range(steps):
            n = chord[i % len(chord)] + octave
            out.append(pad_to(pluck(note_freq(n), step * 1.5, step * 0.6), n_samples(step)))
    return np.concatenate(out)


def music(add):
    # D minor flavour, our own progressions.
    prog_menu = [(50, 57, 62, 65), (46, 53, 58, 62), (48, 55, 60, 64), (45, 52, 57, 61)]
    bar = 4.0
    r = seeded("menu")
    pad = chord_pad(prog_menu * 2, bar, r)
    arpeggio = arp(prog_menu * 2, bar, steps=16, octave=12)
    bass = np.concatenate([sine(note_freq(c[0] - 12), bar) * env_adsr(bar, 0.05, 0.3, 0.7, 0.5) for c in prog_menu * 2])
    pulse = np.tile(pad_to(sine_sweep(70, 40, 0.18) * env_exp(0.18, 0.05), n_samples(bar / 4)), 32)
    mixed = pad * 0.5 + arpeggio * 0.18 + bass * 0.35 + pad_to(pulse, len(pad)) * 0.25
    st = convolve(to_stereo(mixed, 0.4, r), reverb_ir(3.0, 0.8, r, brightness=5000, stereo=True), wet=0.35)
    add("mus_main_menu", "Music", make_loop(st[: len(mixed) + n_samples(1.0)], 1.0), tier=2, target_db=-20, loop=True, stereo=True)

    r = seeded("lobby")
    prog_lobby = [(50, 57, 64, 69), (48, 55, 62, 67)]
    pad = chord_pad(prog_lobby * 3, 5.0, r, cutoff=1100)
    st = convolve(to_stereo(pad, 0.6, r), reverb_ir(4.0, 1.2, r, brightness=3500, stereo=True), wet=0.5)
    add("mus_lobby", "Music", make_loop(st[: len(pad) + n_samples(1.5)], 1.5), tier=2, target_db=-26, loop=True, stereo=True)

    r = seeded("intro")
    hits = mix(*[(saturate(sine_sweep(90, 38, 0.9) * env_exp(0.9, 0.25), 2), 1.0, k * 0.75) for k in range(4)])
    riser = sweep_filter(pink(3.0, r), 200, 5000, q=3) * np.linspace(0, 1, n_samples(3.0)) ** 2
    chord = chord_pad([(50, 57, 62, 69)], 3.0, r, cutoff=2500)
    intro = mix((hits, 0.8, 0), (riser, 0.4, 0), (chord, 0.6, 3.0), (saturate(sine_sweep(80, 30, 2.0) * env_exp(2.0, 0.5), 2), 1.0, 3.0))
    st = convolve(to_stereo(intro, 0.5, r), reverb_ir(2.5, 0.6, r, stereo=True), wet=0.3)
    add("mus_match_intro", "Music", fade(st, 0.01, 0.5), tier=2, target_db=-17, stereo=True)

    r = seeded("victory")
    notes = [62, 66, 69, 74]
    mel = mix(*[(pluck(note_freq(n + 12), 1.2, 0.4), 0.6, i * 0.22) for i, n in enumerate(notes)])
    chord = chord_pad([(50, 57, 62, 66)], 4.0, r, cutoff=3000)
    vic = mix((chord, 0.6, 0.6), (mel, 1.0, 0), (saturate(sine_sweep(100, 40, 1.0) * env_exp(1.0, 0.3), 2), 0.6, 0.66))
    st = convolve(to_stereo(vic, 0.5, r), reverb_ir(3.0, 0.8, r, stereo=True), wet=0.35)
    add("mus_victory", "Music", fade(st, 0.01, 0.8), tier=2, target_db=-17, stereo=True)

    r = seeded("defeat")
    notes = [62, 60, 57, 53]
    mel = mix(*[(pluck(note_freq(n), 1.5, 0.5), 0.6, i * 0.45) for i, n in enumerate(notes)])
    chord = chord_pad([(50, 53, 57, 60)], 5.0, r, cutoff=900)
    dft = mix((chord, 0.7, 0.3), (mel, 0.8, 0))
    st = convolve(to_stereo(dft, 0.5, r), reverb_ir(3.5, 1.0, r, brightness=3000, stereo=True), wet=0.4)
    add("mus_defeat", "Music", fade(st, 0.01, 1.0), tier=2, target_db=-19, stereo=True)


def build(add):
    add("ab_tailwind", "Abilities", tailwind(seeded("tw")), tier=1, target_db=-13)
    add("ab_crosswind_deploy", "Abilities", crosswind_deploy(seeded("cwd")), tier=1, target_db=-14)
    add("ab_crosswind_loop", "Abilities", crosswind_loop(seeded("cwl")), tier=1, target_db=-20, loop=True)
    add("ab_crosswind_pass", "Abilities", crosswind_pass(seeded("cwp")), tier=1, target_db=-13)
    add("ab_sonar_throw", "Abilities", sonar_throw(seeded("st")), tier=1, target_db=-16)
    add("ab_sonar_ping", "Abilities", sonar_ping(seeded("sp")), tier=1, target_db=-14)
    add("ab_tideline", "Abilities", tideline(seeded("tl")), tier=1, target_db=-13)
    add("ab_anchor_deploy", "Abilities", anchor_deploy(seeded("ad")), tier=1, target_db=-13)
    add("ab_anchor_loop", "Abilities", anchor_loop(seeded("al")), tier=2, target_db=-22, loop=True)
    add("ab_breakwall_deploy", "Abilities", breakwall_deploy(seeded("bw")), tier=1, target_db=-12)
    add("ab_deployable_destroyed", "Abilities", deployable_destroyed(seeded("dd")), tier=1, target_db=-13)
    add("ab_ready", "Abilities", ability_ready(seeded("ar")), tier=1, target_db=-20)
    add("ab_ult_ready", "Abilities", ult_ready(seeded("ur")), tier=1, target_db=-18)
    soundscapes(add)
    music(add)
