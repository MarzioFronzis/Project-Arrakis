"""Settore M6R-A: altimetria, mappe e pareti del canyon.
Uso: python tools/m6r/sector.py
Scrive assets/m6r/sector/* (dati di gioco) e .tools/work/walls.npz (sorgente per Blender).
Coordinate Godot: x est, z sud, y alto, metri. Settore 512x512, orizzonte 6144x6144."""
import json
import os
import subprocess
import sys

import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "m6r", "sector")
WORK = os.path.join(ROOT, ".tools", "work")
HDRI = os.path.join(ROOT, ".tools", "src", "ph", "hdri")
os.makedirs(OUT, exist_ok=True)
os.makedirs(WORK, exist_ok=True)


def _h(ix, iy, s):
    n = (ix.astype(np.int64) * 374761393 + iy.astype(np.int64) * 668265263 + s * 1274126177) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0 * 2 - 1


def noise(x, y, s=0):
    x, y = np.broadcast_arrays(np.asarray(x, float), np.asarray(y, float))
    ix, iy = np.floor(x), np.floor(y)
    fx, fy = x - ix, y - iy
    u, v = fx**3 * (fx * (fx * 6 - 15) + 10), fy**3 * (fy * (fy * 6 - 15) + 10)
    a = _h(ix, iy, s) * (1 - u) + _h(ix + 1, iy, s) * u
    b = _h(ix, iy + 1, s) * (1 - u) + _h(ix + 1, iy + 1, s) * u
    return a * (1 - v) + b * v


def fbm(x, y, s=0, o=4, g=0.5):
    r, a, t = 0.0, 1.0, 0.0
    for i in range(o):
        r = r + a * noise(x * 2**i + 17.3 * i, y * 2**i - 9.1 * i, s + i)
        t += a
        a *= g
    return r / t


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# --- Bordo del massiccio: una sola linea che entra nel canyon e ne esce.
CTRL = np.array([(-900, -330), (-620, -190), (-430, -110), (-330, -78), (-250, -92), (-185, -66), (-128, -80), (-82, -62), (-52, -74),
                 (-26, -66), (-14, -86), (-17, -112), (-4, -138), (12, -160), (10, -186), (20, -208), (38, -219), (54, -210), (55, -190),
                 (43, -172), (42, -148), (27, -124), (13, -104), (16, -84), (30, -66), (62, -58), (98, -74), (150, -60), (210, -84),
                 (262, -70), (330, -96), (440, -150), (640, -210), (900, -360)], float)


def spline(p, step):
    out = []
    q = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    for i in range(1, len(q) - 2):
        t = np.linspace(0, 1, 60, endpoint=False)[:, None]
        a, b, c, d = q[i - 1], q[i], q[i + 1], q[i + 2]
        out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t**2 + (3 * b - a - 3 * c + d) * t**3))
    o = np.vstack(out + [p[-1:]])
    s = np.r_[0, np.cumsum(np.hypot(*np.diff(o, axis=0).T))]
    k = np.arange(0, s[-1], step)
    return np.c_[np.interp(k, s, o[:, 0]), np.interp(k, s, o[:, 1])]


EDGE = spline(CTRL, 4.0)
POLY = np.vstack([EDGE, [(900, -1100), (300, -1500), (-500, -1400), (-900, -1000)]])


def signed(x, z):
    """Distanza dal bordo: positiva dentro la roccia."""
    sh = x.shape
    x, z = x.ravel(), z.ravel()
    best = np.full(x.shape, 1e9)
    ins = np.zeros(x.shape, bool)
    n = len(POLY)
    for i in range(n):
        a, b = POLY[i], POLY[(i + 1) % n]
        d = b - a
        t = np.clip(((x - a[0]) * d[0] + (z - a[1]) * d[1]) / (d @ d), 0, 1)
        best = np.minimum(best, (x - a[0] - t * d[0])**2 + (z - a[1] - t * d[1])**2)
        if a[1] != b[1]:
            ins ^= ((a[1] > z) != (b[1] > z)) & (x < d[0] * (z - a[1]) / d[1] + a[0])
    return (np.sqrt(best) * np.where(ins, 1, -1)).reshape(sh)


WIND = np.deg2rad(24)
MESAS = [(-1500, -1650, 420, 230), (-640, -2350, 520, 330), (900, -2050, 360, 260), (1750, -1250, 300, 170), (2300, 500, 340, 210),
         (1500, 1900, 260, 150), (-2350, 300, 420, 240), (-1500, 1900, 300, 170), (250, 2500, 420, 260)]
