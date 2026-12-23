"""Blender: mezzo del deserto M6R. Scocca a suddivisione, telaio tubolare, pneumatici con battistrada, sospensioni.
Uso: blender -b --factory-startup -P tools/m6r/rover_build.py [-- bake]
Coordinate Blender: muso verso -Y, z alto. Esporta scocca, ruota, bracci e molle come oggetti separati."""
import math
import os
import sys
import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector, noise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bake as B

ROOT = B.ROOT
OUT = os.path.join(ROOT, "assets", "m6r", "rover")
bpy.ops.wm.read_factory_settings(use_empty=True)
S = bpy.context.scene
P = {}  # oggetto -> gruppo


def mk(name, vs, fs, mat, grp="body", smooth=True):
    me = bpy.data.meshes.new(name)
    me.from_pydata(vs, [], fs)
    o = bpy.data.objects.new(name, me)
    S.collection.objects.link(o)
    return fin(o, mat, grp, smooth)


def fin(o, mat, grp="body", smooth=True):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(o.data)
    bm.free()
    o.data.materials.clear()
    o.data.materials.append(bpy.data.materials[mat])
    o.data.polygons.foreach_set("use_smooth", np.full(len(o.data.polygons), smooth))
    P[o.name] = grp
    return o


def mods(o, *ms):
    for t, kw in ms:
        m = o.modifiers.new(t, t)
        for k, v in kw.items():
            setattr(m, k, v)
    B.act(o)
    for m in list(o.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)
    return o


def mirror(o):
    q = o.copy()
    q.data = o.data.copy()
    q.data.transform(Matrix.Scale(-1, 4, (1, 0, 0)))
    q.data.flip_normals()
    q.name = o.name + "_m"
    S.collection.objects.link(q)
    P[q.name] = P[o.name]
    return q


def tube(name, pts, r, mat="frame", grp="body", cyc=False, seg=4, smooth_curve=True):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions, cu.bevel_depth, cu.bevel_resolution, cu.resolution_u = "3D", r, seg, 6
    sp = cu.splines.new("BEZIER" if smooth_curve else "POLY")
    pt = sp.bezier_points if smooth_curve else sp.points
    pt.add(len(pts) - 1)
    for q, p in zip(pt, pts):
        q.co = p if smooth_curve else (*p, 1)
        if smooth_curve:
            q.handle_left_type = q.handle_right_type = "AUTO"
    sp.use_cyclic_u = cyc
    cu.use_fill_caps = True
    o = bpy.data.objects.new(name, cu)
    S.collection.objects.link(o)
    B.act(o)
    bpy.ops.object.convert(target="MESH")
    return fin(bpy.context.view_layer.objects.active, mat, grp)


def lathe(name, prof, mat, grp, axis="X", n=48, at=(0, 0, 0)):
    vs, fs = [], []
    for a in range(n):
        t = 2 * math.pi * a / n
        for x, r in prof:
            vs.append((x, r * math.cos(t), r * math.sin(t)))
    k = len(prof)
    for a in range(n):
        for i in range(k - 1):
            b = (a + 1) % n
            fs.append((a * k + i, a * k + i + 1, b * k + i + 1, b * k + i))
    o = mk(name, vs, fs, mat, grp)
    if axis == "Z":
        o.data.transform(Matrix.Rotation(math.radians(-90), 4, "Y"))
    if axis == "Y":
        o.data.transform(Matrix.Rotation(math.radians(-90), 4, "Z"))
    o.data.transform(Matrix.Translation(at))
    return o


def box(name, c, s, mat, grp="body", bev=.012, rot=(0, 0, 0), taper=1.0, puff=0.0, sub=0):
    bpy.ops.mesh.primitive_cube_add(size=1)
    o = bpy.context.view_layer.objects.active
    o.name = name
    for v in o.data.vertices:
        if v.co.z > 0:
            v.co.x *= taper
            v.co.y *= taper
        v.co = Vector((v.co.x * s[0], v.co.y * s[1], v.co.z * s[2]))
    if puff:
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.subdivide_edges(bm, edges=bm.edges, cuts=7, use_grid_fill=True)
        for v in bm.verts:
            u = [2 * v.co[i] / s[i] for i in range(3)]
            w = [1 - abs(q)**3 for q in u]
            v.co.x += puff * u[0] * w[1] * w[2]
            v.co.y += puff * u[1] * w[0] * w[2]
            v.co.z += puff * u[2] * w[0] * w[1]
            v.co += Vector((1, 1, 1)) * .006 * noise.noise(v.co * 9)
        bm.to_mesh(o.data)
        bm.free()
    mods(o, ("BEVEL", dict(width=bev, segments=3, limit_method="ANGLE")), *([("SUBSURF", dict(levels=sub))] if sub else []))
    o.data.transform(Matrix.Translation(c) @ Matrix.Rotation(rot[2], 4, "Z") @ Matrix.Rotation(rot[1], 4, "Y") @ Matrix.Rotation(rot[0], 4, "X"))
    return fin(o, mat, grp)


