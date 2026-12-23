"""Blender, fase 1: Narem ad alta risoluzione. Corpo CC0 di Blender Studio + abiti simulati.
Uso: blender -b --factory-startup -P tools/m6r/narem_build.py  -> .tools/work/narem_high.blend + anteprima"""
import hashlib
import math
import os
import time
import bpy
import bmesh
import numpy as np
from mathutils import Vector, noise
from mathutils.bvhtree import BVHTree

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
WORK = os.path.join(ROOT, ".tools", "work")
SRC = os.path.join(ROOT, ".tools", "src", "human", "human-base-meshes-bundle-v1.4.1", "human_base_meshes_bundle.blend")
bpy.ops.wm.read_factory_settings(use_empty=True)
S = bpy.context.scene
S.unit_settings.system = "METRIC"


def link(o):
    if o.name not in S.collection.objects:
        S.collection.objects.link(o)
    return o


def act(o):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


def apply_all(o):
    act(o)
    for m in list(o.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)


def smooth(o):
    o.data.polygons.foreach_set("use_smooth", np.ones(len(o.data.polygons), bool))
    return o


def mat(name, rgb, rough=0.9, metal=0.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*rgb, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    return m


M = {"linen": mat("linen", (.52, .43, .32)), "coat": mat("coat", (.20, .165, .135)), "shawl": mat("shawl", (.36, .20, .115)), "trousers": mat("trousers", (.25, .21, .17)),
     "leather": mat("leather", (.13, .075, .045), .6), "metal": mat("metal", (.30, .27, .23), .45, .8), "glass": mat("glass", (.05, .03, .015), .12), "wrap": mat("wrap", (.45, .38, .29))}


def setmat(o, k):
    o.data.materials.clear()
    o.data.materials.append(M[k])
    return smooth(o)


with bpy.data.libraries.load(SRC) as (a, b):
    b.objects = ["GEO-body_male_realistic"]
body = link(b.objects[0])
body.location = (0, 0, 0)
body.modifiers["Multires"].levels = 1 if "Multires" in body.modifiers else 0
for m in body.modifiers:
    m.levels = min(1, m.total_levels)
apply_all(body)
body.name = "body"
print("BODY", len(body.data.vertices))
V = np.empty(len(body.data.vertices) * 3)
body.data.vertices.foreach_get("co", V)
V = V.reshape(-1, 3)


def arm_t(p):
    """Coordinata lungo il braccio (0 spalla, 1 polso) e distanza dall'asse."""
    x = abs(p[0])
    a, e, w = Vector((.185, .02, 1.33)), Vector((.30, .01, 1.09)), Vector((.385, -.06, .885))
    q = Vector((x, p[1], p[2]))
    best = (9, 0)
    for s, f, t0, t1 in ((a, e, 0, .5), (e, w, .5, 1)):
        d = f - s
        t = (q - s).dot(d) / d.dot(d)
        c = max(-.2 if t0 == 0 else 0, min(1.8 if t1 == 1 else 1, t))
        dd = (q - s - d * c).length
        if dd < best[0]:
            best = (dd, t0 + (t1 - t0) * c)
    return best[1], best[0]


ARM = np.array([arm_t(p) for p in V])
is_arm = (ARM[:, 1] < .11) & (ARM[:, 0] > .10) & (np.abs(V[:, 0]) > .19)


def patch(name, keep, off, src=body):
    """Copia la parte del corpo scelta e la stacca lungo le normali."""
    me = src.data.copy()
    o = link(bpy.data.objects.new(name, me))
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    k = keep
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not all(k[v.index] for v in f.verts)], context="FACES")
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * off
    bm.to_mesh(me)
    bm.free()
    me.materials.clear()
    return o


def relax(o, n, f=.5):
    m = o.modifiers.new("s", "SMOOTH")
    m.iterations, m.factor = n, f
    apply_all(o)
    return o