FLOOR0 = 2.0


def dunes(x, z):
    u, v = x * np.cos(WIND) + z * np.sin(WIND), -x * np.sin(WIND) + z * np.cos(WIND)
    r = np.hypot(x, z)
    far = ss(300, 900, r)
    h = 0.0
    for lam, top, w1, w2, s, k in ((92, 15.5, 30, 7, 3, 1 - far), (235, 46, 80, 16, 9, ss(200, 700, r))):
        uu = u + w1 * fbm(v / (lam * 1.35), u / (lam * 2.6), s, 2) + w2 * noise(v / (lam * .33), u / (lam * .8), s + 5)
        amp = top * np.clip(0.62 + 0.62 * noise(v / (lam * 1.9) + 3.1, uu / (lam * 1.05), s + 8), 0.10, 1.05) * k
        if lam == 92:
            # Corridoio aperto fra le dune (rotta del verme) e spiazzo del rifugio.
            c = 62 + 16 * np.sin(x / 95.0) + 10 * noise(x / 60, 1.5, 44)
            amp = amp * (0.10 + 0.90 * ss(20, 52, np.abs(z - c))) * (0.05 + 0.95 * ss(-38, 0, z)) * (0.12 + 0.88 * ss(42, 92, np.hypot(x + 28, z + 26)))
        p = np.mod(uu / lam, 1.0)
        slip = np.clip(amp / (np.tan(np.deg2rad(32.5)) * lam), 0.02, 0.45)
        a = 1 - slip
        up = 0.5 - 0.5 * np.cos(np.pi * np.clip(p / a, 0, 1))
        up = up * 0.55 + np.clip(p / a, 0, 1)**1.35 * 0.45
        h = h + amp * np.where(p < a, up, np.clip(1 - (p - a) / slip, 0, 1)**1.12)
    h = h + 0.55 * fbm(x / 26, z / 26, 21, 3) + 1.6 * noise(x / 120, z / 120, 25)
    return h


def height(x, z, detail=True):
    d = signed(x, z) + 1.5 * fbm(x / 16, z / 16, 31, 2)
    d = d + ss(300, 520, np.maximum(np.abs(x), -z)) * 170 * fbm(x / 420, z / 420, 35, 5)
    h = FLOOR0 + dunes(x, z)
    near = np.exp(-np.clip(-d, 0, None) / 9.0)
    canyon = ss(-58, -84, z) * (np.abs(x - 15) < 70) * (z > -245)
    h = h * (1 - 0.75 * canyon) + canyon * (0.6 + 0.035 * np.clip(-z - 80, 0, 200))
    h = h + near * (1.5 + 1.1 * noise(x / 13, z / 13, 33)) * (d < 0) + (d >= 0) * 1.5
    # Spiazzo del rifugio, livellato a mano d'uomo.
    pad = ss(17, 9.5, np.hypot(x + 42, (z + 47) * 1.05))
    h = h * (1 - pad) + (3.4 + .10 * fbm(x / 6, z / 6, 52, 3)) * pad
    # Il plateau sale dietro le pareti scolpite: qui conta solo la quota superiore.
    top = 39 + 5 * fbm(x / 70, z / 70, 41, 3) + 12 * ss(60, 420, d) * (1 + 0.6 * fbm(x / 160, z / 160, 47, 3))
    r = np.maximum(np.abs(x), 0)
    soft = ss(300, 380, r)
    lo, hi = 17.0 * (1 - soft), 23.0 * (1 - soft) + soft * 40
    rise = ss(lo, hi, d + soft * 6 * fbm(x / 30, z / 30, 49, 3))
    h = h * (1 - rise) + top * rise
    rock = ss(-2.0, 3.0, d)
    if np.max(np.abs(x)) > 400:
        for i, (mx, mz, rad, top) in enumerate(MESAS):
            q = np.hypot((x - mx) * (1 + .25 * np.sin(i)), z - mz) + rad * 0.55 * fbm(x / 330, z / 330, 60 + i, 5)
            e = np.clip((rad - q) / (rad * 0.42), 0, 1)
            prof = np.interp(e, [0, .22, .34, .38, .55, .60, .82, .86, 1], [0, .12, .20, .52, .58, .83, .87, 1, 1.02])
            h = h * (1 - ss(0, .2, e)) + ss(0, .2, e) * np.maximum(h, 4 + prof * top)
            rock = np.maximum(rock, ss(0.16, 0.36, e))
    return h, rock, d


