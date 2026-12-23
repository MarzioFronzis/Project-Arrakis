"""Retarget CMU -> scheletro di Narem e archivio per il motion matching.
Uso: python tools/m6r/motion.py  -> assets/m6r/narem/motion.bin + motion.json (30 Hz)"""
import json, os, struct, sys
import concurrent.futures as cf
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bvh as V
from bvh import mul, inv, rot, between

R = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(R, "assets", "m6r", "narem")
MAP = [("hips", "Hips"), ("spine", "Spine"), ("chest", "Spine1"), ("neck", "Neck1"), ("head", "Head")]
for a, b in (("L", "Left"), ("R", "Right")):
    MAP += [("clav_" + a, b + "Shoulder"), ("arm_" + a, b + "Arm"), ("fore_" + a, b + "ForeArm"), ("hand_" + a, b + "Hand"),
            ("thigh_" + a, b + "UpLeg"), ("shin_" + a, b + "Leg"), ("foot_" + a, b + "Foot"), ("toe_" + a, b + "ToeBase")]
BONES = [m[0] for m in MAP]
NB = len(BONES)
# ripresa: (gruppo, inizio s, fine s, specchio)
CLIPS = [("loco", t, 0, 99, 1) for t in ("16_11 16_12 16_15 16_16 16_17 16_18 16_19 16_20 16_21 16_33 16_34 16_35 16_36 16_37 16_38 16_39 16_40 16_41 16_42 16_43 16_44 "
                                          "16_48 16_49 16_51 16_53 16_55 16_57 16_08 02_01 02_03 35_01 104_06 09_01").split()]
CLIPS += [("loco", "82_08", 3.0, 14.0, 0), ("loco", "69_13", 0, 20, 0), ("loco", "38_04", 0, 24, 1), ("loco", "69_16", 0, 9, 0), ("loco", "69_18", 0, 8.5, 0)]
CLIPS += [("sneak", "77_34", 0.6, 9.2, 1), ("sneak", "77_32", 0.8, 15.5, 1), ("sneak", "77_30", .6, 10, 0)]
CLIPS += [("jump", "16_05", 0, 9, 0), ("jumprun", "75_01", 0, 9, 0), ("jumpup", "13_39", 0, 9, 0), ("idle", "82_08", 0, 7.5, 0), ("look", "77_01", 0, 9, 0), ("wait", "40_10", 0, 14, 0),
          ("pickup", "69_73", 0, 5, 0), ("reach", "80_08", 0, 7.2, 0), ("wrench", "62_01", 0, 9, 0), ("drink", "79_38", 0, 4.4, 0), ("sit", "86_09", 8, 36, 0), ("steps", "13_35", 0, 10, 0),
          ("ledge", "82_02", 0, 12, 0)]
IX = {b: i for i, b in enumerate(BONES)}
SW = [IX[b[:-1] + ("R" if b[-1] == "L" else "L")] if b[-2] == "_" else IX[b] for b in BONES]


def rest():
    d = open(os.path.join(OUT, "narem.glb"), "rb").read()
    j = json.loads(d[20:20 + struct.unpack("<I", d[12:16])[0]])
    N = j["nodes"]
    par = {c: i for i, n in enumerate(N) for c in n.get("children", [])}
    ix = {n["name"]: i for i, n in enumerate(N)}

    def glob(i):
        t, q = np.array(N[i].get("translation", [0, 0, 0]), float), np.array(N[i].get("rotation", [0, 0, 0, 1]), float)
        q = q[[3, 0, 1, 2]]
        if i in par:
            T, Q = glob(par[i])
            return T + rot(Q, t), mul(Q, q)
        return t, q
    g = {n: glob(ix[n]) for n in BONES + ["root"]}
    return {n: g[n][0] for n in g}, {n: g[n][1] for n in g}, {b: (N[par[ix[b]]]["name"]) for b in BONES}


RP, RQ, PAR = rest()
CHILD = {"arm": "fore", "fore": "hand", "thigh": "shin", "shin": "foot", "foot": "toe"}


def smooth(x, s):
    k = np.exp(-.5 * (np.arange(-int(3 * s), int(3 * s) + 1) / s)**2)
    k /= k.sum()
    p = len(k) // 2
    return np.stack([np.convolve(np.pad(x[:, i], p, mode="edge"), k, "valid") for i in range(x.shape[1])], 1)


