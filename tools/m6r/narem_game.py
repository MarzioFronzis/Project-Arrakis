"""Blender, fase 2: Narem da gioco. Mesh ridotta, mappe 2K, scheletro, pesi, animazioni.
Uso: blender -b .tools/work/narem_high.blend -P tools/m6r/narem_game.py [-- nobake]"""
import math
import os
import sys
import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector, kdtree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bake as B

ROOT = B.ROOT
OUT = os.path.join(ROOT, "assets", "m6r", "narem")
NOBAKE = "nobake" in sys.argv
S = bpy.context.scene
FIT = Matrix.Diagonal((.95, .95, 1.045, 1))

D = (0.05, .55, .55)
B.material("linen", (.36, .295, .215), "rough_linen", 3.2, .7, .30, bump=.35, dust=.25)
B.material("trousers", (.21, .150, .100), "hessian_380", 3.5, .6, .30, bump=.4, dust=.25, dust_z=D)
B.material("coat", (.150, .098, .062), "caban", 3.0, .6, .25, bump=.35, dust=.16, dust_z=(.40, .80, .30), wear=.35, wear_col=(.26, .21, .165))
B.material("shawl", (.30, .125, .060), "hessian_380", 9.0, .6, .30, bump=.28, dust=.35, wear=.3, wear_col=(.46, .27, .16))
B.material("wrap", (.42, .35, .26), "hessian_380", 5.0, .7, .30, bump=.6, dust=.2)
B.material("leather", (.125, .064, .036), "brown_leather", 3.5, .7, .06, (.45, .75), bump=.35, dust=.18, dust_z=(-.02, .13, .30), wear=.55, wear_col=(.27, .17, .10))
B.material("metal", (.20, .185, .165), "green_metal_rust", 2.5, .5, .09, (.35, .7), .85, bump=.15, dust=.35, wear=.8, wear_col=(.52, .48, .42), noise_k=.5)
B.material("glass", (.030, .017, .008), None, rough=(.08, .14), bump=0, dust=.0, grime=0, noise_k=.1)

TRIS = {"shirt": 2800, "trousers": 1500, "vest": 1500, "skirt": 4400, "hood": 5200, "cape": 2800, "scarf": 900, "visor": 420, "rim": 420, "glove_L": 1900, "glove_R": 1900,
        "boot_L": 1500, "boot_R": 1500, "bedroll": 700, "belt": 560, "belt2": 380, "bandolier": 560, "face": 260}
parts = [o for o in S.objects if o.type == "MESH"]
lows = []
for o in parts:
    n = next((v for k, v in TRIS.items() if o.name == k), 420 if not o.name.startswith(("strap", "roll", "sole")) and "_strap" not in o.name else 170)
    l = B.low_from(o, n)
    l["keep_uv"] = o.name in ("shirt", "trousers", "vest", "skirt", "hood", "cape", "scarf", "glove_L", "glove_R", "bracer_L", "bracer_R", "shin_L", "shin_R", "face")
    lows.append(l)


def tuck(under, covers, gap, reach=.035):
    """Dopo la riduzione gli strati si intersecano: rientra lo strato interno sotto quelli che lo coprono."""
    from mathutils.bvhtree import BVHTree
    L = {l.name[:-4]: l for l in lows}
    u = L[under].data
    for c in covers:
        m = L[c].data
        t = BVHTree.FromPolygons([v.co[:] for v in m.vertices], [p.vertices[:] for p in m.polygons])
        n = 0
        for v in u.vertices:
            axis = Vector((0, .01, v.co.z)) if abs(v.co.x) < .19 else None
            q, nr, _, d = t.find_nearest(v.co, reach)
            if q is None:
                continue
            # Il verso "fuori" e' quello che si allontana dall'asse del corpo o dell'arto.
            if axis is not None and nr.dot(q - axis) < 0:
                nr = -nr
            elif axis is None:
                s = "L" if v.co.x > 0 else "R"
                a, b = Vector(ARM[s][0]), Vector(ARM[s][1])
                k = a + (b - a) * max(0, min(1, (q - a).dot(b - a) / (b - a).length_squared))
                if nr.dot(q - k) < 0:
                    nr = -nr
            if (v.co - q).dot(nr) > -gap and (v.co - q).cross(nr).length < .012:
                v.co = q - nr * gap
                n += 1
        print("TUCK", under, c, n, flush=True)