Z = (.22, .80, .32)
B.material("paint", (.125, .112, .088), "green_metal_rust", 1.6, .35, .09, (.45, .75), 0.0, bump=.12, dust=.26, dust_z=Z, wear=.95, wear_col=(.30, .235, .18), grime=.6, noise_k=.35, noise_s=3.5)
B.material("paint2", (.20, .058, .028), "green_metal_rust", 1.6, .35, .09, (.5, .8), 0.0, bump=.12, dust=.26, dust_z=Z, wear=.95, wear_col=(.30, .235, .18), grime=.6, noise_k=.4, noise_s=3.5)
B.material("frame", (.060, .056, .052), "green_metal_rust", 3, .4, .09, (.4, .65), .75, bump=.1, dust=.25, dust_z=Z, wear=.7, wear_col=(.33, .27, .21))
B.material("steel", (.25, .235, .215), "rusty_metal_02", 3, .35, .35, (.3, .55), .9, bump=.1, dust=.25, dust_z=Z, wear=.6, wear_col=(.5, .47, .42), noise_k=.5)
B.material("rubber", (.028, .026, .025), None, rough=(.75, .95), bump=0, dust=.35, dust_z=None, wear=.35, wear_col=(.17, .135, .10), grime=.3)
B.material("seat", (.12, .062, .034), "brown_leather", 3, .7, .06, (.5, .8), bump=.4, dust=.4, wear=.5, wear_col=(.25, .16, .10))
B.material("canvas", (.36, .285, .19), "hessian_380", 3, .7, .30, bump=.6, dust=.25, grime=.6)
B.material("strap", (.11, .070, .042), "brown_leather", 4, .5, .06, (.6, .8), bump=.3, dust=.3)
B.material("lamp", (.75, .68, .52), None, rough=(.08, .15), bump=0, dust=.15, grime=0)
B.material("dark", (.020, .018, .016), None, rough=(.7, .9), bump=0, dust=.35)

R = .56
WB = 1.52  # semi-passo
TR = 1.06  # semi-carreggiata


# --- Scocca: gabbia di sezioni con suddivisione, muso a becco basso, fiancate scavate.
def shell(name, secs, mat, crease=0, th=.022, sub=2, cap=True):
    n = len(secs[0][1])
    vs = [(x, y, z) for y, ring in secs for x, z in ring]
    fs = []
    for i in range(len(secs) - 1):
        for j in range(n - 1):
            fs.append((i * n + j, (i + 1) * n + j, (i + 1) * n + j + 1, i * n + j + 1))
    o = mk(name, vs, fs, mat)
    mods(o, ("SUBSURF", dict(levels=sub)), ("SOLIDIFY", dict(thickness=th, offset=-1)), ("BEVEL", dict(width=.005, segments=2, limit_method="ANGLE", angle_limit=math.radians(50))))
    return o


# Mezza sezione speculare: (x, z) dal centro in alto verso il fianco basso.
def sec(y, top, w1, z1, w2, z2, w3, z3):
    h = [(0, top), (w1 * .55, top - .008), (w1, z1), (w2, z2), (w2 * .985, (z2 + z3) * .5), (w3, z3)]
    return (y, [(-a, b) for a, b in reversed(h[1:])] + h)


shell("hood", [sec(-2.28, .72, .20, .705, .30, .66, .27, .56), sec(-2.12, .84, .30, .82, .44, .73, .38, .52), sec(-1.75, .96, .36, .93, .52, .82, .44, .56), sec(-1.25, 1.06, .42, 1.03, .58, .90, .50, .55),
               sec(-.86, 1.14, .46, 1.11, .64, .95, .55, .50), sec(-.80, 1.145, .465, 1.115, .645, .955, .56, .50)], "paint")