def border_group(o, name="pin", test=None):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    ids = [v.index for v in bm.verts if (test(v.co) if test else v.is_boundary)]
    bm.free()
    g = o.vertex_groups.new(name=name)
    g.add(ids, 1.0, "REPLACE")
    return g


def cloth(o, *a, **k):
    """Simulazione con cache: si ripete solo se cambiano mesh di partenza o parametri."""
    v = np.empty(len(o.data.vertices) * 3, np.float32)
    o.data.vertices.foreach_get("co", v)
    key = hashlib.md5(v.round(4).tobytes() + repr((a, sorted(k.items()))).encode()).hexdigest()[:12]
    f = os.path.join(WORK, "cloth", f"{o.name}_{key}.npy")
    t = time.time()
    if os.path.exists(f):
        o.data.vertices.foreach_set("co", np.load(f))
        o.data.update()
        return o
    _cloth(o, *a, **k)
    v = np.empty(len(o.data.vertices) * 3, np.float32)
    o.data.vertices.foreach_get("co", v)
    os.makedirs(os.path.dirname(f), exist_ok=True)
    np.save(f, v)
    print("CLOTH", o.name, len(v) // 3, "%.1fs" % (time.time() - t), flush=True)
    return o


def _cloth(o, frames=36, shrink=0.0, bend=.6, mass=.3, tension=15, pin="pin", selfc=True, dist=.004, gravity=1.0):
    c = o.modifiers.new("cloth", "CLOTH")
    s = c.settings
    s.quality, s.mass, s.bending_stiffness = 5, mass, bend
    s.tension_stiffness = s.compression_stiffness = tension
    s.shear_stiffness = 6
    s.shrink_min = shrink
    s.effector_weights.gravity = gravity
    s.air_damping = 2.5
    if pin:
        s.vertex_group_mass = pin
    k = c.collision_settings
    k.collision_quality, k.distance_min = 2, dist
    k.use_self_collision, k.self_distance_min = selfc, dist
    c.point_cache.frame_start, c.point_cache.frame_end = 1, frames
    S.frame_start, S.frame_end = 1, frames
    for f in range(1, frames + 1):
        S.frame_set(f)
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(o.evaluated_get(dg))
    o.modifiers.clear()
    o.data = me
    S.frame_set(1)
    return o


def collide(o, thick=.004):
    m = o.modifiers.new("Collision", "COLLISION")
    o.collision.thickness_outer = thick
    o.collision.cloth_friction = 12


def push_out(o, objs, pad, it=3):
    """Porta fuori dagli abiti sottostanti i vertici che li toccano: la simulazione parte pulita."""
    trees = []
    for q in objs:
        bm = bmesh.new()
        bm.from_mesh(q.data)
        bm.normal_update()
        trees.append(BVHTree.FromBMesh(bm))
        bm.free()
    for _ in range(it):
        for v in o.data.vertices:
            for t in trees:
                p, n, _i, d = t.find_nearest(v.co, .12)
                if p is None:
                    continue
                s = (v.co - p).dot(n)
                if s < pad and (s > 0 or d < .10):
                    v.co = v.co + n * (pad - s)
        relax(o, 1, .35)


def push_in(o, outs, pad, it=2, reach=.035):
    """Ritira lo strato interno sotto quello esterno, solo dove questo lo copre davvero."""
    trees = []
    for q in outs:
        bm = bmesh.new()
        bm.from_mesh(q.data)
        bm.normal_update()
        trees.append(BVHTree.FromBMesh(bm))
        bm.free()
    for _ in range(it):
        for v in o.data.vertices:
            for t in trees:
                p, n, _i, d = t.find_nearest(v.co, reach)
                if p is None:
                    continue
                w = v.co - p
                s = w.dot(n)
                if s > -pad and (w - n * s).length < .003:
                    v.co = v.co - n * (s + pad)


def sub(o, n=1):
    m = o.modifiers.new("sub", "SUBSURF")
    m.levels = m.render_levels = n
    apply_all(o)
    return o


# Collisore leggero: il corpo senza mani e piedi, a densita' ridotta.
prox = link(bpy.data.objects.new("prox", body.data.copy()))
q = prox.modifiers.new("d", "DECIMATE")
q.ratio = .14
apply_all(prox)
collide(prox)
print("PROX", len(prox.data.vertices), flush=True)
z, x, y = V[:, 2], V[:, 0], V[:, 1]
hand = np.where(is_arm | ((np.abs(x) > .30) & (z < .95)), ARM[:, 0] > 1.0, False)

# --- Camicia e pantaloni: tessuto piu' ampio del corpo, quindi con pieghe vere.
shirt = patch("shirt", ((z > .96) & (z < 1.445) | (is_arm & (z > .80))) & ~hand & ~((np.abs(x) > .30) & (ARM[:, 0] > 1.0)) & ~((z < 1.0) & (np.abs(x) < .28) & (z < .96)), .012)
border_group(shirt)
cloth(shirt, 26, -.11, .35, selfc=False)
setmat(sub(shirt), "linen")
tro = patch("trousers", (z > .30) & (z < 1.04) & (np.abs(x) < .275) & ~hand & ~(is_arm), .014)
border_group(tro)
cloth(tro, 26, -.12, .4, selfc=False)
setmat(sub(tro), "trousers")


def ring_radius(zv, th, pts, pad, soft=.02):
    """Raggio di supporto del corpo alla quota zv nella direzione th."""
    d = np.array([math.sin(th), -math.cos(th)])
    s = pts[np.abs(pts[:, 2] - zv) < soft]
    if len(s) == 0:
        return pad
    # Inviluppo convesso: proiezione massima corretta con l'angolo.
    best = 1e9
    for da in np.linspace(-1.2, 1.2, 17):
        e = np.array([math.sin(th + da), -math.cos(th + da)])
        best = min(best, (s[:, :2] @ e).max() / max(math.cos(da), .05))
    return best + pad


def rings(name, zs, ths, fn, closed=False):
    n, k = len(zs), len(ths)
    vs = [fn(i, j) for i in range(n) for j in range(k)]
    fs = []
    for i in range(n - 1):
        for j in range(k if closed else k - 1):
            q = (j + 1) % k
            fs.append((i * k + j, (i + 1) * k + j, (i + 1) * k + q, i * k + q))
    me = bpy.data.meshes.new(name)
    me.from_pydata(vs, [], fs)
    # UV parametriche: un solo ritaglio per capo.
    uv = me.uv_layers.new(name="UVMap")
    q = 0
    for i in range(n - 1):
        for j in range(k if closed else k - 1):
            for a, b in ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)):
                uv.data[q].uv = (b / k, a / n)
                q += 1
    return link(bpy.data.objects.new(name, me))


