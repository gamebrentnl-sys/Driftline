"""
Small DSP toolkit for Driftline's procedural sound effects.

Everything here is our own synthesis (oscillators, filtered noise, modal
resonators, a feedback-delay reverb). No samples from other games or libraries
are used, so every generated file is original and safe to upload to Roblox.

All signals are float64 numpy arrays at SR. Mono arrays are 1-D, stereo arrays
are shape (n, 2).
"""

from __future__ import annotations

import numpy as np
from scipy import signal

SR = 48000


# ── basics ──────────────────────────────────────────────────────────────────

def n_samples(seconds: float) -> int:
    return max(1, int(round(seconds * SR)))


def t_axis(seconds: float) -> np.ndarray:
    return np.arange(n_samples(seconds)) / SR


def silence(seconds: float) -> np.ndarray:
    return np.zeros(n_samples(seconds))


def pad_to(x: np.ndarray, length: int) -> np.ndarray:
    if len(x) >= length:
        return x[:length]
    shape = (length - len(x),) + x.shape[1:]
    return np.concatenate([x, np.zeros(shape)])


def mix(*layers: tuple[np.ndarray, float, float]) -> np.ndarray:
    """mix((signal, gain, offset_seconds), ...) into one buffer."""
    end = 0
    for sig, _, offset in layers:
        end = max(end, n_samples(offset) + len(sig) if offset > 0 else len(sig))
    out = np.zeros(end)
    for sig, gain, offset in layers:
        start = n_samples(offset) if offset > 0 else 0
        # A short fade on every layer's end: layers are often cut-off envelopes,
        # and a hard stop is an audible click.
        tail = min(len(sig) // 4, n_samples(0.006))
        if tail > 1:
            sig = sig.copy()
            sig[-tail:] *= np.linspace(1, 0, tail)
        out[start : start + len(sig)] += sig * gain
    return out


# ── sources ─────────────────────────────────────────────────────────────────

def white(seconds: float, rng: np.random.Generator) -> np.ndarray:
    return rng.uniform(-1, 1, n_samples(seconds))


def pink(seconds: float, rng: np.random.Generator) -> np.ndarray:
    # Voss-McCartney approximation via filtering white noise.
    b = [0.049922035, -0.095993537, 0.050612699, -0.004408786]
    a = [1, -2.494956002, 2.017265875, -0.522189400]
    x = signal.lfilter(b, a, white(seconds, rng))
    return x / (np.max(np.abs(x)) + 1e-9)


def brown(seconds: float, rng: np.random.Generator) -> np.ndarray:
    x = np.cumsum(white(seconds, rng))
    x = signal.lfilter([1, -1], [1, -0.995], x)  # DC block
    return x / (np.max(np.abs(x)) + 1e-9)


def sweep_phase(f0: float, f1: float, seconds: float, curve: str = "exp") -> np.ndarray:
    n = n_samples(seconds)
    if curve == "exp":
        f = f0 * (f1 / f0) ** (np.arange(n) / max(1, n - 1))
    else:
        f = np.linspace(f0, f1, n)
    return 2 * np.pi * np.cumsum(f) / SR


def sine_sweep(f0: float, f1: float, seconds: float, curve: str = "exp") -> np.ndarray:
    return np.sin(sweep_phase(f0, f1, seconds, curve))


def saw_sweep(f0: float, f1: float, seconds: float) -> np.ndarray:
    ph = sweep_phase(f0, f1, seconds) / (2 * np.pi)
    return 2 * (ph % 1.0) - 1


def square(freq: float, seconds: float, duty: float = 0.5) -> np.ndarray:
    ph = (t_axis(seconds) * freq) % 1.0
    return np.where(ph < duty, 1.0, -1.0)


def sine(freq: float, seconds: float, phase: float = 0.0) -> np.ndarray:
    return np.sin(2 * np.pi * freq * t_axis(seconds) + phase)


def fm(carrier: float, ratio: float, index: float, seconds: float) -> np.ndarray:
    t = t_axis(seconds)
    mod = np.sin(2 * np.pi * carrier * ratio * t) * index
    return np.sin(2 * np.pi * carrier * t + mod)


# ── envelopes ───────────────────────────────────────────────────────────────

def env_exp(seconds: float, decay: float, attack: float = 0.0005) -> np.ndarray:
    """Fast attack, exponential decay with time constant `decay` seconds."""
    t = t_axis(seconds)
    env = np.exp(-t / max(decay, 1e-5))
    if attack > 0:
        env *= np.clip(t / attack, 0, 1)
    return env


def env_adsr(seconds: float, a: float, d: float, s: float, r: float) -> np.ndarray:
    n = n_samples(seconds)
    t = np.arange(n) / SR
    env = np.ones(n) * s
    env[t < a] = t[t < a] / max(a, 1e-5)
    mask = (t >= a) & (t < a + d)
    env[mask] = 1 - (1 - s) * (t[mask] - a) / max(d, 1e-5)
    rel_start = seconds - r
    mask = t >= rel_start
    env[mask] *= np.clip(1 - (t[mask] - rel_start) / max(r, 1e-5), 0, 1)
    return env


def fade(x: np.ndarray, fade_in: float = 0.002, fade_out: float = 0.01) -> np.ndarray:
    x = x.copy()
    a, b = n_samples(fade_in), n_samples(fade_out)
    if a > 1:
        ramp = np.linspace(0, 1, a)
        x[:a] *= ramp if x.ndim == 1 else ramp[:, None]
    if b > 1:
        ramp = np.linspace(1, 0, b)
        x[-b:] *= ramp if x.ndim == 1 else ramp[:, None]
    return x


# ── filters ─────────────────────────────────────────────────────────────────

def _sos(kind: str, freq, order: int = 2):
    nyq = SR / 2
    if isinstance(freq, (tuple, list)):
        wn = [min(max(f / nyq, 1e-4), 0.999) for f in freq]
    else:
        wn = min(max(freq / nyq, 1e-4), 0.999)
    return signal.butter(order, wn, btype=kind, output="sos")


def lowpass(x: np.ndarray, freq: float, order: int = 2) -> np.ndarray:
    return signal.sosfilt(_sos("lowpass", freq, order), x, axis=0)


def highpass(x: np.ndarray, freq: float, order: int = 2) -> np.ndarray:
    return signal.sosfilt(_sos("highpass", freq, order), x, axis=0)


def bandpass(x: np.ndarray, lo: float, hi: float, order: int = 2) -> np.ndarray:
    return signal.sosfilt(_sos("bandpass", (lo, hi), order), x, axis=0)


def sweep_filter(x: np.ndarray, f_start: float, f_end: float, q: float = 2.0, kind: str = "bp",
                 block: int = 256) -> np.ndarray:
    """Time-varying state-variable filter (bp/lp/hp), frequency moves exponentially."""
    n = len(x)
    out = np.zeros(n)
    low = band = 0.0
    damp = 1.0 / q
    for start in range(0, n, block):
        frac = start / max(1, n - 1)
        fc = f_start * (f_end / f_start) ** frac
        f = 2 * np.sin(np.pi * min(fc, SR / 6) / SR)
        seg = x[start : start + block]
        for i, v in enumerate(seg):
            low += f * band
            high = v - low - damp * band
            band += f * high
            out[start + i] = band if kind == "bp" else (low if kind == "lp" else high)
    return out


def resonator(x: np.ndarray, freq: float, decay: float) -> np.ndarray:
    """Two-pole resonator: rings at `freq` with time constant `decay`."""
    r = np.exp(-1.0 / (decay * SR))
    w = 2 * np.pi * freq / SR
    a = [1, -2 * r * np.cos(w), r * r]
    b = [(1 - r * r) * 0.5]
    return signal.lfilter(b, a, x)


def modal(excite: np.ndarray, modes: list[tuple[float, float, float]]) -> np.ndarray:
    """Sum of resonators: modes = [(freq, decay_seconds, gain), ...]."""
    out = np.zeros(len(excite))
    for freq, decay, gain in modes:
        if freq < SR / 2.2:
            out += resonator(excite, freq, decay) * gain
    return out


def saturate(x: np.ndarray, drive: float) -> np.ndarray:
    return np.tanh(x * drive) / np.tanh(drive)


def pitch_shift_resample(x: np.ndarray, ratio: float) -> np.ndarray:
    """Varispeed: ratio > 1 is higher and shorter."""
    n = int(len(x) / ratio)
    idx = np.arange(n) * ratio
    return np.interp(idx, np.arange(len(x)), x)


# ── space ───────────────────────────────────────────────────────────────────

def reverb_ir(seconds: float, decay: float, rng: np.random.Generator, brightness: float = 6000,
              predelay: float = 0.01, early: int = 8, stereo: bool = False) -> np.ndarray:
    """Synthetic impulse response: sparse early reflections + dense decaying noise tail."""
    n = n_samples(seconds)
    chans = []
    for _ in range(2 if stereo else 1):
        tail = rng.standard_normal(n) * np.exp(-t_axis(seconds) / decay)
        tail = lowpass(tail, brightness, 1)
        ir = np.zeros(n)
        start = n_samples(predelay)
        ir[start:] += tail[: n - start] * 0.4
        for _ in range(early):
            pos = start + rng.integers(0, n_samples(0.06))
            if pos < n:
                ir[pos] += rng.uniform(0.3, 0.8) * rng.choice([-1, 1])
        chans.append(ir / (np.sqrt(np.sum(ir**2)) + 1e-9))
    return np.stack(chans, axis=1) if stereo else chans[0]


def convolve(x: np.ndarray, ir: np.ndarray, wet: float, dry: float = 1.0) -> np.ndarray:
    if ir.ndim == 2:
        x2 = x if x.ndim == 2 else np.stack([x, x], axis=1)
        out = np.zeros((len(x2) + len(ir) - 1, 2))
        for c in range(2):
            out[:, c] = signal.fftconvolve(x2[:, c], ir[:, c]) * wet
            out[: len(x2), c] += x2[:, c] * dry
        return out
    out = signal.fftconvolve(x, ir) * wet
    out[: len(x)] += x * dry
    return out


def slapback(x: np.ndarray, delays: list[tuple[float, float]], lp: float = 2500) -> np.ndarray:
    """Discrete echoes (delay_seconds, gain), each one darker than the source."""
    end = len(x) + max(n_samples(d) for d, _ in delays)
    out = pad_to(x.copy(), end)
    dark = lowpass(x, lp, 2)
    for d, g in delays:
        s = n_samples(d)
        out[s : s + len(dark)] += dark * g
    return out


# ── loops ───────────────────────────────────────────────────────────────────

def make_loop(x: np.ndarray, crossfade: float = 1.5) -> np.ndarray:
    """Turn a buffer into a seamless loop: the tail is crossfaded into the head."""
    c = n_samples(crossfade)
    head, body, tail = x[:c], x[c:-c] if len(x) > 2 * c else x[c:], x[-c:]
    ramp = np.linspace(0, 1, c)
    if x.ndim == 2:
        ramp = ramp[:, None]
    # equal-power crossfade
    blended = tail * np.cos(ramp * np.pi / 2) + head * np.sin(ramp * np.pi / 2)
    return np.concatenate([body, blended])


def to_stereo(x: np.ndarray, width: float, rng: np.random.Generator) -> np.ndarray:
    """Pseudo-stereo by decorrelating with a short random allpass chain."""
    if x.ndim == 2:
        return x
    side = x.copy()
    for _ in range(4):
        d = int(rng.integers(30, 400))
        g = 0.6
        b = np.zeros(d + 1)
        b[0], b[-1] = -g, 1
        a = np.zeros(d + 1)
        a[0], a[-1] = 1, -g
        side = signal.lfilter(b, a, side)
    left = x + side * width
    right = x - side * width
    return np.stack([left, right], axis=1)


# ── loudness ────────────────────────────────────────────────────────────────

def peak_normalize(x: np.ndarray, peak_db: float = -1.0) -> np.ndarray:
    peak = np.max(np.abs(x)) + 1e-12
    return x * (10 ** (peak_db / 20) / peak)


def rms_db(x: np.ndarray, window: float = 0.05) -> float:
    """Loudest short-term RMS (dBFS) - a simple stand-in for momentary loudness."""
    mono = x if x.ndim == 1 else x.mean(axis=1)
    w = max(1, n_samples(window))
    if len(mono) <= w:
        r = np.sqrt(np.mean(mono**2))
    else:
        r = np.sqrt(np.max(np.convolve(mono**2, np.ones(w) / w, mode="valid")))
    return 20 * np.log10(r + 1e-12)


def loudness_normalize(x: np.ndarray, target_db: float, peak_ceiling_db: float = -1.0) -> np.ndarray:
    """Scale to a short-term RMS target, then soft-limit so no peak exceeds the ceiling."""
    gain = 10 ** ((target_db - rms_db(x)) / 20)
    y = x * gain
    ceiling = 10 ** (peak_ceiling_db / 20)
    if np.max(np.abs(y)) > ceiling:
        y = np.tanh(y / ceiling) * ceiling
    return y


def seeded(*parts) -> np.random.Generator:
    """Deterministic RNG from any labels (Python's hash() is salted per run)."""
    import zlib

    return np.random.default_rng(zlib.crc32(repr(parts).encode()))
