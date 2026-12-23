"""Anteprima Cycles di un .blend: blender -b file.blend -P tools/m6r/preview.py -- uscita.png dist altezza angolo1,angolo2 [larg alt]"""
import math
import sys
import bpy
from mathutils import Vector

a = sys.argv[sys.argv.index("--") + 1:]
out, dist, h, angs = a[0], float(a[1]), float(a[2]), [float(q) for q in a[3].split(",")]
w, ht = (int(a[4]), int(a[5])) if len(a) > 5 else (420, 760)
S = bpy.context.scene
S.render.engine = "CYCLES"
S.cycles.samples = 24
S.cycles.use_denoising = True
S.render.resolution_x, S.render.resolution_y = w, ht
S.view_settings.view_transform = "AgX"
W = bpy.data.worlds.new("w")
W.use_nodes = True
W.node_tree.nodes["Background"].inputs[0].default_value = (.55, .62, .72, 1)
W.node_tree.nodes["Background"].inputs[1].default_value = .55
S.world = W
l = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
l.data.energy, l.data.angle = 4.0, .03
l.data.color = (1, .9, .78)
S.collection.objects.link(l)
c = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
c.data.lens = 60
S.collection.objects.link(c)
S.camera = c
for i, g in enumerate(angs):
    r = math.radians(g)
    d = Vector((math.sin(r), -math.cos(r), 0))
    c.location = Vector((0, 0, h)) + d * dist + Vector((0, 0, .08 * dist))
    c.rotation_euler = (Vector((0, 0, h)) - c.location).to_track_quat("-Z", "Y").to_euler()
    s = math.radians(g + 50)
    l.rotation_euler = Vector((-math.sin(s), math.cos(s), -.85)).to_track_quat("-Z", "Y").to_euler()
    S.render.filepath = out.replace(".png", f"_{i}.png")
    bpy.ops.render.render(write_still=True)
