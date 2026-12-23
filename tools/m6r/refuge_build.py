"""Blender: rifugio M6R in terra cruda, tenda e stuoie simulate, anfore e taniche CC0.
Uso: blender -b --factory-startup -P tools/m6r/refuge_build.py [-- preview]
Coordinate Blender locali: fronte verso -Y. Un oggetto per materiale: adobe, cloth, wood, jars, can."""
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
OUT = os.path.join(ROOT, "assets", "m6r", "refuge")
PH = os.path.join(ROOT, ".tools", "src", "ph")
os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
S = bpy.context.scene
G = {k: [] for k in ("adobe", "cloth", "cloth2", "wood", "jars", "can")}


def obj(name, vs, fs, g=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata(vs, [], fs)
    o = bpy.data.objects.new(name, me)
    S.collection.objects.link(o)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    if g:
        G[g].append(o)
    return o


def lathe(name, prof, at, g=None, n=48, sx=1, sy=1, rz=0.0, wob=0.0):
    vs = []
    for r, z in prof:
        for a in range(n):
            t = 2 * math.pi * a / n
            q = r * (1 + wob * noise.noise(Vector((math.cos(t) * 1.4 + at[0], math.sin(t) * 1.4, z * .6))))
            x, y = q * math.cos(t) * sx, q * math.sin(t) * sy
            vs.append((at[0] + x * math.cos(rz) - y * math.sin(rz), at[1] + x * math.sin(rz) + y * math.cos(rz), at[2] + z))
    k = len(prof)
    fs = [(i * n + a, i * n + (a + 1) % n, (i + 1) * n + (a + 1) % n, (i + 1) * n + a) for i in range(k - 1) for a in range(n)]
    fs += [tuple(range(n - 1, -1, -1)), tuple(range((k - 1) * n, k * n))]
    return obj(name, vs, fs, g)


def apply(o):
    B.act(o)
    for m in list(o.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)


# --- Massa muraria: volumi rastremati fusi in un solo corpo.
solid = []
solid.append(lathe("main", [(3.7, -1.2), (3.55, .3), (3.35, 1.4), (3.0, 2.3), (2.35, 3.0), (1.4, 3.42), (.4, 3.55)], (0, 0, 0), sx=1.16, sy=.94, wob=.05))
solid.append(lathe("side", [(2.5, -1.2), (2.4, .3), (2.2, 1.3), (1.8, 2.0), (1.1, 2.45), (.3, 2.6)], (4.4, .5, 0), sx=1.1, wob=.06))
solid.append(lathe("tower", [(1.45, -1.2), (1.32, 1.0), (1.14, 3.0), (1.02, 4.9), (1.06, 5.2), (1.10, 5.75), (.98, 5.95), (.5, 6.05)], (-2.9, 1.2, 0), wob=.04))
solid.append(lathe("porch", [(1.75, -1.2), (1.68, .4), (1.55, 1.6), (1.28, 2.15), (.85, 2.45), (.25, 2.58)], (.35, -2.75, 0), sx=.98, sy=1.0, wob=.04))
for i, a in enumerate((-155, -118, -60, -22, 25)):  # contrafforti
    t = math.radians(a)
    x, y = 3.95 * math.cos(t), 3.25 * math.sin(t)
    solid.append(lathe(f"but{i}", [(.72, -1.2), (.62, .5), (.42, 1.6), (.24, 2.35), (.08, 2.6)], (x, y, 0), sx=1.3, sy=.8, rz=t, wob=.05))
# Muro frangivento curvo, crestato e consumato.
R1 = 8.2
for s0, s1, h0 in ((168, 246, 1.75), (296, 350, 1.45)):
    for a in np.arange(s0, s1, 4.0):
        t = math.radians(a)
        f = (a - s0) / (s1 - s0)
        h = h0 * (.55 + .45 * math.sin(math.pi * min(1, f * 1.4 + .12))) + .16 * noise.noise(Vector((a * .11, 0, 0)))
        solid.append(lathe(f"w{a}", [(.46, -1.2), (.40, .2), (.31, h * .7), (.24, h), (.10, h + .10)], (1.2 + R1 * math.cos(t), .6 + R1 * .88 * math.sin(t), 0), n=20, sx=.85, sy=1.35, rz=t, wob=.10))
B.act(*solid)
bpy.ops.object.join()
ad = bpy.context.view_layer.objects.active
ad.name = "adobe"
m = ad.modifiers.new("r", "REMESH")
m.mode, m.voxel_size = "VOXEL", .075
apply(ad)


def cut(o):
    m = ad.modifiers.new("b", "BOOLEAN")
    m.operation, m.object, m.solver = "DIFFERENCE", o, "EXACT"
    apply(ad)
    bpy.data.objects.remove(o)


def arch(name, w, h, d, at, rz):
    """Volume ad arco per aperture strombate."""
    pr = [(-w / 2, -.6)] + [(-w / 2 * math.cos(q), h - w / 2 + w / 2 * math.sin(q) * 1.15) for q in np.linspace(0, math.pi, 15)] + [(w / 2, -.6)]
    n = len(pr)
    vs = [(x * .86, d, z) for x, z in pr] + [(x * 1.10, -d, z) for x, z in pr]
    fs = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))] + [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)]
    o = obj(name, vs, fs)
    o.data.transform(Matrix.Translation(at) @ Matrix.Rotation(rz, 4, "Z"))
    return o


