"""Converte il filmato di Godot (AVI) in MP4 H.264: blender -b --factory-startup -P tools/m6r/film.py -- in.avi out.mp4 fps"""
import os, sys
import bpy
src, dst, fps = sys.argv[sys.argv.index("--") + 1:][:3]
s = bpy.context.scene
s.sequence_editor_create()
st = s.sequence_editor.sequences.new_movie("m", os.path.abspath(src), 1, 1)
s.frame_start, s.frame_end = 1, st.frame_final_duration
s.render.resolution_x, s.render.resolution_y, s.render.resolution_percentage = 1280, 720, 100
s.render.fps = int(fps)
s.view_settings.view_transform = "Standard"
r = s.render
r.image_settings.file_format = "FFMPEG"
r.ffmpeg.format, r.ffmpeg.codec = "MPEG4", "H264"
r.ffmpeg.constant_rate_factor, r.ffmpeg.ffmpeg_preset = "MEDIUM", "GOOD"
r.ffmpeg.audio_codec = "NONE"
r.use_file_extension = False
r.filepath = os.path.abspath(dst)
bpy.ops.render.render(animation=True)
print("FILM", s.frame_end)