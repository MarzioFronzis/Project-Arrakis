"""Effetti, ambienti e musica originali sintetizzati (seed fisso).
Uso: python tools/gen_audio.py   (richiede numpy e ffmpeg nel PATH)"""
import os
import subprocess
from concurrent.futures import ThreadPoolExecutor

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")
jobs = []


def rnd(seed):
    return np.random.default_rng(48104 + seed)


def t_(d):
    return np.arange(int(SR * d)) / SR


def band(n, lo, hi, seed, tilt=0.0):
    """Rumore filtrato in frequenza; circolare, quindi adatto ai loop."""
    f = np.fft.rfftfreq(n, 1 / SR)
    s = np.fft.rfft(rnd(seed).standard_normal(n))
    g = 1 / (1 + (lo / np.maximum(f, 1)) ** 4) / (1 + (f / hi) ** 4)
    if tilt:
        g *= (np.maximum(f, 20) / 200) ** tilt
    v = np.fft.irfft(s * g, n)
    return v / np.abs(v).max()


def slow(n, cycles, seed):
    """Modulazione lenta 0..1, periodica sulla durata."""
    x = np.arange(n) / n
    r = rnd(seed)
    v = sum(np.sin(2 * np.pi * (c * x + r.random())) / (i + 1) for i, c in enumerate(cycles))
    return (v - v.min()) / (v.max() - v.min())


def env(n, a, d, p=1.0):
    t = np.arange(n) / SR
    return np.clip(t / a, 0, 1) * np.exp(-np.maximum(t - a, 0) / d) ** p


def write(path, v, peak=0.8, fade=0.004):
    v = np.asarray(v, float)
    v = v / np.abs(v).max() * peak
    if fade:
        k = int(SR * fade)
        r = np.linspace(0, 1, k)
        if v.ndim == 2:
            r = r[:, None]
        v[:k] *= r
        v[-k:] *= r[::-1]
    jobs.append((path, v))


def encode(job):
    path, v = job
    ch = 2 if v.ndim == 2 else 1
    p = os.path.join(OUT, path + ".ogg")
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "s16le", "-ar", str(SR), "-ac", str(ch), "-i", "-",
                    "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", "4", p],
                   input=(v * 32767).astype("<i2").tobytes(), check=True)


# --- ambienti in loop --------------------------------------------------
n = SR * 16
write("ambience/wind_loop", 0.8 * band(n, 90, 420, 1) * (0.35 + 0.65 * slow(n, [1, 3, 5], 2)) + 0.3 * band(n, 500, 1500, 3) * slow(n, [2, 3, 7], 4) ** 2, 0.6, 0)
n = SR * 6
t = t_(6)
write("ambience/worm_loop", band(n, 22, 75, 5) * (0.5 + 0.5 * slow(n, [2, 3, 5], 6)) + 0.35 * np.sin(2 * np.pi * 34 * t) + 0.3 * band(n, 120, 520, 7) * slow(n, [3, 4, 9], 8) ** 2, 0.85, 0)
n = SR * 2
t = t_(2)
eng = sum(np.sin(2 * np.pi * 46 * h * t + 0.7 * h) / h ** 1.1 for h in range(1, 12)) * (1 + 0.35 * np.sin(2 * np.pi * 23 * t))
write("ambience/engine_loop", np.tanh(eng * 0.9) + 0.22 * band(n, 200, 900, 9), 0.55, 0)