def ik(hip, ankle, l1, l2, pole):
    d = ankle - hip
    L = np.clip(np.linalg.norm(d, axis=-1, keepdims=True), .2, (l1 + l2) * .998)
    u = d / np.linalg.norm(d, axis=-1, keepdims=True)
    ca = np.clip((l1 * l1 + L * L - l2 * l2) / (2 * l1 * L), -1, 1)
    p = pole - u * (pole * u).sum(-1, keepdims=True)
    p /= np.linalg.norm(p, axis=-1, keepdims=True) + 1e-9
    return hip + u * l1 * ca + p * l1 * np.sqrt(1 - ca * ca), hip + u * L


def retarget(c):
    grp, take, t0, t1, mir = c
    b = V.Bvh(os.path.join(R, ".tools", "src", "cmu", take + ".bvh"))
    G, P = b.fk()
    hz = round(1 / b.dt)
    n = b.names
    T, TP = G[0], P[0]
    st = hz // 30
    a, z = 1 + int(t0 * hz), min(len(G), 1 + int(t1 * hz))
    G, P = G[a:z:st], P[a:z:st]
    f = len(G)
    src = [n.index(s) for _, s in MAP]
    D = mul(G[:, src], inv(T[src]))
    # Scala dalla lunghezza reale delle gambe.
    ln = lambda p, *q: sum(np.linalg.norm(p[a] - p[b]) for a, b in zip(q, q[1:]))
    k = ln(RP, "thigh_L", "shin_L", "foot_L") / ln(TP, *(n.index("Left" + w) for w in ("UpLeg", "Leg", "Foot")))
    # Allinea le direzioni delle ossa lunghe: la posa di riposo di Narem ha le braccia abbassate.
    A = np.tile([1.0, 0, 0, 0], (NB, 1))
    for i, (nb, sb) in enumerate(MAP):
        s = nb.split("_")
        if s[0] in ("arm", "fore", "thigh", "shin"):
            ch = n.index({"arm": "ForeArm", "fore": "Hand", "thigh": "Leg", "shin": "Foot"}[s[0]].join([sb[:4] if s[1] == "L" else sb[:5], ""]))
            A[i] = between(RP[CHILD[s[0]] + "_" + s[1]] - RP[nb], TP[ch] - TP[src[i]])
        elif s[0] == "hand":
            # Mano distesa lungo l'avambraccio nella posa a T: qui la direzione di riposo e' quella modellata.
            g = 1.0 if s[1] == "L" else -1.0
            ch, el = n.index(sb), n.index(sb.replace("Hand", "ForeArm"))
            f_ = A[IX["fore_" + s[1]]]
            A[i] = mul(between(rot(f_, np.array([.3029 * g, -.8746, .3786])), TP[ch] - TP[el]), f_)
    Q = mul(D, A)
    # Spalle smorzate, collo diviso con la testa.
    ident = np.array([1.0, 0, 0, 0])
    for s in "LR":
        i = IX["clav_" + s]
        q = mul(inv(Q[:, IX["chest"]]), Q[:, i])
        q = q * np.sign(q[:, :1])
        q = q * .55 + ident * .45
        Q[:, i] = mul(Q[:, IX["chest"]], q / np.linalg.norm(q, axis=1, keepdims=True))
    # Radice: proiezione del bacino, orientamento medio di bacino e torace.
    fw = rot(Q[:, 0], np.tile([0, 0, 1.0], (f, 1))) + rot(Q[:, IX["chest"]], np.tile([0, 0, 1.0], (f, 1)))
    fw = smooth(fw[:, [0, 2]], 7)
    yaw = np.unwrap(np.arctan2(fw[:, 0], fw[:, 1]))
    mid = (RP["thigh_L"] + RP["thigh_R"]) / 2 - RP["hips"]
    hp = (P[:, n.index("LeftUpLeg")] + P[:, n.index("RightUpLeg")]) / 2 * k - rot(Q[:, 0], np.tile(mid, (f, 1)))
    rt = smooth(hp[:, [0, 2]], 5)
    yq = V.quat_axis(1, -yaw)
    Q = mul(yq[:, None], Q)

    def loc(p):
        q = p.copy()
        q[:, 0] -= rt[:, 0]
        q[:, 2] -= rt[:, 1]
        return rot(yq, q)
    # Pavimento: quota della caviglia in appoggio, ricondotta a quella di Narem.
    ank = {s: P[:, n.index(w + "Foot")] * k for s, w in (("L", "Left"), ("R", "Right"))}
    toe = {s: P[:, n.index(w + "ToeBase")] * k for s, w in (("L", "Left"), ("R", "Right"))}
    floor = min(np.percentile(ank["L"][:, 1], 12), np.percentile(ank["R"][:, 1], 12)) - RP["foot_L"][1]
    H = loc(hp)
    H[:, 1] -= floor
    con, foot = {}, {}
    for s in "LR":
        v = np.linalg.norm(np.gradient(toe[s], axis=0), axis=1) * 30
        va = np.linalg.norm(np.gradient(ank[s], axis=0), axis=1) * 30
        lo = toe[s][:, 1] - np.percentile(toe[s][:, 1], 8)
        c_ = (np.minimum(v, va) < .55) & (lo < .06)
        c_ = np.convolve(c_, np.ones(3) / 3, "same") > .5
        con[s] = c_
        foot[s] = loc(ank[s])
        foot[s][:, 1] -= floor
        # Pianta parallela al suolo in appoggio pieno.
        i = IX["foot_" + s]
        flat = c_ & (va < .25) & (lo < .03)
        if flat.sum() > 4:
            y = rot(Q[flat][:, i], np.tile([0, 0, 1.0], (flat.sum(), 1)))
            pit = np.median(np.arctan2(y[:, 1], np.hypot(y[:, 0], y[:, 2])))
            cor = V.quat_axis(0, np.array([pit]))
            for j in (i, IX["toe_" + s]):
                Q[:, j] = mul(Q[:, j], cor)
    # Gambe: IK verso la caviglia della ripresa, cosi' l'appoggio resta esatto anche con proporzioni diverse.
    hq = Q[:, 0]
    for s in "LR":
        hip = H + rot(hq, np.tile(RP["thigh_" + s] - RP["hips"], (f, 1)))
        l1, l2 = np.linalg.norm(RP["shin_" + s] - RP["thigh_" + s]), np.linalg.norm(RP["foot_" + s] - RP["shin_" + s])
        fwd = rot(Q[:, IX["thigh_" + s]], np.tile([0, 0, 1.0], (f, 1)))
        ff = rot(Q[:, IX["foot_" + s]], np.tile([0, 0, 1.0], (f, 1)))
        kn, an = ik(hip, foot[s], l1, l2, fwd + .35 * ff)
        foot[s] = an
        for bn, d in (("thigh_", kn - hip), ("shin_", an - kn)):
            i = IX[bn + s]
            cur = rot(Q[:, i], np.tile(RP[("shin_" if bn == "thigh_" else "foot_") + s] - RP[bn + s], (f, 1)))
            Q[:, i] = mul(between(cur, d), Q[:, i])

    def pack(Q, H, foot, con, sg):
        G = np.stack([mul(Q[:, i], RQ[b]) for i, b in enumerate(BONES)], 1)
        L = np.stack([mul(inv(G[:, IX[PAR[b]]] if PAR[b] in IX else np.tile(RQ["root"], (f, 1))), G[:, i]) for i, b in enumerate(BONES)], 1)
        for i in range(1, f):
            fl = (L[i] * L[i - 1]).sum(-1) < 0
            L[i][fl] *= -1
        vel = rot(yq, np.c_[np.gradient(rt[:, 0]), np.zeros(f), np.gradient(rt[:, 1])] * 30)
        w = np.gradient(yaw) * 30
        return np.c_[L[..., [1, 2, 3, 0]].reshape(f, -1), H, vel[:, 0] * sg, vel[:, 2], w * sg, con["L"], con["R"], foot["L"], foot["R"]].astype(np.float32)
    out = [(grp, take, pack(Q, H, foot, con, 1))]
    if mir:
        M = np.array([-1.0, 1, 1])
        out.append((grp, take + "m", pack((Q * np.array([1, 1, -1, -1.0]))[:, SW], H * M, {"L": foot["R"] * M, "R": foot["L"] * M}, {"L": con["R"], "R": con["L"]}, -1)))
    return out