cut(arch("door", 1.30, 2.05, 1.5, (.35, -4.1, 0), 0))
for i, (x, y, z, r) in enumerate(((-2.05, -3.05, 1.45, -.55), (3.05, -1.9, 1.35, .6), (4.9, -1.75, 1.05, .25), (5.9, -1.2, 1.05, .7))):
    q = arch(f"win{i}", .42, .72, .75, (x, y, z), r)
    q.data.transform(Matrix.Translation((0, 0, .0)))
    # Le finestre non scendono al suolo.
    for v in q.data.vertices:
        if v.co.z < z - .3:
            v.co.z = z - .12
    cut(q)
for a in range(6):  # feritoie della torre del vento
    t = math.radians(a * 60 + 10)
    q = arch(f"slot{a}", .26, .62, .5, (-2.9 + 1.05 * math.cos(t), 1.2 + 1.05 * math.sin(t), 5.0), t + math.pi / 2)
    for v in q.data.vertices:
        if v.co.z < 4.8:
            v.co.z = 4.93
    cut(q)
m = ad.modifiers.new("r", "REMESH")
m.mode, m.voxel_size = "VOXEL", .065
m = ad.modifiers.new("s", "SMOOTH")
m.iterations, m.factor = 5, .5
apply(ad)
ad.data.update()
for v in ad.data.vertices:  # mano, erosione, colature, intonaco staccato
    c = v.co
    n1 = noise.fractal(c * .9, .9, 2.1, 4)
    dr = noise.noise(Vector((math.atan2(c.y, c.x) * 9, c.z * .35, 3)))
    pat = noise.noise(c * .75 + Vector((9, 4, 2)))
    k = -.045 * max(0, dr) * min(1, max(0, c.z) / 1.5) - (.035 if pat > .30 and c.z > .2 else 0) + .035 * n1 + .012 * noise.noise(c * 7)
    v.co = c + v.normal * k
m = ad.modifiers.new("d", "DECIMATE")
m.ratio = min(1, 52000 / (len(ad.data.polygons) * 2))
apply(ad)
G["adobe"].append(ad)
print("ADOBE", len(ad.data.polygons), flush=True)