# --- effetti -----------------------------------------------------------
n = int(SR * 0.28)
write("sfx/step_sand", band(n, 350, 2600, 10) * env(n, 0.03, 0.06), 0.5)
n = int(SR * 0.2)
write("sfx/step_rock", band(n, 300, 3500, 11) * env(n, 0.002, 0.022) + 0.7 * np.sin(2 * np.pi * 130 * t_(0.2)) * env(n, 0.002, 0.03), 0.5)
d = 1.4
t = t_(d)
f = 78 * np.exp(-t * 3.2) + 38
write("sfx/thump", np.sin(2 * np.pi * np.cumsum(f) / SR) * env(len(t), 0.003, 0.22) + 0.25 * band(len(t), 200, 1400, 12) * env(len(t), 0.002, 0.03), 0.9)
d = 3.6
t = t_(d)
f = 62 + 26 * np.sin(np.pi * np.clip(t / 2.6, 0, 1)) + 3 * np.sin(2 * np.pi * 5.3 * t)
p = 2 * np.pi * np.cumsum(f) / SR
roar = np.tanh(1.8 * (np.sin(p) + 0.6 * np.sin(2.02 * p) + 0.4 * np.sin(3.1 * p))) * (0.55 + 0.45 * np.sin(2 * np.pi * 19 * t + 2 * np.sin(2 * np.pi * 2 * t)))
write("sfx/worm_roar", (roar + 0.55 * band(len(t), 150, 900, 13)) * np.clip(t / 0.5, 0, 1) * np.clip((d - t) / 1.6, 0, 1), 0.9)
d = 5.0
t = t_(d)
p = 2 * np.pi * np.cumsum(48 + 14 * np.sin(2 * np.pi * t / d - 1)) / SR
write("sfx/worm_call", (np.sin(p) + 0.5 * np.sin(1.5 * p) + 0.3 * np.sin(2.51 * p)) * np.sin(np.pi * t / d) ** 1.5 + 0.2 * band(len(t), 60, 240, 14) * np.sin(np.pi * t / d), 0.7)
d = 1.8
t = t_(d)
write("sfx/worm_hit", np.sin(2 * np.pi * np.cumsum(70 * np.exp(-t * 2.4) + 26) / SR) * env(len(t), 0.004, 0.4) + 0.7 * band(len(t), 80, 1100, 15) * env(len(t), 0.01, 0.35), 0.95)
n = int(SR * 0.7)
t = t_(0.7)
clk = sum(np.sin(2 * np.pi * q * t) * np.exp(-t * (6 + q / 180)) for q in (212, 517, 893, 1371, 2210))
write("sfx/clank", clk + 1.2 * band(n, 300, 3000, 16) * env(n, 0.002, 0.03), 0.7)
n = int(SR * 0.4)
write("sfx/hurt", band(n, 80, 700, 17) * env(n, 0.004, 0.08) + 0.6 * np.sin(2 * np.pi * 88 * t_(0.4)) * env(n, 0.004, 0.07), 0.7)
n = int(SR * 0.6)
write("sfx/grip", band(n, 140, 1300, 18) * env(n, 0.05, 0.13) + 0.5 * np.sin(2 * np.pi * 96 * t_(0.6)) * env(n, 0.01, 0.12), 0.6)
d = 1.5
t = t_(d)
r = rnd(19)
wat = np.zeros(len(t))
for i in range(26):
    s = int(r.uniform(0, 1.2) * SR)
    k = int(SR * r.uniform(0.04, 0.12))
    u = np.arange(k) / SR
    wat[s:s + k] += np.sin(2 * np.pi * (r.uniform(420, 1100) * u + 1800 * u ** 2)) * np.exp(-u * 40) * r.uniform(0.4, 1)
write("sfx/water", wat + 0.12 * band(len(t), 600, 3000, 20) * np.sin(np.pi * t / d), 0.6)


def bell(freqs, d, dec):
    q = t_(d)
    return sum(a * np.sin(2 * np.pi * f * q) * np.exp(-q * dec * (1 + 0.3 * i)) for i, (f, a) in enumerate(freqs)) * np.clip(q / 0.008, 0, 1)


write("sfx/pickup", bell([(293.7, 1), (440, 0.7), (587.3, 0.5), (881, 0.25)], 1.6, 3.0), 0.5)
write("sfx/gate", bell([(146.8, 1), (220, 0.8), (311.1, 0.35), (440, 0.4), (663, 0.2)], 3.2, 1.5), 0.6)
write("sfx/ui", bell([(330, 1), (495, 0.4)], 0.16, 30), 0.4)
d = 1.1
t = t_(d)
f = 14 + 34 * np.clip(t / 0.8, 0, 1) ** 2
p = 2 * np.pi * np.cumsum(f) / SR
write("sfx/engine_start", np.tanh(2 * sum(np.sin(h * p) / h for h in range(1, 8))) * np.clip((d - t) / 0.3, 0, 1), 0.5)
f = 46 * (1 - np.clip(t / 0.9, 0, 1)) + 10
p = 2 * np.pi * np.cumsum(f) / SR
write("sfx/engine_stop", np.tanh(1.5 * sum(np.sin(h * p) / h for h in range(1, 7))) * np.clip(1 - t / d, 0, 1), 0.45)
d = 16.0
t = t_(d)
n = len(t)
sh = band(n, 24, 95, 21) + 0.5 * np.sin(2 * np.pi * 41.2 * t) + 0.35 * np.sin(2 * np.pi * 61.9 * t + 2 * np.sin(2 * np.pi * 0.13 * t)) + 0.14 * np.sin(2 * np.pi * 247 * t) * (0.5 + 0.5 * np.sin(2 * np.pi * 0.4 * t))
write("sfx/ship", sh * np.sin(np.pi * np.clip(t / d, 0, 1)) ** 0.8, 0.85)

# --- musica: bordoni, voci lente, percussioni rade ----------------------
RE = 73.42  # scala originale su Re: 1, b2, 4, 5, b6, 7b


