"""Blender: fauna, oggetti di missione e nave. Superfici scolpite per profili, mappe cotte dalla versione densa.
Uso: blender -b --factory-startup -P tools/m6r/things_build.py -- scarab|sferza|signaler|marker|wreck|cistern|ship|kit"""
import math
import os
import sys
import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bake as B

WHAT = sys.argv[-1]
OUT = os.path.join(B.ROOT, "assets", "m6r", "things")
bpy.ops.wm.read_factory_settings(use_empty=True)
S = bpy.context.scene
PAIRS = []
rng = np.random.default_rng(abs(hash(WHAT)) % 1000 if False else sum(map(ord, WHAT)))


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def hsh(ix, iy, s):
    n = (ix.astype(np.int64) * 374761393 + iy.astype(np.int64) * 668265263 + s * 1274126177) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0 * 2 - 1


def noise(x, y, s, py=64):
    ix, iy = np.floor(x), np.floor(y)
    fx, fy = x - ix, y - iy
    u, v = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    w = lambda a, b: hsh(a, np.mod(b, py), s)
    return (w(ix, iy) * (1 - u) + w(ix + 1, iy) * u) * (1 - v) + (w(ix, iy + 1) * (1 - u) + w(ix + 1, iy + 1) * u) * v


def curve(pts):
    """Interpolazione morbida (Catmull-Rom) di punti chiave (u, valori...)."""
    p = np.array(pts, float)

    def f(u):
        k = np.clip(np.searchsorted(p[:, 0], u) - 1, 0, len(p) - 2)
        a, b = p[k], p[k + 1]
        c, d = p[np.maximum(k - 1, 0)], p[np.minimum(k + 2, len(p) - 1)]
        h = (b[:, 0] - a[:, 0])[:, None]
        t = ((u - a[:, 0])[:, None]) / h
        m0 = (b[:, 1:] - c[:, 1:]) / (b[:, :1] - c[:, :1]) * h
        m1 = (d[:, 1:] - a[:, 1:]) / (d[:, :1] - a[:, :1]) * h
        t2, t3 = t * t, t * t * t
        return (2 * t3 - 3 * t2 + 1) * a[:, 1:] + (t3 - 2 * t2 + t) * m0 + (-2 * t3 + 3 * t2) * b[:, 1:] + (t3 - t2) * m1
    return f


def loft(name, keys, mat, disp=None, hi=(420, 220), lo=(26, 14), e=2.0, part=None, ext=None, up=(0, 0, 1), ulo=None):
    """keys: (u, x, y, z, semilarghezza, semialtezza). disp(u, a, c, s): rilievo radiale in metri; a = giro 0..1 dal dorso."""
    F = curve(keys)
    res = []
    for tag, (nu, nv) in (("h", hi), ("l", lo)):
        u = np.linspace(0, 1, nu)
        if ulo and tag == "l":
            u = np.array(ulo, float)
            nu = len(u)
        q = F(u)
        C, W, H = q[:, :3], np.maximum(q[:, 3], 1e-4), np.maximum(q[:, 4], 1e-4)
        T = np.gradient(C, axis=0)
        T /= np.linalg.norm(T, axis=1, keepdims=True) + 1e-9
        R = np.cross(T, np.array(up, float))
        R /= np.linalg.norm(R, axis=1, keepdims=True) + 1e-9
        U = np.cross(R, T)
        a = np.linspace(0, 1, nv + 1)
        th = a * 2 * np.pi + np.pi
        c, s = np.cos(th), np.sin(th)
        cc, sn = np.sign(c) * np.abs(c)**(2 / e), np.sign(s) * np.abs(s)**(2 / e)
        uu, aa = np.meshgrid(u, np.mod(a + .5, 1), indexing="ij")
        d = np.zeros_like(uu)
        if disp:
            d = disp(uu, aa, np.broadcast_to(c, uu.shape), np.broadcast_to(s, uu.shape))
        k = 1 + d / np.maximum(np.sqrt((W[:, None] * sn)**2 + (H[:, None] * cc)**2), 1e-4)
        k = 1 + (k - 1) * np.minimum(1, np.minimum(uu, 1 - uu) * 40)
        P = C[:, None] + R[:, None] * (W[:, None] * sn * k)[..., None] + U[:, None] * (H[:, None] * cc * k)[..., None]
        i, j = np.meshgrid(np.arange(nu - 1), np.arange(nv), indexing="ij")
        b = (i * (nv + 1) + j).ravel()
        f = np.c_[b, b + 1, b + nv + 2, b + nv + 1]  # facce verso l'esterno
        me = bpy.data.meshes.new(name)
        me.from_pydata(P.reshape(-1, 3).tolist(), [], f.tolist())
        uv = me.uv_layers.new(name="UVMap")
        li = np.empty(len(me.loops), np.int32)
        me.loops.foreach_get("vertex_index", li)
        # UV a lunghezza d'arco: anche le testate dei blocchi ricevono i loro pixel.
        su = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=2).mean(1))]
        cv = np.linalg.norm(np.diff(P, axis=1), axis=2).sum(1).max()
        g = np.stack(np.meshgrid(su, a * cv, indexing="ij"), -1).reshape(-1, 2) / max(su[-1], cv)
        uv.data.foreach_set("uv", g[li].astype(np.float32).ravel())
        for p in me.polygons:
            p.use_smooth = True
        me.update()
        o = bpy.data.objects.new(name + "_" + tag, me)
        S.collection.objects.link(o)
        res.append(o)
    h, l = res
    h.data.materials.append(bpy.data.materials[mat])
    l["keep_uv"] = True
    l["part"] = part or WHAT
    r = float(np.median(np.maximum(F(np.linspace(0, 1, 30))[:, 3], F(np.linspace(0, 1, 30))[:, 4])))
    l["ext"] = ext or max(.002, r * .35)
    PAIRS.append((h, l))
    return h, l


