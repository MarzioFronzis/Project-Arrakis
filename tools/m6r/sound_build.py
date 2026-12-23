"""Suoni e musica di M6R. Le materie prime sono registrazioni CC0 (vento, passi, motore, ruggito, versi): qui si tagliano,
si stirano e si fondono. La musica e' originale, scritta qui: corde pizzicate, tamburo a cornice e archi per modello fisico.
Uso: python tools/m6r/sound_build.py [sfx|music]  -> assets/m6r/sound/*.ogg"""
import glob
import os
import subprocess
import sys
import numpy as np
import scipy.signal as ss
import soundfile as sf

SR = 44100
SRC = ".tools/src/snd/"
OUT = "assets/m6r/sound/"
rng = np.random.default_rng(11)
os.makedirs(OUT, exist_ok=True)


def rd(p, mono=True):
    a, sr = sf.read(SRC + p, always_2d=True)
    a = ss.resample_poly(a, SR, sr) if sr != SR else a
    return a.mean(1) if mono else (a if a.shape[1] > 1 else np.repeat(a, 2, 1))


def bp(a, lo, hi, n=2):
    w = [max(lo, 5) / (SR / 2), min(hi, SR * .49) / (SR / 2)]
    return ss.sosfiltfilt(ss.butter(n, w, "band", output="sos"), a, axis=0)


def lp(a, f, n=3):
    return ss.sosfiltfilt(ss.butter(n, f / (SR / 2), output="sos"), a, axis=0)


def hp(a, f, n=2):
    return ss.sosfiltfilt(ss.butter(n, f / (SR / 2), "high", output="sos"), a, axis=0)


def rate(a, k):
    """Riproduzione a velocita' k (piu' lenta = piu' grave), come un nastro."""
    x = np.arange(0, len(a) - 1, k)
    i = x.astype(int)
    f = (x - i) if a.ndim == 1 else (x - i)[:, None]
    return a[i] * (1 - f) + a[i + 1] * f


