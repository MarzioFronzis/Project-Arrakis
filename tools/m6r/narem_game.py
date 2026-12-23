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

# --- Animazione: rotazioni globali rispetto alla posa di riposo, IK analitica alle gambe.
REST = {b: arm.data.bones[b].matrix_local.to_quaternion() for b in ORDER}
HEAD = {b: arm.data.bones[b].head_local.copy() for b in ORDER}
TAIL = {b: arm.data.bones[b].tail_local.copy() for b in ORDER}
PAR = {b: J[b][2] for b in ORDER}
I = Quaternion()


def rx(a): return Quaternion((1, 0, 0), math.radians(a))
def ry(a): return Quaternion((0, 1, 0), math.radians(a))
def rz(a): return Quaternion((0, 0, 1), math.radians(a))


def ik(hip, ankle, s):
    """Rotazioni globali di coscia e gamba; ginocchio in avanti (-y) e leggermente in fuori."""
    a, b, c = HEAD["thigh_" + s], HEAD["shin_" + s], HEAD["foot_" + s]
    l1, l2 = (b - a).length, (c - b).length
    d = ankle - hip
    L = min(d.length, (l1 + l2) * .9985)
    d.normalize()
    ca = max(-1, min(1, (l1 * l1 + L * L - l2 * l2) / (2 * l1 * L)))
    pole = Vector((.10 if s == "L" else -.10, -1, 0))
    pole = (pole - d * pole.dot(d)).normalized()
    knee = hip + d * (l1 * ca) + pole * (l1 * math.sqrt(max(0, 1 - ca * ca)))
    foot = hip + d * L

    def frame(u):
        u = u.normalized()
        f = (pole - u * pole.dot(u)).normalized()
        return Matrix((f.cross(u), f, u)).transposed().to_quaternion()
    rp = Vector((.10 if s == "L" else -.10, -1, 0)).normalized()

    def rest(u):
        u = u.normalized()
        f = (rp - u * rp.dot(u)).normalized()
        return Matrix((f.cross(u), f, u)).transposed().to_quaternion()
    return frame(knee - hip) @ rest(b - a).inverted(), frame(foot - knee) @ rest(c - b).inverted(), foot


acts = []


def clip(name, frames, fn):
    a = bpy.data.actions.new(name)
    arm.animation_data_create()
    arm.animation_data.action = a
    prev = {}
    for f in range(frames + 1):
        pose, hips, feet = fn(f / frames)
        R = {"root": I}
        P = {"root": Vector()}
        for b in ORDER[0:]:
            p = PAR[b]
            if p is None:
                continue
            loc = P[p] + R[p] @ (HEAD[b] - HEAD[p])
            if b == "hips":
                loc = HEAD["hips"] + hips
            P[b] = loc
            if b[:6] == "thigh_" and feet:
                s = b[-1]
                R[b], R["shin_" + s], _ = ik(loc, feet[s][0], s)
            elif b[:5] == "shin_" and feet:
                pass
            elif b[:5] == "foot_" and feet:
                R[b] = feet[b[-1]][1]
            elif b[:4] == "toe_" and feet:
                R[b] = feet[b[-1]][2]
            else:
                R[b] = R[p] @ pose.get(b, I)
        # Falda: segue la coscia piu' avanzata davanti, la piu' arretrata dietro.
        for s in "LR":
            q = (R["hips"].inverted() @ R["thigh_" + s]).to_euler()
            k = q.x
            R["skf_" + s] = R["hips"] @ Quaternion((1, 0, 0), min(k * .82, .05)) @ Quaternion((0, 1, 0), q.y * .5)
            R["skb_" + s] = R["hips"] @ Quaternion((1, 0, 0), max(k * .62, -.03)) @ Quaternion((0, 1, 0), q.y * .4)
        for b in ORDER[1:]:
            pb = arm.pose.bones[b]
            pb.rotation_mode = "QUATERNION"
            q = REST[b].inverted() @ (R[PAR[b]].inverted() @ R[b]) @ REST[b]
            if b in prev and prev[b].dot(q) < 0:
                q.negate()
            prev[b] = q
            pb.rotation_quaternion = q
            pb.keyframe_insert("rotation_quaternion", frame=f)
            if b == "hips":
                pb.location = REST["hips"].inverted() @ hips
                pb.keyframe_insert("location", frame=f)
    acts.append(a)
    t = arm.animation_data.nla_tracks.new()
    t.name = name
    t.strips.new(name, 0, a)
    arm.animation_data.action = None