def tube(name, pts, r, mat, lo=(14, 8), hi=(160, 48), disp=None, part=None, taper=1.0, e=2.0):
    pts = np.array(pts, float)
    L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))]
    L /= L[-1]
    k = [(L[i], *pts[i], r * (1 + (taper - 1) * L[i]), r * (1 + (taper - 1) * L[i])) for i in range(len(pts))]
    t = pts[-1] - pts[0]
    k = [(0, *(pts[0]), 1e-4, 1e-4)] + [((.012 + .976 * q[0]), *q[1:]) for q in k] + [(1, *(pts[-1]), 1e-4, 1e-4)]
    return loft(name, k, mat, disp, hi, lo, part=part, up=(0, 1, 0) if abs(t[2]) > np.linalg.norm(t[:2]) else (0, 0, 1), e=e)


def slab(name, c, half, mat, disp=None, lo=(8, 12), hi=(260, 260), part=None, e=6.0):
    """Blocco smussato: profilo lungo z."""
    x, y, z = c
    a, b, h = half
    return loft(name, [(0, x, y, z - h, 1e-3, 1e-3), (.03, x, y, z - h * .98, a * .94, b * .94), (.09, x, y, z - h * .93, a, b), (.5, x, y, z, a, b), (.91, x, y, z + h * .93, a, b), (.97, x, y, z + h * .98, a * .94, b * .94),
                       (1, x, y, z + h, 1e-3, 1e-3)], mat, disp, hi, lo, e=e, part=part, up=(0, 1, 0),
                ulo=(0, .015, .03, .09, .3, .5, .7, .91, .97, .985, 1))


def finish(size, ao_dist):
    lows = [l for _, l in PAIRS]
    B.unwrap(lows, margin=.004)
    B.bake(PAIRS, size, OUT, WHAT, ao=10, ao_dist=ao_dist)
    for h, _ in PAIRS:
        bpy.data.objects.remove(h)
    for p in sorted({l["part"] for l in lows}):
        g = [l for l in lows if l["part"] == p]
        B.act(*g)
        if len(g) > 1:
            bpy.ops.object.join()
        o = bpy.context.view_layer.objects.active
        o.data.materials.clear()
        o.name = o.data.name = p
        lows = [l for l in lows if l not in g]
    B.act(*[o for o in S.objects if o.type == "MESH"])
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, WHAT + ".glb"), export_format="GLB", use_selection=True, export_materials="NONE", export_yup=True, export_animations=False)
    for o in S.objects:
        if o.type == "MESH":
            o.data.calc_loop_triangles()
            print("PART", o.name, len(o.data.loop_triangles), flush=True)


def leg(pre, seg, spines, seed, mat="shell"):
    """Segmenti rigidi di zampa: origine all'articolazione, asse verso -Z."""
    for nm, L, r0, r1, bulge in seg:
        def d(u, a, c, s, r0=r0, sd=seed):
            q = np.zeros_like(u)
            for i in range(spines):
                p = .15 + .75 * i / max(1, spines - 1)
                q += r0 * 1.1 * np.exp(-((u - p) / .012)**2 - ((np.minimum(a, 1 - a) - .0) / .035)**2)
            return q + r0 * (.10 * noise(u * 30, a * 14, sd, 14) + .22 * np.exp(-((a - .5) / .05)**2) * ss(0, .1, u) * ss(1, .9, u) + .05 * noise(u * 120, a * 60, sd + 1, 60))
        loft(pre + nm, [(0, 0, 0, r0 * .35, r0 * .25, r0 * .25), (.04, 0, 0, r0 * .2, r0 * .75, r0 * .8), (.10, 0, 0, -L * .05, r0, r0 * 1.1), (.35, 0, bulge * .6, -L * .33, r0 * .95, r0 * 1.25), (.75, 0, bulge, -L * .73, (r0 + r1) * .5, (r0 + r1) * .55),
                        (.96, 0, 0, -L * .98, r1, r1), (1, 0, 0, -L, r1 * .2, r1 * .2)], mat, d, (260, 120), (9, 7), part=pre + nm, up=(0, 1, 0))


