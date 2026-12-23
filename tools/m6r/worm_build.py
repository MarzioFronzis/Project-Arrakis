"""Blender: creatura delle sabbie M6R. Corpo continuo scolpito, mappe cotte, scheletro lungo la spina.
Uso: blender -b --factory-startup -P tools/m6r/worm_build.py [-- preview]
Design originale: muso a cuneo corazzato con fessura orizzontale e valve sovrapposte, creste laterali, pieghe asimmetriche
fra gli anelli. Nessuna bocca circolare a denti concentrici.
Asse: testa verso -Y, z alto. Lunghezza 118 m, raggio massimo circa 5 m."""
import math
import os
import sys
import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bake as B

ROOT = B.ROOT
OUT = os.path.join(ROOT, "assets", "m6r", "worm")
bpy.ops.wm.read_factory_settings(use_empty=True)
S = bpy.context.scene
L = 118.0
R0 = 5.0


def hsh(ix, iy, s):
    n = (ix.astype(np.int64) * 374761393 + iy.astype(np.int64) * 668265263 + s * 1274126177) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0 * 2 - 1


def noise(x, y, s, py):
    """Rumore periodico in y (giro del corpo) con periodo py celle."""
    ix, iy = np.floor(x), np.floor(y)
    fx, fy = x - ix, y - iy
    u, v = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    w = lambda a, b: hsh(a, np.mod(b, py), s)
    return (w(ix, iy) * (1 - u) + w(ix + 1, iy) * u) * (1 - v) + (w(ix, iy + 1) * (1 - u) + w(ix + 1, iy + 1) * u) * v


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# Bordi degli anelli: spessori irregolari, piu' corti verso testa e coda.
rng = np.random.default_rng(11)
edges = [9.5]
while edges[-1] < L:
    edges.append(edges[-1] + rng.uniform(2.3, 4.1) * (0.8 + .35 * math.sin(math.pi * edges[-1] / L)))
edges = np.array(edges)


def surface(s, th, detail=True):
    """s: metri dalla punta; th: 0 = dorso, in senso orario. Restituisce punti (n, 3)."""
    c, sn = np.cos(th), np.sin(th)
    ta = th / (2 * np.pi)
    # Profilo: muso a cuneo, collo appena stretto, corpo pieno, coda lunga.
    r = R0 * np.interp(s, [0, .5, 1.6, 3.5, 6.5, 10, 14, 26, 60, 88, 106, 114, 117.4, L], [.004, .30, .50, .72, .90, .985, .95, 1.0, 1.02, .90, .60, .34, .14, .02])
    head = ss(11, 3, s)
    # Sezione: piu' larga che alta davanti, ventre appiattito, dorso con carena.
    w = 1 + .10 + .26 * head
    h = 1 - .02 - .24 * head
    flat = 1 - .14 * ss(.35, 1.0, -c)
    x, z = r * w * sn, r * h * c * np.where(c < 0, flat, 1)
    n = np.dstack([sn, c])[0] if s.ndim == 1 else None
    nx, nz = sn / w, c / h
    ln = np.hypot(nx, nz)
    nx, nz = nx / ln, nz / ln
    d = np.zeros_like(s)
    # Anelli embricati: il bordo di ciascuno copre il successivo, con linea ondulata.
    wob = s + .55 * noise(s / 14, ta * 6, 3, 6) + .28 * noise(s / 5, ta * 14, 4, 14) - .50 * np.abs(sn)**3 + .35 * c
    i = np.clip(np.searchsorted(edges, wob) - 1, 0, len(edges) - 2)
    a, b = edges[i], edges[i + 1]
    f = np.clip((wob - a) / (b - a), 0, 1)
    body = ss(9.0, 11.5, s) * ss(L, L - 6, s)
    k = r / R0
    lip = f**1.6 * (1 - ss(.93, 1.0, f))
    d += body * k * (.62 * lip - .28 * np.exp(-(f / .07)**2) + .10 * np.sin(np.pi * f))
    # Placche dorsali divise da solchi longitudinali sfalsati per anello.
    if detail:
        seg = 9 + (i % 3) * 2
        ph = ta * seg + hsh(i, i * 0, 9) * .5 + .10 * noise(s / 1.3, ta * 40, 12, 40)
        g = np.abs(np.mod(ph, 1) - .5) * 2
        dors = ss(-.45, .25, c)
        d += body * k * dors * (-.20 * ss(.90, 1.0, g) + .10 * (1 - g**4)) * (1 - .6 * ss(.8, 1, f))
    # Ventre: pieghe trasversali fini, muscolari.
    vent = ss(-.15, -.6, c)
    d += body * k * vent * .10 * np.sin(s * 5.2 + 1.5 * noise(s / 3, ta * 10, 15, 10))
    # Creste laterali: serie di pinne basse rivolte all'indietro.
    lat = np.exp(-((np.abs(sn) - .985) / .05)**2) * ss(-.12, .16, c + .05)
    d += body * k * lat * (.25 + .85 * f**2.0 * (1 - ss(.94, 1.0, f)))
    # Carena dorsale irregolare.
    d += ss(6, 16, s) * ss(L, L - 12, s) * k * np.exp(-(sn / .16)**2) * (c > 0) * (.18 + .30 * f**1.5)
    # Muso: valve corazzate sovrapposte che divergono dalla punta.
    hw = ss(13, 10, s)
    for q, (s0, amp, nv) in enumerate(((2.2, .30, 5), (4.6, .42, 7), (7.4, .50, 9))):
        zig = s0 + .9 * np.abs(np.mod(ta * nv + .5 * (q % 2), 1) - .5) * 2 + .16 * noise(s, ta * 20, 20 + q, 20)
        d += hw * amp * np.where(s < zig, ss(zig - 2.4, zig - .05, s), 0) * (.45 + .55 * k) - hw * .16 * np.exp(-((s - zig - .10) / .12)**2)
    # Fessura orale orizzontale: taglio profondo ai lati del cuneo, con labbra ispessite.
    zz = z / np.maximum(r * h, .05)
    mouth = zz + .10 + .16 * ss(0, 7, s) - .05 * noise(s / 1.2, ta * 12, 31, 12)
    along = ss(7.6, 6.2, s)
    d += along * (-1.9 * k**.5 * np.exp(-(mouth / .085)**2) + .34 * np.exp(-((np.abs(mouth) - .24) / .10)**2))
    if detail:
        # Lamelle filtranti dentro la fessura.
        d += along * np.exp(-(mouth / .10)**2) * .30 * np.sin(s * 9)
        # Pelle: rughe allungate, pori, graffi di sabbia.
        d += k * (.085 * noise(s / 1.1, ta * 34, 41, 34) + .050 * noise(s / .42, ta * 74, 42, 74) + .026 * noise(s / .17, ta * 190, 43, 190))
        wr = 1 - np.abs(noise(s / .55, ta * 26, 44, 26))
        d += k * .055 * (wr**5) * (1 - .4 * f)
        sc = noise(s / 3.2, ta * 120, 45, 120)
        d -= k * .06 * ss(.55, .9, sc)
        pit = noise(s / .8, ta * 44, 46, 44)
        d -= body * k * .16 * ss(.62, .85, pit)
    # Costolature che irradiano dalla punta, piu' marcate sul dorso.
    rib = np.abs(np.mod(ta * 13 + .12 * noise(s / 2, ta * 13, 51, 13), 1) - .5) * 2
    d += hw * ss(.5, 3.0, s) * ss(-.1, .5, c) * (.34 * rib**2.2 - .10) * k
    d *= ss(0, .9, s)
    return np.stack([x + nx * d, s, z + nz * d], -1), f, d