ARM = {s: ((.185 * k, .02, 1.335), (.385 * k, -.06, .885)) for s, k in (("L", 1), ("R", -1))}
names = {l.name[:-4] for l in lows}
import bmesh
for s, k in (("L", 1), ("R", -1)):
    # La manica finisce dentro il bracciale: niente lembi al polso.
    a, b = (Vector(q) for q in ARM[s])
    u = (b - a).normalized()
    br = next(l for l in lows if l.name[:-4] == "bracer_" + s)
    ts = sorted((v.co - a).dot(u) for v in br.data.vertices)
    cut = ts[int(len(ts) * .45)]
    sh = next(l for l in lows if l.name[:-4] == "shirt").data
    bm = bmesh.new()
    bm.from_mesh(sh)
    d = [f for f in bm.faces if f.calc_center_median().x * k > .22 and (f.calc_center_median() - a).dot(u) > cut]
    print("POLSO", s, len(d), flush=True)
    bmesh.ops.delete(bm, geom=d, context="FACES")
    bm.to_mesh(sh)
    bm.free()
tuck("shirt", [c for c in ("vest", "bracer_L", "bracer_R") if c in names], .012)
tuck("vest", [c for c in ("hood",) if c in names], .008, .025)
tuck("shirt", [c for c in ("hood",) if c in names], .010, .025)
B.unwrap(lows)
print("LOW", sum(len(l.data.polygons) for l in lows), flush=True)
if not NOBAKE:
    B.bake(list(zip(parts, lows)), 2048, OUT, "narem", ext=.010)

# --- Scheletro (coordinate del corpo sorgente, poi FIT).
J = {"root": ((0, 0, 0), (0, .15, 0), None), "hips": ((0, .0, .93), (0, .0, 1.04), "root"), "spine": ((0, .0, 1.04), (0, .012, 1.19), "hips"),
     "chest": ((0, .012, 1.19), (0, .03, 1.41), "spine"), "neck": ((0, .03, 1.41), (0, .0, 1.50), "chest"), "head": ((0, .0, 1.50), (0, -.02, 1.70), "neck"),
     "cape1": ((0, .14, 1.27), (0, .17, 1.06), "chest"), "cape2": ((0, .17, 1.06), (0, .19, .84), "cape1"), "cape3": ((0, .19, .84), (0, .21, .60), "cape2")}
for s, n in ((1, "L"), (-1, "R")):
    J.update({"clav_" + n: ((.03 * s, .01, 1.37), (.185 * s, .02, 1.335), "chest"), "arm_" + n: ((.185 * s, .02, 1.335), (.30 * s, .01, 1.09), "clav_" + n),
              "fore_" + n: ((.30 * s, .01, 1.09), (.385 * s, -.06, .885), "arm_" + n), "hand_" + n: ((.385 * s, -.06, .885), (.425 * s, -.11, .78), "fore_" + n),
              "thigh_" + n: ((.095 * s, .0, .90), (.135 * s, .005, .485), "hips"), "shin_" + n: ((.135 * s, .005, .485), (.172 * s, .055, .085), "thigh_" + n),
              "foot_" + n: ((.172 * s, .055, .085), (.200 * s, -.065, .015), "shin_" + n), "toe_" + n: ((.200 * s, -.065, .015), (.215 * s, -.13, .012), "foot_" + n),
              "skf_" + n: ((.10 * s, -.10, 1.0), (.13 * s, -.15, .52), "hips"), "skb_" + n: ((.10 * s, .11, 1.0), (.13 * s, .18, .52), "hips")})
for n in "LR":
    a, b = Vector(J["hand_" + n][0]), Vector(J["hand_" + n][1])
    u = (b - a).normalized()
    J.update({"fing1_" + n: (tuple(a + u * .098), tuple(a + u * .140), "hand_" + n), "fing2_" + n: (tuple(a + u * .140), tuple(a + u * .190), "fing1_" + n)})
ORDER = []


def visit(b):
    ORDER.append(b)
    for k, v in J.items():
        if v[2] == b:
            visit(k)