ANK = {s: HEAD["foot_" + s].copy() for s in "LR"}
TOEB = {s: HEAD["toe_" + s].copy() for s in "LR"}


def foot_at(s, fwd, up, pitch, slope=0.0, toe=0.0, width=.55, yaw=0.0):
    """Piede con pianta a fwd metri davanti al bacino; pitch>0 alza il tallone ruotando sulla punta."""
    sg = 1 if s == "L" else -1
    base = ANK[s].copy()
    base.x *= width
    tb = TOEB[s].copy()
    tb.x = base.x + (tb.x - ANK[s].x)
    q = rx(-math.degrees(slope))
    foot = q @ rx(pitch)
    piv = tb if pitch > 0 else Vector((base.x, base.y + .05, 0))
    a = piv + rx(pitch) @ (base - piv)
    off = Vector((0, -fwd, up))
    a = q @ a + Vector((0, -fwd, up + fwd * math.tan(slope)))
    return a, foot @ rz(yaw * sg), q @ rx(max(0, pitch) * .15 + toe) @ rz(yaw * sg) if pitch > 0 else foot @ rz(yaw * sg)


def gait(stride, duty, lift, bob, lean, arm_a, elbow, hip_drop, twist, slope=0.0, width=.5, heel=22, strike=-16, armrot=0.0):
    """Ciclo: in appoggio il piede arretra a velocita' costante, quindi non scivola."""
    def one(s, ph):
        if ph < duty:
            u = ph / duty
            fwd = stride * duty * (.5 - u)
            pit = strike * (1 - u / .16) if u < .16 else (heel * ((u - .62) / .38)**1.6 if u > .62 else 0)
            return foot_at(s, fwd, 0, pit, slope, width=width)
        u = (ph - duty) / (1 - duty)
        e = u * u * (3 - 2 * u)
        # Raccordo con velocita' nulla rispetto al suolo ai due estremi.
        fwd = stride * duty * (-.5 + e) + stride * (1 - duty) * (u * (1 - u) * (2 * u - 1)) * .9
        up = lift * math.sin(math.pi * u)**1.3 * (1 - .35 * u)
        pit = heel * (1 - u / .55)**1.0 * 1.25 if u < .55 else strike * ((u - .55) / .45)
        if u < .12:
            pit = heel * (1 + u * .8)
        return foot_at(s, fwd, up, pit, slope, width=width)

    def f(t):
        a = 2 * math.pi * t
        c = math.cos(a)  # piede sinistro avanti a t=0
        feet = {"L": one("L", t % 1), "R": one("R", (t + .5) % 1)}
        run = duty < .5
        ph = a * 2
        z = hip_drop + bob * (-math.cos(ph - (.9 if run else .25)))
        hips = Vector((.022 * math.sin(a - .4) * (.6 if run else 1), -.015 * lean / 6, z))
        P = {"hips": rz(-twist * c) @ ry(-3.2 * math.sin(a - .3)) @ rx(-lean * .35 * -1)}
        P["hips"] = rz(-twist * c) @ ry(3.0 * math.sin(a - .3)) @ rx(lean * .3)
        P["spine"] = rz(twist * c * .8) @ rx(lean * .35)
        P["chest"] = rz(twist * c * 1.1) @ rx(lean * .35 + 1.2 * math.cos(ph)) @ ry(-2.2 * math.sin(a - .3))
        P["neck"] = rx(-lean * .45)
        P["head"] = rx(-lean * .45 - 1.0 * math.cos(ph)) @ rz(-twist * c * .7)
        for s, k in (("L", 1), ("R", -1)):
            w = -c * k  # braccio opposto alla gamba
            P["clav_" + s] = rz(-3 * c)
            P["arm_" + s] = ry(-k * (-17 + armrot)) @ rx(-arm_a * (w - .12))
            P["fore_" + s] = rx(-elbow - arm_a * .38 * max(0, w))
            P["hand_" + s] = rx(-6) @ ry(k * 4)
        cp = 5 + lean * .5 + stride * 3.2
        P["cape1"] = rx(cp * .8 + 2 * math.sin(ph - .6))
        P["cape2"] = rx(cp * .5 + 3 * math.sin(ph - 1.6))
        P["cape3"] = rx(cp * .4 + 4 * math.sin(ph - 2.6))
        return P, hips, feet
    return f