TORSO = V[~is_arm & (np.abs(x) < .23)]
# --- Soprabito: corpetto senza maniche dal busto, falda simulata con apertura frontale.
vest = patch("vest", (z > 1.0) & (z < 1.40) & (np.abs(x) < .205) & ~((np.abs(x) < .028 + (z - 1.0) * .16) & (y < 0) & (z > 1.05)), .030)
push_out(vest, [shirt], .010, 2)
border_group(vest, test=lambda c: c.z < 1.03 or c.z > 1.36)
cloth(vest, 18, -.05, 1.2, .5, selfc=False)
setmat(sub(vest), "coat")
ZS, TH = np.linspace(1.035, .47, 62), np.radians(np.linspace(14, 346, 210))
R0 = [ring_radius(1.02, t, TORSO, .034) for t in TH]


def skirt(i, j):
    f = i / (len(ZS) - 1)
    t = TH[j]
    r = R0[j] * (1 + .34 * f) + .055 * f
    r += .030 * f**.6 * math.sin(t * 17 + 1.3 * math.sin(t * 3)) + .012 * f * math.sin(t * 31 + 2)
    side = 1 + .10 * f * abs(math.sin(t))
    return (r * math.sin(t) * side, -r * math.cos(t) + .02 * f, ZS[i] - .05 * f * (1 - math.cos(t)) * .5)


