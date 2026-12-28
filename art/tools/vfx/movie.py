"""Joins the preview frames of a technique effect: wide view on top, close view below.

    blender -b --factory-startup -P art/tools/vfx/movie.py -- <frames dir> <out.mp4> <element> [element...]
"""
import os
import sys

import bpy
import numpy as np

folder, out, *elements = sys.argv[sys.argv.index("--") + 1:]


def load(path):
    im = bpy.data.images.load(path)
    w, h = im.size
    a = np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4)
    bpy.data.images.remove(im)
    return a


names, labels = [], []
for e in elements:
    n = len([f for f in os.listdir(folder) if f.startswith(e + "_wide_")])
    for i in range(n):
        a = np.concatenate([load(os.path.join(folder, f"{e}_{k}_{i:03d}.png")) for k in ("close", "wide")], 0)
        im = bpy.data.images.new("j", a.shape[1], a.shape[0], alpha=True)
        im.pixels = a.ravel()
        im.filepath_raw, im.file_format = os.path.join(folder, f"j_{e}_{i:03d}.png"), "PNG"
        im.save()
        bpy.data.images.remove(im)
    size = (a.shape[1], a.shape[0])
    js = [f"j_{e}_{i:03d}.png" for i in range(n)]
    fast = (js + js[-1:] * 25) * 3
    slow = [j for j in js for _ in range(6)] + js[-1:] * 30
    names += fast + slow
    labels += [(f"{e}, real speed", len(fast)), (f"{e}, 1/6 speed", len(slow))]
sc = bpy.context.scene
ed = sc.sequence_editor_create()
st = ed.strips.new_image("p", os.path.join(folder, names[0]), 1, 1)
for x in names[1:]:
    st.elements.append(x)
st.frame_final_duration = len(names)
at = 1
for i, (text, n) in enumerate(labels):
    t = ed.strips.new_effect(f"t{i}", "TEXT", 2, frame_start=at, length=n)
    t.text, t.font_size, t.location, t.color = text, 30, (0.5, 0.96), (0.08, 0.08, 0.16, 1)
    at += n
r = sc.render
sc.frame_start, sc.frame_end, r.fps = 1, len(names), 60
r.resolution_x, r.resolution_y, r.resolution_percentage = *size, 100
sc.view_settings.view_transform = "Standard"
r.image_settings.media_type = "VIDEO"
r.image_settings.file_format = "FFMPEG"
r.ffmpeg.format, r.ffmpeg.codec, r.ffmpeg.constant_rate_factor = "MPEG4", "H264", "HIGH"
r.filepath = out
bpy.ops.render.render(animation=True)
print("MOVIE", len(names))