if WHAT == "scarab":
    B.material("shell", (.085, .060, .042), "rock_face_03", 9.0, .35, .16, (.28, .55), .15, bump=.15, dust=.45, wear=.7, wear_col=(.30, .21, .13), grime=.8, noise_k=.5, noise_s=18)
    B.material("soft", (.12, .075, .05), "brown_leather", 12, .6, .06, (.6, .85), bump=.3, dust=.3)

    def shell(u, a, c, s):
        side = np.minimum(a, 1 - a)
        rid = .0055 * np.abs(np.sin(side * 2 * np.pi * 7))**.6 * ss(.30, .20, side) * ss(.1, .3, u) * ss(1, .85, u)
        seam = -.008 * np.exp(-(side / .006)**2) * ss(.14, .2, u)
        pit = -.0035 * ss(.45, .8, noise(u * 70, a * 90, 3, 90))
        rim = .010 * np.exp(-((side - .27) / .018)**2)
        return rid + seam + pit + rim + .004 * noise(u * 9, a * 10, 5, 10)
    # Corpo lungo 34 cm: dorso a cupola, bordo sporgente, scudo del torace con cresta.
    loft("body", [(0, 0, .175, .085, .01, .01), (.06, 0, .165, .090, .055, .035), (.25, 0, .110, .105, .105, .070), (.5, 0, .035, .112, .122, .082), (.75, 0, -.045, .108, .115, .074), (.93, 0, -.090, .098, .088, .050), (1, 0, -.098, .095, .03, .02)],
         "shell", shell, (700, 500), (30, 28), part="body")
    loft("thorax", [(0, 0, -.075, .098, .03, .02), (.15, 0, -.088, .100, .098, .056), (.5, 0, -.125, .097, .100, .056), (.85, 0, -.160, .085, .070, .040), (1, 0, -.172, .080, .02, .012)], "shell",
         lambda u, a, c, s: .012 * np.exp(-((u - .55) / .10)**2) * ss(-.2, .6, c) + .005 * noise(u * 14, a * 22, 8, 22) - .003 * ss(.4, .8, noise(u * 50, a * 70, 9, 70)), (400, 380), (16, 22), part="body")
    loft("head", [(0, 0, -.155, .078, .02, .015), (.2, 0, -.168, .076, .048, .030), (.6, 0, -.200, .066, .050, .022), (.9, 0, -.228, .052, .036, .010), (1, 0, -.236, .048, .01, .004)], "shell",
         lambda u, a, c, s: .004 * noise(u * 14, a * 22, 18, 22), (240, 240), (12, 14), part="body")
    for k in (-1, 1):
        tube("mand%d" % k, [(.030 * k, -.215, .050), (.050 * k, -.250, .046), (.036 * k, -.285, .044), (.012 * k, -.292, .044)], .0085, "shell", (9, 6), part="body", taper=.35)
        tube("ant%d" % k, [(.034 * k, -.200, .082), (.075 * k, -.245, .105), (.120 * k, -.262, .090)], .0035, "soft", (8, 5), part="body")
    leg("leg_", (("a", .115, .0135, .009, .012), ("b", .150, .0095, .0028, -.010)), 5, 30)
    finish(1024, .10)