def normals(h, cell):
    gz, gx = np.gradient(h, cell)
    n = np.dstack([-gx, np.ones_like(h), -gz])
    return n / np.linalg.norm(n, axis=2, keepdims=True)


def shift(a, dx, dz):
    """Campiona a(x+dx, z+dz) in celle, bilineare, con bordi ripetuti."""
    H, W = a.shape
    gx, gz = np.clip(np.arange(W) + dx, 0, W - 1.001), np.clip(np.arange(H) + dz, 0, H - 1.001)
    ix, iz = gx.astype(int), gz.astype(int)
    fx, fz = gx - ix, (gz - iz)[:, None]
    r0, r1 = a[iz], a[iz + 1]
    return (r0[:, ix] * (1 - fx) + r0[:, ix + 1] * fx) * (1 - fz) + (r1[:, ix] * (1 - fx) + r1[:, ix + 1] * fx) * fz


def horizon(h, cell, az, maxd):
    """Tangente massima dell'orizzonte nella direzione az (x=cos, z=sin)."""
    t = np.full(h.shape, -1.0)
    d = cell * 1.5
    while d < maxd:
        t = np.maximum(t, (shift(h, np.cos(az) * d / cell, np.sin(az) * d / cell) - h) / d)
        d *= 1.13
    return t