# Presa d'aria e nervatura centrale rialzata.
shell("spine", [(-1.95, [(-.085, .895), (-.05, .945), (.05, .945), (.085, .895)]), (-1.6, [(-.12, .97), (-.075, 1.045), (.075, 1.045), (.12, .97)]), (-1.1, [(-.15, 1.06), (-.10, 1.135), (.10, 1.135), (.15, 1.06)]),
                (-.84, [(-.17, 1.115), (-.11, 1.175), (.11, 1.175), (.17, 1.115)])], "paint2", th=.012)
for i in range(6):
    o = box(f"louver{i}", (.335 + .010 * i, -1.62 + i * .115, .995 + i * .0235), (.16, .055, .016), "dark", bev=.004, rot=(.45, .24, .06))
    mirror(o)
# Fianchi: longherone corazzato aperto all'abitacolo e serbatoi laterali scavati.
for y0, y1, nm in ((-.80, .62, "side"),):
    secs = []
    for t in np.linspace(0, 1, 7):
        y = y0 + (y1 - y0) * t
        dip = .22 * math.sin(math.pi * min(1, t * 1.15))**.8
        w = .66 + .05 * math.sin(math.pi * t)
        secs.append((y, [(w - .13, .90 - dip * .6), (w - .10, .985 - dip), (w - .02, 1.0 - dip), (w + .02, .94 - dip * .8), (w, .74), (w - .06, .52), (w - .17, .47)]))
    o = shell(nm, secs, "paint")
    mirror(o)
box("floor", (0, -.10, .50), (1.16, 1.55, .05), "dark", bev=.01)
box("tunnel", (0, -.15, .58), (.20, 1.3, .15), "frame", bev=.03)
# Coda: vano tecnico con carena tesa e portello.
shell("tail", [sec(.62, 1.20, .44, 1.16, .66, .98, .54, .50), sec(.70, 1.24, .45, 1.20, .68, 1.0, .55, .50), sec(1.15, 1.22, .42, 1.18, .60, 1.0, .48, .56), sec(1.62, 1.12, .36, 1.08, .50, .94, .38, .64), sec(1.86, 1.00, .28, .97, .38, .88, .30, .72)], "paint")
o = mk("tailcap", [(.30 * math.cos(a), 1.845 + .02 * math.sin(a), .845 + .125 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 28, endpoint=False)], [tuple(range(28))], "dark")
mods(o, ("SOLIDIFY", dict(thickness=.03)))
for i in range(5):
    tube(f"tailbar{i}", [(-.27 + .02 * abs(i - 2), 1.862, .765 + i * .040), (.27 - .02 * abs(i - 2), 1.862, .765 + i * .040)], .009, "steel", seg=2, smooth_curve=False)
box("hatch", (0, 1.17, 1.222), (.52, .56, .018), "paint2", bev=.007, rot=(-.03, 0, 0))
for sx in (-1, 1):
    box(f"hinge{sx}", (.18 * sx, .90, 1.238), (.10, .045, .022), "steel", bev=.004)
# Griglia frontale e motore visibile fra scocca e paraurti.
for i in range(7):
    tube(f"grill{i}", [(-.23 + i * .0767, -2.285, .57), (-.23 + i * .0767, -2.30, .635), (-.23 + i * .0767, -2.268, .70)], .008, "steel", seg=2)
box("radiator", (0, -2.20, .63), (.52, .06, .16), "dark", bev=.01)

# --- Telaio tubolare.
for z0, x0 in ((.42, .40),):
    a = tube("rail", [(x0 * .75, -2.25, .52), (x0, -1.75, z0), (x0 + .06, -.8, z0 - .02), (x0 + .06, .7, z0 - .02), (x0, 1.5, z0 + .08), (x0 * .8, 1.95, .62)], .036)
    mirror(a)
for y in (-1.75, -1.3, -.8, 0, .7, 1.3, 1.75):
    tube(f"x{y}", [(-.44, y, .42 + max(0, y - 1.2) * .2), (.44, y, .42 + max(0, y - 1.2) * .2)], .026, smooth_curve=False)
cage = [[(.60, -.78, 1.02), (.585, -.62, 1.34), (.50, -.30, 1.86), (.47, -.10, 1.945)], [(.47, -.10, 1.945), (.475, .30, 1.965), (.49, .72, 1.93)], [(.49, .72, 1.93), (.56, .80, 1.60), (.58, .84, 1.12)],
        [(.49, .72, 1.93), (.46, 1.15, 1.58), (.34, 1.66, 1.09)]]
