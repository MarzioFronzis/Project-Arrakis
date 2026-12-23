"""Dispone le scansioni: basi delle pareti, imbocco, isole di roccia fra le dune.
Uso: python tools/m6r/scatter.py  -> assets/m6r/sector/rocks.json [id,x,y,z,yaw,pitch,roll,scala]"""
import json, os
import numpy as np
import sector as S

R = np.random.default_rng(48104)
H = np.fromfile(os.path.join(S.OUT, "near.bin"), "<f4").reshape(1025, 1025)
FRONT = {}  # direzione del lato buono della scansione, in gradi yaw (0 = +z)
out = []


def y(x, z):
    i, j = int(np.clip((x + 256) * 2, 0, 1023)), int(np.clip((z + 256) * 2, 0, 1023))
    return float(H[j:j + 2, i:i + 2].min())


RAD = {"namaqualand_boulder_02": 1.0, "namaqualand_boulder_03": 1.2, "namaqualand_boulder_04": 1.1, "namaqualand_boulder_05": .55, "namaqualand_boulder_06": .5,
       "namaqualand_cliff_01": 1.2, "namaqualand_cliff_02": 1.2, "mountainside": 1.2}


def put(k, x, z, yaw, s, sink, pitch=0.0, roll=0.0):
    # Appoggio sul punto piu' basso dell'impronta: sui pendii nessun lato resta sospeso.
    g = y(x, z)
    if k in RAD:
        g = min([g] + [y(x + np.cos(a) * RAD[k] * s, z + np.sin(a) * RAD[k] * s) for a in np.linspace(0, 6.28, 9)[:-1]])
    out.append([k, round(float(x), 2), round(g - sink * s, 2), round(float(z), 2), round(float(yaw), 3), round(float(pitch), 3), round(float(roll), 3), round(float(s), 3)])


e = S.spline(S.CTRL, 1.0)
t = np.gradient(e, axis=0)
t /= np.linalg.norm(t, axis=1, keepdims=True)
n = np.c_[-t[:, 1], t[:, 0]]
if np.median(S.signed(e[:, 0] + n[:, 0] * 3, e[:, 1] + n[:, 1] * 3)) > 0:
    n = -n
BIG = ["namaqualand_cliff_01", "namaqualand_cliff_02", "mountainside"]
MID = ["namaqualand_boulder_02", "namaqualand_boulder_03", "namaqualand_boulder_04"]
LOW = ["namaqualand_boulder_05", "namaqualand_boulder_06"]
i = 0
while i < len(e):
    p, q = e[i], n[i]
    if abs(p[0]) > 235:
        i += 5
        continue
    yaw = np.arctan2(q[0], q[1])
    refuge = np.hypot(p[0] + 42, p[1] + 62) < 24
    if R.random() < .62 and not refuge:
        k = BIG[R.choice(3, p=[.42, .33, .25])]
        s = {"namaqualand_cliff_01": R.uniform(1.0, 1.9), "namaqualand_cliff_02": R.uniform(.7, 1.1), "mountainside": R.uniform(.9, 1.5)}[k]
        put(k, *(p + q * R.uniform(-1.0, 1.0)), yaw + R.uniform(-.35, .35), s, 1.0)
    # Detriti a gruppi, dal grande al piccolo, allontanandosi dalla parete.
    if R.random() < .75 and not refuge:
        c = p + q * R.uniform(3.5, 7)
        put(MID[R.integers(3)], *c, R.uniform(0, 6.28), R.uniform(.9, 2.3), .35, R.uniform(-.2, .2), R.uniform(-.2, .2))
        for _ in range(R.integers(2, 6)):
            w = c + R.normal(0, 2.6, 2) + q * 1.5
            put(LOW[R.integers(2)], *w, R.uniform(0, 6.28), R.uniform(.35, 1.3), .15, R.uniform(-.4, .4), R.uniform(-.4, .4))
    i += int(R.uniform(7, 15))
# Isole fra le dune: solo massi chiusi. Le scansioni di parete sono gusci aperti e stanno soltanto contro le pareti.
B2, B3, B4 = MID
for cx, cz, parts in ((78, 22, [(B4, 0, 0, .5, 4.6), (B3, 5.5, -3.5, 3.6, 3.4), (B2, -6.5, 3, -.6, 3.6), (B4, 3, 5.5, 2.2, 2.4)]),
                      (-118, 12, [(B3, 0, 0, .3, 4.4), (B4, 6, -5, 3.3, 3.4), (B2, -5.5, -5, 2.8, 4.0), (B3, -6, 4, 1.2, 2.3)]),
                      (150, 118, [(B4, 0, 0, 1.2, 5.2), (B3, -7, 2, 4.3, 4.0), (B4, 6, 5, .9, 3.0), (B2, 1, -7, 2.0, 3.4)]),
                      (-70, 168, [(B3, 0, 0, 2.1, 4.2), (B4, -6, 4, -1.0, 3.0), (B2, 6, 2, .4, 3.0)])):
    for k, dx, dz, yw, s in parts:
        put(k, cx + dx, cz + dz, yw, s, .24, R.uniform(-.10, .10), R.uniform(-.10, .10))
    for _ in range(16):
        a, r = R.uniform(0, 6.28), R.uniform(7, 16)
        k = MID[R.integers(3)] if R.random() < .35 else LOW[R.integers(2)]
        put(k, cx + np.cos(a) * r, cz + np.sin(a) * r, R.uniform(0, 6.28), R.uniform(.4, 1.6), .38, R.uniform(-.3, .3), R.uniform(-.3, .3))
json.dump(out, open(os.path.join(S.OUT, "rocks.json"), "w"))
print("rocce", len(out))