def features(d):
    """Traiettoria futura (0,2 0,4 0,6 s), direzioni, piedi e loro velocita', velocita' della radice."""
    o, n = NB * 4, len(d)
    end = max(0, n - 1)
    calm = np.hypot(d[end, o + 3], d[end, o + 4]) < .2
    F = np.zeros((n, 26))
    fl, fr = d[:, o + 8:o + 11], d[:, o + 11:o + 14]
    vel, w = d[:, o + 3:o + 5], d[:, o + 5]
    F[:, 12:15], F[:, 15:18] = fl, fr
    F[:, 18:21], F[:, 21:24] = np.gradient(fl, axis=0) * 30, np.gradient(fr, axis=0) * 30
    F[:, 24:26] = vel
    ok = np.zeros(n, np.float32)
    for i in range(n):
        x = z = a = 0.0
        for k in range(18):
            j = min(i + k, end)
            c, s = np.cos(a), np.sin(a)
            x += (vel[j, 0] * c + vel[j, 1] * s) / 30
            z += (-vel[j, 0] * s + vel[j, 1] * c) / 30
            a += w[j] / 30
            if k % 6 == 5:
                q = k // 6
                F[i, q * 2:q * 2 + 2] = x, z
                F[i, 6 + q * 2:8 + q * 2] = np.sin(a), np.cos(a)
        ok[i] = i + 18 < n or (calm and i + 4 < n)
    return F, ok


