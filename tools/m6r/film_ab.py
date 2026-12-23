"""Monta due AVI uno sopra l'altro (prima/dopo) in MP4: blender -b --factory-startup -P tools/m6r/film_ab.py -- a.avi b.avi out.mp4 fps"""
import os, sys
import bpy
a, b, dst, fps = sys.argv[sys.argv.index("--") + 1:][:4]
s = bpy.context.scene
s.sequence_editor_create()
q = s.sequence_editor.sequences
n = 0
for i, (f, t) in enumerate(((a, "PRIMA"), (b, "DOPO"))):
    m = q.new_movie(t, os.path.abspath(f), 1 + i, 1)
    m.transform.offset_y = 360 - 720 * i
    m.blend_type = "ALPHA_OVER"
    n = max(n, m.frame_final_duration)
for i, t in enumerate(("PRIMA", "DOPO")):
    x = q.new_effect(t + "_t", "TEXT", 5 + i, frame_start=1, frame_end=n)
    x.text, x.font_size = t, 40
    x.location = (.08, .97 - .5 * i)
    x.blend_type = "ALPHA_OVER"
s.frame_start, s.frame_end = 1, n
r = s.render
r.resolution_x, r.resolution_y, r.resolution_percentage = 1280, 1440, 60
r.fps = int(fps)
s.view_settings.view_transform = "Standard"
r.image_settings.file_format = "FFMPEG"
r.ffmpeg.format, r.ffmpeg.codec = "MPEG4", "H264"
r.ffmpeg.constant_rate_factor, r.ffmpeg.ffmpeg_preset = "MEDIUM", "GOOD"
r.ffmpeg.audio_codec = "NONE"
r.use_file_extension = False
r.filepath = os.path.abspath(dst)
bpy.ops.render.render(animation=True)
print("FILM", n)