def grid(name, ns, nt, detail, sv=None):
    s = sv if sv is not None else np.linspace(0.02, L - .02, ns)
    ns = len(s)
    t = np.linspace(0, 2 * np.pi, nt + 1)  # ultima colonna duplicata: cucitura UV pulita sotto il ventre
    t = t + np.pi
    ss_, tt = np.meshgrid(s, t, indexing="ij")
    p, f, d = surface(ss_.ravel(), np.mod(tt.ravel(), 2 * np.pi), detail)
    i, j = np.meshgrid(np.arange(ns - 1), np.arange(nt), indexing="ij")
    a = (i * (nt + 1) + j).ravel()
    q = np.c_[a, a + 1, a + nt + 2, a + nt + 1]
    me = bpy.data.meshes.new(name)
    me.vertices.add(len(p))
    me.vertices.foreach_set("co", p.astype(np.float32).ravel())
    me.loops.add(q.size)
    me.loops.foreach_set("vertex_index", q.astype(np.int32).ravel())
    me.polygons.add(len(q))
    me.polygons.foreach_set("loop_start", np.arange(0, q.size, 4, dtype=np.int32))
    me.polygons.foreach_set("use_smooth", np.ones(len(q), bool))
    me.update(calc_edges=True)
    me.validate()
    o = bpy.data.objects.new(name, me)
    S.collection.objects.link(o)
    return o, s, t, p, q


B.material("hide", (.215, .155, .108), "rock_face_03", .16, .55, .16, (.70, .92), 0.0, bump=.0, dust=.30, wear=.55, wear_col=(.40, .315, .225), grime=.9, noise_k=.55, noise_s=.35, dust_col=(.46, .35, .24))

