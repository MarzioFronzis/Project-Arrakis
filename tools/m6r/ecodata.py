"""Dati per l'ecologia: distanza dalla roccia (celle di 4 m) e profilo superiore del verme per la cavalcata."""
import json, os, struct
import numpy as np
from PIL import Image
R = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
A = os.path.join(R, "assets", "m6r")
m = np.array(Image.open(os.path.join(A, "sector", "near_mask.png")).convert("RGBA"))[..., 0] / 255.0
C = 4.0
n = 128
xs = -256 + C * (np.arange(n) + .5)
X, Z = np.meshgrid(xs, xs)
wall = np.array([[m[int((z + 256) * 2) - 3:int((z + 256) * 2) + 4, int((x + 256) * 2) - 3:int((x + 256) * 2) + 4].max() > .35 for x in xs] for z in xs])
wx, wz = X[wall], Z[wall]
d = np.array([[np.hypot(wx - x, wz - z).min() for x in xs] for z in xs])
rock = d < 13                                   # detriti ai piedi delle pareti
rock |= (Z < -72) & (d < 26)                    # fondo del canyon
SAFE = [(-118, 12, 18), (77, 22, 18), (-70, 168, 17), (150, 118, 18), (-42, -50, 21)]
for x, z, r in SAFE:
    rock |= np.hypot(X - x, Z - z) < r
rx, rz = X[rock], Z[rock]
D = np.array([[0 if rock[j, i] else np.hypot(rx - xs[i], rz - xs[j]).min() for i in range(n)] for j in range(n)])
D.clip(0, 255).astype(np.uint8).tofile(os.path.join(A, "sector", "rock.bin"))
print("roccia %.0f%%  distanza max %.0f m" % (rock.mean() * 100, D.max()))

b = open(os.path.join(A, "worm", "worm.glb"), "rb").read()
L = struct.unpack("<I", b[12:16])[0]
j = json.loads(b[20:20 + L])
B = b[28 + L:]
a = j["accessors"][j["meshes"][0]["primitives"][0]["attributes"]["POSITION"]]
v = j["bufferViews"][a["bufferView"]]
P = np.frombuffer(B, "<f4", a["count"] * 3, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, 3)
s = -P[:, 2] if P[:, 2].min() < -50 else P[:, 2]
print("asse verme", P.min(0), P.max(0))
xo = [0, .4, .8, 1.4, 2.4, 3.6]
T = []
for q in np.arange(0, 118, .5):
    row = []
    for x in xo:
        k = (np.abs(s - q) < 1.0) & (P[:, 1] > 0)
        k2 = k & (np.abs(np.abs(P[:, 0]) - x) < (.55 if x < 1 else .8))
        row.append(round(float(np.median(P[k2, 1])), 3) if k2.any() else (row[-1] if row else 0.0))
    T.append(row)
json.dump({"x": xo, "step": .5, "top": T}, open(os.path.join(A, "worm", "top.json"), "w"))
print("dorso a 20 m", T[40], "a 40 m", T[80])