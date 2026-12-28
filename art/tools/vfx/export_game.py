"""Art of the painted strokes as the game uses it: 9 images and the shapes of FlashStep.

    blender -b --factory-startup -P art/tools/vfx/export_game.py -- <dir for Shapes.json>

Images go to art/export/vfx/game. `Brush_base` holds ink + white, so the game tints it for any element.
Star and Puff are 2x2 flipbooks for ParticleEmitters (half drawn, flash, torn, wisps).
Each stroke shape is exported once per brush stage, because Roblox cannot move a texture on a mesh.
"""
import json
import math
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path[:0] = [HERE]
import bpy
import numpy as np
from mathutils import Vector as V

import brush

ART = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(ART, "export", "vfx", "game")
INK = [int("1C1A2B"[i:i + 2], 16) / 255 for i in (0, 2, 4)]


def save(name, rgb, alpha):
    h, w = alpha.shape
    im = bpy.data.images.new(name, w, h, alpha=True)
    im.colorspace_settings.name, im.alpha_mode = "sRGB", "CHANNEL_PACKED"
    px = np.ones((h, w, 4), np.float32)
    px[..., :3], px[..., 3] = rgb, alpha
    im.pixels = px.ravel()
    im.filepath_raw, im.file_format = os.path.join(OUT, name + ".png"), "PNG"
    im.save()


def flipbook(a):
    f = np.split(a, 4)  # rows run bottom-up, frame 0 goes to the top left
    return np.concatenate([np.concatenate(f[2:], 1), np.concatenate(f[:2], 1)], 0)


os.makedirs(OUT, exist_ok=True)
b = brush.stroke()
ink, mid = b["ink"], b["mid"]
alpha = mid + ink * (1 - mid)
k = (mid / np.maximum(alpha, 1e-6))[..., None]
save("Brush_base", k + np.array(INK) * (1 - k), alpha)
save("Brush_glow", mid[..., None], np.ones_like(mid))
save("Brush_core", 1.0, b["core"])
for name, layers in (("Star", brush.star()), ("Puff", brush.puff())):
    for layer, a in layers.items():
        save(f"{name}_{layer}", 1.0, flipbook(a))

src, got = open(os.path.join(HERE, "FlashStep.py"), encoding="utf-8").read(), {}


def ribbon(name, path, widths, up):
    got["last"] = (path, widths, up)


ns = {"math": math, "V": V, "ribbon": ribbon}
shapes = {}
for f, stages in (("arc", (1, 2, 3)), ("trail", (1, 2, 3)), ("ring", (2,))):
    exec(re.search(rf"^def {f}\(\):.*?(?=^def |^class )", src, re.S | re.M).group(0), ns)
    ns[f]()
    path, widths, up = got["last"]
    n = len(path)
    for s in stages:
        v, uv = [], []
        for i, (p, w, side) in enumerate(zip(path, widths, up)):
            for j, q in enumerate((p - side * w / 2, p + side * w / 2)):
                v.append([round(-q.x, 4), round(q.z, 4), round(q.y, 4)])
                uv.append([round(i / (n - 1), 4), round(1 - (s + (0.004 if j == 0 else 0.996)) / 4, 4)])
        shapes[f"{f.capitalize()}{s}"] = {"v": v, "t": uv, "n": n}
json.dump(shapes, open(os.path.join(sys.argv[sys.argv.index("--") + 1], "Shapes.json"), "w"), separators=(",", ":"))
print("EXPORT", len(os.listdir(OUT)), "images", len(shapes), "shapes")