def tube(name, pts, r, g):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions, cu.bevel_depth, cu.bevel_resolution, cu.resolution_u = "3D", r, 3, 8
    cu.use_fill_caps = True
    sp = cu.splines.new("BEZIER")
    sp.bezier_points.add(len(pts) - 1)
    for q, p in zip(sp.bezier_points, pts):
        q.co = p
        q.handle_left_type = q.handle_right_type = "AUTO"
    o = bpy.data.objects.new(name, cu)
    S.collection.objects.link(o)
    B.act(o)
    bpy.ops.object.convert(target="MESH")
    o = bpy.context.view_layer.objects.active
    for v in o.data.vertices:
        v.co += Vector((noise.noise(v.co * 3), noise.noise(v.co * 3 + Vector((5, 0, 0))), 0)) * r * .45
    G[g].append(o)
    return o


# --- Tenda: quadrilatero teso fra muro e pali, con frange di sostegno.
def drape(name, corners, nu, nv, pins, frames, g, slack=.06, bend=2.0, thick=.012, objs=()):
    a, b, c, d = (Vector(q) for q in corners)
    vs = [((a.lerp(b, u)).lerp(d.lerp(c, u), v)) + Vector((0, 0, .02 * noise.noise(Vector((u * 5, v * 5, 1))))) for v in np.linspace(0, 1, nv) for u in np.linspace(0, 1, nu)]
    fs = [(j * nu + i, j * nu + i + 1, (j + 1) * nu + i + 1, (j + 1) * nu + i) for j in range(nv - 1) for i in range(nu - 1)]
    o = obj(name, vs, fs)
    vg = o.vertex_groups.new(name="pin")
    vg.add([int(round(v * (nv - 1))) * nu + int(round(u * (nu - 1))) for u, v in pins], 1.0, "REPLACE")
    m = o.modifiers.new("c", "CLOTH")
    s = m.settings
    s.quality, s.mass, s.bending_stiffness, s.shrink_min = 6, .35, bend, -slack
    s.tension_stiffness = s.compression_stiffness = 25
    s.vertex_group_mass = "pin"
    m.collision_settings.use_self_collision = False
    m.collision_settings.distance_min = .015
    S.frame_start, S.frame_end = 1, frames
    m.point_cache.frame_end = frames
    for f in range(1, frames + 1):
        S.frame_set(f)
    me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    o.modifiers.clear()
    o.data = me
    S.frame_set(1)
    m = o.modifiers.new("s", "SUBSURF")
    m.levels = 1
    m = o.modifiers.new("t", "SOLIDIFY")
    m.thickness = thick
    apply(o)
    uv = o.data.uv_layers.active
    G[g].append(o)
    print("CLOTH", name, len(o.data.polygons), flush=True)
    return o


P1, P2, P3 = (-3.1, -7.3, 2.75), (3.6, -7.6, 2.55), (.2, -8.1, 2.75)
A0, A1 = (-2.8, -1.9, 3.35), (3.1, -1.8, 3.25)
drape("awning", (A0, A1, P2, P1), 56, 52, [(0, 0), (.17, 0), (.33, 0), (.5, 0), (.67, 0), (.83, 0), (1, 0), (1, 1), (0, 1), (.5, 1), (0, .5), (1, .5)], 40, "cloth", .035)
for i, p in enumerate((P1, P2, tuple(G["cloth"][0].data.vertices[0].co) if False else (.25, -7.45, 2.60))):
    tube(f"pole{i}", [(p[0] + .22 * (i - .5), p[1] - .25, -1.0), (p[0] + .05, p[1] - .06, 1.0), (p[0], p[1], p[2] + .22)], .052, "wood")
    if i < 2:
        s = -1 if i == 0 else 1
        tube(f"rope{i}", [(p[0], p[1], p[2] + .05), (p[0] + s * 1.0, p[1] - 1.0, 1.0), (p[0] + s * 1.9, p[1] - 1.9, -.1)], .013, "wood")
for x in (-3.45, 4.15):
    tube(f"mid{x}", [(x, -5.05, -1.0), (x * .97, -5.0, 1.0), (x * .86, -4.7, 3.0)], .045, "wood")