WALK = dict(stride=1.62, duty=.61, lift=.085, bob=.017, lean=4, arm_a=17, elbow=16, hip_drop=-.030, twist=4.5)
RUN = dict(stride=3.35, duty=.34, lift=.26, bob=.035, lean=12, arm_a=34, elbow=72, hip_drop=-.075, twist=8, heel=38, strike=-7, width=.35, armrot=3)
up, dn = math.radians(18), math.radians(-18)
clip("walk", 30, gait(**WALK))
clip("run", 30, gait(**RUN))
clip("walk_up", 30, gait(**{**WALK, "lean": 15, "hip_drop": -.065, "lift": .13, "slope": up, "strike": -4, "heel": 30}))
clip("walk_down", 30, gait(**{**WALK, "lean": -5, "hip_drop": -.075, "slope": dn, "strike": -10, "heel": 14}))
clip("run_up", 30, gait(**{**RUN, "lean": 22, "hip_drop": -.11, "slope": up, "strike": 6}))
clip("run_down", 30, gait(**{**RUN, "lean": 2, "hip_drop": -.11, "slope": dn, "heel": 28}))

# Andatura irregolare: appoggi a intervalli diversi, trascinamento laterale e pause. Passo totale 2.4 m.
KEYS = [("L", .02, .14, .85, .10), ("R", .20, .27, .60, .05), ("L", .46, .58, .75, .11), ("R", .66, .70, .45, .03), ("R", .84, .95, .90, .09)]
TOT = 1.7


def irregular():
    # Posizioni nel mondo degli appoggi; il corpo avanza in modo non uniforme.
    ev = {"L": [], "R": []}
    pos = {"L": -.295, "R": .295}
    tot = {"L": sum(k[3] for k in KEYS if k[0] == "L"), "R": sum(k[3] for k in KEYS if k[0] == "R")}
    for s, a, b, d, h in KEYS:
        ev[s].append((a, b, d / tot[s] * TOT, h))

    def one(s, t):
        p, u_, pit, yaw = pos[s] + shift, 0, 0, 6
        for a, b, d, h in ev[s]:
            if t >= b:
                p += d
            elif t > a:
                u = (t - a) / (b - a)
                e = u * u * (3 - 2 * u)
                p += d * e
                u_ = h * math.sin(math.pi * u)
                pit = 18 * math.sin(math.pi * u) * (1 - u) * 1.6 - 8 * math.sin(math.pi * u) * u
                yaw = 6 + 16 * math.sin(math.pi * u) * (h < .06)
        return p, u_, pit, yaw

    # Il corpo sta in media a meta' fra i due piedi.
    shift = 0.0
    shift = -sum((one("L", i / 60)[0] + one("R", i / 60)[0]) / 2 - TOT * i / 60 for i in range(60)) / 60

    def f(t):
        body = TOT * t
        L, R = one("L", t), one("R", t)
        feet = {}
        for s, q in (("L", L), ("R", R)):
            feet[s] = foot_at(s, q[0] - body, q[1], q[2], 0, width=.72, yaw=q[3])
        c = max(-.5, min(.5, L[0] - R[0]))
        w = math.sin(2 * math.pi * t) * .6 + math.sin(6 * math.pi * t + 1) * .4
        mid = (L[0] + R[0]) / 2 - body
        # Il bacino resta fra i piedi: accelera e aspetta con loro.
        hips = Vector((.045 * w, -max(-.32, min(.32, mid * .9)), -.115 - .02 * math.sin(4 * math.pi * t)))
        P = {"hips": rz(-10 * c) @ rx(6) @ ry(2.5 * w), "spine": rx(7) @ rz(7 * c), "chest": rx(6) @ rz(12 * c) @ ry(-3 * w), "neck": rx(-7), "head": rx(-9) @ rz(-8 * c + 9 * math.sin(2 * math.pi * t + 2))}
        for s, k in (("L", 1), ("R", -1)):
            P["arm_" + s] = ry(-k * -2) @ rx(16 * c * k - 14)
            P["fore_" + s] = rx(-42 - 8 * c * k)
            P["hand_" + s] = rx(-10)
        P["cape1"], P["cape2"], P["cape3"] = rx(6 + 3 * w), rx(3 + 3 * w), rx(3)
        return P, hips, feet
    return f