elif WHAT == "sferza":
    # Predatore di gola: corpo basso a placche, sei zampe, collo mobile, coda a frusta portata alta. Circa 2,3 m con la coda.
    B.material("shell", (.21, .145, .095), "rock_face_03", 2.2, .6, .16, (.50, .80), 0, bump=.3, dust=.35, wear=.6, wear_col=(.42, .31, .20), grime=.9, noise_k=.7, noise_s=5)
    B.material("dark", (.050, .034, .026), "brown_leather", 5, .5, .06, (.35, .6), .1, bump=.2, dust=.15, wear=.5, wear_col=(.20, .13, .08))
    B.material("eye", (.36, .20, .05), None, rough=(.08, .16), bump=0, dust=0, grime=0, noise_k=.3)

    def plates(n, amp, sd):
        def f(u, a, c, s):
            w = u * n + .10 * noise(u * 6, a * 9, sd, 9) - .22 * (1 - c) * .5
            t = np.mod(w, 1)
            lip = amp * (t**1.8 * (1 - ss(.92, 1, t))) * ss(-.75, -.1, c)
            keel = amp * 1.5 * np.exp(-(np.minimum(a, 1 - a) / .022)**2) * (.25 + .75 * t) * (1 - ss(.9, 1, t))
            lat = amp * 1.3 * np.exp(-((np.minimum(a, 1 - a) - .20) / .020)**2) * t
            belly = amp * .30 * np.sin(u * n * 18) * ss(-.3, -.8, c)
            return lip + keel + lat + belly + amp * (.30 * noise(u * n * 3, a * 18, sd + 1, 18) + .16 * noise(u * n * 11, a * 60, sd + 2, 60)) - amp * .4 * ss(.5, .85, noise(u * n * 5, a * 34, sd + 3, 34))
        return f
    loft("abd", [(0, 0, .02, .02, .03, .03), (.08, 0, .06, .02, .105, .090), (.3, 0, .22, .035, .165, .135), (.6, 0, .45, .05, .150, .120), (.88, 0, .66, .085, .080, .070), (1, 0, .74, .10, .02, .02)], "shell", plates(6, .020, 3), (900, 420), (34, 20), part="abdomen")
    loft("tho", [(0, 0, .10, .01, .02, .02), (.1, 0, .06, .01, .115, .095), (.35, 0, -.08, .015, .165, .125), (.7, 0, -.28, .03, .130, .105), (.92, 0, -.41, .05, .080, .070), (1, 0, -.45, .055, .02, .02)], "shell", plates(4, .022, 13), (800, 420), (28, 20), part="thorax")

    def skull(u, a, c, s):
        side = np.minimum(a, 1 - a)
        brow = .020 * np.exp(-((u - .42) / .10)**2 - ((side - .13) / .05)**2)
        sock = -.016 * np.exp(-((u - .50) / .045)**2 - ((side - .19) / .035)**2)
        return brow + sock + .006 * noise(u * 14, a * 16, 21, 16) + .010 * np.exp(-(side / .03)**2) * ss(.1, .3, u) * ss(.95, .6, u)
    loft("skull", [(0, 0, .03, .0, .03, .03), (.12, 0, .0, .0, .082, .070), (.4, 0, -.10, .012, .098, .078), (.7, 0, -.22, -.005, .062, .048), (.93, 0, -.32, -.03, .030, .022), (1, 0, -.335, -.034, .008, .006)], "shell", skull, (600, 420), (24, 20), part="head")
    for k in (-1, 1):
        loft("eye%d" % k, [(0, .070 * k, -.150, .040, .001, .001), (.2, .071 * k, -.146, .040, .014, .012), (.5, .073 * k, -.138, .041, .019, .016), (.8, .071 * k, -.128, .042, .014, .012), (1, .070 * k, -.124, .042, .001, .001)], "eye", None, (60, 60), (8, 8), part="head", ext=.006)
        tube("fang%d" % k, [(.045 * k, -.22, -.035), (.085 * k, -.31, -.060), (.070 * k, -.40, -.075), (.022 * k, -.445, -.080)], .019, "dark", (12, 8), part="jaw_" + ("L" if k > 0 else "R"), taper=.18)
        for i in range(2):
            tube("palp%d%d" % (k, i), [(.03 * k + .02 * k * i, -.26, -.045), (.05 * k + .02 * k * i, -.33, -.105), (.035 * k + .02 * k * i, -.38, -.115)], .008, "dark", (7, 5), part="head", taper=.5)
    # Coda: segmenti identici concatenati in gioco.
    loft("tail", [(0, 0, 0, 0, .02, .02), (.1, 0, .008, 0, .050, .045), (.45, 0, .06, 0, .046, .042), (.85, 0, .115, 0, .036, .034), (1, 0, .135, 0, .012, .012)], "shell", plates(1.6, .009, 33), (260, 240), (10, 12), part="tail")
    tube("sting", [(0, 0, 0), (0, .08, .012), (0, .19, .0), (0, .30, -.05)], .026, "dark", (12, 8), part="sting", taper=.12)
    leg("leg_", (("a", .40, .042, .028, .035), ("b", .50, .030, .007, -.030)), 6, 40)
    finish(1024, .4)