for i, c in enumerate(cage):
    mirror(tube(f"cage{i}", c, .029))
for i, (x, y, z) in enumerate(((.47, -.10, 1.945), (.49, .72, 1.93), (.585, -.64, 1.30))):
    tube(f"bar{i}", [(-x, y, z), (0, y - (.03 if i < 2 else .05), z + (.015 if i < 2 else 0)), (x, y, z)], .026)
tube("brace1", [(-.48, .74, 1.90), (.56, .82, 1.18)], .020, smooth_curve=False)
tube("brace2", [(.48, .74, 1.90), (-.56, .82, 1.18)], .020, smooth_curve=False)
for sx in (-1, 1):  # giunti saldati
    for q in ((.47, -.10, 1.945), (.49, .72, 1.93)):
        bpy.ops.mesh.primitive_uv_sphere_add(radius=.040, segments=16, ring_count=10, location=(q[0] * sx, q[1], q[2]))
        fin(bpy.context.view_layer.objects.active, "frame")
# Paraurti e verricello.
tube("bumper", [(-.52, -2.22, .50), (-.40, -2.46, .50), (0, -2.52, .50), (.40, -2.46, .50), (.52, -2.22, .50)], .036)
tube("bumper2", [(-.34, -2.36, .74), (-.26, -2.44, .70), (0, -2.46, .69), (.26, -2.44, .70), (.34, -2.36, .74)], .024)
for sx in (-1, 1):
    tube(f"bumpv{sx}", [(.30 * sx, -2.49, .50), (.27 * sx, -2.44, .70)], .020, smooth_curve=False)
lathe("winch", [(-.15, 0), (-.15, .062), (-.13, .064), (-.125, .046), (.125, .046), (.13, .064), (.15, .062), (.15, 0)], "steel", "body", at=(0, -2.38, .555))
lathe("rope", [(-.12, .05)] + [(-.118 + i * .0118, .050 + .006 * (i % 2)) for i in range(21)] + [(.12, .05)], "strap", "body", at=(0, -2.38, .555))
# Skid plate.
o = mk("skid", [(-.36, -2.30, .47), (.36, -2.30, .47), (-.42, -1.85, .345), (.42, -1.85, .345), (-.42, -1.2, .335), (.42, -1.2, .335)], [(0, 1, 3, 2), (2, 3, 5, 4)], "steel")
mods(o, ("SOLIDIFY", dict(thickness=.012)), ("BEVEL", dict(width=.004, segments=2, limit_method="ANGLE")))

# --- Fari incassati con cornice.
for sx in (-1, 1):
    lathe(f"lampring{sx}", [(-.045, .055), (-.05, .090), (.02, .098), (.03, .092), (.03, .080), (.012, .076)], "frame", "body", "Y", 28, (.325 * sx, -2.235, .775))
    lathe(f"lamp{sx}", [(.0, .078), (.018, .055), (.024, .028), (.026, 0)], "lamp", "body", "Y", 28, (.325 * sx, -2.232, .775)).data.transform(Matrix.Identity(4))
for sx in (-1, 0, 1):
    lathe(f"toplamp{sx}", [(-.05, 0), (-.05, .045), (-.02, .066), (.022, .068), (.022, .058), (.012, .056)], "frame", "body", "Y", 24, (.21 * sx, -.17, 2.02))
    lathe(f"toplens{sx}", [(.010, .056), (.020, .035), (.024, 0)], "lamp", "body", "Y", 24, (.21 * sx, -.17, 2.02))
    tube(f"topst{sx}", [(.21 * sx, -.13, 1.945), (.21 * sx, -.14, 1.98)], .012, smooth_curve=False)

# --- Abitacolo: plancia, volante, sedile avvolgente cucito, leve.
shell("dash", [(-.86, [(-.60, .92), (-.52, 1.10), (0, 1.15), (.52, 1.10), (.60, .92)]), (-.70, [(-.60, .90), (-.52, 1.09), (0, 1.13), (.52, 1.09), (.60, .90)]), (-.60, [(-.58, .84), (-.51, 1.0), (0, 1.045), (.51, 1.0), (.58, .84)]),
               (-.585, [(-.55, .72), (-.48, .80), (0, .82), (.48, .80), (.55, .72)])], "dark", th=.016)