sk = rings("skirt", ZS, TH, skirt)
push_out(sk, [tro], .008, 2)
border_group(sk, test=lambda c: c.z > 1.025)
cloth(sk, 36, 0, .9, .45)
setmat(sub(sk), "coat")

# --- Cappuccio con mantellina: anelli attorno a testa, collo e spalle.
UP = V[(z > 1.1) & (np.abs(x) < .33)]
HZ = np.concatenate([np.linspace(1.712, 1.44, 34), np.linspace(1.43, 1.225, 30)])
HT = np.radians(np.linspace(0, 360, 168, endpoint=False))
C = (0, -.035)
UPc = UP - np.array([C[0], C[1], 0])


def hood(i, j):
    zv, t = HZ[i], HT[j]
    front = math.cos(t)
    if zv > 1.44:
        k = (zv - 1.44) / .272
        r = .146 * math.sqrt(max(0, 1 - max(0, (k - .42) / .58)**2.3))
        r *= 1 - .30 * max(0, 1 - k / .36)**1.5
        r *= 1.0 + .16 * max(0, -front) * min(1, k * 2) + .30 * max(0, front)**2 * min(1, k * 1.6)
        r += .004 * math.sin(k * 21 + 3 * math.sin(t))
        lift = .030 * max(0, front) * k * k - .018 * max(0, -front) * k
    else:
        k = (1.44 - zv) / .215
        neck, sh = .112, ring_radius(max(zv - .015, 1.2), t, UPc, .022, .03)
        s = min(1, k / .42)
        s = s * s * (3 - 2 * s)
        r = neck + (max(sh, neck) - neck) * s
        r += .012 * math.sin(t * 13 + 2 * math.sin(2 * t)) * s
        lift = -.035 * s * (1 - math.cos(t + .5)) * .5
    return (C[0] + r * math.sin(t), C[1] - r * math.cos(t), zv + lift)


hd = rings("hood", HZ, HT, hood, True)
bm = bmesh.new()
bm.from_mesh(hd.data)
bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary and e.verts[0].index < 168 and e.verts[1].index < 168])
bmesh.ops.remove_doubles(bm, verts=[v for v in bm.verts if v.index < 168], dist=.02)
bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.y < C[1] - .055 and 1.485 < v.co.z < 1.688 and abs(v.co.x) < .094 * max(0, 1 - ((v.co.z - 1.575) / .122)**2)**.6], context="VERTS")
bm.to_mesh(hd.data)
bm.free()
push_out(hd, [vest, shirt], .010)
border_group(hd, test=lambda c: (c.z > 1.70 and c.y > C[1] - .03) or (c.y < C[1] - .09 and c.z > 1.68) or abs(c.z - 1.437) < .003)
cloth(hd, 26, -.05, .9, .35, selfc=True)
setmat(sub(hd), "shawl")

# --- Mantello corto asimmetrico, dalla spalla sinistra alla schiena.
CW, CH = 74, 84
TORc = TORSO - np.array([C[0], C[1], 0])


def cape(i, j):
    f, u = i / (CH - 1), j / (CW - 1)
    t = math.radians(100 + 135 * u)
    r = ring_radius(1.27, t, TORc, .050, .03)
    r = r * (1 - .10 * f) + .10 * f + .014 * f**.5 * math.sin(u * 30 + 1.5 * math.sin(u * 9))
    return (C[0] + r * math.sin(t), C[1] - r * math.cos(t), 1.315 - .035 * u - (.62 + .13 * math.sin(math.pi * u) - .12 * u) * f)


cp = rings("cape", range(CH), range(CW), cape)
push_out(cp, [vest, shirt, sk, hd], .010)
border_group(cp, test=lambda c: c.z > 1.275)
cloth(cp, 36, 0, .7, .4)
setmat(sub(cp), "shawl")