elif WHAT == "signaler":
    # Segnalatore: treppiede basso, tamburo di bronzo inciso, molla e percussore. Originale, alto 95 cm.
    B.material("bronze", (.23, .135, .060), "green_metal_rust", 5, .5, .09, (.30, .6), .85, bump=.15, dust=.3, wear=.8, wear_col=(.62, .42, .20), noise_k=.5, noise_s=12)
    B.material("iron", (.09, .082, .075), "rusty_metal_02", 5, .6, .10, (.45, .8), .7, bump=.3, dust=.3, wear=.6, wear_col=(.38, .35, .32))
    B.material("cord", (.30, .20, .11), "hessian_380", 12, .7, .30, bump=.6, dust=.3)

    def eng(u, a, c, s):
        band = .004 * (np.exp(-((u - .30) / .012)**2) + np.exp(-((u - .70) / .012)**2))
        g = np.abs(np.mod(a * 14 + .5 * np.floor(u * 8), 1) - .5) * 2
        return band - .003 * ss(.80, .95, g) * ss(.33, .36, u) * ss(.67, .64, u) + .0012 * noise(u * 40, a * 60, 2, 60)
    loft("drum", [(0, 0, 0, .40, .01, .01), (.03, 0, 0, .40, .085, .085), (.10, 0, 0, .42, .118, .118), (.5, 0, 0, .56, .130, .130), (.90, 0, 0, .70, .118, .118), (.97, 0, 0, .72, .085, .085), (1, 0, 0, .72, .01, .01)], "bronze", eng, (500, 420), (18, 24), part="base", up=(0, 1, 0))
    tube("shaft", [(0, 0, .70), (0, 0, .95)], .020, "iron", (6, 10), part="hammer")
    loft("cap", [(0, 0, 0, .90, .01, .01), (.1, 0, 0, .90, .055, .055), (.5, 0, 0, .93, .066, .066), (.9, 0, 0, .965, .040, .040), (1, 0, 0, .97, .005, .005)], "bronze", lambda u, a, c, s: .004 * np.cos(a * 2 * np.pi * 9) * ss(.1, .4, u), (200, 200), (10, 18), part="hammer", up=(0, 1, 0))
    for i in range(3):
        t = 2 * math.pi * i / 3 + .3
        c, s_ = math.cos(t), math.sin(t)
        tube("leg%d" % i, [(c * .10, s_ * .10, .60), (c * .21, s_ * .21, .36), (c * .27, s_ * .27, .12), (c * .25, s_ * .25, -.10)], .017, "iron", (14, 8), part="base", taper=.55)
        tube("strut%d" % i, [(c * .12, s_ * .12, .43), (c * .20, s_ * .20, .30)], .008, "iron", (5, 6), part="base")
        tube("cord%d" % i, [(c * .125, s_ * .125, .50), (math.cos(t + 1.05) * .145, math.sin(t + 1.05) * .145, .47), (math.cos(t + 2.1) * .125, math.sin(t + 2.1) * .125, .50)], .008, "cord", (12, 6), part="base", disp=lambda u, a, c, s: .002 * np.sin(u * 160 + a * 6.28 * 3))
    tube("spring", [(math.cos(q * .9) * .040, math.sin(q * .9) * .040, .735 + q * .0052) for q in range(28)], .0055, "iron", (90, 6), (700, 30), part="base")
    tube("crank", [(.12, 0, .56), (.17, 0, .56), (.175, 0, .50), (.215, 0, .495)], .009, "iron", (14, 7), part="base")
    finish(1024, .25)

elif WHAT == "marker":
    B.material("wood", (.20, .135, .085), "brown_leather", 3, .6, .06, (.75, .95), bump=.5, dust=.4, wear=.5, wear_col=(.36, .28, .20))
    B.material("cloth", (.34, .13, .055), "hessian_380", 7, .7, .30, bump=.5, dust=.35)
    B.material("stone", (.26, .19, .13), "rock_face_03", 1.5, .7, .16, bump=.4, dust=.5)
    tube("pole", [(0, 0, -.3), (.02, .01, .6), (-.015, .0, 1.5), (.02, .0, 2.45)], .034, "wood", (22, 9), (400, 90), lambda u, a, c, s: .006 * noise(u * 9, a * 7, 4, 7) + .003 * noise(u * 14, a * 40, 5, 40), part="pole", taper=.6)
    for i, z in enumerate((2.30, 2.10, 1.88)):
        def fold(u, a, c, s, i=i):
            return .03 * np.sin(u * 11 + i) * ss(.05, .4, u) * np.abs(s)
        L = .95 - .17 * i
        loft("flag%d" % i, [(0, .0, .0, z, .004, .02), (.06, .0, .03, z, .007, .060), (.4, .05, L * .4, z - .05, .006, .085), (.75, -.05, L * .75, z - .03, .006, .070), (1, .04, L, z - .12, .003, .02)], "cloth", fold, (260, 120), (18, 8), part="flag", ext=.02)
    for i in range(7):
        t = i * .9
        r = .20 + .05 * (i % 2)
        q = .10 + .035 * ((i * 7) % 3)
        x, y = math.cos(t) * r, math.sin(t) * r
        loft("st%d" % i, [(0, x, y - q, .04, .01, .01), (.15, x, y - q * .7, .04, q * .7, q * .5), (.5, x, y, .05, q, q * .75), (.85, x, y + q * .7, .04, q * .65, q * .5), (1, x, y + q, .04, .01, .01)], "stone",
             lambda u, a, c, s, i=i: .016 * noise(u * 4, a * 4, 50 + i, 4) + .006 * noise(u * 14, a * 14, 60 + i, 14), (180, 160), (12, 10), part="pole", ext=.03)
    finish(1024, .4)

