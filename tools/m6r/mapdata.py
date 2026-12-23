"""Mappa del settore disegnata dal rilievo vero: ombreggiatura, curve di livello, roccia. -> assets/m6r/sector/map.png"""
import json
import numpy as np
from PIL import Image, ImageFilter

h = np.fromfile("assets/m6r/sector/near.bin", "<f4").reshape(1025, 1025)[::2, ::2][:512, :512]
gy, gx = np.gradient(h)
sh = np.clip(.90 + (-gx * .8 - gy * .6) * .45, .45, 1.15)
base = np.array([.80, .66, .47])[None, None] * sh[..., None]
rock = np.zeros((512, 512))
yy, xx = np.mgrid[0:512, 0:512]
for r in json.load(open("assets/m6r/sector/rocks.json")):
    q = np.hypot(xx - (r[1] + 256), yy - (r[3] + 256))
    rock = np.maximum(rock, np.clip(1.2 - q / max(1.0, r[7] * .9), 0, 1))
safe = np.fromfile("assets/m6r/sector/rock.bin", np.uint8).reshape(128, 128)
safe = np.asarray(Image.fromarray(((safe == 0) * 255).astype(np.uint8)).resize((512, 512), 3).filter(ImageFilter.GaussianBlur(3))) / 255.
base = base * (1 - .38 * safe[..., None]) + np.array([.42, .25, .16]) * .38 * safe[..., None]
base = base * (1 - .75 * rock[..., None]) + np.array([.30, .19, .13]) * .75 * rock[..., None]
lev = np.abs(((h / 4) % 1) - .5) > .465
base[lev] *= .84
n = np.random.default_rng(1).normal(0, .018, (512, 512, 1))
Image.fromarray((np.clip(base + n, 0, 1) * 255).astype(np.uint8)).save("assets/m6r/sector/map.png")