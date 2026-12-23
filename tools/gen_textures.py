"""Texture originali e ripetibili (seed fisso). Uso: python tools/gen_textures.py"""
import os
import struct
import zlib

import numpy as np

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "textures")
rng = np.random.default_rng(48104)


def save(name, a):
    a = np.clip(a * 255 + 0.5, 0, 255).astype(np.uint8)
    h, w, c = a.shape
    raw = b"".join(b"\0" + a[y].tobytes() for y in range(h))

    def ch(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))

    with open(os.path.join(OUT, name + ".png"), "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + ch(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6 if c == 4 else 2, 0, 0, 0))
                + ch(b"IDAT", zlib.compress(raw, 9)) + ch(b"IEND", b""))


def fbm(n, beta, ax=1.0, ay=1.0):
    """Rumore ripetibile ai bordi per sintesi spettrale."""
    fx = np.fft.fftfreq(n) * n * ax
    fy = (np.fft.fftfreq(n) * n * ay)[:, None]
    r = np.sqrt(fx ** 2 + fy ** 2)
    r[0, 0] = 1
    s = np.fft.fft2(rng.standard_normal((n, n))) / r ** beta
    s[0, 0] = 0
    v = np.real(np.fft.ifft2(s))
    v -= v.min()
    return v / v.max()


def norm(v):
    return (v - v.min()) / (v.max() - v.min())


def grey(v, tint=(1, 1, 1)):
    return np.stack([v * t for t in tint], -1)


N = 512
yy, xx = np.mgrid[0:N, 0:N] / N

# Sabbia: RG = pendenza delle increspature, B = grana/variazione.
w = fbm(N, 2.2)
ph = 2 * np.pi * (9 * xx + 2 * yy) + (w - 0.5) * 16
hgt = (0.5 + 0.5 * np.sin(ph)) ** 1.6 * (0.45 + 0.55 * fbm(N, 1.8))
gx = np.roll(hgt, -1, 1) - np.roll(hgt, 1, 1)
gy = np.roll(hgt, -1, 0) - np.roll(hgt, 1, 0)
m = np.abs(np.stack([gx, gy])).max()
save("sand", np.stack([0.5 - gx / m * 0.5, 0.5 - gy / m * 0.5, np.clip(0.75 * fbm(N, 1.6) + 0.25 * rng.random((N, N)), 0, 1)], -1))

# Roccia: strati orizzontali deformati e fratture.
w = fbm(N, 2.0)
bands = 0.5 + 0.5 * np.sin(2 * np.pi * (11 * yy) + (w - 0.5) * 9)
bands = 0.6 * bands + 0.4 * (0.5 + 0.5 * np.sin(2 * np.pi * 29 * yy + (w - 0.5) * 14))
crack = np.clip(1 - np.abs(fbm(N, 1.5, 1.0, 0.35) - 0.5) * 26, 0, 1)
v = np.clip(0.60 + 0.24 * bands + 0.34 * (fbm(N, 1.2) - 0.5) - 0.20 * crack, 0, 1)
save("rock", grey(v, (1.0, 0.97, 0.93)))

# Intonaco di terra cruda: macchie larghe, paglia sottile.
v = 0.78 + 0.30 * (fbm(N, 1.7) - 0.5) + 0.16 * (fbm(N, 0.8, 0.2, 1.0) - 0.5)
save("plaster", grey(np.clip(v, 0, 1), (1.0, 0.98, 0.95)))

# Tessuto: trama e ordito.
n = 256
y2, x2 = np.mgrid[0:n, 0:n] / n
weave = 0.5 + 0.25 * np.sin(2 * np.pi * 32 * x2) + 0.25 * np.sin(2 * np.pi * 32 * y2)
fold = fbm(n, 2.0)
save("cloth", grey(np.clip(0.70 + 0.16 * weave + 0.30 * (fold - 0.5), 0, 1)))

# Metallo: graffi lunghi e sabbiatura.
v = 0.80 + 0.22 * (fbm(n, 1.0, 0.12, 1.0) - 0.5) + 0.26 * (fbm(n, 1.8) - 0.5)
save("metal", grey(np.clip(v, 0, 1), (1.0, 0.97, 0.92)))

# Pelle del verme: scaglie allungate con creste.
f1 = np.full((N, N), 9.0)
f2 = np.full((N, N), 9.0)
pts = rng.random((230, 2))
for px, py in pts:
    dx = np.abs(xx - px)
    dy = np.abs(yy - py)
    d = np.sqrt((np.minimum(dx, 1 - dx) * 2.6) ** 2 + np.minimum(dy, 1 - dy) ** 2)
    f2 = np.where(d < f1, f1, np.minimum(f2, d))
    f1 = np.minimum(f1, d)
edge = np.clip((f2 - f1) * 26, 0, 1)
wr = 0.5 + 0.5 * np.sin(2 * np.pi * 14 * yy + (fbm(N, 2.0) - 0.5) * 22)
v = 0.62 + 0.15 * edge + 0.14 * wr + 0.42 * (fbm(N, 1.5) - 0.5)
save("worm", grey(np.clip(v, 0, 1), (1.0, 0.96, 0.90)))

# Sbuffo morbido per particelle.
n = 128
y3, x3 = np.mgrid[0:n, 0:n] / (n - 1) * 2 - 1
r = np.sqrt(x3 ** 2 + y3 ** 2)
a = np.clip(1 - r, 0, 1) ** 1.3 * (0.45 + 0.9 * fbm(n, 1.7))
save("puff", np.dstack([np.ones((n, n, 3)), np.clip(a, 0, 1)]))
print("texture ok")