elif WHAT == "wreck":
    # Slitta da carovana spezzata: pattini, assi, casse, tela strappata, otri.
    B.material("wood", (.17, .112, .070), "brown_leather", 1.6, .6, .06, (.75, .95), bump=.6, dust=.45, wear=.5, wear_col=(.34, .26, .18))
    B.material("cloth", (.30, .235, .155), "hessian_380", 2.2, .7, .30, bump=.6, dust=.4)
    B.material("iron", (.10, .085, .07), "rusty_metal_02", 2, .7, .10, (.5, .85), .6, bump=.3, dust=.4)
    B.material("hide", (.19, .105, .060), "brown_leather", 3, .7, .06, (.5, .8), bump=.4, dust=.3, wear=.4, wear_col=(.32, .21, .13))
    grain = lambda sd, k=1.0: (lambda u, a, c, s: k * (.006 * noise(u * 7, a * 60, sd, 60) + .003 * noise(u * 30, a * 160, sd + 1, 160)))
    for k in (-1, 1):
        tube("run%d" % k, [(.62 * k, -1.75, .62), (.62 * k, -1.60, .22), (.62 * k, -1.1, .07), (.62 * k, .2, .06), (.60 * k + .10, 1.5, .02 if k > 0 else .16)], .055, "wood", (26, 8), (420, 90), grain(3), part="wreck", e=3.0)
        for i in range(3):
            y = -1.0 + i * .75
            tube("post%d%d" % (k, i), [(.62 * k, y, .05), (.60 * k, y + .02, .42)], .032, "wood", (6, 7), disp=grain(9), part="wreck")
    for i in range(9):
        y = -1.25 + i * .235
        tw = rng.uniform(-.07, .07)
        br = i in (6, 8)
        slab("pl%d" % i, (.12 * (i == 7) + (.25 if br else 0), y, .455 - (.12 if br else 0)), ((.45 if br else .76), .100, .020), "wood", grain(20 + i), (8, 14), (120, 420), part="wreck")
        for q in PAIRS[-1]:
            q.rotation_euler = (rng.uniform(-.03, .03), .30 if br else rng.uniform(-.02, .02), tw)
    for i, (x, y, z, a, b, h, r) in enumerate(((-.30, -.85, .70, .28, .24, .22, .1), (.32, -.70, .67, .22, .27, .19, -.2), (1.25, .75, .17, .26, .22, .20, .7))):
        def crate(u, a_, c, s, i=i):
            g = np.abs(np.mod(u * 5, 1) - .5) * 2
            return -.012 * ss(.90, .98, g) + .004 * noise(u * 9, a_ * 50, 70 + i, 50) + .012 * (np.exp(-((u - .16) / .03)**2) + np.exp(-((u - .84) / .03)**2))
        slab("cr%d" % i, (x, y, z), (a, b, h), "wood", crate, (12, 16), (360, 360), part="wreck", e=9)
        for q in PAIRS[-1]:
            q.rotation_euler = (0, 0, r) if i < 2 else (.0, .0, r)
    def sag(u, a, c, s):
        return .035 * noise(u * 5, a * 9, 80, 9) + .018 * np.sin(a * 2 * np.pi * 11 + 3 * u) * ss(0, .3, u) + .008 * noise(u * 22, a * 40, 81, 40)
    loft("tarp", [(0, -.1, .20, .60, .02, .02), (.12, -.05, .28, .62, .42, .16), (.4, .0, .62, .55, .60, .24), (.7, .25, 1.05, .28, .62, .20), (.92, .40, 1.45, .10, .48, .09), (1, .45, 1.62, .04, .05, .02)], "cloth", sag, (700, 520), (34, 30), part="wreck", ext=.08)
    for i, (x, y, z, r) in enumerate(((-.95, .35, .15, .17), (-1.15, .02, .13, .15), (.10, -.30, .62, .15))):
        loft("skin%d" % i, [(0, x, y - r * 1.7, z, .02, .02), (.12, x, y - r * 1.4, z, r * .35, r * .3), (.4, x, y - r * .3, z, r, r * .82), (.75, x, y + r * .9, z, r * .85, r * .7), (.95, x, y + r * 1.5, z + .02, r * .25, r * .22), (1, x, y + r * 1.6, z + .02, .02, .02)], "hide",
             lambda u, a, c, s, i=i: .010 * noise(u * 6, a * 8, 90 + i, 8) + .006 * np.sin(a * 6.28 * 12) * (ss(.3, .1, u) + ss(.75, .95, u)), (260, 220), (14, 12), part="wreck")
    for k in (-1, 1):
        tube("strap%d" % k, [(.45 * k, -1.35, .485), (.45 * k, -.4, .50), (.45 * k, .5, .49)], .018, "iron", (10, 6), part="wreck")
    finish(1024, .8)

