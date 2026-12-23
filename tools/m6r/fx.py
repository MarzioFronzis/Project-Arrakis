"""Texture di polvere: sbuffi morbidi (4 varianti in atlante 2x2) e fumo di sabbia a strie."""
import os, sys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
import sector as S
O = os.path.join(S.ROOT, "assets", "m6r", "fx")
g = np.linspace(-1, 1, 256)
x, y = np.meshgrid(g, g)
rows = []
for j in range(2):
    r = []
    for i in range(2):
        s = 10 * (j * 2 + i)
        q = np.hypot(x + .16 * S.fbm(x * 2.2, y * 2.2, s, 3), y + .16 * S.fbm(x * 2.2, y * 2.2, s + 5, 3))
        n = .5 + .5 * S.fbm(x * 3 + s, y * 3, s + 1, 5, .55)
        a = np.clip(1 - q / .92, 0, 1)**1.25 * np.clip(n * 1.9 - .35, 0, 1)
        l = np.clip(.72 + .5 * S.fbm(x * 2 + s, y * 2, s + 2, 4) - .22 * y, 0, 1)
        r.append(np.dstack([l, l, l, np.clip(a * 1.25, 0, 1)]))
    rows.append(np.hstack(r))
Image.fromarray((np.vstack(rows) * 255).astype(np.uint8), "RGBA").save(os.path.join(O, "puff.png"))