# --- Sciarpa sul volto e al collo: calco liscio della testa, poi pieghe.
scarf = patch("scarf", (z > 1.40) & (z < 1.568) & (np.abs(x) < .14) & ((y < .02) | (z < 1.49)), .016)
relax(scarf, 110, .6)
border_group(scarf)
cloth(scarf, 14, -.07, .5, selfc=False)
setmat(sub(scarf), "wrap")

# --- Visiera: fascia curva davanti agli occhi, con montatura.
vis = patch("visor", (z > 1.545) & (z < 1.615) & (y < -.055), .0)
bpy.data.objects.remove(vis)


def band(i, j):
    t = math.radians(-68 + 136 * j / 40)
    f = i / 12 - .5
    r = .108 + .010 * math.cos(t) - .020 * f * f * 4 * .35
    return (r * .80 * math.sin(t), -.036 - r * 1.10 * math.cos(t), 1.580 + f * (.046 + .012 * math.cos(t)) - .006 * math.cos(2 * t))


vis = rings("visor", range(13), range(41), band)
m = vis.modifiers.new("t", "SOLIDIFY")
m.thickness = .004
apply_all(vis)
setmat(sub(vis), "glass")


def tube(name, pts, r, k, cyc=False, flat=1.0, res=3):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions, cu.bevel_depth, cu.bevel_resolution = "3D", r, res
    sp = cu.splines.new("NURBS")
    sp.points.add(len(pts) - 1)
    for q, p in zip(sp.points, pts):
        q.co = (*p, 1)
    sp.use_cyclic_u, sp.use_endpoint_u, sp.order_u = cyc, True, 4
    o = link(bpy.data.objects.new(name, cu))
    act(o)
    bpy.ops.object.convert(target="MESH")
    return setmat(bpy.context.view_layer.objects.active, k)


rim = [band(0, j) for j in range(0, 41, 2)] + [band(i, 40) for i in range(3, 12, 3)] + [band(12, j) for j in range(40, -1, -2)] + [band(i, 0) for i in range(9, 0, -3)]
tube("rim", [(p[0] * 1.02, p[1] - .001, p[2]) for p in rim], .0052, "metal", True)


# --- Protezioni sagomate dal corpo: bordo ispessito, leggera bombatura.
def plate(name, keep, off, k, th=.006, it=30):
    o = patch(name, keep, off)
    relax(o, it, .6)
    push_out(o, [shirt, tro], .003, 2)
    m = o.modifiers.new("t", "SOLIDIFY")
    m.thickness, m.offset = th, 1
    b = o.modifiers.new("b", "BEVEL")
    b.width, b.segments, b.limit_method = th * .35, 2, "ANGLE"
    apply_all(o)
    return setmat(o, k)


at = ARM[:, 0]
for sgn, nm in ((1, "L"), (-1, "R")):
    side = x * sgn > 0
    plate("bracer_" + nm, side & is_arm & (at > .62) & (at < .93), .013, "leather", .0045, 10)
    plate("shin_" + nm, side & (z > .16) & (z < .47) & (np.abs(x) < .27) & (y < .045), .024, "leather", .006, 16)
HV = np.empty(len(hd.data.vertices) * 3)
hd.data.vertices.foreach_get("co", HV)
HV = HV.reshape(-1, 3)
ds = np.linalg.norm((HV - np.array([.205, .015, 1.345])) * np.array([1, .85, 1]), axis=1)
for kk, (r1, of) in enumerate(((.085, .016), (.112, .009))):
    o = patch(f"pauldron{kk}", (ds < r1) & (HV[:, 2] > 1.20) & (HV[:, 0] > .10), of, hd)
    relax(o, 60, .6)
    q = o.modifiers.new("t", "SOLIDIFY")
    q.thickness, q.offset = .005, 1
    apply_all(o)
    setmat(o, "metal" if kk == 0 else "leather")