elif WHAT == "cistern":
    # Antica cisterna di gola: vera in pietra a conci, bacile, argano. Diametro 3 m.
    B.material("stone", (.30, .215, .145), "rock_face_03", .7, .7, .16, bump=.5, dust=.5, wear=.4, wear_col=(.44, .34, .24), grime=.8)
    B.material("wood", (.17, .112, .070), "brown_leather", 1.6, .6, .06, (.75, .95), bump=.6, dust=.4, wear=.5, wear_col=(.34, .26, .18))
    B.material("iron", (.10, .085, .07), "rusty_metal_02", 2, .7, .10, (.5, .85), .6, bump=.3, dust=.3)
    n = 13
    for row in range(3):
        for i in range(n):
            if row == 2 and i in (3, 4, 9):
                continue
            t = 2 * math.pi * (i + .5 * (row % 2)) / n
            rr = 1.32 - row * .03
            slab("b%d_%d" % (row, i), (0, 0, 0), (.335 - row * .006, .20, .165), "stone", lambda u, a, c, s, q=row * 20 + i: .020 * noise(u * 3, a * 5, q, 5) + .008 * noise(u * 11, a * 18, q + 7, 18), (7, 12), (120, 150), part="cistern", e=7)
            for q in PAIRS[-1]:
                q.location = (math.cos(t) * rr, math.sin(t) * rr, .14 + row * .325)
                q.rotation_euler = (rng.uniform(-.03, .03), rng.uniform(-.03, .03), t + math.pi / 2 + rng.uniform(-.03, .03))
    for k in (-1, 1):
        tube("up%d" % k, [(1.25 * k, 0, .2), (1.20 * k, .02, 1.3), (1.12 * k, 0, 2.25)], .085, "wood", (14, 8), (300, 120), lambda u, a, c, s: .012 * noise(u * 6, a * 7, 5, 7) + .005 * noise(u * 9, a * 50, 6, 50), part="cistern", e=3)
    tube("beam", [(-1.4, 0, 2.15), (0, 0, 2.10), (1.4, 0, 2.17)], .080, "wood", (14, 8), (300, 120), lambda u, a, c, s: .010 * noise(u * 8, a * 7, 15, 7), part="cistern")
    tube("reel", [(-.35, 0, 1.95), (.35, 0, 1.95)], .11, "iron", (10, 12), part="cistern", disp=lambda u, a, c, s: .012 * np.abs(np.sin(u * 40)))
    tube("rope", [(0, -.11, 1.95), (0, -.115, 1.2), (0, -.11, .35)], .014, "wood", (6, 6), part="cistern")
    slab("basin", (0, -2.1, .22), (.75, .42, .24), "stone", lambda u, a, c, s: .03 * noise(u * 4, a * 7, 200, 7) + .01 * noise(u * 14, a * 24, 201, 24), (12, 18), (300, 320), part="cistern", e=5)
    finish(1024, .7)

elif WHAT == "ship":
    # Nave sconosciuta: lunga chiglia orizzontale da cui pendono lame verticali di altezza diversa. 900 m.
    B.material("hull", (.060, .058, .060), "rusty_metal_02", .012, .5, .10, (.35, .6), .7, bump=.0, dust=.0, wear=.5, wear_col=(.22, .20, .18), grime=.6, noise_k=.6, noise_s=.02)

    def panels(sd, nu, na):
        def f(u, a, c, s):
            i = np.floor(u * nu)
            g = np.abs(np.mod(u * nu, 1) - .5) * 2
            j = np.abs(np.mod(a * na + .5 * np.mod(i, 2), 1) - .5) * 2
            k = hsh(i, np.floor(a * na + .5 * np.mod(i, 2)), sd)
            return 1.6 * k - 2.2 * np.maximum(ss(.90, .97, g), ss(.90, .97, j)) + 3.0 * (np.abs(hsh(np.floor(u * nu * 4), np.floor(a * na * 3), sd + 1)) > .82)
        return f
    loft("keel", [(0, 0, 450, 6, 2, 1), (.08, 0, 400, 4, 24, 9), (.3, 0, 220, 0, 58, 20), (.55, 0, 0, 0, 74, 27), (.8, 0, -230, 6, 46, 18), (.95, 0, -390, 16, 14, 7), (1, 0, -450, 22, 1, 1)], "hull", panels(3, 60, 40), (1400, 700), (46, 22), part="ship", ext=10, e=2.6)
    n = 21
    for i in range(n):
        t = i / (n - 1)
        y = 360 - 700 * t
        h = 60 + 230 * math.sin(math.pi * min(1, t * 1.15)) ** 1.5 * (.55 + .45 * abs(math.sin(i * 2.4))) + 14 * (i % 3)
        x = 26 * math.sin(i * 1.9) * math.sin(math.pi * t)
        w = 5.5 + 3.5 * math.sin(math.pi * t)
        d = 13 + 9 * math.sin(math.pi * t)
        loft("blade%d" % i, [(0, x, y, 14, w * .6, d * .5), (.08, x, y, -4, w, d), (.45, x * 1.15, y + 6, -h * .45, w * .8, d * .95), (.8, x * 1.25, y + 14, -h * .82, w * .42, d * .7), (1, x * 1.3, y + 22, -h, .4, d * .15)], "hull", panels(30 + i, 26, 10), (420, 140), (14, 8), part="ship", ext=5, e=3, up=(0, 1, 0))
    for i in range(6):
        y = 250 - 95 * i
        loft("tower%d" % i, [(0, 0, y, 14, 9, 16), (.5, 4, y - 4, 34 + 8 * (i % 2), 6, 12), (1, 6, y - 9, 48 + 16 * (i % 3), .8, 2)], "hull", panels(70 + i, 12, 10), (260, 140), (8, 8), part="ship", ext=5, e=3, up=(0, 1, 0))
    finish(2048, 60)