def sun_of(name):
    """Direzione del sole nella panoramica: azimut u in [0,1), elevazione in gradi."""
    import re
    cache = os.path.join(WORK, name + ".sun.json")
    if os.path.exists(cache):
        return json.load(open(cache))
    f = open(os.path.join(HDRI, name + ".hdr"), "rb").read()
    m = re.search(rb"-Y (\d+) \+X (\d+)\n", f)
    H, W = int(m[1]), int(m[2])
    b = np.frombuffer(f, np.uint8)
    i = m.end()
    e = np.zeros((H // 2 + H // 16, W), np.float32)
    for y in range(e.shape[0]):
        i += 4
        ch = []
        for _ in range(4):
            row, n = np.empty(W, np.uint8), 0
            while n < W:
                c = int(b[i])
                if c > 128:
                    row[n:n + c - 128] = b[i + 1]
                    n += c - 128
                    i += 2
                else:
                    row[n:n + c] = b[i + 1:i + 1 + c]
                    n += c
                    i += 1 + c
            ch.append(row)
        e[y] = (ch[0].astype(np.float32) + ch[1] + ch[2]) * np.exp2(ch[3].astype(np.float32) - 136)
    y, x = np.unravel_index(np.argmax(e), e.shape)
    r = (float(x / W), float(90 - 180 * (y + .5) / H))
    json.dump(r, open(cache, "w"))
    return r


# Azimut del sole scelto per la composizione (gradi da +x verso +z) ed elevazione dal cielo reale.
LIGHTS = {"day": ("qwantani_puresky", 152, 34), "sunset": ("qwantani_sunset_puresky", 168, 8), "storm": ("kloofendal_misty_morning_puresky", 140, 38)}


def walls():
    """Pareti: superficie (lungo il bordo, quota) con cenge, strati, fratture e nicchie."""
    e = spline(CTRL, 0.75)
    k = np.abs(e[:, 0]) < 345
    e = e[k]
    s = np.arange(len(e)) * 0.75
    sm = e.copy()
    for _ in range(60):
        sm[1:-1] = (sm[:-2] + 2 * sm[1:-1] + sm[2:]) / 4
    t = np.gradient(sm, axis=0)
    t /= np.linalg.norm(t, axis=1, keepdims=True)
    n = np.c_[-t[:, 1], t[:, 0]]  # verso il deserto
    q = signed(e[:, 0] + n[:, 0] * 3, e[:, 1] + n[:, 1] * 3)
    if np.median(q) > 0:
        n = -n
    S = s[:, None]
    rows = 66
    v = np.linspace(0, 1, rows)[None, :]
    top = 40 + 5 * fbm(e[:, 0] / 70, e[:, 1] / 70, 41, 3)[:, None] + 5.0 * noise(S / 26, 0, 71) + 2.4 * noise(S / 9.5, 3, 72)
    base = -3.0
    y = base + (top - base) * v
    # Strati inclinati con spessori irregolari: rocce dure sporgenti, tenere arretrate.
    yy = y + 0.035 * e[:, :1] + 1.4 * noise(S / 48, 0, 75)
    beds = np.cumsum(np.random.default_rng(7).uniform(1.1, 5.2, 24)) - 8
    hard = np.random.default_rng(8).uniform(-1, 1, 25)
    idx = np.searchsorted(beds, yy)
    lo, hi = beds[np.clip(idx - 1, 0, 23)], beds[np.clip(idx, 0, 23)]
    f = np.clip((yy - lo) / np.maximum(hi - lo, 1e-3), 0, 1)
    layer = hard[idx] * 1.25 + 0.55 * (1 - np.abs(2 * f - 1)**5)
    setback = 5.5 * v**1.25 + 2.6 * ss(.30, .35, v + .09 * noise(S / 19, 1, 77)) + 3.4 * ss(.62, .67, v + .10 * noise(S / 27, 2, 78)) * (1 + .5 * noise(S / 15, 5, 79))
    but = 6.4 * fbm(S / 24, y / 95, 81, 3)
    crack = -3.0 * np.clip(1 - np.abs(noise(S / 5.2 + .25 * noise(S / 9, y / 9, 85), y / 42, 84)) * 7.5, 0, 1)
    chip = 1.05 * fbm(S / 3.6, y / 3.0, 87, 3) + 0.5 * np.abs(noise(S / 1.7, y / 1.5, 90))
    talus = 3.4 * np.clip(1 - v / .17, 0, 1)**1.6
    o = -setback + (layer + but + crack + chip) * ss(0, .06, v) * (1 - .5 * ss(.93, 1, v)) + talus
    o -= 8.5 * ss(.955, 1, v)
    y = y + 0.5 * fbm(S / 4, v * 12, 95, 2) - 2.5 * ss(.965, 1, v)
    P = np.dstack([e[:, :1] + n[:, :1] * o, y, e[:, 1:] + n[:, 1:] * o])
    U = np.dstack([np.repeat(S, rows, 1), y])
    # Cavita': differenza rispetto alla media locale dell'offset.
    b = o.copy()
    for _ in range(6):
        b[1:-1] = (b[:-2] + b[1:-1] * 2 + b[2:]) / 4
        b[:, 1:-1] = (b[:, :-2] + b[:, 1:-1] * 2 + b[:, 2:]) / 4
    cav = np.clip(0.5 + (o - b) * 0.55, 0, 1)
    np.savez(os.path.join(WORK, "walls.npz"), P=P.astype(np.float32), U=U.astype(np.float32), C=cav.astype(np.float32), B=(0.5 + 0.5 * hard[idx]).astype(np.float32))
    return P


def raster(h, P, cell, half):
    """Alza una copia dell'altimetria con le pareti, per ombre e occlusione."""
    h = h.copy()
    q = P.reshape(-1, 3)
    for ox in (0, .35, -.35):
        for oz in (0, .35, -.35):
            i, j = ((q[:, 0] + ox + half) / cell).astype(int), ((q[:, 2] + oz + half) / cell).astype(int)
            m = (i >= 0) & (j >= 0) & (i < h.shape[1]) & (j < h.shape[0])
            np.maximum.at(h, (j[m], i[m]), q[m, 1])
    return h


def ripples(n=1024, tile=6.0):
    """Increspature eoliche ripetibili: fronti asimmetrici con biforcazioni."""
    g = np.arange(n) / n
    x, y = np.meshgrid(g, g)

    def tn(a, b, s):
        X, Y = x * a, y * b
        ix, iy = np.floor(X), np.floor(Y)
        fx, fy = X - ix, Y - iy
        u, v = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
        w = lambda i, j: _h(np.mod(i, a), np.mod(j, b), s)
        return (w(ix, iy) * (1 - u) + w(ix + 1, iy) * u) * (1 - v) + (w(ix, iy + 1) * (1 - u) + w(ix + 1, iy + 1) * u) * v
    waves = 44
    ph = x * waves + 1.5 * tn(6, 5, 1) + .8 * tn(13, 9, 2) + .28 * tn(34, 15, 3)
    p = np.mod(ph, 1)
    h = np.where(p < .68, .5 - .5 * np.cos(np.pi * p / .68), .5 + .5 * np.cos(np.pi * (p - .68) / .32))
    h = h * np.clip(.72 + .5 * tn(8, 11, 4), .25, 1.1) * 0.017 + .004 * tn(5, 5, 6)
    c = tile / n
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / (2 * c)
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / (2 * c)
    v = np.dstack([-gx, gy, np.ones_like(h)])
    v /= np.linalg.norm(v, axis=2, keepdims=True)
    hh = (h - h.min()) / np.ptp(h)
    Image.fromarray((np.dstack([v * .5 + .5, hh]) * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, "ripples.png"))


def main():
    P = walls()
    only = sys.argv[1] if len(sys.argv) > 1 else None
    if only is None:
        for n, _, _ in LIGHTS.values():
            sun_of(n)
        # Griglie indipendenti: una per processo.
        ps = [subprocess.Popen([sys.executable, __file__, t]) for t in ("near", "far")]
        ripples()
        sys.exit(max(p.wait() for p in ps))
    meta = {"lights": {}}
    suns = []
    for k, (n, az, el) in LIGHTS.items():
        u, sel = sun_of(n)
        el = sel if sel > 3 else el
        el = max(el, 7.5)
        a, e = np.deg2rad(az), np.deg2rad(el)
        suns.append((a, e))
        meta["lights"][k] = {"to_sun": [float(np.cos(a) * np.cos(e)), float(np.sin(e)), float(np.sin(a) * np.cos(e))], "sky_u": float(u), "az": az, "el": float(el)}
        print(k, "elevazione", round(float(el), 1), "sky_u", round(float(u), 3))
    for tag, n, half in (("near", 1025, 256.0), ("far", 1025, 3072.0)):
        if tag != only:
            continue
        cell = 2 * half / (n - 1)
        g = np.linspace(-half, half, n)
        x, z = np.meshgrid(g, g)
        h, rock, d = height(x, z)
        h.astype("<f4").tofile(os.path.join(OUT, tag + ".bin"))
        N = normals(h, cell)
        occ = raster(h, P, cell, half) if tag == "near" else h
        ao = np.zeros_like(h)
        for i in range(12):
            t = np.clip(horizon(occ, cell, i * np.pi / 6, 60 if tag == "near" else 900), 0, None)
            ao += 1 - t / np.sqrt(1 + t * t)
        ao = (ao / 12)**1.15
        # Faccia di scivolamento: pendio vicino all'angolo di riposo, sottovento.
        slip = ss(.42, .56, np.hypot(N[..., 0], N[..., 2])) * (N[..., 0] * np.cos(WIND) + N[..., 2] * np.sin(WIND) > 0) * (1 - rock)
        # Creste: curvatura convessa.
        b = h.copy()
        for _ in range(8):
            b[1:-1, 1:-1] = (b[:-2, 1:-1] + b[2:, 1:-1] + b[1:-1, :-2] + b[1:-1, 2:]) / 4
        crest = np.clip(.5 + (h - b) * (2.2 if tag == "near" else .25), 0, 1)
        Image.fromarray((np.dstack([rock, ao, slip, crest]) * 255).clip(0, 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, tag + "_mask.png"))
        Image.fromarray(((N[..., [0, 2, 1]] * .5 + .5) * 255).round().astype(np.uint8), "RGB").save(os.path.join(OUT, tag + "_nor.png"))
        sh = []
        for (a, e), w in zip(suns, (.018, .03, .10)):
            t = horizon(occ, cell, a, 260 if tag == "near" else 2400)
            m = 1 - ss(np.tan(e) - w, np.tan(e) + w, t)
            sh.append((m + np.roll(m, 1, 0) + np.roll(m, 1, 1) + np.roll(m, (1, 1), (0, 1))) / 4)
        Image.fromarray((np.dstack(sh) * 255).astype(np.uint8), "RGB").save(os.path.join(OUT, tag + "_sun.png"))
        print(tag, "quote", h.min().round(1), h.max().round(1), "pendenza max sabbia", np.degrees(np.arccos(N[..., 1][rock < .01].min())).round(1))
        if tag == "near":
            np.save(os.path.join(WORK, "near.npy"), h)
            L = np.array(meta["lights"]["day"]["to_sun"])
            im = np.clip((N @ L), 0, 1) * (.25 + .75 * sh[0]) + .15 * ao
            Image.fromarray((np.clip(im, 0, 1) * 255).astype(np.uint8)).save(os.path.join(WORK, "relief.png"))
        else:
            im = np.clip((N @ np.array(meta["lights"]["day"]["to_sun"])), 0, 1)
            Image.fromarray((im * 255).astype(np.uint8)).save(os.path.join(WORK, "relief_far.png"))
    json.dump(meta, open(os.path.join(OUT, "sector.json"), "w"), indent=1)


if __name__ == "__main__":
    main()