clip("irregular", 72, irregular())


def idle(t):
    a = 2 * math.pi * t
    b = math.sin(a * 2)
    w = math.sin(a)
    feet = {"L": foot_at("L", .05, 0, 0, width=.78, yaw=9), "R": foot_at("R", -.05, 0, 0, width=.78, yaw=12)}
    P = {"hips": ry(1.6 * w) @ rz(3), "spine": rx(1.5 + .5 * b), "chest": rx(1.2 * b) @ rz(-2 + 1.5 * w), "neck": rx(-1), "head": rx(-1 - .8 * b) @ rz(9 * math.sin(a + .7) * abs(math.sin(a + .7)))}
    for s, k in (("L", 1), ("R", -1)):
        P["clav_" + s] = ry(-k * .8 * b)
        P["arm_" + s] = ry(-k * -15) @ rx(-2)
        P["fore_" + s] = rx(-17 - 1.5 * b)
        P["hand_" + s] = rx(-5)
    P["cape1"], P["cape2"] = rx(1.5 * math.sin(a - .5)), rx(2 * math.sin(a - 1.2))
    return P, Vector((.018 * w, 0, -.018 + .003 * b)), feet


clip("idle", 150, idle)


def drive(t):
    a = 2 * math.pi * t
    v = .4 * math.sin(a * 4)
    P = {"hips": rx(-14), "spine": rx(4 + v), "chest": rx(6), "neck": rx(3), "head": rx(2 - v)}
    for s, k in (("L", 1), ("R", -1)):
        P["arm_" + s] = rx(-50) @ ry(-k * -16)
        P["fore_" + s] = rx(-34) @ rz(-k * 14)
        P["hand_" + s] = rx(12)
        P["thigh_" + s] = rx(-70) @ ry(-k * 5)
        P["shin_" + s] = rx(56)
        P["foot_" + s] = rx(-8)
    P["cape1"], P["cape2"], P["cape3"] = rx(-4), rx(-6), rx(-10)
    return P, Vector((0, 0, 0)), None


clip("drive", 60, drive)


def jump(t):
    e = math.sin(math.pi * min(1, t * 1.0))
    feet = None
    P = {"hips": rx(8), "spine": rx(6), "chest": rx(4), "head": rx(-10)}
    for s, k in (("L", 1), ("R", -1)):
        P["arm_" + s] = ry(-k * 6) @ rx(-18 * k)
        P["fore_" + s] = rx(-45)
        P["thigh_" + s] = rx(-48 if s == "L" else -8)
        P["shin_" + s] = rx(62 if s == "L" else 38)
        P["foot_" + s] = rx(20)
    P["cape1"], P["cape2"], P["cape3"] = rx(18), rx(10), rx(8)
    return P, Vector((0, 0, 0)), feet


clip("jump", 10, jump)

os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, ".tools", "work", "narem_game.blend"))
S.render.fps = 30
bpy.ops.object.select_all(action="DESELECT")
arm.select_set(True)
mesh.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "narem.glb"), export_format="GLB", use_selection=True, export_materials="NONE", export_animation_mode="NLA_TRACKS",
                          export_force_sampling=True, export_yup=True, export_tangents=False, export_def_bones=False)
print("DONE", [a.name for a in acts])