elif WHAT == "kit":
    # Oggetti in mano: borraccia, chiave, bastone di Iram, secchio.
    B.material("hide", (.17, .092, .052), "brown_leather", 7, .7, .06, (.45, .75), bump=.4, dust=.2, wear=.5, wear_col=(.32, .20, .12))
    B.material("iron", (.13, .118, .105), "rusty_metal_02", 7, .5, .10, (.4, .7), .8, bump=.2, dust=.15, wear=.8, wear_col=(.45, .42, .38))
    B.material("wood", (.19, .125, .078), "brown_leather", 5, .6, .06, (.7, .9), bump=.5, dust=.25, wear=.6, wear_col=(.38, .29, .20))
    B.material("cloth", (.24, .10, .05), "hessian_380", 14, .7, .30, bump=.5, dust=.25)
    loft("can", [(0, 0, 0, -.13, .01, .01), (.06, 0, 0, -.128, .045, .030), (.35, 0, 0, -.06, .075, .045), (.65, 0, 0, .02, .066, .040), (.82, 0, 0, .065, .026, .024), (.94, 0, 0, .10, .019, .019), (1, 0, 0, .105, .004, .004)], "hide", lambda u, a, c, s: .0025 * noise(u * 8, a * 10, 3, 10) + .003 * np.exp(-((np.abs(a - .5) - .25) / .01)**2) * ss(.8, .6, u), (300, 260), (16, 14), part="canteen", up=(0, 1, 0))
    tube("wr", [(0, 0, -.16), (0, 0, .0), (0, 0, .13)], .011, "iron", (8, 8), part="wrench", e=3)
    tube("wj1", [(0, 0, .12), (0, .028, .145), (0, .030, .185)], .012, "iron", (10, 7), part="wrench", e=3)
    tube("wj2", [(0, 0, .12), (0, -.028, .145), (0, -.026, .180)], .012, "iron", (10, 7), part="wrench", e=3)
    tube("staff", [(0, 0, -1.10), (.012, .01, -.6), (-.010, 0, -.1), (.012, -.01, .35), (-.004, .0, .62), (.045, .0, .74), (.10, .0, .72)], .017, "wood", (40, 9), (700, 90), lambda u, a, c, s: .0045 * noise(u * 14, a * 6, 7, 6) + .0016 * noise(u * 20, a * 40, 8, 40), part="staff")
    tube("wrap", [(0, 0, -.12), (-.006, 0, .0), (.0, 0, .12)], .022, "cloth", (8, 9), disp=lambda u, a, c, s: .002 * np.sin(u * 90 + a * 6.28), part="staff")
    loft("bucket", [(0, 0, 0, -.30, .01, .01), (.05, 0, 0, -.30, .095, .095), (.12, 0, 0, -.28, .108, .108), (.8, 0, 0, -.05, .135, .135), (.88, 0, 0, -.03, .140, .140), (.93, 0, 0, -.045, .122, .122), (1, 0, 0, -.08, .01, .01)], "hide", lambda u, a, c, s: .003 * np.cos(a * 6.28 * 14) * ss(.1, .2, u) * ss(.85, .75, u) + .006 * np.exp(-((u - .75) / .02)**2), (300, 260), (18, 18), part="bucket", up=(0, 1, 0))
    tube("handle", [(-.135, 0, -.05), (-.10, 0, .05), (0, 0, .09), (.10, 0, .05), (.135, 0, -.05)], .007, "iron", (16, 6), part="bucket")
    finish(1024, .10)