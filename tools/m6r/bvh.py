"""Lettura BVH e cinematica diretta vettoriale (numpy). Sorgente: CMU Graphics Lab Motion Capture Database."""
import numpy as np


def quat_axis(ax, a):
    q = np.zeros(a.shape + (4,))
    q[..., 0] = np.cos(a / 2)
    q[..., 1 + ax] = np.sin(a / 2)
    return q


def mul(a, b):
    w, x, y, z = np.moveaxis(a, -1, 0)
    W, X, Y, Z = np.moveaxis(b, -1, 0)
    return np.stack([w * W - x * X - y * Y - z * Z, w * X + x * W + y * Z - z * Y, w * Y - x * Z + y * W + z * X, w * Z + x * Y - y * X + z * W], -1)


def inv(q):
    return q * np.array([1, -1, -1, -1.0])


def rot(q, v):
    u = q[..., 1:]
    t = 2 * np.cross(u, v)
    return v + q[..., :1] * t + np.cross(u, t)


def between(a, b):
    """Rotazione minima che porta a su b."""
    a, b = a / np.linalg.norm(a, axis=-1, keepdims=True), b / np.linalg.norm(b, axis=-1, keepdims=True)
    q = np.concatenate([1 + (a * b).sum(-1, keepdims=True), np.cross(a, b)], -1)
    return q / np.linalg.norm(q, axis=-1, keepdims=True)


class Bvh:
    """names, parent, offset (j,3), rot (f,j,4) locali, root (f,3), dt. Il fotogramma 0 e' la posa a T."""

    def __init__(s, path):
        tok = open(path, encoding="utf-8", errors="replace").read().split("MOTION")
        s.names, s.parent, off, ch, st = [], [], [], [], []
        end = False
        for ln in tok[0].splitlines():
            w = ln.split()
            if not w:
                continue
            if w[0] in ("ROOT", "JOINT"):
                s.parent.append(st[-1] if st else -1)
                st.append(len(s.names))
                s.names.append(w[1])
                off.append([0, 0, 0])
                ch.append([])
            elif w[0] == "End":
                end = True
                st.append(-9)
            elif w[0] == "OFFSET" and not end:
                off[st[-1]] = [float(q) for q in w[1:4]]
            elif w[0] == "CHANNELS":
                ch[st[-1]] = w[2:]
            elif w[0] == "}":
                end = False
                st.pop()
        s.offset = np.array(off, float)
        m = tok[1].split("\n", 3)
        s.dt = float(m[2].split(":")[1])
        D = np.array(m[3].split(), float).reshape(int(m[1].split(":")[1]), -1)
        s.rot = np.zeros((len(D), len(s.names), 4))
        c = 0
        for j, k in enumerate(ch):
            q = np.tile([1.0, 0, 0, 0], (len(D), 1))
            for n in k:
                if n.endswith("position"):
                    if j == 0:
                        if not hasattr(s, "root"):
                            s.root = np.zeros((len(D), 3))
                        s.root[:, "XYZ".index(n[0])] = D[:, c]
                else:
                    q = mul(q, quat_axis("XYZ".index(n[0]), np.radians(D[:, c])))
                c += 1
            s.rot[:, j] = q

    def fk(s):
        G, P = np.zeros_like(s.rot), np.zeros(s.rot.shape[:2] + (3,))
        for j, p in enumerate(s.parent):
            if p < 0:
                G[:, j], P[:, j] = s.rot[:, j], s.root
            else:
                G[:, j] = mul(G[:, p], s.rot[:, j])
                P[:, j] = P[:, p] + rot(G[:, p], s.offset[j])
        return G, P