for i, x in enumerate((-.13, .0, .13)):
    lathe(f"gauge{i}", [(-.03, 0), (-.03, .040), (.016, .044), (.016, .036), (.006, .034), (.006, 0)], "steel", "body", "Y", 24, (0, 0, 0)).data.transform(Matrix.Translation((x, -.612, 1.000)) @ Matrix.Rotation(math.radians(180), 4, "Z") @ Matrix.Rotation(.5, 4, "X"))
SW = Matrix.Translation((0, -.40, 1.085)) @ Matrix.Rotation(math.radians(62), 4, "X")
w = tube("wheel_rim", [(.175 * math.cos(a), .155 * math.sin(a), 0) for a in np.linspace(0, 2 * math.pi, 16, endpoint=False)], .0155, "seat", "steer", True)
for i, a in enumerate((0, 2.3, 3.98)):
    tube(f"spoke{i}", [(0, 0, -.03), (.09 * math.cos(a), .08 * math.sin(a), -.018), (.17 * math.cos(a), .15 * math.sin(a), 0)], .009, "steel", "steer", seg=3)
lathe("hub", [(-.05, 0), (-.05, .03), (-.02, .042), (.0, .036), (.004, 0)], "frame", "steer", "Z", 24)
tube("column", [(0, -.42, 1.06), (0, -.72, .90)], .020, smooth_curve=False)
for sx in (-1, 1):
    pass
box("seat_base", (0, .24, .66), (.56, .58, .17), "seat", puff=.030, bev=.03, rot=(.10, 0, 0), sub=1)
box("seat_back", (0, .555, 1.05), (.55, .15, .74), "seat", puff=.030, bev=.035, rot=(-.22, 0, 0), sub=1, taper=.86)
box("seat_head", (0, .665, 1.52), (.30, .11, .20), "seat", puff=.020, bev=.03, rot=(-.22, 0, 0), sub=1)
for sx in (-1, 1):
    box(f"bolster{sx}", (.255 * sx, .23, .745), (.11, .54, .12), "seat", puff=.022, bev=.03, rot=(.10, 0, 0), sub=1)
    box(f"bolsterb{sx}", (.245 * sx, .50, 1.03), (.10, .13, .60), "seat", puff=.020, bev=.03, rot=(-.22, 0, 0), sub=1)
    tube(f"belt{sx}", [(.12 * sx, .62, 1.44), (.125 * sx, .455, 1.32), (.12 * sx, .40, 1.05), (.14 * sx, .36, .80)], .012, "strap", seg=2)
for i, z in enumerate((.86, 1.0, 1.14)):
    tube(f"seam{i}", [(-.19, .462 + (z - .86) * .20, z), (0, .452 + (z - .86) * .20, z), (.19, .462 + (z - .86) * .20, z)], .006, "strap", seg=2)
for sx in (-1, 1):
    tube(f"lever{sx}", [(.10 * sx, -.12, .62), (.105 * sx, -.16, .80), (.10 * sx, -.20, .93)], .011, "steel", seg=3)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=.024, segments=16, ring_count=10, location=(.10 * sx, -.205, .945))
    fin(bpy.context.view_layer.objects.active, "seat")

# --- Tenda parasole tesa sui tubi, con pieghe da tensione.
n, k = 34, 40
vs, fs = [], []
for i in range(n):
    for j in range(k):
        u, v = i / (n - 1), j / (k - 1)
        y = -.13 + .87 * u
        x = (-.51 + 1.02 * v)
        edge = (2 * v - 1)**2
        z = 1.985 + .02 * math.sin(math.pi * u) - .060 * math.sin(math.pi * v)**.8 * math.sin(math.pi * u)**.7 - .045 * max(0, edge - .86) / .14
        z += .010 * math.sin(u * 21 + 7 * (v - .5)) * edge + .006 * noise.noise(Vector((x * 5, y * 5, 0)))
        vs.append((x, y, z))
for i in range(n - 1):
    for j in range(k - 1):
        fs.append((i * k + j, i * k + j + 1, (i + 1) * k + j + 1, (i + 1) * k + j))