def stretch(a, k, win=.25):
    """Stiramento spettrale a fasi casuali: trasforma un suono breve in una tessitura."""
    n = int(win * SR) // 2 * 2
    w = np.hanning(n)
    a = np.pad(a, n)
    L = int(len(a) * k)
    o = np.zeros(L + n)
    for q in range(0, L - n, n // 4):
        p = int(q / k)
        s = np.abs(np.fft.rfft(a[p:p + n] * w)) if p + n <= len(a) else None
        if s is None:
            break
        o[q:q + n] += np.fft.irfft(s * np.exp(1j * rng.uniform(0, 2 * np.pi, len(s)))) * w
    return o[n // 2:L]


def loop(a, x=2.0):
    n = int(x * SR)
    t = np.linspace(0, 1, n)
    t = t if a.ndim == 1 else t[:, None]
    b = a[:-n].copy()
    b[:n] = a[:n] * np.sqrt(t) + a[-n:] * np.sqrt(1 - t)
    return b


def ir(sec, bright=3500, seed=5):
    r = np.random.default_rng(seed)
    n = int(sec * SR)
    a = r.normal(size=(n, 2)) * np.exp(-np.arange(n) / SR * 6.9 / sec)[:, None]
    a = lp(a, bright, 1)
    a[:int(.012 * SR)] *= .2
    return a / np.sqrt((a**2).sum(0))


def rev(a, sec=2.5, wet=.3, bright=3500):
    s = np.stack([a, a], 1) if a.ndim == 1 else a
    r = ir(sec, bright)
    w = np.stack([ss.fftconvolve(s[:, k], r[:, k]) for k in (0, 1)], 1)
    w[:len(s)] += s * (1 - wet) / max(wet, .01)
    return w * wet


def norm(a, db):
    return a * 10**(db / 20) / (np.sqrt((a**2).mean()) + 1e-9)


def save(n, a, db=-20, peak=-2, q=5):
    a = norm(a - a.mean(0), db)
    p = 10**(peak / 20)
    if np.abs(a).max() > p:
        a = np.tanh(a / p) * p
    sf.write(".tools/work/snd.wav", a, SR)
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", ".tools/work/snd.wav", "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", str(q), OUT + n + ".ogg"], check=True)
    print("%-14s %.1f s" % (n, len(a) / SR), flush=True)


def fade(a, i=.005, o=.05):
    a = a.copy()
    n, m = int(i * SR), int(o * SR)
    a[:n] = (a[:n].T * np.linspace(0, 1, n)).T
    a[-m:] = (a[-m:].T * np.linspace(1, 0, m)).T
    return a


def grains(src, sec, every, amp=None):
    """Sabbia che scorre: frammenti veri di passo sulla sabbia sparsi fitti."""
    o = np.zeros((int(sec * SR), 2))
    t = 0.0
    while t < sec - .5:
        g = src[rng.integers(len(src))]
        g = rate(g, rng.uniform(.7, 1.5))
        n = min(len(g), int(rng.uniform(.06, .28) * SR))
        s = rng.integers(0, max(1, len(g) - n))
        g = g[s:s + n] * np.hanning(n)
        i = int(t * SR)
        p = rng.uniform(.15, .85)
        k = rng.uniform(.3, 1) * (amp(t / sec) if amp else 1)
        o[i:i + n] += np.outer(g, [np.sqrt(1 - p), np.sqrt(p)])[:len(o) - i] * k
        t += rng.exponential(every)
    return o


def sfx():
    wind = rd("wind1/a.wav", False)
    gust = rd("wind3/a.wav", False)
    st = [rd(p[len(SRC):].replace("\\", "/")) for p in sorted(glob.glob(SRC + "steps/*/flac/*Sand*"))]
    ro = [rd(p[len(SRC):].replace("\\", "/")) for p in sorted(glob.glob(SRC + "steps/*/flac/*Stone*"))]
    roar = rd("roar/a.wav")
    w = hp(wind, 70)
    save("wind_loop", loop(w[:int(40 * SR)], 4), -26)
    # Gola: lo stesso vento attraverso le risonanze lunghe delle pareti.
    c = sum(bp(wind, f * .94, f * 1.06, 1) * g for f, g in ((96, 1), (143, .9), (214, .7), (331, .45)))
    save("canyon_loop", loop(rev(c[:int(38 * SR)], 4.0, .6, 1800)[:int(38 * SR)], 4), -25)
    # Tempesta: tre strati di vento a velocita' diverse e granelli contro la stoffa.
    n = int(34 * SR)
    a = rate(wind, 1.35)[:int(30 * SR)]
    b = rate(wind[::-1], .8)[:len(a)]
    hiss = grains(st, len(a) / SR, .012)
    g = 1 + .5 * np.sin(np.arange(len(a)) / SR * 2 * np.pi / 7.5)[:, None]
    save("storm_loop", loop(norm(hp(a, 90), -20) * g + norm(b, -22) + norm(hp(hiss, 1800), -29), 4), -17)
    long = rd("sand/a.mp3")
    on = np.flatnonzero(np.diff((ss.convolve(np.abs(long), np.ones(900) / 900, "same") > np.abs(long).mean() * 1.15).astype(int)) == 1)
    print("passi nella registrazione lunga", len(on))
    pool = [fade(s, .002, .06) for s in st]
    for i in range(6):
        # Tallone smorzato e fruscio: un passo su duna, non su ghiaia.
        s = pool[i % len(pool)]
        s = lp(s, 5200, 1) + np.pad(lp(s, 220, 2) * 1.4, (0, 0))
        save("step_sand_%d" % (i + 1), fade(rate(s, rng.uniform(.86, .98)), .002, .06), -25)
        s = fade(ro[i % len(ro)], .001, .06)
        save("step_rock_%d" % (i + 1), fade(rev(s, .6, .16)[:int(.7 * SR)], .001, .2), -25)
        s = lp(pool[(i * 2 + 1) % len(pool)], 2400, 1)
        save("step_soft_%d" % (i + 1), fade(rate(s, rng.uniform(.68, .8)), .03, .12), -31)
    # Motore: sei giri registrati, resi continui sovrapponendo copie sfasate.
    for i in range(6):
        e = rd("eng%d/a.wav" % i)
        e = lp(e, 3600, 1)
        n = len(e)
        o = np.tile(e, 9)[:int(5 * SR)]
        j = np.tile(np.roll(rate(e, 1.007), n // 3), 9)[:len(o)]
        body = o * .7 + j[:len(o)] * .5
        save("engine_%d" % i, loop(body + bp(body, 60, 240) * .5, .4), -21)
    # Verme: rombo dal vento e dal ruggito rallentati, sabbia in moto.
    deep = lp(rate(wind.mean(1), .16), 95)[:int(26 * SR)]
    voice = lp(stretch(rate(roar, .28), 1.2, .35), 170)
    voice = np.resize(voice, len(deep))
    pulse = 1 + .45 * np.sin(np.arange(len(deep)) / SR * 2 * np.pi * .55) * np.sin(np.arange(len(deep)) / SR * 2 * np.pi * .13)
    save("rumble_loop", loop((norm(deep, -20) + norm(voice, -22)) * pulse, 3), -15)
    save("slide_loop", loop(lp(grains(st, 16, .009), 4200, 1) + norm(rate(hp(wind, 300), .7)[:16 * SR], -34), 2), -21)
    br = norm(lp(rate(roar, .42), 1500), -15)
    br = br[:int(7 * SR)]
    env = np.exp(-np.linspace(0, 1, len(br)) * 2.2)
    sand = grains(st, len(br) / SR, .004, lambda u: min(1, u * 9) * np.exp(-u * 3.4))
    boom = np.sin(2 * np.pi * np.cumsum(np.linspace(58, 26, len(br))) / SR) * np.exp(-np.arange(len(br)) / SR * 1.6)
    save("breach", fade(rev(np.stack([br * env + boom * .5] * 2, 1) + norm(sand, -19), 4.5, .38, 2200), .03, 1.5), -17)
    save("worm_far", fade(rev(lp(rate(roar, .30), 420), 6.5, .75, 900), .5, 3), -23)
    # Fauna.
    x = SRC + "creat/x/"
    cr = lambda n: rd("creat/x/" + n)
    for i, n in enumerate(("bug_01.ogg", "bug_02.ogg", "bug_04.ogg")):
        save("scarab_%d" % (i + 1), fade(rate(hp(cr(n), 500), 1.25)), -28)
    rat = np.zeros(int(1.7 * SR))
    ck = hp(cr("bug_03.ogg"), 900)[:int(.03 * SR)] * np.hanning(int(.03 * SR))
    t = 0.
    while t < 1.55:
        i = int(t * SR)
        rat[i:i + len(ck)] += ck * (.4 + .6 * np.sin(np.pi * t / 1.6)) * rng.uniform(.7, 1)
        t += rng.uniform(.021, .030)
    save("sferza_warn", fade(rev(rat, 1.2, .25), .01, .4), -23)
    save("sferza_bite", fade(rev(rate(cr("monster_05.ogg"), .8) + np.pad(rat[:3000] * 2, (0, max(0, len(rate(cr("monster_05.ogg"), .8)) - 3000)))[:len(rate(cr("monster_05.ogg"), .8))], .8, .15), .004, .2), -20)
    # Segnalatore: membrana grande su sabbia (modi di Bessel) e molla.
    n = int(1.4 * SR)
    t = np.arange(n) / SR
    d = sum(np.sin(2 * np.pi * (46 * m) * t * (1 + .10 * np.exp(-t * 30))) * np.exp(-t * (5 + 5 * m)) * g for m, g in ((1, 1), (1.594, .6), (2.136, .45), (2.653, .25), (3.156, .12)))
    d += norm(np.pad(ro[0][:int(.05 * SR)], (0, n))[:n], -34) * 3
    d[:len(st[0])] += norm(st[0], -30)[:n]
    save("thump", fade(d, .001, .3), -18)
    save("whoosh", fade(hp(gust, 150), .3, .8), -26)
    # Nave: coro grave ottenuto stirando motore e ruggito insieme.
    e = np.tile(rd("eng0/a.wav"), 4)
    s = stretch(rate(e, .5)[:3 * SR], 9, .5)[:int(26 * SR)]
    r = stretch(rate(roar, .5)[:4 * SR], 7, .5)[:len(s)]
    s = lp(norm(s[:len(r)], -20) + norm(r, -23), 700, 1)
    save("ship_loop", loop(rev(s, 7, .6, 900)[:len(s)], 5), -19)


# --- Musica -----------------------------------------------------------------------------------------------------

def f(n):
    return 440. * 2**((n - 69) / 12)


def pluck(freq, sec, bright=.5, damp=.996):
    """Corda pizzicata (Karplus-Strong) con cassa: attacco morbido, decadimento naturale."""
    n = int(sec * SR)
    p = SR / freq
    N = int(p)
    ex = lp(rng.uniform(-1, 1, N + 400), 1200 + 6000 * bright, 1)[200:200 + N]
    ex -= np.roll(ex, int(N * .18))
    # y[n] = x[n] + damp * media(y[n-N], y[n-N-1]): stesso anello, risolto come filtro ricorsivo.
    a = np.zeros(N + 2)
    a[0] = 1
    a[N] = -damp * (1 - (p - N)) * .5 - damp * .5 * (1 - (p - N))
    a[N + 1] = -damp * (p - N)
    a[N], a[N + 1] = -damp * (.72 - .5 * (p - N)), -damp * (.28 + .5 * (p - N))
    y = ss.lfilter([1.], a, np.pad(ex, (0, n - N)))
    y = y + bp(y, 90, 240, 1) * .7 + bp(y, 380, 620, 1) * .35
    return fade(y / np.abs(y).max(), .002, min(.4, sec * .3))


def bow(freq, sec, seed=0):
    """Arco grave: rumore d'archetto filtrato da armoniche lente e leggermente instabili."""
    n = int(sec * SR)
    r = np.random.default_rng(seed)
    t = np.arange(n) / SR
    vib = np.cumsum(1 + .0022 * np.sin(2 * np.pi * 4.7 * t + seed) + .0016 * lp(r.normal(size=n), 1.2, 1) * 40) / SR
    o = np.zeros(n)
    for h in range(1, 15):
        if freq * h > 5000:
            break
        am = 1 + .35 * np.interp(t, np.linspace(0, sec, int(sec * 3) + 2), r.uniform(-1, 1, int(sec * 3) + 2))
        o += np.sin(2 * np.pi * freq * h * vib + r.uniform(0, 6)) * am / h**1.25 * (1.5 if h in (2, 3, 5) else 1)
    o = norm(o, -20) + norm(bp(r.normal(size=n), freq * 2, 2600, 1), -43)
    e = np.minimum(1, t / (sec * .35)) * np.minimum(1, (sec - t) / (sec * .4))
    return lp(o * e**1.3, 2400, 1)


def drum(v=1., hi=False):
    """Tamburo a cornice: colpo al centro o sul bordo."""
    n = int(1.6 * SR)
    t = np.arange(n) / SR
    b = 118 if hi else 74
    o = sum(np.sin(2 * np.pi * b * m * t * (1 + .06 * np.exp(-t * 28))) * np.exp(-t * (6 + 6 * m) * (1.7 if hi else 1)) * g for m, g in ((1, 1), (1.594, .55), (2.136, .4), (2.295, .3), (2.917, .18)))
    k = bp(rng.normal(size=n), 500, 3800, 1) * np.exp(-t * (70 if hi else 120))
    return (o + k * (.9 if hi else .35)) * v


class Mix:
    def __init__(s, sec):
        s.a = np.zeros((int(sec * SR), 2))

    def put(s, x, t, g=1., pan=.5):
        i = int(t * SR)
        n = min(len(x), len(s.a) - i)
        if n > 0:
            s.a[i:i + n] += np.outer(x[:n], [np.sqrt(1 - pan), np.sqrt(pan)]) * g


def music():
    # Modo: re con seconda minore e terza instabile (re mib fa sol la sib do). Poche note, molto spazio.
    D = 38
    sc = [0, 1, 3, 5, 7, 8, 10]
    deg = lambda k, o=0: D + 12 * (o + k // 7) + sc[k % 7]

    def phrase(m, t, notes, g=.30, br=.45, pan=.45):
        for dt, k, o, v, L in notes:
            m.put(pluck(f(deg(k, o)) * (1 + rng.normal() * .0006), L, br), t + dt + rng.normal() * .012, g * v, pan + rng.normal() * .05)

    A = [(0, 0, 2, 1, 5), (1.6, 4, 2, .8, 4), (2.3, 3, 2, .7, 4), (3.1, 1, 2, .8, 4), (4.7, 0, 2, .9, 6)]
    B = [(0, 4, 2, .9, 4), (.8, 5, 2, .6, 3), (1.6, 4, 2, .8, 4), (3.2, 2, 2, .7, 4), (4.0, 3, 2, .6, 4), (5.4, 1, 2, .9, 6)]
    C = [(0, 0, 3, .7, 5), (.5, 6, 2, .5, 4), (1.9, 4, 2, .8, 5), (3.6, 5, 2, .6, 4), (4.2, 3, 2, .7, 5)]
    # Calma: corda sola, archi lontani.
    m = Mix(96)
    for i, t in enumerate((0, 22, 46, 70)):
        m.put(bow(f(deg(0, 1)), 24, i), t, .55, .35)
        m.put(bow(f(deg((4, 3, 5, 4)[i], 1)), 20, i + 9), t + 3, .34, .7)
    for t, p in ((4, A), (17, B), (33, A), (45, C), (60, B), (74, A)):
        phrase(m, t, p)
        m.put(pluck(f(deg(0, 1)), 7, .25), t - .02, .26, .5)
    save("music_calm", fade(rev(m.a, 4.2, .42, 3200)[:len(m.a)], .5, 5), -23)
    # Tensione: tamburo irregolare, archi stretti che salgono di un semitono.
    m = Mix(72)
    pat = [0, .75, 1.0, 1.9, 2.55, 3.0]
    for b in range(17):
        lv = min(1, .35 + b * .05)
        for j, q in enumerate(pat):
            if rng.random() < .86:
                m.put(drum(lv * (1 if j in (0, 3) else .55), j in (1, 2, 4)), 3 + b * 3.9 + q * 1.02 + rng.normal() * .012, .30, .5 + .12 * (-1)**j)
    for i, t in enumerate(range(0, 66, 11)):
        m.put(bow(f(deg(0, 0) if i % 2 == 0 else deg(1, 0)), 14, 30 + i), t, .60, .5)
        m.put(bow(f(deg((0, 1, 0, 3, 1, 4)[i], 2)), 12, 40 + i), t + 2, .20, .25 + .1 * i)
    for t, p in ((14, C), (36, B), (55, A)):
        phrase(m, t, p, .2, .6, .62)
    save("music_tense", fade(rev(m.a, 2.6, .30, 2600)[:len(m.a)], .2, 5), -21)
    # Cavalcata: lo stesso motivo su un passo ampio.
    m = Mix(80)
    for b in range(24):
        for q, v, h in ((0, 1, 0), (1.05, .5, 1), (1.4, .7, 0), (2.1, .45, 1), (2.45, .5, 1)):
            m.put(drum(v, bool(h)), 1 + b * 2.8 + q + rng.normal() * .01, .34, .5)
        k = (0, 0, 5, 3, 0, 0, 1, 4)[b % 8]
        m.put(pluck(f(deg(k, 1)), 3.4, .5), 1 + b * 2.8, .42, .42)
        m.put(pluck(f(deg(k + 4, 1)), 2.6, .5), 1 + b * 2.8 + 1.4, .26, .58)
    for i in range(6):
        m.put(bow(f(deg((0, 5, 3, 0, 1, 0)[i], 1)), 15, 60 + i), i * 11.2, .62, .4)
        m.put(bow(f(deg((4, 7, 5, 9, 8, 7)[i], 1)), 13, 70 + i), i * 11.2 + 1.5, .40, .65)
    for t, p in ((12, A), (23, B), (34, C), (45, A), (57, B)):
        phrase(m, t, p, .34, .7, .5)
    save("music_ride", fade(rev(m.a, 3.0, .32, 3600)[:len(m.a)], .05, 6), -19)
    # Nave: archi che si aprono, nessuna percussione, l'ultima nota resta sospesa.
    m = Mix(46)
    for t, k, o, L, g in ((0, 0, 0, 20, .7), (3, 4, 1, 18, .45), (8, 7, 1, 18, .42), (13, 8, 1, 17, .40), (16, 0, 0, 24, .75), (20, 5, 1, 20, .45), (23, 9, 1, 19, .38), (26, 11, 1, 18, .30)):
        m.put(bow(f(deg(k, o)), L, int(t) + 80), t, g, .3 + .05 * k)
    phrase(m, 9, A, .20, .3)
    phrase(m, 30, [(0, 0, 3, .8, 6), (2.6, 1, 3, .7, 8)], .20, .3)
    save("music_ship", fade(rev(m.a, 6.0, .5, 3000)[:len(m.a)], .4, 7), -20)


{"sfx": sfx, "music": music}[sys.argv[1]]()