drape("curtain", ((-.32, -3.62, 2.02), (.86, -3.62, 2.02), (.80, -3.70, .02), (-.02, -3.70, .02)), 34, 46, [(q, 0) for q in np.linspace(0, 1, 9)], 30, "cloth2", .10, .8, .010)
tube("rod", [(-.45, -3.62, 2.04), (.35, -3.62, 2.05), (1.0, -3.62, 2.04)], .025, "wood")
# Travi che sporgono dalla cupola.
for i, a in enumerate(range(-150, -20, 22)):
    t = math.radians(a)
    x, y = 3.42 * math.cos(t), 2.8 * math.sin(t)
    tube(f"beam{i}", [(x * .8, y * .8, 2.25), (x * 1.16, y * 1.18, 2.20)], .060, "wood")


# --- Stuoie posate sul terreno (il motore le appoggia: base a z=0.03).
def rug(name, c, w, l, rz, g):
    nu, nv = 26, 40
    vs = []
    for j in range(nv):
        for i in range(nu):
            u, v = i / (nu - 1) - .5, j / (nv - 1) - .5
            p = Vector((u * w * (1 + .03 * noise.noise(Vector((v * 4, 1, 0)))), v * l, .035 + .022 * noise.noise(Vector((u * 5 + c[0], v * 7, 0)))))
            p.z += .05 * max(0, abs(v) - .46) / .04 * (.5 + .5 * noise.noise(Vector((u * 6, v, 2))))
            vs.append(Matrix.Translation(c) @ Matrix.Rotation(rz, 4, "Z") @ p)
    fs = [(j * nu + i, j * nu + i + 1, (j + 1) * nu + i + 1, (j + 1) * nu + i) for j in range(nv - 1) for i in range(nu - 1)]
    o = obj(name, vs, fs, g)
    m = o.modifiers.new("t", "SOLIDIFY")
    m.thickness = .02
    apply(o)


rug("rug1", (-1.0, -5.6, 0), 1.5, 2.4, .25, "cloth2")
rug("rug2", (1.6, -5.9, 0), 1.3, 2.0, -.35, "cloth")
# Panca di terra e cuscini: la panca e' parte della muratura percepita, i cuscini sono stoffa.


def cushion(c, s, rz, g):
    bpy.ops.mesh.primitive_cube_add(size=1)
    o = bpy.context.view_layer.objects.active
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges, cuts=9, use_grid_fill=True)
    for v in bm.verts:
        u = v.co * 2
        k = (1 - abs(u.x)**3) * (1 - abs(u.y)**3)
        h = .22 + .78 * k**.45
        v.co = Vector((v.co.x * s[0] * (1 - .08 * abs(u.y)**2), v.co.y * s[1] * (1 - .08 * abs(u.x)**2), v.co.z * s[2] * h + .02 * noise.noise(v.co * 6)))
    bm.to_mesh(o.data)
    bm.free()
    o.data.transform(Matrix.Translation(c) @ Matrix.Rotation(rz, 4, "Z"))
    G[g].append(o)


for c, s, r, g in (((-1.55, -4.85, .14), (.60, .60, .24), .3, "cloth"), ((-.75, -6.4, .14), (.55, .62, .22), 1.0, "cloth2"), ((1.9, -5.2, .14), (.62, .55, .24), -.4, "cloth2")):
    cushion(c, s, r, g)