WT = [1.0] * 6 + [.9] * 6 + [.75] * 6 + [.75] * 6 + [.8] * 2
if __name__ == "__main__":
    with cf.ProcessPoolExecutor(6) as ex:
        res = [q for r in ex.map(retarget, CLIPS) for q in r]
    meta, at = [], 0
    for g, t, d in res:
        meta.append({"g": g, "t": t, "a": at, "n": len(d)})
        at += len(d)
    D = np.concatenate([r[2] for r in res])
    D.astype("<f4").tofile(os.path.join(OUT, "motion.bin"))
    json.dump({"bones": BONES, "stride": D.shape[1], "clips": meta}, open(os.path.join(OUT, "motion.json"), "w"))
    # Caratteristiche normalizzate per gruppo di grandezze e gia' pesate; quelle non valide hanno la prima a 1e6.
    L = [r for r in res if r[0] in ("loco", "sneak")]
    FF = [features(r[2]) for r in L]
    X = np.concatenate([f[0] for f in FF])
    ok = np.concatenate([f[1] for f in FF])
    sc = np.zeros(26)
    for a, b in ((0, 2), (2, 4), (4, 6), (6, 12), (12, 18), (18, 24), (24, 26)):
        sc[a:b] = 1 / X[:, a:b].std(0).mean()
    sc *= np.array(WT) / np.sqrt(np.array([6] * 6 + [6] * 6 + [6] * 6 + [6] * 6 + [2] * 2))
    X = X * sc
    X[ok < .5, 0] = 1e6
    assert [m["g"] for m in meta[:len(L)]] == [r[0] for r in L]
    X.astype("<f4").tofile(os.path.join(OUT, "motion_feat.bin"))
    json.dump({"bones": BONES, "stride": D.shape[1], "clips": meta, "scale": sc.tolist()}, open(os.path.join(OUT, "motion.json"), "w"))
    print("fotogrammi", len(D), "campi", D.shape[1], "MB", round(D.nbytes / 1e6, 2), "nan", int(np.isnan(D).sum()))
    for g in dict.fromkeys(m["g"] for m in meta):
        s = np.concatenate([r[2] for r in res if r[0] == g])
        o = NB * 4
        print(g, len(s), "bacino y %.2f..%.2f" % (s[:, o + 1].min(), s[:, o + 1].max()), "vel max %.1f" % np.hypot(s[:, o + 3], s[:, o + 4]).max(), "appoggi %.2f %.2f" % (s[:, o + 6].mean(), s[:, o + 7].mean()),
              "caviglia in appoggio %.3f" % np.median(s[s[:, o + 6] > 0, o + 9]))