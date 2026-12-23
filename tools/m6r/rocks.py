"""Blender: riduce le scansioni CC0 e costruisce le pareti del canyon.
Uso: .tools/blender/blender.exe -b --factory-startup -P tools/m6r/rocks.py"""
import os
import sys
import bpy
import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
PH = os.path.join(ROOT, ".tools", "src", "ph")
OUT = os.path.join(ROOT, "assets", "m6r", "rocks")
os.makedirs(OUT, exist_ok=True)
SET = {"namaqualand_cliff_01": (14000, 2048), "namaqualand_cliff_02": (18000, 2048), "mountainside": (16000, 2048),
       "namaqualand_boulder_02": (7000, 1024), "namaqualand_boulder_03": (5000, 1024), "namaqualand_boulder_04": (5000, 1024),
       "namaqualand_boulder_05": (2600, 1024), "namaqualand_boulder_06": (2600, 1024)}


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def export(path):
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_materials="NONE", export_yup=True, export_tangents=False,
                              export_animations=False, export_vertex_color="ACTIVE", export_all_vertex_colors=True)


for name, (tris, tex) in ({} if "walls" in sys.argv else SET).items():
    clear()
    bpy.ops.import_scene.gltf(filepath=os.path.join(PH, name, name + ".gltf"))
    ms = [o for o in bpy.data.objects if o.type == "MESH"]
    imgs = {}
    for im in bpy.data.images:
        for k in ("diff", "nor_gl", "arm"):
            if "_" + k in im.name or "_" + k in im.filepath:
                imgs[k] = im
    bpy.ops.object.select_all(action="DESELECT")
    for o in ms:
        o.select_set(True)
    bpy.context.view_layer.objects.active = ms[0]
    if len(ms) > 1:
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    # Salda i vertici duplicati lungo le cuciture UV (altrimenti la riduzione apre fessure) e scarta i frammenti staccati.
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=max(o.dimensions) * 1e-5)
    seen, parts = set(), []
    for f0 in bm.faces:
        if f0 in seen:
            continue
        seen.add(f0)
        st, isl = [f0], []
        while st:
            f = st.pop()
            isl.append(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g not in seen:
                        seen.add(g)
                        st.append(g)
        parts.append(isl)
    big = max(len(q) for q in parts)
    bad = [f for q in parts if len(q) < big * .08 for f in q]
    print("ISOLE", len(parts), "scartate", sum(len(q) < big * .08 for q in parts), "facce", len(bad), "di", len(bm.faces))
    bmesh.ops.delete(bm, geom=bad, context="FACES")
    bm.to_mesh(o.data)
    bm.free()
    n = sum(len(p.vertices) - 2 for p in o.data.polygons)
    m = o.modifiers.new("d", "DECIMATE")
    m.ratio = min(1.0, tris / n)
    bpy.ops.object.modifier_apply(modifier="d")
    o.name = o.data.name = name
    o.data.materials.clear()
    for p in o.data.polygons:
        p.use_smooth = True
    print("ROCK", name, n, "->", sum(len(p.vertices) - 2 for p in o.data.polygons), [round(x, 1) for x in o.dimensions], sorted(imgs))
    export(os.path.join(OUT, name + ".glb"))
    s = bpy.context.scene
    s.render.image_settings.file_format = "JPEG"
    s.render.image_settings.quality = 88
    s.view_settings.view_transform = "Raw" if "Raw" in [i.name for i in s.view_settings.bl_rna.properties["view_transform"].enum_items] else "Standard"
    for k, im in imgs.items():
        if im.size[0] > tex:
            im.scale(tex, tex)
        im.filepath_raw = os.path.join(OUT, f"{name}_{k}.jpg")
        im.file_format = "JPEG"
        im.save(quality=88)

clear()
d = np.load(os.path.join(ROOT, ".tools", "work", "walls.npz"))
P, U, C, B = d["P"], d["U"], d["C"], d["B"]
cols, rows = P.shape[:2]
W = 48
for c0 in range(0, cols - 1, W):
    c1 = min(cols - 1, c0 + W)
    p, u, cv, b = (a[c0:c1 + 1].reshape((-1,) + a.shape[2:]) for a in (P, U, C, B))
    nc = c1 - c0 + 1
    i, j = np.meshgrid(np.arange(nc - 1), np.arange(rows - 1), indexing="ij")
    a = (i * rows + j).ravel()
    f = np.c_[a, a + rows, a + rows + 1, a + 1]
    v = np.c_[p[:, 0], -p[:, 2], p[:, 1]]
    me = bpy.data.meshes.new(f"wall_{c0 // W:02d}")
    me.from_pydata(v.tolist(), [], f.tolist())
    # Facce rivolte verso il deserto: normale media contro l'interno.
    uvl = me.uv_layers.new(name="UVMap")
    li = np.empty(len(me.loops), np.int32)
    me.loops.foreach_get("vertex_index", li)
    uvl.data.foreach_set("uv", u[li].astype(np.float32).ravel())
    col = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    col.data.foreach_set("color", np.c_[cv, b, np.zeros_like(cv), np.ones_like(cv)].astype(np.float32).ravel())
    me.polygons.foreach_set("use_smooth", np.ones(len(me.polygons), bool))
    # Normali calcolate sulla griglia intera: nessuna cucitura fra blocchi.
    o = bpy.data.objects.new(me.name, me)
    bpy.context.collection.objects.link(o)
gu, gv = np.gradient(P, axis=0), np.gradient(P, axis=1)
N = np.cross(gu, gv)
N /= np.linalg.norm(N, axis=2, keepdims=True) + 1e-9
for o in bpy.data.objects:
    k = int(o.name[5:7]) * W
    me = o.data
    n = N[k:min(cols - 1, k + W) + 1].reshape(-1, 3)
    n = np.c_[n[:, 0], -n[:, 2], n[:, 1]]
    me.update()
    fn = np.array([q.normal[:] for q in me.polygons[:200]])
    vi = np.array([q.vertices[0] for q in me.polygons[:200]])
    if np.mean((fn * n[vi]).sum(1)) < 0:
        n = -n
    me.normals_split_custom_set_from_vertices(n.tolist())
export(os.path.join(OUT, "walls.glb"))
print("WALL", cols, rows, "tri", (cols - 1) * (rows - 1) * 2)