# --- Mani guantate: anatomia del corpo.
for sgn, nm in ((1, "L"), (-1, "R")):
    g = patch("glove_" + nm, (x * sgn > .30) & (z < .96) & (at > .90), .0025)
    setmat(sub(g), "leather")

def surf(objs, o, d, reach=.6):
    """Punto esterno degli abiti lungo la direzione d."""
    best = None
    for ob in objs:
        hit, p, n, _ = ob.ray_cast(Vector(o) + Vector(d) * reach, -Vector(d), distance=reach)
        if hit and (best is None or (p - Vector(o)).dot(Vector(d)) > (best - Vector(o)).dot(Vector(d))):
            best = p
    return best if best else Vector(o) + Vector(d) * .16


STR = []
# --- Stivali: piede avvolto, dita cancellate, suola separata.
for sgn, nm in ((1, "L"), (-1, "R")):
    k = (x * sgn > 0) & (z < .40) & (np.abs(x) < .28)
    o = patch("boot_" + nm, k, .012)
    p = V[k & (z < .10)]
    bm = bmesh.new()
    for q in p[(p[:, 2] < .075)]:
        c = Vector(q)
        n2 = Vector((c.x - .205 * sgn, c.y + .01, 0)).normalized() * .012
        bm.verts.new((c.x + n2.x, c.y + n2.y, min(c.z, .055) + .008))
    r = bmesh.ops.convex_hull(bm, input=bm.verts)
    bmesh.ops.delete(bm, geom=[g for g in r["geom_interior"] if isinstance(g, bmesh.types.BMVert)], context="VERTS")
    me = bpy.data.meshes.new("h")
    bm.to_mesh(me)
    bm.free()
    h = link(bpy.data.objects.new("h", me))
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(o.data)
    bm.free()
    act(o)
    h.select_set(True)
    bpy.ops.object.join()
    r = o.modifiers.new("r", "REMESH")
    r.mode, r.voxel_size = "VOXEL", .0055
    q = o.modifiers.new("s", "SMOOTH")
    q.iterations, q.factor = 14, .6
    apply_all(o)
    # Pieghe di flessione alla caviglia.
    n = o.data.vertices
    for v in n:
        c = v.co
        w = math.exp(-((c.z - .115) / .05)**2) + .6 * math.exp(-((c.z - .27) / .07)**2)
        v.co += v.normal * (.0042 * w * math.sin(c.z * 300 + 9 * noise.noise(c * 14)))
    setmat(o, "leather")
    # Suola: contorno del piede estruso.
    pts = V[k & (z < .04)][:, :2]
    cx = pts.mean(0)
    out = []
    for a in np.linspace(0, 2 * math.pi, 48, endpoint=False):
        best = 1e9
        for da in np.linspace(-1.3, 1.3, 27):
            e = np.array([math.cos(a + da), math.sin(a + da)])
            best = min(best, ((pts - cx) @ e).max() / max(math.cos(da), .05))
        out.append(cx + (best + .015) * np.array([math.cos(a), math.sin(a)]))
    zz = [(-.026, .985), (-.022, 1.0), (.004, 1.01), (.012, .995)]
    vs = [(*(cx + (q - cx) * s), h + .010 * max(0, (-.075 - q[1]) / .06)) for h, s in zz for q in out]
    fs = [(i * 48 + j, i * 48 + (j + 1) % 48, (i + 1) * 48 + (j + 1) % 48, (i + 1) * 48 + j) for i in range(3) for j in range(48)]
    fs += [tuple(range(47, -1, -1)), tuple(range(144, 192))]
    me = bpy.data.meshes.new("sole_" + nm)
    me.from_pydata(vs, [], fs)
    setmat(link(bpy.data.objects.new("sole_" + nm, me)), "leather")
    # Fasce attorno a stivale e stinco.
    LEG = V[(x * sgn > 0) & (np.abs(x) < .28)]
    for zi, tilt in ((.150, .012), (.200, -.010), (.30, .010), (.40, -.008)):
        s = LEG[np.abs(LEG[:, 2] - zi) < .02]
        c = s[:, :2].mean(0)
        objs = [o, tro, bpy.data.objects["shin_" + nm]]
        ring = [surf(objs, (c[0], c[1], zi + tilt * math.sin(t)), (math.sin(t), -math.cos(t), 0), .13) for t in np.linspace(0, 2 * math.pi, 30, endpoint=False)]
        ring = [(ring[i - 1] + ring[i] * 2 + ring[(i + 1) % 30]) / 4 for i in range(30)]
        STR.append((f"strap_{nm}{int(zi * 100)}", ring))