o = mk("canopy", vs, fs, "canvas")
mods(o, ("SOLIDIFY", dict(thickness=.008)))
for sx in (-1, 1):
    for i in range(7):
        y = -.08 + i * .125
        tube(f"lace{sx}{i}", [(.50 * sx, y, 1.99), (.525 * sx, y + .015, 1.945), (.47 * sx, y + .02, 1.925)], .007, "strap", seg=2)

# --- Carico: rotoli, tanica, cassetta, cinghie.
def bundle(name, c, L, r, rz=0.0, seed=0):
    vs, fs = [], []
    for i in range(41):
        f = i / 40
        e = min(1, (1 - abs(2 * f - 1)**14) + .25)
        for j in range(40):
            t = 2 * math.pi * j / 40
            q = r * e * (1 + .10 * noise.noise(Vector((f * 8 + seed, math.cos(t) * 1.6, math.sin(t) * 1.6))) - .13 * sum(math.exp(-((f - g) / .025)**2) for g in (.22, .5, .78)))
            q *= 1 + .03 * math.sin(5 * t + f * 14)
            vs.append(((f - .5) * L, q * math.cos(t), q * math.sin(t) * .92))
    for i in range(40):
        for j in range(40):
            fs.append((i * 40 + j, i * 40 + (j + 1) % 40, (i + 1) * 40 + (j + 1) % 40, (i + 1) * 40 + j))
    fs += [tuple(range(40)), tuple(range(1600, 1640))]
    o = mk(name, vs, fs, "canvas")
    M = Matrix.Translation(c) @ Matrix.Rotation(rz, 4, "Z")
    o.data.transform(M)
    for g in (.22, .5, .78):
        q = tube(f"{name}s{int(g * 100)}", [((g - .5) * L, r * .93 * math.cos(t), r * .87 * math.sin(t)) for t in np.linspace(0, 2 * math.pi, 14, endpoint=False)], .010, "strap", cyc=True, seg=2)
        q.data.transform(M)


bundle("roll1", (0, .98, 1.375), .92, .125, 0, 1)
bundle("roll2", (.02, 1.235, 1.345), .78, .105, .05, 5)
box("crate", (-.02, 1.52, 1.215), (.62, .28, .20), "paint2", bev=.014, rot=(-.24, 0, 0))
for x in (-.2, .18):
    box(f"crs{x}", (x, 1.52, 1.225), (.045, .30, .215), "strap", bev=.004, rot=(-.24, 0, 0))
for sx in (-1, 1):  # contenitori d'acqua cilindrici con tappo, nei fianchi posteriori
    lathe(f"tank{sx}", [(-.33, 0), (-.33, .05), (-.30, .105), (-.24, .125), (-.12, .127), (-.115, .134), (-.095, .134), (-.09, .127), (.09, .127), (.095, .134), (.115, .134), (.12, .127), (.24, .125), (.30, .105), (.33, .05), (.36, .045), (.36, 0)],
          "steel", "body", "Y", 36, (.735 * sx, .98, .985))
    for y in (.84, 1.12):
        tube(f"tkst{sx}{y}", [(.60 * sx, y, .92), (.66 * sx, y, .865), (.78 * sx, y, .860), (.87 * sx, y, .985), (.78 * sx, y, 1.12), (.64 * sx, y, 1.12), (.58 * sx, y, 1.05)], .011, "frame", seg=2)
# Scarico doppio e antenna.
for sx in (-1, 1):
    tube(f"exh{sx}", [(.22 * sx, 1.55, .60), (.30 * sx, 1.84, .60), (.36 * sx, 2.0, .74), (.37 * sx, 2.06, 1.0)], .034, "steel")
tube("antenna", [(-.44, .80, 1.90), (-.46, .86, 2.4), (-.48, 1.02, 2.95)], .006, "frame", seg=2)
# Parafanghi sagomati sopra le ruote.
for yc, nm in ((-WB, "f"), (WB, "r")):
    vs, fs = [], []
    for i in range(17):
        a = math.radians(28 + 122 * i / 16)
        for j in range(6):
            x = TR - .19 + .40 * j / 5
            rr = R + .165 - .055 * (abs(2 * j / 5 - 1)**3) + .012 * math.sin(a * 2)
            vs.append((x, yc - rr * math.cos(a) * 1.02, R + .02 + rr * math.sin(a)))
    for i in range(16):
        for j in range(5):
            fs.append((i * 6 + j, (i + 1) * 6 + j, (i + 1) * 6 + j + 1, i * 6 + j + 1))
    o = mk("fender" + nm, vs, fs, "paint2" if nm == "f" else "paint")
    mods(o, ("SUBSURF", dict(levels=1)), ("SOLIDIFY", dict(thickness=.016)), ("BEVEL", dict(width=.005, segments=2, limit_method="ANGLE")))
    mirror(o)
    for d in (-.22, .22):
        mirror(tube(f"fst{nm}{d}", [(.46, yc + d * .7, .74), (.93, yc + d, R + .672)], .016, smooth_curve=False))