def pad(f, d, seed, bright=5):
    q = t_(d)
    r = rnd(seed)
    out = []
    for c in range(2):
        v = np.zeros(len(q))
        for h in range(1, bright + 1):
            for det in (-0.0021, 0.0017):
                v += np.sin(2 * np.pi * f * h * (1 + det * (1 + 0.3 * c)) * q + r.random() * 6.28) / h ** 1.8
        out.append(v)
    return np.stack(out, -1) * (np.sin(np.pi * np.clip(q / d, 0, 1)) ** 1.1)[:, None]


def reed(f, d, seed):
    q = t_(d)
    vib = 1 + 0.004 * np.sin(2 * np.pi * 4.7 * q) * np.clip(q / 1.2, 0, 1)
    p = 2 * np.pi * np.cumsum(f * vib) / SR
    v = np.sin(p) + 0.45 * np.sin(2 * p) + 0.28 * np.sin(3 * p) + 0.10 * np.sin(5 * p)
    v += 0.10 * band(len(q), f * 1.5, f * 5, seed)
    e = np.clip(q / 0.5, 0, 1) * np.clip((d - q) / 1.0, 0, 1)
    return np.repeat((v * e)[:, None], 2, 1)


def drum(f, d, seed):
    q = t_(d)
    v = np.sin(2 * np.pi * np.cumsum(f * (1 + 0.9 * np.exp(-q * 26))) / SR) * np.exp(-q * 5.0) + 0.16 * band(len(q), 150, 900, seed) * np.exp(-q * 32)
    return np.repeat(v[:, None], 2, 1)


def mix(total, items):
    """Somma circolare: le code rientrano all'inizio, loop senza stacchi."""
    n = int(SR * total)
    m = np.zeros((n, 2))
    for at, v, g in items:
        i = np.arange(len(v)) + int(at * SR)
        np.add.at(m, i % n, v * g)
    # Riverbero semplice circolare.
    for dl, g in ((0.113, 0.30), (0.271, 0.22), (0.467, 0.16), (0.733, 0.10)):
        m += np.roll(m, int(dl * SR), 0)[:, ::-1] * g
    return m


def ratio(s):
    return 2 ** (s / 12)


def song(total, chords, notes, drums=()):
    it = []
    step = total / len(chords)
    for i, c in enumerate(chords):
        for j, s in enumerate(c):
            it.append((i * step, pad(RE * ratio(s), step * 1.7, 100 + i * 7 + j), 0.30 / (1 + 0.35 * j)))
    for k, (at, s, d, g) in enumerate(notes):
        it.append((at, reed(RE * ratio(s), d, 300 + k), 0.10 * g))
    for k, (at, f, g) in enumerate(drums):
        it.append((at, drum(f, 1.4, 500 + k % 5), 0.55 * g))
    return mix(total, it)


write("music/menu", song(64, [(0, 7, 12), (-4, 8, 15), (-7, 5, 13), (0, 7, 17)], [(6, 31, 4, 1), (11, 29, 3, .8), (15, 25, 6, 1), (38, 24, 4, .8), (43, 32, 3, .7), (47, 31, 7, 1)]), 0.6, 0)
write("music/refuge", song(56, [(0, 12, 19), (5, 12, 20), (-2, 10, 17), (0, 7, 19)], [(9, 36, 3, .6), (13, 32, 4, .6), (30, 31, 3, .6), (34, 34, 5, .6)]), 0.5, 0)
write("music/desert", song(72, [(0, 7), (1, 8), (0, 12), (-4, 3), (-2, 5), (0, 7)], [(20, 24, 6, .8), (28, 25, 4, .7), (58, 31, 5, .6)], [(12, 55, .5), (24, 55, .5), (25.2, 73, .3), (48, 55, .5), (60, 55, .5), (61.2, 73, .3)]), 0.55, 0)
beats = []
bar = 2.4
for b in range(24):
    for o, f, g in ((0, 52, 1.0), (0.9, 69, .45), (1.5, 52, .6), (2.1, 92, .3)):
        beats.append((b * bar + o, f, g * (0.55 if b < 6 else 0.9)))
write("music/ride", song(57.6, [(0, 7, 12), (1, 8, 13), (-4, 8, 12), (-2, 5, 13)], [(14.4, 24, 4, 1), (18.6, 25, 2, .9), (21, 29, 5, 1), (28.8, 31, 5, 1.1), (34.5, 32, 3, 1), (38, 29, 4, 1), (43.2, 36, 6, 1.1), (50, 34, 5, 1)], beats), 0.7, 0)
write("sfx/title", mix(9.0, [(0, pad(RE, 8.5, 900), .5), (0, pad(RE * ratio(7), 8.5, 901), .35), (0.2, pad(RE * ratio(13), 8, 902), .2), (0, drum(46, 2.5, 903), .9)]), 0.75, 0.3)

with ThreadPoolExecutor(4) as ex:
    list(ex.map(encode, jobs))
print("audio ok", len(jobs))