# --- Cintura, tracolla, borse, rotolo.
def strap(name, path, w, th, k, closed=True):
    """Nastro piatto lungo un percorso, larghezza verticale lungo la superficie."""
    n = len(path)
    P = [Vector(p) for p in path]
    c = sum(P, Vector()) / n
    vs, fs = [], []
    for i, p in enumerate(P):
        t = (P[(i + 1) % n] - P[i - 1]) if closed or 0 < i < n - 1 else (P[min(i + 1, n - 1)] - P[max(i - 1, 0)])
        t.normalize()
        o = p - c
        o = (o - t * o.dot(t)).normalized()
        if abs(o.z) > .75:
            o = Vector((0, 0, 1))
            o = (o - t * o.dot(t)).normalized()
        s = t.cross(o).normalized()
        for a, b in ((-.5, 0), (-.42, 1), (.42, 1), (.5, 0)):
            vs.append(p + s * (w * a) + o * (th * b))
    for i in range(n if closed else n - 1):
        q = (i + 1) % n
        for j in range(4):
            fs.append((i * 4 + j, i * 4 + (j + 1) % 4, q * 4 + (j + 1) % 4, q * 4 + j))
    me = bpy.data.meshes.new(name)
    me.from_pydata(vs, [], fs)
    o = link(bpy.data.objects.new(name, me))
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    b = o.modifiers.new("b", "BEVEL")
    b.width, b.segments = th * .3, 2
    apply_all(o)
    return setmat(o, k)


for nm_, r_ in STR:
    strap(nm_, r_, .022, .005, "leather")
cl = [vest, sk]
belt = []
for t in np.linspace(0, 2 * math.pi, 56, endpoint=False):
    r = max((surf(cl, (0, 0, zv), (math.sin(t), -math.cos(t), 0)) - Vector((0, 0, zv))).length for zv in (1.0, 1.02, 1.04))
    belt.append(r)
belt = np.array(belt)
for _ in range(4):
    belt = (np.roll(belt, 1) + 2 * belt + np.roll(belt, -1)) / 4
TT = np.linspace(0, 2 * math.pi, 56, endpoint=False)
BP = [(r * math.sin(t), -r * math.cos(t), 1.02 + .006 * math.sin(t)) for r, t in zip(belt + .003, TT)]
strap("belt", BP, .052, .007, "leather")
BP2 = [((r + .008) * math.sin(t), -(r + .008) * math.cos(t), .985 - .030 * math.sin(t + .6)) for r, t in zip(belt + .006, TT)]
strap("belt2", BP2, .026, .005, "leather")
cross = []
for a in np.linspace(0, 2 * math.pi, 60, endpoint=False):
    d = Vector((-.62 * math.cos(a), -math.sin(a), .78 * math.cos(a))).normalized()
    cross.append(surf([shirt, vest], (0, .01, 1.20), d) + d * .004)
for _ in range(5):
    cross = [(cross[i - 1] + cross[i] * 2 + cross[(i + 1) % 60]) / 4 for i in range(60)]
strap("bandolier", cross, .040, .006, "leather")