# La testa usa piu' della meta' della risoluzione: la vediamo da vicino.
HEAD = 24.0
low_s = np.concatenate([np.linspace(.02, HEAD, 74, endpoint=False), np.linspace(HEAD, L - .02, 190)])
low, sv, tv, lp, lq = grid("worm", 0, 64, False, low_s)
uv = low.data.uv_layers.new(name="UVMap")
li = np.empty(len(low.data.loops), np.int32)
low.data.loops.foreach_get("vertex_index", li)
vs = np.where(sv < HEAD, sv / HEAD * .46, .46 + (sv - HEAD) / (L - HEAD) * .54)
UV = np.stack(np.meshgrid(np.linspace(0, 1, 65), vs), -1).reshape(-1, 2)
uv.data.foreach_set("uv", UV[li].astype(np.float32).ravel())
low.data.calc_loop_triangles()
print("LOW", len(low.data.loop_triangles), flush=True)

if "preview" in sys.argv:
    h, *_ = grid("high", 2200, 520, True)
    h.data.materials.append(bpy.data.materials["hide"])
    bpy.data.objects.remove(low)
    # Curva di presentazione: emersione ad arco.
    p = np.empty(len(h.data.vertices) * 3, np.float32)
    h.data.vertices.foreach_get("co", p)
    p = p.reshape(-1, 3)
    if "head" in sys.argv:
        p[:, 1] -= 9
        h.data.vertices.foreach_set("co", p.ravel())
        h.data.update()
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, ".tools", "work", "worm_head.blend"))
        sys.exit(0)
    a = p[:, 1] / 60.0
    rad = 60.0
    q = np.c_[p[:, 0], np.sin(a) * (rad + p[:, 2] - 0) - 30, np.cos(a) * (rad + p[:, 2]) - rad + 8]
    h.data.vertices.foreach_set("co", q.astype(np.float32).ravel())
    h.data.update()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, ".tools", "work", "worm_high.blend"))
    sys.exit(0)

# Cottura in due tratti per contenere la memoria: testa fitta, corpo piu' largo.
pairs = []
nl = 65
cut = int(np.searchsorted(sv, HEAD))
for nm, s0, s1, ns, nt in (("a", .02, HEAD + .6, 1700, 1100), ("b", HEAD - .6, L - .02, 3000, 640)):
    h, *_ = grid("h" + nm, 0, nt, True, np.linspace(s0, s1, ns))
    h.data.materials.append(bpy.data.materials["hide"])
    l = low.copy()
    l.data = low.data.copy()
    S.collection.objects.link(l)
    f = np.empty(len(l.data.polygons), np.int32)
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(l.data)
    y = HEAD
    bmesh.ops.delete(bm, geom=[q for q in bm.faces if (q.calc_center_median().y > sv[cut]) == (nm == "a")], context="FACES")
    bm.to_mesh(l.data)
    bm.free()
    l["ext"] = .9
    pairs.append((h, l))
B.bake(pairs, 2048, OUT, "worm", ao=12, ao_dist=3.0)
for h, l in pairs:
    bpy.data.objects.remove(h)
    bpy.data.objects.remove(l)

# --- Scheletro: ossa ogni 3 m; il motore le dispone lungo la scia.
NB = 40
arm = bpy.data.objects.new("Worm", bpy.data.armatures.new("Worm"))
S.collection.objects.link(arm)
B.act(arm)
bpy.ops.object.mode_set(mode="EDIT")
st = L / NB
for i in range(NB):
    e = arm.data.edit_bones.new(f"b{i:02d}")
    e.head, e.tail = (0, i * st, 0), (0, (i + 1) * st, 0)
bpy.ops.object.mode_set(mode="OBJECT")
y = np.repeat(sv, nl)
u = np.clip(y / st - .5, 0, NB - 1)
i0 = np.floor(u).astype(int)
f = u - i0
f = f * f * (3 - 2 * f)
gs = [low.vertex_groups.new(name=f"b{i:02d}") for i in range(NB)]
for v in range(len(y)):
    gs[i0[v]].add([v], float(1 - f[v]), "REPLACE")
    if f[v] > .001 and i0[v] + 1 < NB:
        gs[i0[v] + 1].add([v], float(f[v]), "REPLACE")
# Normali continue sulla cucitura.
n = np.empty(len(low.data.vertices) * 3, np.float32)
low.data.vertices.foreach_get("normal", n)
n = n.reshape(-1, nl, 3)
e = n[:, 0] + n[:, -1]
e /= np.linalg.norm(e, axis=1, keepdims=True)
n[:, 0] = n[:, -1] = e
low.data.normals_split_custom_set_from_vertices(n.reshape(-1, 3).tolist())
low.data.materials.clear()
low.data.materials.append(bpy.data.materials.new("worm"))
low.parent = arm
m = low.modifiers.new("arm", "ARMATURE")
m.object = arm
bpy.ops.object.select_all(action="DESELECT")
arm.select_set(True)
low.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "worm.glb"), export_format="GLB", use_selection=True, export_materials="NONE", export_yup=True, export_animations=False)
print("DONE")