# Bulloni sulla scocca.
bol = []
for y in np.linspace(-1.95, -.95, 6):
    bol.append((.50 + (y + 1.95) * .075, y, .755 + (y + 1.95) * .07))
for y in (.80, 1.05, 1.30):
    bol.append((.63 - (y - .8) * .13, y, .92))
for i, q in enumerate(bol):
    mirror(lathe(f"bolt{i}", [(-.012, .016), (.006, .016), (.012, .011), (.013, 0)], "steel", "body", "X", 8, q))

# --- Ruota: cerchio a razze scolpite, spalla, battistrada direzionale.
prof = [(-.11, .335), (-.135, .36), (-.158, .42), (-.162, .47), (-.150, .515), (-.125, .538), (-.06, .546), (0, .548), (.06, .546), (.125, .538), (.150, .515), (.162, .47), (.158, .42), (.135, .36), (.11, .335), (-.11, .335)]
o = lathe("tyre", prof, "rubber", "wheel", n=72)
mods(o, ("SUBSURF", dict(levels=1)))
for i in range(26):  # tasselli a spina, sfalsati sui due lati
    for s in (-1, 1):
        a = 2 * math.pi * (i + (.5 if s > 0 else 0)) / 26
        q = box(f"tread{i}{s}", (0, 0, 0), (.135, .058, .034), "rubber", "wheel", bev=.006, rot=(0, 0, s * .42), taper=.86)
        q.data.transform(Matrix.Rotation(a, 4, "X") @ Matrix.Translation((.070 * s, 0, .556)))
        q = box(f"shoulder{i}{s}", (0, 0, 0), (.030, .070, .075), "rubber", "wheel", bev=.007, taper=.8)
        q.data.transform(Matrix.Rotation(a + .02, 4, "X") @ Matrix.Translation((.150 * s, 0, .505)) @ Matrix.Rotation(-s * 1.12, 4, "Y") @ Matrix.Rotation(math.radians(90), 4, "Y"))
lathe("rim", [(-.12, .31), (-.13, .345), (-.115, .352), (-.10, .325), (-.03, .285), (.04, .285), (.10, .325), (.115, .352), (.13, .345), (.12, .31), (.09, .300), (.05, .27), (-.05, .27), (-.12, .31)], "steel", "wheel", n=56)
lathe("hubcap", [(-.10, .085), (.02, .10), (.06, .095), (.085, .070), (.10, .045), (.125, .040), (.13, 0)], "frame", "wheel", n=32)
for i in range(6):
    a = 2 * math.pi * i / 6
    vs = []
    for r, w2, x0, x1 in ((.07, .050, .0, .062), (.16, .036, .0, .066), (.24, .042, .0, .056), (.300, .068, -.005, .046)):
        vs += [(x1, -w2, r), (x1 + .010, 0, r), (x1, w2, r), (x0, w2 * .8, r), (x0, -w2 * .8, r)]
    fs = [(q * 5 + j, q * 5 + (j + 1) % 5, (q + 1) * 5 + (j + 1) % 5, (q + 1) * 5 + j) for q in range(3) for j in range(5)]
    q = mk(f"wspoke{i}", vs, fs, "paint2", "wheel")
    mods(q, ("SUBSURF", dict(levels=2)))
    q.data.transform(Matrix.Rotation(a, 4, "X"))
    q = lathe(f"nut{i}", [(0, .013), (.018, .013), (.022, .008), (.022, 0)], "steel", "wheel", n=6, at=(.070, .062 * math.sin(a + .5), .062 * math.cos(a + .5)))

# --- Sospensione: braccio doppio, mozzo, ammortizzatore con molla (origine al mozzo lato telaio).
IN = TR - .42
for nm, zi, zo in (("lo", -.12, -.08), ("up", .10, .10)):
    for d in (-.19, .19):
        tube(f"arm{nm}{d}", [(-.46, d, zi), (-.20, d * .55, (zi + zo) * .5), (-.045, 0, zo)], .023 if nm == "lo" else .018, "frame", "arm", smooth_curve=True)