visit("root")
arm = bpy.data.objects.new("Narem", bpy.data.armatures.new("Narem"))
S.collection.objects.link(arm)
B.act(arm)
bpy.ops.object.mode_set(mode="EDIT")
for b in ORDER:
    e = arm.data.edit_bones.new(b)
    e.head, e.tail = FIT @ Vector(J[b][0]), FIT @ Vector(J[b][1])
    e.roll = 0
    if J[b][2]:
        e.parent = arm.data.edit_bones[J[b][2]]
bpy.ops.object.mode_set(mode="OBJECT")

# --- Pesi: distanza dai segmenti ossei nella posa originale, morbida alle giunture.
HARD = {"visor": "head", "rim": "head", "face": "head", "bedroll": "chest", "belt": "hips", "belt2": "hips", "sole_L": "foot", "sole_R": "foot",
        "bracer_L": "fore_L", "bracer_R": "fore_R", "shin_L": "shin_L", "shin_R": "shin_R", "pauldron0": "clav_L"}


def seg(p, b):
    a, e = np.array(J[b][0]), np.array(J[b][1])
    d = e - a
    t = np.clip(((p - a) @ d) / (d @ d), 0, 1)
    return np.linalg.norm(p - a - t[:, None] * d, axis=1)


def sm(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def limb(p):
    """Pesi del corpo per ogni vertice (n x ossa)."""
    W = {b: np.zeros(len(p)) for b in ORDER}
    x, y, z = p.T
    for s, n in ((1, "L"), (-1, "R")):
        side = np.maximum(x * s, 0)
        a, e, w = (np.array(J[k + n][0]) for k in ("arm_", "fore_", "hand_"))
        u = (w - a) / np.linalg.norm(w - a)
        t = (p - a) @ u
        Le, Lw = (e - a) @ u, (w - a) @ u
        dist = np.minimum(seg(p, "arm_" + n), np.minimum(seg(p, "fore_" + n), seg(p, "hand_" + n)))
        isarm = sm(-.075, .055, t) * sm(.17, .11, dist) * (side > .10) * np.maximum(sm(.135, .205, side), sm(1.12, 1.05, z) * (side > .2))
        el, wr = sm(Le - .05, Le + .05, t), sm(Lw - .025, Lw + .025, t)
        W["arm_" + n] += isarm * (1 - el)
        W["fore_" + n] += isarm * el * (1 - wr)
        W["hand_" + n] += isarm * wr
        W["clav_" + n] += (1 - isarm) * sm(.06, .19, side) * sm(1.20, 1.34, z) * .8
        leg = sm(.98, .84, z) * (1 - isarm) * sm(-.02 if False else -.03, .03, x * s)
        kn, an = sm(.54, .43, z), sm(.125, .065, z) * sm(.09, .03, y) if False else sm(.13, .07, z)
        toe = sm(-.045, -.085, y) * sm(.10, .05, z)
        W["thigh_" + n] += leg * (1 - kn)
        W["shin_" + n] += leg * kn * (1 - an)
        W["foot_" + n] += leg * kn * an * (1 - toe)
        W["toe_" + n] += leg * kn * an * toe
    rest = np.clip(1 - sum(W.values()), 0, 1)
    c1, c2, c3, c4 = sm(1.00, 1.09, z), sm(1.13, 1.25, z), sm(1.39, 1.45, z), sm(1.47, 1.54, z)
    W["hips"] += rest * (1 - c1)
    W["spine"] += rest * c1 * (1 - c2)
    W["chest"] += rest * c2 * (1 - c3)
    W["neck"] += rest * c3 * (1 - c4)
    W["head"] += rest * c4
    return W


for l in lows:
    n = l.name[:-4]
    p = np.empty(len(l.data.vertices) * 3)
    l.data.vertices.foreach_get("co", p)
    p = p.reshape(-1, 3)
    x, y, z = p.T
    W = limb(p)
    if n in HARD:
        h = HARD[n]
        W = {h + ("_" + n[-1] if h == "foot" else ""): np.ones(len(p))}
        if n.startswith("sole"):
            t = sm(-.045, -.085, y)
            W = {"foot_" + n[-1]: 1 - t, "toe_" + n[-1]: t}
    elif n.startswith("roll"):
        W = {"chest": np.ones(len(p))}
    elif n.startswith("pouch"):
        s = "L" if x.mean() > 0 else "R"
        W = {"hips": np.full(len(p), .75), "thigh_" + s: np.full(len(p), .25)}
    elif n.startswith("strap"):
        s = n[6]
        c = limb(np.array([[J["shin_" + s][0][0], 0, z.mean()]]))
        W = {k: np.full(len(p), v[0]) for k, v in c.items() if v[0] > 0}
    elif n == "skirt":
        f = sm(1.0, .62, z) * .95
        lr = sm(-.055, .055, x)
        fb = sm(-.06, .07, y)
        W = {"hips": 1 - f, "skf_L": f * lr * (1 - fb), "skf_R": f * (1 - lr) * (1 - fb), "skb_L": f * lr * fb, "skb_R": f * (1 - lr) * fb}
    elif n == "cape":
        a, b, c = sm(1.30, 1.12, z), sm(1.12, .92, z), sm(.92, .72, z)
        W = {"chest": 1 - a, "cape1": a * (1 - b), "cape2": a * b * (1 - c), "cape3": a * b * c}
    elif n in ("hood", "scarf", "vest", "pauldron1", "bandolier"):
        # La mantellina segue le braccia solo in parte.
        for s in "LR":
            k = W["arm_" + s] * .55
            W["arm_" + s] = W["arm_" + s] - k
            W["clav_" + s] = W["clav_" + s] + k
            for q in ("fore_", "hand_"):
                W["clav_" + s] += W[q + s]
                W[q + s] = W[q + s] * 0
    if n.startswith("glove"):
        # Dita: due falangi oltre le nocche, pollice escluso (sta di lato, prima delle nocche).
        s = n[-1]
        a, b = np.array(J["hand_" + s][0]), np.array(J["hand_" + s][1])
        u = (b - a) / np.linalg.norm(b - a)
        t = (p - a) @ u
        thumb = (np.abs(p[:, 0] - (a[0] + u[0] * t)) > .026) & (t < .125)
        f1 = sm(.088, .108, t) * ~thumb
        f2 = sm(.130, .150, t) * ~thumb
        h = W["hand_" + s]
        W["fing1_" + s], W["fing2_" + s] = h * f1 * (1 - f2), h * f1 * f2
        W["hand_" + s] = h * (1 - f1)
    for g in list(l.vertex_groups):
        l.vertex_groups.remove(g)
    tot = sum(W.values())
    for k, v in W.items():
        v = v / np.maximum(tot, 1e-6)
        if v.max() < .02:
            continue
        g = l.vertex_groups.new(name=k)
        for i in np.nonzero(v > .02)[0]:
            g.add([int(i)], float(v[i]), "REPLACE")
# Seconda UV: identificativo del capo, per ricolorare o togliere pezzi agli altri personaggi.
IDS = (("hood", 1), ("cape", 2), ("vest", 3), ("skirt", 3), ("shirt", 4), ("trousers", 5), ("scarf", 6), ("visor", 7), ("rim", 7), ("bedroll", 8), ("roll", 8), ("pauldron", 9), ("bandolier", 10), ("pouch", 10), ("glove", 11), ("bracer", 11), ("face", 12))
for l in lows:
    k = next((v for q, v in IDS if l.name.startswith(q)), 0)
    uv2 = l.data.uv_layers.new(name="Part")
    uv2.data.foreach_set("uv", np.full(len(l.data.loops) * 2, (k + .5) / 16, np.float32))
    l.data.uv_layers.active_index = 0
for o in parts:
    bpy.data.objects.remove(o)
B.act(*lows)
bpy.ops.object.join()
mesh = bpy.context.view_layer.objects.active
mesh.name = mesh.data.name = "NaremMesh"
mesh.data.transform(FIT)
mesh.data.materials.clear()
mesh.data.materials.append(bpy.data.materials.new("narem"))
mesh.parent = arm
m = mesh.modifiers.new("arm", "ARMATURE")
m.object = arm
B.act(mesh)
bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)
mesh.data.calc_loop_triangles()
print("TRI", len(mesh.data.loop_triangles), flush=True)

os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, ".tools", "work", "narem_game.blend"))
S.render.fps = 30
bpy.ops.object.select_all(action="DESELECT")
arm.select_set(True)
mesh.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "narem.glb"), export_format="GLB", use_selection=True, export_materials="NONE", export_animations=False, export_yup=True, export_tangents=False, export_def_bones=False)
print("DONE")
