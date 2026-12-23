"""Funzioni Blender condivise: materiali da scansioni CC0, mesh da gioco e cottura delle mappe."""
import os
import bpy
import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
TEX = os.path.join(ROOT, ".tools", "src", "ph", "tex")


def act(*os_):
    bpy.ops.object.select_all(action="DESELECT")
    for o in os_:
        o.select_set(True)
    bpy.context.view_layer.objects.active = os_[-1]


def material(name, tint, tex=None, scale=2.0, tex_k=.8, avg=.2, rough=(.75, .95), metal=0.0, bump=.4, dust=.35, dust_z=None, wear=0.0, wear_col=(.5, .46, .4),
             grime=.5, dust_col=(.44, .335, .23), noise_k=.25, noise_s=6.0):
    """Materiale ad alta risoluzione: tinta + trama reale, polvere dal basso, usura sugli spigoli, sporco nelle pieghe.
    L'emissione porta (0, rugosita', metallo) per la cottura della mappa ORM."""
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    t = m.node_tree
    t.nodes.clear()
    N, L = t.nodes.new, t.links.new

    def math(op, a, b=0.0, c=None, clamp=False):
        n = N("ShaderNodeMath")
        n.operation, n.use_clamp = op, clamp
        for s, v in zip(n.inputs, (a, b, c)):
            if v is None:
                continue
            if isinstance(v, (int, float)):
                s.default_value = v
            else:
                L(v, s)
        return n.outputs[0]

    def mixc(f, a, b, mode="MIX"):
        n = N("ShaderNodeMix")
        n.data_type, n.blend_type = "RGBA", mode
        for s, v in ((n.inputs[0], f), (n.inputs[6], a), (n.inputs[7], b)):
            if isinstance(v, (int, float)):
                s.default_value = v
            elif isinstance(v, tuple):
                s.default_value = (*v, 1)
            else:
                L(v, s)
        return n.outputs[2]

    def rng(v, a, b, c=0.0, d=1.0):
        n = N("ShaderNodeMapRange")
        n.interpolation_type = "SMOOTHSTEP"
        L(v, n.inputs[0])
        for i, q in enumerate((a, b, c, d)):
            n.inputs[i + 1].default_value = q
        return n.outputs[0]

    geo, tc = N("ShaderNodeNewGeometry"), N("ShaderNodeTexCoord")
    ns = N("ShaderNodeTexNoise")
    ns.inputs["Scale"].default_value, ns.inputs["Detail"].default_value = noise_s, 6
    L(tc.outputs["Object"], ns.inputs["Vector"])
    nf = ns.outputs[0]
    col = tint
    height = None
    if tex:
        mp = N("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = (scale,) * 3
        L(tc.outputs["Object"], mp.inputs[0])

        def img(s, cs):
            i = N("ShaderNodeTexImage")
            i.image = bpy.data.images.load(os.path.join(TEX, f"{tex}_{s}.jpg"), check_existing=True)
            i.image.colorspace_settings.name = cs
            i.projection, i.projection_blend = "BOX", .3
            L(mp.outputs[0], i.inputs[0])
            return i.outputs[0]
        d = img("diff", "sRGB")
        bw = N("ShaderNodeRGBToBW")
        L(d, bw.inputs[0])
        lum = math("DIVIDE", bw.outputs[0], avg)
        g = N("ShaderNodeCombineColor")
        for s in g.inputs:
            L(lum, s)
        col = mixc(tex_k, tint, mixc(1.0, tint, g.outputs[0], "MULTIPLY"))
        height = img("disp", "Non-Color")
    v = math("ADD", 1 - noise_k * .5, math("MULTIPLY", nf, noise_k * 1.0))
    g = N("ShaderNodeCombineColor")
    for s in g.inputs:
        L(v, s)
    col = mixc(1.0, col, g.outputs[0], "MULTIPLY")
    pt = geo.outputs["Pointiness"]
    if grime:
        col = mixc(math("MULTIPLY", rng(pt, .49, .43), grime), col, (.05, .035, .025))
    r = math("ADD", rough[0], math("MULTIPLY", nf, rough[1] - rough[0]))
    mt = metal
    if wear:
        w = math("MULTIPLY", rng(math("ADD", pt, math("MULTIPLY", math("SUBTRACT", nf, .5), .10)), .515, .56), wear)
        col = mixc(w, col, wear_col)
        r = math("SUBTRACT", r, math("MULTIPLY", w, .22))
        mt = math("MAXIMUM", metal, math("MULTIPLY", w, .75))
    if dust:
        sx = N("ShaderNodeSeparateXYZ")
        L(geo.outputs["Normal"], sx.inputs[0])
        up = math("MULTIPLY", rng(math("ADD", sx.outputs[2], math("MULTIPLY", math("SUBTRACT", nf, .5), .9)), .35, 1.0), dust)
        if dust_z:
            sp = N("ShaderNodeSeparateXYZ")
            L(tc.outputs["Object"], sp.inputs[0])
            lo = math("MULTIPLY", rng(math("ADD", sp.outputs[2], math("MULTIPLY", nf, (dust_z[0] - dust_z[1]) * .5)), dust_z[0], dust_z[1], 1.0, 0.0), dust_z[2])
            up = math("MAXIMUM", up, lo)
        col = mixc(up, col, dust_col)
        r = math("ADD", r, math("MULTIPLY", up, .25), clamp=True)
        mt = math("MULTIPLY", mt, math("SUBTRACT", 1.0, up)) if not isinstance(mt, (int, float)) or mt > 0 else mt
    b = N("ShaderNodeBsdfPrincipled")
    if isinstance(col, tuple):
        b.inputs["Base Color"].default_value = (*col, 1)
    else:
        L(col, b.inputs["Base Color"])
    b.inputs["Specular IOR Level"].default_value = .4
    if height is not None and bump:
        bp = N("ShaderNodeBump")
        bp.inputs["Strength"].default_value = bump
        bp.inputs["Distance"].default_value = .004
        L(height, bp.inputs["Height"])
        L(bp.outputs[0], b.inputs["Normal"])
    orm = N("ShaderNodeCombineColor")
    for s, v in ((orm.inputs[1], r), (orm.inputs[2], mt)):
        if isinstance(v, (int, float)):
            s.default_value = v
        else:
            L(v, s)
    em = N("ShaderNodeEmission")
    L(orm.outputs[0], em.inputs[0])
    o = N("ShaderNodeOutputMaterial")
    m["bsdf"], m["emit"], m["col"] = b.name, em.name, ""
    ec = N("ShaderNodeEmission")
    ec.name = "ecol"
    if isinstance(col, tuple):
        ec.inputs[0].default_value = (*col, 1)
    else:
        L(col, ec.inputs[0])
    L(b.outputs[0], o.inputs[0])
    o.name = "out"
    return m


def route(m, what):
    t = m.node_tree
    n = t.nodes[{"bsdf": m["bsdf"], "orm": m["emit"], "col": "ecol"}[what]]
    t.links.new(n.outputs[0], t.nodes["out"].inputs[0])


def low_from(o, tris, name=None):
    q = o.copy()
    q.data = o.data.copy()
    q.name = (name or o.name) + "_low"
    bpy.context.scene.collection.objects.link(q)
    q.data.calc_loop_triangles()
    n = len(q.data.loop_triangles)
    if n > tris:
        m = q.modifiers.new("d", "DECIMATE")
        m.ratio = tris / n
        act(q)
        bpy.ops.object.modifier_apply(modifier="d")
    for p in q.data.polygons:
        p.use_smooth = True
    return q


def unwrap(lows, angle=80, margin=.0025):
    # Chi ha gia' UV pulite (corpo, tessuti parametrici) le conserva; gli altri si proiettano.
    keep = [o for o in lows if o.data.uv_layers and o.get("keep_uv")]
    for o in lows:
        if o in keep:
            while len(o.data.uv_layers) > 1:
                o.data.uv_layers.remove(o.data.uv_layers[-1])
            o.data.uv_layers[0].name = "UVMap"
            continue
        while o.data.uv_layers:
            o.data.uv_layers.remove(o.data.uv_layers[0])
        o.data.uv_layers.new(name="UVMap")
    rest = [o for o in lows if o not in keep]
    if rest:
        act(*rest)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=np.radians(angle), island_margin=margin, area_weight=.3)
        bpy.ops.object.mode_set(mode="OBJECT")
    act(*lows)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(margin=margin, rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")


def bake(pairs, size, out, name, ext=.012, ao=12, ao_dist=.35, ao_all=True):
    """pairs: [(alta, bassa)]. Scrive name_alb.jpg, name_nor.png, name_orm.jpg."""
    S = bpy.context.scene
    S.render.engine = "CYCLES"
    S.cycles.device = "CPU"
    S.cycles.use_denoising = False
    S.view_settings.view_transform = "Standard"
    S.render.bake.use_selected_to_active = True
    S.render.bake.margin = 10
    S.render.bake.use_clear = False
    W = S.world or bpy.data.worlds.new("w")
    S.world = W
    W.light_settings.distance = ao_dist
    imgs = {}
    for k, c in (("alb", (.3, .25, .2, 1)), ("nor", (.5, .5, 1, 1)), ("orm", (1, .9, 0, 1)), ("ao", (1, 1, 1, 1))):
        i = bpy.data.images.new(k, size, size, float_buffer=False)
        i.colorspace_settings.name = "sRGB" if k == "alb" else "Non-Color"
        i.generated_color = c
        i.pixels.foreach_set(np.tile(np.array(c, np.float32), size * size))
        imgs[k] = i
    tm = bpy.data.materials.new("target")
    tm.use_nodes = True
    node = tm.node_tree.nodes.new("ShaderNodeTexImage")
    tm.node_tree.nodes.active = node
    mats = {s.material for h, _ in pairs for s in h.material_slots}
    for h, l in pairs:
        l.data.materials.clear()
        l.data.materials.append(tm)
        l.hide_render = True
    for k, kind, route_to, spp in (("nor", "NORMAL", "bsdf", 3), ("alb", "EMIT", "col", 3), ("orm", "EMIT", "orm", 2), ("ao", "AO", "bsdf", ao)):
        for m in mats:
            route(m, route_to)
        node.image = imgs[k]
        S.cycles.samples = spp
        # Solo l'occlusione ha bisogno di vedere le parti vicine: altrove la scena resta minima.
        for h, _ in pairs:
            h.hide_render = k != "ao"
        for h, l in pairs:
            h.hide_render = l.hide_render = False
            act(h, l)
            e = l.get("ext", ext)
            bpy.ops.object.bake(type=kind, cage_extrusion=e, max_ray_distance=e * 2.4, use_selected_to_active=True, use_clear=False, margin=10)
            l.hide_render = True
            h.hide_render = k != "ao"
        print("BAKE", k, flush=True)
    for m in mats:
        route(m, "bsdf")
    a = {k: np.empty(size * size * 4, np.float32) for k in imgs}
    for k, i in imgs.items():
        i.pixels.foreach_get(a[k])
    q = a["orm"].reshape(-1, 4)
    q[:, 0] = a["ao"].reshape(-1, 4)[:, 0]
    q[:, 3] = 1
    imgs["orm"].pixels.foreach_set(q.ravel())
    os.makedirs(out, exist_ok=True)
    for k, e, f in (("alb", "jpg", "JPEG"), ("nor", "png", "PNG"), ("orm", "jpg", "JPEG")):
        i = imgs[k]
        i.filepath_raw = os.path.join(out, f"{name}_{k}.{e}")
        i.file_format = f
        i.save(quality=92) if f == "JPEG" else i.save()
    for _, l in pairs:
        l.hide_render = False
    return tm