box("knuckle", (-.045, 0, .01), (.075, .10, .27), "steel", "arm", bev=.02)
tube("axle", [(-.48, 0, 0), (.02, 0, 0)], .024, "steel", "arm", smooth_curve=False)
lathe("disc", [(-.012, .06), (-.012, .20), (.012, .20), (.012, .06)], "steel", "arm", n=40, at=(-.10, 0, 0))
A0, A1 = Vector((-.14, .02, -.06)), Vector((-.40, .06, .50))
d = A1 - A0
QQ = d.to_track_quat("X", "Z").to_matrix().to_4x4()
L = d.length
for nm, pr, mt in (("damper", [(0, .018), (L * .55, .018), (L * .55, .030), (L * .97, .030), (L * .97, .036), (L, .036), (L, 0)], "steel"),):
    q = lathe(nm, pr, mt, "arm", n=20)
    q.data.transform(Matrix.Translation(A0) @ QQ)
q = tube("spring", [(L * (.10 + .84 * i / 96), .052 * math.cos(i * math.pi / 6), .052 * math.sin(i * math.pi / 6)) for i in range(97)], .0085, "paint2", "arm", seg=3, smooth_curve=False)
q.data.transform(Matrix.Translation(A0) @ QQ)

for o in list(S.objects):
    if o.type == "MESH":
        o.data.calc_loop_triangles()
print("HIGH", sum(len(o.data.loop_triangles) for o in S.objects if o.type == "MESH"), len(P), flush=True)
os.makedirs(os.path.join(ROOT, ".tools", "work"), exist_ok=True)

if "bake" not in sys.argv:
    # Anteprima assemblata.
    for o in list(S.objects):
        g = P.get(o.name)
        if g in ("wheel", "arm"):
            for sx in (-1, 1):
                for y in (-WB, WB):
                    q = o.copy()
                    q.matrix_world = Matrix.Translation((TR * sx, y, R)) @ (Matrix.Identity(4) if sx > 0 else Matrix.Rotation(math.pi, 4, "Z"))
                    S.collection.objects.link(q)
            S.collection.objects.unlink(o)
        elif g == "steer":
            o.matrix_world = SW
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, ".tools", "work", "rover_high.blend"))
    sys.exit(0)

# --- Versione da gioco: gruppi uniti, riduzione, mappe.
groups = {}
for g in ("body", "wheel", "arm", "steer"):
    os_ = [o for o in S.objects if P.get(o.name) == g]
    groups[g] = os_
BUD = {"body": 24000, "wheel": 4200, "arm": 1900, "steer": 700}
pairs = []
finals = {}
for g, os_ in groups.items():
    tot = 0
    for o in os_:
        o.data.calc_loop_triangles()
        tot += len(o.data.loop_triangles)
    ls = []
    for o in os_:
        t = len(o.data.loop_triangles)
        ls.append(B.low_from(o, max(24 if t < 600 else 60, int(t**.82 * BUD[g] / sum(len(x.data.loop_triangles)**.82 for x in os_)))))
    B.act(*os_)
    bpy.ops.object.join()
    h = bpy.context.view_layer.objects.active
    B.act(*ls)
    bpy.ops.object.join()
    l = bpy.context.view_layer.objects.active
    l.name = l.data.name = g
    l["ext"] = .010
    pairs.append((h, l))
    finals[g] = l
    print("LOW", g, len(l.data.polygons), flush=True)
B.unwrap([l for _, l in pairs], margin=.0018)
# I gruppi si separano nello spazio perche' l'occlusione di uno non sporchi l'altro.
for i, (h, l) in enumerate(pairs):
    h.location.x = l.location.x = i * 12
B.bake(pairs, 2048, OUT, "rover", ao=16, ao_dist=.6)
for h, l in pairs:
    l.location.x = 0
    l.data.materials.clear()
    bpy.data.objects.remove(h)
finals["steer"].matrix_world = Matrix.Identity(4)
bpy.ops.object.select_all(action="DESELECT")
for l in finals.values():
    l.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "rover.glb"), export_format="GLB", use_selection=True, export_materials="NONE", export_yup=True, export_animations=False)
print("DONE")