def pouch(name, t, zc, w, h, dpt, k="leather"):
    i = int(round(t / (2 * math.pi) * 56)) % 56
    r = belt[i] + .012
    c = Vector((r * math.sin(t), -r * math.cos(t), zc))
    bpy.ops.mesh.primitive_cube_add(size=1)
    o = bpy.context.view_layer.objects.active
    o.name = name
    o.scale = (w, dpt, h)
    bpy.ops.object.transform_apply(scale=True)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges, cuts=5, use_grid_fill=True)
    for v in bm.verts:  # borsa gonfia, piu' larga in basso, con patta
        u = v.co
        k1 = (1 - (2 * u.x / w)**4) * (1 - (2 * u.z / h)**4)
        u.y += (.35 * dpt * k1) * (-1 if u.y < 0 else .1)
        u.x *= 1 + .08 * (-u.z / h)
        if u.z > .02 * h and u.y < 0:
            u.y -= .0045
    bm.to_mesh(o.data)
    bm.free()
    b = o.modifiers.new("b", "BEVEL")
    b.width, b.segments = .006, 2
    b.limit_method = "ANGLE"
    apply_all(o)
    o.rotation_euler = (0, 0, t)
    o.location = c + Vector((math.sin(t), -math.cos(t), 0)) * dpt * .5
    bpy.ops.object.transform_apply(location=True, rotation=True)
    setmat(sub(o), k)
    f = tube(name + "_strap", [c + Vector((math.sin(t), -math.cos(t), 0)) * (dpt * 1.5) + Vector((0, 0, q)) for q in (h * .30, h * .05, -h * .2)], .005, "metal")


pouch("pouch1", math.radians(48), .955, .095, .115, .045)
pouch("pouch2", math.radians(-42), .960, .075, .095, .040)
pouch("pouch3", math.radians(-95), .935, .120, .150, .055)
n = 40
roll = []
for i in range(n):
    f = i / (n - 1)
    roll.append(f)


def roll_v(i, j):
    f, t = i / 47, 2 * math.pi * j / 48
    e = 1 - max(0, abs(f - .5) * 2 - .90) * 3.2
    r = .056 * e * (1 + .07 * noise.noise(Vector((f * 9, math.cos(t) * 1.5, math.sin(t) * 1.5))) - .16 * (math.exp(-((f - .25) / .03)**2) + math.exp(-((f - .75) / .03)**2)))
    r *= 1 + .02 * math.sin(3 * t + f * 25)
    return (-.17 + .34 * f, .205 + r * math.cos(t), 1.065 + r * math.sin(t))


rl = rings("bedroll", range(48), range(48), roll_v, True)
bm = bmesh.new()
bm.from_mesh(rl.data)
bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary])
bm.to_mesh(rl.data)
bm.free()
setmat(rl, "wrap")
for f in (.25, .75):
    c = (-.17 + .34 * f, .205, 1.065)
    tube(f"rollstrap{int(f * 100)}", [(c[0], c[1] + .054 * math.cos(t), c[2] + .054 * math.sin(t)) for t in np.linspace(0, 6.283, 16, endpoint=False)], .007, "leather", True)

# Ordine degli strati: ogni capo interno rientra sotto quello esterno.
G = bpy.data.objects
push_in(vest, [hd, G["pauldron1"]], .006)
push_in(hd, [G["pauldron0"], G["pauldron1"]], .003)
push_in(shirt, [vest, hd, G["bracer_L"], G["bracer_R"], G["glove_L"], G["glove_R"]], .005)
push_in(tro, [G["boot_L"], G["boot_R"], G["shin_L"], G["shin_R"]], .005)
push_in(sk, [G["belt"]], .003)
push_in(scarf, [hd], .004)

# Testa sotto il cappuccio: resta solo la parte che puo' intravedersi.
face = patch("face", (z > 1.50) & (z < 1.66) & (y < .0), .0)
setmat(face, "leather")
bpy.data.objects.remove(body)
bpy.data.objects.remove(prox)
for o in S.objects:
    o.modifiers.clear() if o.type == "MESH" else None
    if o.type == "MESH":
        o.vertex_groups.clear()
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(WORK, "narem_high.blend"))
print("HIGH", sum(len(o.data.polygons) for o in S.objects if o.type == "MESH"), [o.name for o in S.objects])