def imported(name, g, places):
    bpy.ops.import_scene.gltf(filepath=os.path.join(PH, name, name + ".gltf"))
    ms = [o for o in bpy.context.selected_objects if o.type == "MESH"]
    B.act(*ms)
    if len(ms) > 1:
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.data.transform(o.matrix_world)
    o.parent = None
    o.matrix_world = Matrix.Identity(4)
    m = o.modifiers.new("d", "DECIMATE")
    o.data.calc_loop_triangles()
    m.ratio = min(1, 2600 / len(o.data.loop_triangles))
    apply(o)
    for x, y, z, rz, sc, tilt in places:
        q = o.copy()
        q.data = o.data.copy()
        q.data.transform(Matrix.Translation((x, y, z)) @ Matrix.Rotation(rz, 4, "Z") @ Matrix.Rotation(tilt, 4, "X") @ Matrix.Scale(sc, 4))
        S.collection.objects.link(q)
        G[g].append(q)
    bpy.data.objects.remove(o)


imported("ceramic_vase_02", "jars", [(-2.6, -3.75, -.03, 0, 2.7, 0), (-3.1, -4.15, -.03, 1, 2.2, 0), (-2.35, -4.4, -.02, 2, 1.7, 0), (2.75, -4.0, -.03, 3, 2.9, 0), (3.25, -4.45, -.02, .4, 1.9, 0), (2.3, -4.35, .13, 1.2, 1.5, 1.45)])
imported("metal_jerrycan", "can", [(4.0, -3.35, -.02, .4, 1.15, 0), (4.4, -3.6, -.02, 1.2, 1.15, 0), (4.05, -3.95, -.02, 2.2, 1.15, 0)])
for k, src in (("jars", "ceramic_vase_02"), ("can", "metal_jerrycan")):
    for im in bpy.data.images:
        for s in ("diff", "nor_gl", "arm"):
            if src in im.filepath and "_" + s in im.filepath:
                im.filepath_raw = os.path.join(OUT, f"{k}_{s}.jpg")
                im.file_format = "JPEG"
                im.save(quality=90)

final = []
for g, os_ in G.items():
    for o in os_:
        o.data.materials.clear()
        for p in o.data.polygons:
            p.use_smooth = True
    B.act(*os_)
    if len(os_) > 1:
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = o.data.name = g
    if g not in ("jars", "can"):
        while o.data.uv_layers:
            o.data.uv_layers.remove(o.data.uv_layers[0])
        o.data.uv_layers.new(name="UVMap")
        B.act(o)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.cube_project(cube_size=1.0, scale_to_bounds=False)
        bpy.ops.object.mode_set(mode="OBJECT")
    final.append(o)

# Occlusione per vertice, con un piano a terra.
bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, -.02))
ground = bpy.context.view_layer.objects.active
S.render.engine = "CYCLES"
S.cycles.device, S.cycles.samples = "CPU", 48
W = bpy.data.worlds.new("w")
S.world = W
W.light_settings.distance = 3.0
S.render.bake.target = "VERTEX_COLORS"
mt = bpy.data.materials.new("m")
mt.use_nodes = True
for o in final:
    o.data.materials.append(mt)
for o in final:
    c = o.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    o.data.color_attributes.active_color = c
    B.act(o)
    bpy.ops.object.bake(type="AO")
    print("AO", o.name, flush=True)
bpy.data.objects.remove(ground)
if "preview" in sys.argv:
    for g, c in (("adobe", (.50, .36, .24)), ("cloth", (.36, .28, .19)), ("cloth2", (.30, .10, .05)), ("wood", (.13, .085, .055)), ("jars", (.36, .20, .12)), ("can", (.16, .15, .11))):
        o = bpy.data.objects[g]
        q = B.material("pv_" + g, c, {"adobe": "clay_plaster", "cloth": "hessian_380", "cloth2": "hessian_380"}.get(g), .5, dust=.2)
        o.data.materials.clear()
        o.data.materials.append(q)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, ".tools", "work", "refuge.blend"))
else:
    B.act(*final)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "refuge.glb"), export_format="GLB", use_selection=True, export_materials="NONE", export_yup=True, export_animations=False, export_vertex_color="ACTIVE", export_all_vertex_colors=True)
print("DONE", [(o.name, len(o.data.polygons)) for o in final])
