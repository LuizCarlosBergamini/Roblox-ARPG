"""FlashStep effect: meshes, brush textures and a preview on a pale floor like Act1.

    blender -b --factory-startup -P art/tools/vfx/FlashStep.py -- <temp dir> <element> <wide|close|phone|sheet> [times...]

Time is in frames at 30 fps from the landing (0). The blade hits at frame 1.
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path[:0] = [HERE, os.path.dirname(HERE)]
import bpy
import numpy as np
from mathutils import Matrix, Quaternion
from mathutils import Vector as V

import brush
import r15_rig as rig

ART = os.path.dirname(os.path.dirname(HERE))
INK = "1C1A2B"
ELEMENTS = {"Physical": "E9E4DA", "Fire": "FF6A2A", "Ice": "5AC8FF", "Lightning": "FFE14A", "Shadow": "8B5CF6"}
START, ENEMY, HIT = V((0, -27, 0)), V((0, -3.6, 0)), 1.0


def rgb(h):
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return (*[x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c], 1)


def ribbon(name, path, widths, up):
    """Strip along `path`; u follows the path, v goes across. One quad per step."""
    n, verts = len(path), []
    for p, w, side in zip(path, widths, up):
        verts += [p - side * w / 2, p + side * w / 2]
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], [(2 * i, 2 * i + 2, 2 * i + 3, 2 * i + 1) for i in range(n - 1)])
    uv = me.uv_layers.new(name="UV")
    for loop in me.loops:
        i = loop.vertex_index
        uv.data[loop.index].uv = ((i // 2) / (n - 1), i % 2)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def arc():
    """Follows the blade of FlashStep_Slash: low left, across the front, high right."""
    path, side, width = [], [], []
    for i in range(29):
        t = i / 28
        a = math.radians(-8 + 222 * t)
        out = V((math.cos(a), -math.sin(a), 0))
        path.append(V((-0.5, -0.2, 1.7 + 3.4 * t ** 1.3)) + out * 5.2)
        side.append((out + V((0, 0, 0.35))).normalized())
        width.append(0.25 + 2.7 * math.sin(math.pi * min(1, t * 0.97 + 0.03)) ** 0.8 * (0.55 + 0.45 * t))
    return ribbon("VFX_FlashStep_SlashArc", path, width, side)


def trail():
    """Unit length along +Y (stretched in the game from start to landing), pointed ends."""
    ts = [i / 12 for i in range(13)]
    return ribbon("VFX_FlashStep_Trail", [V((0, t, 0)) for t in ts], [0.12 + 0.88 * math.sin(math.pi * t) ** 0.7 for t in ts], [V((0, 0, 1))] * 13)


def ring():
    ts = [math.radians(360 * i / 32) for i in range(33)]
    d = [V((math.cos(a), math.sin(a), 0)) for a in ts]
    return ribbon("Shared_Burst_Ring", d, [0.22] * 33, d)


def coil():
    """Wind curling around the trail: 1.6 turns along +Y, unit length, radius 1."""
    path, side = [], []
    for i in range(33):
        a = 2 * math.pi * 1.6 * i / 32
        out = V((math.cos(a), 0, math.sin(a)))
        path.append(out * (0.55 + 0.45 * math.sin(math.pi * i / 32)) + V((0, i / 32, 0)))
        side.append(V((0, 1, 0)))
    return ribbon("VFX_FlashStep_Coil", path, [0.004 + 0.035 * math.sin(math.pi * i / 32) for i in range(33)], side)


def hairline():
    """Thin arc outside the main slash."""
    ts = [i / 28 for i in range(29)]
    out = [V((math.cos(math.radians(10 + 190 * t)), -math.sin(math.radians(10 + 190 * t)), 0)) for t in ts]
    return ribbon("VFX_FlashStep_Hairline", [o * 6.6 + V((-0.5, -0.2, 1.9 + 3.2 * t)) for o, t in zip(out, ts)],
                  [0.08 + 0.42 * math.sin(math.pi * t) for t in ts], out)


def card():
    ob = ribbon("Shared_Burst_Star", [V((-1, 0, 0)), V((1, 0, 0))], [2, 2], [V((0, 1, 0))] * 2)
    return ob


def shard():
    me = bpy.data.meshes.new("Shard")
    me.from_pydata([V(p) for p in ((0, 0, 1), (0.16, 0, 0), (0, 0, -0.55), (-0.16, 0, 0))], [], [(0, 1, 2, 3)])
    ob = bpy.data.objects.new("Shard", me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def image(name, alpha):
    h, w = alpha.shape
    im = bpy.data.images.new(name, w, h, alpha=True)
    px = np.ones((h, w, 4), np.float32)
    px[..., 3] = alpha
    im.pixels = px.ravel()
    im.filepath_raw, im.file_format = os.path.join(ART, "export", "vfx", name + ".png"), "PNG"
    im.save()
    return im


def paint(name, images):
    """Ink, mid and core stacked. Returns (material, controls)."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.surface_render_method = "BLENDED"
    t = m.node_tree
    t.nodes.clear()
    new, link = t.nodes.new, t.links.new
    uv, move = new("ShaderNodeTexCoord"), new("ShaderNodeMapping")
    move.inputs["Scale"].default_value = (1, 0.25, 1)
    link(uv.outputs["UV"], move.inputs["Vector"])
    ctl, below = {"move": move}, new("ShaderNodeBsdfTransparent").outputs[0]
    for k in brush.LAYERS:
        tex, emit, mix, fade = new("ShaderNodeTexImage"), new("ShaderNodeEmission"), new("ShaderNodeMixShader"), new("ShaderNodeMath")
        tex.image, fade.operation = images[k], "MULTIPLY"
        link(move.outputs[0], tex.inputs[0])
        link(tex.outputs["Alpha"], fade.inputs[0])
        link(fade.outputs[0], mix.inputs[0])
        link(below, mix.inputs[1])
        link(emit.outputs[0], mix.inputs[2])
        below = mix.outputs[0]
        ctl[k] = (emit.inputs["Color"], fade.inputs[1])
    link(below, new("ShaderNodeOutputMaterial").inputs[0])
    return m, ctl


def flat(name, color, alpha=1.0, glow=False):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    t = m.node_tree
    if glow or alpha < 1:
        m.surface_render_method = "BLENDED"
        t.nodes.clear()
        e, tr, mix, out = (t.nodes.new(n) for n in ("ShaderNodeEmission", "ShaderNodeBsdfTransparent", "ShaderNodeMixShader", "ShaderNodeOutputMaterial"))
        e.inputs[0].default_value, mix.inputs[0].default_value = color, alpha
        t.links.new(tr.outputs[0], mix.inputs[1])
        t.links.new(e.outputs[0], mix.inputs[2])
        t.links.new(mix.outputs[0], out.inputs[0])
        return m, mix.inputs[0]
    b = t.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value, b.inputs["Roughness"].default_value = color, 1
    b.inputs["Specular IOR Level"].default_value = 0
    return m, None


class Stroke:
    """One painted mesh. `show` picks the stage, its transparency and how light it is."""

    def __init__(self, ob, images, tint):
        self.ob, self.tint = ob, tint
        mat, self.ctl = paint(ob.name, images)
        ob.data.materials.append(mat)
        ob.visible_shadow = False

    def show(self, stage, alpha=1.0, white=0.0):
        self.ob.hide_render = stage is None or alpha <= 0
        if self.ob.hide_render:
            return
        self.ctl["move"].inputs["Location"].default_value = (0, stage * 0.25, 0)
        for k, c in (("ink", rgb(INK)), ("mid", tuple(a * (1 - white) + white for a in self.tint)), ("core", (1, 1, 1, 1))):
            self.ctl[k][0].default_value, self.ctl[k][1].default_value = c, alpha


def step(t, table):
    """table = [(from frame, stage, alpha, white)], last row ends it."""
    now = (None, 0, 0)
    for at, *rest in table:
        if t >= at - 1e-6:
            now = rest
    return now


def body(arm, clip, f):
    a = bpy.data.actions[f"FlashStep_{clip}"]
    arm.animation_data_create()
    arm.animation_data.action = a
    arm.animation_data.action_slot = a.slots[0]
    bpy.context.scene.frame_set(int(f), subframe=f - int(f))


class Scene:
    def __init__(self, element):
        self.arm = rig.build()
        for clip in ("Dash", "Slash"):
            with bpy.data.libraries.load(os.path.join(ART, "blender", "anim", f"FlashStep_{clip}.blend")) as (src, dst):
                dst.actions = [f"FlashStep_{clip}"]
        col = {"Left": "D9A07C", "Right": "D9A07C", "Mid": "3B5BA8", "Face": "1C1A2B", "Blade": "C9D6F0", "GripMat": "2D233C", "Edge": "8FA6D8"}
        for n, c in col.items():
            bpy.data.materials[n].name = "old_" + n
            m, _ = flat(n, rgb(c))
            for ob in bpy.data.objects:
                for s in ob.material_slots:
                    if s.material and s.material.name == "old_" + n:
                        s.material = m
        dark, _ = flat("Trousers", rgb("2A2540"))
        for ob in bpy.data.objects:
            if any(k in ob.name for k in ("Leg", "Foot", "LowerTorso")):
                ob.material_slots[0].material = dark
        self.floor = rig.box("Floor", (0, 0, -0.5), (300, 300, 1), flat("Floor", rgb("CFE0DE"))[0])
        foe, foe2 = flat("Foe", rgb("4A2A9A"))[0], flat("Foe2", rgb("1E1838"))[0]
        self.foe = [rig.box("Foe_" + n, ENEMY + V(c), s, foe if n != "Legs" else foe2) for n, c, s in
                    (("Legs", (0, 0, 1), (1.8, 0.9, 2)), ("Body", (0, 0, 3), (2.2, 1.1, 2)), ("Head", (0, 0, 4.6), (1.2, 1.2, 1.2)),
                     ("ArmL", (1.7, 0, 2.9), (0.9, 0.9, 2.1)), ("ArmR", (-1.7, 0, 2.9), (0.9, 0.9, 2.1)))]
        self.foe_mats, self.flash = [(o, o.material_slots[0].material) for o in self.foe], flat("Flash", (1, 1, 1, 1), 1, True)[0]
        tint = rgb(ELEMENTS[element])
        s, b = brush.stroke(), brush.star()
        s = {k: image(f"Shared_Brush_{k}", a) for k, a in s.items()}
        b = {k: image(f"Shared_Star_{k}", a) for k, a in b.items()}
        self.arc = Stroke(arc(), s, tint)
        self.arc2 = Stroke(self.copy(self.arc.ob, "Arc2"), s, tint)
        self.trails = [Stroke(trail(), s, tint)]
        self.trails += [Stroke(self.copy(self.trails[0].ob, f"Trail{i}"), s, tint) for i in (2, 3, 4, 5)]
        self.trails_flat = [Stroke(self.copy(self.trails[0].ob, f"TrailFlat{i}"), s, tint) for i in (1,)]
        self.ring = Stroke(ring(), s, tint)
        self.ring0 = Stroke(self.copy(self.ring.ob, "Ring0"), s, tint)
        self.star = Stroke(card(), b, tint)
        self.secondary(s, b, tint)
        for s in (self.arc, self.trails[0], self.ring, self.coils[0], self.hairs[0]):
            print(f"MESH {s.ob.name}: {2 * len(s.ob.data.polygons)} triangles per side")
        rng = np.random.default_rng(3)
        self.shards = []
        for i in range(14):
            ob = shard()
            mat, ctl = flat("Shard", rgb(INK) if i % 3 == 0 else tint if i % 3 == 1 else (1, 1, 1, 1), 1, True)
            ob.data.materials.append(mat)
            a, e = rng.uniform(0, 2 * math.pi), rng.uniform(0.1, 1.1)
            self.shards.append((ob, V((math.cos(a) * math.cos(e), math.sin(a) * math.cos(e), math.sin(e))), rng.uniform(0.7, 1.4), rng.uniform(4, 8)))
        dust = {k: image(f"Shared_Puff_{k}", a) for k, a in brush.puff().items()}
        grey, self.puffs = rgb("D9DEE6"), []
        for where, n in ((START, 6), (V((0, 0, 0)), 7)):
            for i in range(n):
                a = 2 * math.pi * i / n + rng.uniform(-0.3, 0.3)
                self.puffs.append((Stroke(self.copy(self.star.ob, f"Puff{len(self.puffs)}"), dust, grey), where,
                                   V((math.cos(a), math.sin(a), 0)), rng.uniform(0.55, 0.95), rng.uniform(-0.5, 0.5), rng.uniform(0, 1)))
        # afterimage: the Dash pose, frozen where the jump started
        self.place(START, True)
        body(self.arm, "Dash", 2)
        gm, self.ghost_alpha = flat("Ghost", tuple(a * 0.35 + b * 0.65 for a, b in zip(tint, rgb("3E3A66"))), 0.5, True)
        dg = bpy.context.evaluated_depsgraph_get()
        self.ghost = []
        for ob in [o for o in bpy.data.objects if o.parent == self.arm]:
            me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
            me.materials.clear()
            me.materials.append(gm)
            g = bpy.data.objects.new("Ghost", me)
            g.matrix_world = ob.matrix_world.copy()
            bpy.context.scene.collection.objects.link(g)
            g.visible_shadow = False
            self.ghost.append(g)
        self.light()

    def secondary(self, s, b, tint):
        """Small effects around the main strokes. Same meshes and textures, so they cost no new images."""
        rng = np.random.default_rng(12)
        line = lambda n: Stroke(self.copy(self.trails[0].ob, n), s, tint)
        self.coils = [Stroke(coil(), s, tint)]
        self.coils.append(Stroke(self.copy(self.coils[0].ob, "Coil2"), s, tint))
        self.hairs = [Stroke(hairline(), s, tint)]
        self.hairs.append(Stroke(self.copy(self.hairs[0].ob, "Hair2"), s, tint))
        self.cut, self.scar = line("Cut"), line("Scar")
        # (stroke, angle, first radius, length, width, delay)
        self.rays = [(line(f"Ray{i}"), 2 * math.pi * i / 9 + rng.uniform(-0.25, 0.25), rng.uniform(2.4, 3.2), rng.uniform(2.0, 4.0), rng.uniform(0.3, 0.6), rng.uniform(0, 0.8)) for i in range(9)]
        self.kick = [(line(f"Kick{i}"), math.pi + math.radians(a), 0.9, l, w, 0) for i, (a, l, w) in enumerate(((-48, 2.6, 0.4), (-20, 4.0, 0.6), (8, 4.8, 0.7), (33, 3.4, 0.5), (58, 2.2, 0.35)))]
        self.glint = Stroke(self.copy(self.star.ob, "Glint"), b, tint)
        self.pop = Stroke(self.copy(self.star.ob, "Pop"), b, tint)

        def bit(color, k):
            ob = shard()
            ob.data.materials.append(flat("Bit", color, 1, True)[0])
            ob.visible_shadow = False
            return ob, k

        self.drops, self.embers, self.crumbs = [], [], []
        for i in range(12):  # ink flung off the blade along its path
            a = math.radians(30 + 150 * i / 11)
            d = V((-math.sin(a), -math.cos(a), 0)) * 0.8 + V((math.cos(a), -math.sin(a), 0)) + V((0, 0, rng.uniform(0, 0.5)))
            home = V((math.cos(a) * 5.4 - 0.5, -math.sin(a) * 5.4, 1.9 + 3 * i / 11))
            self.drops.append((*bit(rgb(INK) if i % 3 else tint, rng.uniform(0.4, 0.85)), home, d.normalized(), rng.uniform(1.8, 4.2), 1 + i / 11))
        for i in range(12):  # slow sparks that rise after the hit
            a = rng.uniform(0, 2 * math.pi)
            self.embers.append((*bit(tint if i % 2 else (1, 1, 1, 1), rng.uniform(0.4, 0.7)), ENEMY + V((math.cos(a), math.sin(a), 0)) * rng.uniform(0.8, 3.6) + V((0, 0, rng.uniform(0.4, 2.5))), rng.uniform(0.18, 0.36), rng.uniform(2, 5)))
        for i in range(10):  # slivers left hanging along the trail
            y = START.y * (0.12 + 0.8 * i / 9)
            self.crumbs.append((*bit(rgb(INK) if i % 2 else tint, rng.uniform(0.35, 0.7)), V((rng.uniform(-1.3, 1.3), y, rng.uniform(1.2, 4.2))), 1.5 + 2 * i / 9))

    def around(self, t):
        for i, (s, y, l, rad, tw, delay) in enumerate(((self.coils[0], 0.12, 0.5, 1.5, 0.0, 0.5), (self.coils[1], 0.48, 0.42, 1.2, 2.4, 1.0))):
            q = t - delay
            s.show(*step(q, [(0, 0, 1, 1), (0.5, 1, 1, 0.7), (2, 2, 1, 0), (4, 3, 1, 0), (6.5, 3, 0.5, 0), (8, None, 0, 0)]))
            k = rad * (1 + 0.07 * max(0, q))
            s.ob.location, s.ob.scale = (0, START.y * (1 - y), 2.7), (k, -START.y * l, k)
            s.ob.rotation_euler = (0, tw + 0.16 * q, 0)
        for s, delay, k, z in ((self.hairs[0], 1.5, 1.0, 0), (self.hairs[1], 2.5, 1.12, 0.5)):
            q = t - delay
            s.show(*step(q, [(0, 0, 1, 0.8), (0.5, 1, 1, 0.3), (2, 2, 1, 0), (4, 3, 1, 0), (6, None, 0, 0)]))
            k *= 1 + 0.02 * max(0, q)
            s.ob.scale, s.ob.location = (k, k, 1), (0, 0, z)
            s.ob.rotation_euler = (0, 0, math.radians(-3 * q))
        # a second, thin cut opens on the enemy just after the burst
        self.cut.show(*step(t, [(3.5, 0, 1, 1), (4, 1, 1, 1), (5.5, 2, 1, 0), (7, 3, 1, 0), (8.5, None, 0, 0)]))
        d = self.view @ V((math.cos(math.radians(128)), math.sin(math.radians(128)), 0))
        w = self.view @ V((-math.sin(math.radians(128)), math.cos(math.radians(128)), 0))
        length = 8.5
        self.cut.ob.rotation_euler = Matrix((d.cross(w), d, w)).transposed().to_euler()
        self.cut.ob.location = ENEMY + V((0, 0, 2.9)) - d * length / 2 + self.view @ V((0, 0, 3.2))
        self.cut.ob.scale = (1, length, 0.55 * max(0.3, 1 - 0.12 * max(0, t - 4)))
        # marks on the floor: strike lines, the push-off, a short scar
        for group, centre, first in ((self.rays, ENEMY, HIT + 0.5), (self.kick, START, 0)):
            for s, a, near, l, wide, delay in group:
                q = t - first - delay
                s.show(*step(q, [(0, 0, 1, 1), (0.5, 1, 1, 0.6), (1.5, 2, 1, 0), (3, 3, 1, 0), (5.5, None, 0, 0)]))
                go = 1 - (1 - min(1, max(0, q) / 5)) ** 2.5
                s.ob.location = centre + V((-math.sin(a), math.cos(a), 0)) * (near + 2.2 * go) + V((0, 0, 0.12))
                s.ob.rotation_euler, s.ob.scale = (0, math.radians(90), a), (1, l, wide)
        self.scar.show(*step(t, [(HIT, 0, 0.9, 0), (1.5, 1, 0.9, 0), (4, 2, 0.8, 0), (9, 3, 0.8, 0), (13, 3, 0.4, 0), (16, None, 0, 0)]))
        self.scar.ob.location, self.scar.ob.rotation_euler, self.scar.ob.scale = ENEMY + V((3.4, -1.2, 0.05)), (0, math.radians(90), math.radians(72)), (1, 7.5, 1.0)
        # light on the sword tip while the pose holds, and a small second burst
        for s, first, where, size in ((self.glint, 5, V((-4.05, 1.65, 4.8)), 0.95), (self.pop, 3, ENEMY + V((1.3, 0.2, 4.6)), 1.0)):
            q = t - first
            s.show(*step(q, [(0, 0, 1, 1), (0.5, 1, 1, 0.6), (2, 2, 1, 0), (3.5, 3, 1, 0), (4.5, None, 0, 0)]))
            s.ob.location, s.ob.scale = where + self.view @ V((0, 0, 3)), (size * (1 + 0.08 * max(0, q)),) * 3
            s.ob.rotation_euler = (self.view @ Quaternion((0, 0, 1), 0.25 * q)).to_euler()
        for ob, size, home, d, far, first in self.drops:
            q = max(0, t - first) / 7
            ob.hide_render = not 0 <= t - first < 7
            ob.location = home + d * far * (1 - (1 - min(1, q)) ** 2.2) - V((0, 0, 1.6 * q * q))
            ob.rotation_euler, ob.scale = d.to_track_quat("Z", "Y").to_euler(), (size * (1 - q ** 2) + 0.001,) * 3
        for ob, size, home, up, first in self.embers:
            q = t - first
            ob.hide_render = not 0 <= q < 11
            ob.location = home + V((0.25 * math.sin(q * 0.6 + home.x * 3), 0, up * max(0, q)))
            ob.rotation_euler, ob.scale = (self.view @ Quaternion((1, 0, 0), math.radians(90))).to_euler(), (size * max(0.001, math.sin(math.pi * min(1, max(0, q) / 11)) ** 0.6),) * 3
        for ob, size, home, first in self.crumbs:
            q = t - first
            ob.hide_render = not 0 <= q < 8
            ob.location = home + V((0, 0.35 * (1 - math.exp(-max(0, q) / 2)) * 3, -0.03 * max(0, q) ** 2))
            ob.rotation_euler, ob.scale = (math.radians(90) + 0.1 * q, 0, 0), (size * max(0.001, 1 - max(0, q) / 8),) * 3

    def copy(self, ob, name):
        o = bpy.data.objects.new(name, ob.data.copy())
        o.data.materials.clear()
        bpy.context.scene.collection.objects.link(o)
        return o

    def place(self, p, back):
        self.arm.location, self.arm.rotation_euler = p, (0, 0, math.pi if back else 0)
        bpy.context.view_layer.update()

    def light(self):
        sc = bpy.context.scene
        w = bpy.data.worlds.new("W")
        sc.world = w
        w.use_nodes = True
        w.node_tree.nodes["Background"].inputs[0].default_value = rgb("C9D2DE")
        w.node_tree.nodes["Background"].inputs[1].default_value = 0.75
        sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
        sun.data.energy, sun.data.angle, sun.rotation_euler = 2.3, 0.02, (math.radians(38), math.radians(12), math.radians(150))
        sc.collection.objects.link(sun)
        r = sc.render
        r.engine = "BLENDER_EEVEE"
        sc.eevee.taa_render_samples = 8
        sc.view_settings.view_transform = "Standard"

    def camera(self, kind):
        sc = bpy.context.scene
        cam = sc.camera or bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
        if not sc.camera:
            sc.collection.objects.link(cam)
            sc.camera = cam
        target, az, pitch, dist, fov = {"wide": (V((0, -12.5, 1.5)), 0, 40, 46, 24), "close": (V((0, -1.6, 2.4)), 32, 55, 40, 24),
                                         "phone": (V((0, 0, 2.4)), 32, 55, 70, 30)}[kind]
        a, p = math.radians(az), math.radians(pitch)
        d = V((math.cos(a) * math.cos(p), -math.sin(a) * math.cos(p), math.sin(p)))
        cam.data.sensor_fit, cam.data.angle, cam.data.clip_end = "VERTICAL", math.radians(fov), 400
        cam.location = target + d * dist
        cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
        self.view = cam.rotation_euler.to_quaternion()

    def at(self, t):
        """Everything at time t (frames from the landing)."""
        if t < 0:
            self.place(START, True)
            body(self.arm, "Dash", max(0, min(2, t + 2)))
        else:
            self.place(V((0, 0, 0)), False)
            body(self.arm, "Slash", min(15, t))
        self.around(t)
        # trail: one main streak and two thin ones, from the start to the landing
        table = [(0, 0, 1, 1), (0.5, 1, 1, 0.8), (1.5, 2, 1, 0.3), (3, 3, 1, 0), (5.5, 3, 0.5, 0), (7, None, 0, 0)]
        length = -START.y + 1
        for s, (x, z, w, delay, a, b) in zip(self.trails, ((0, 2.7, 1.5, 0, 0, 1), (1.1, 4.1, 0.6, 0.5, 0.2, 0.93), (-1.0, 1.2, 0.7, 0.5, 0.04, 0.7), (1.3, 1.7, 0.4, 1, 0.35, 0.85), (-1.2, 3.6, 0.45, 0, 0.1, 0.55))):
            s.show(*step(t - delay, table))
            thin = max(0.35, 1 - 0.09 * max(0, t - 1))
            s.ob.location, s.ob.scale = (x, START.y + length * a, z), (1, length * (b - a), w * thin)
        f = self.trails_flat[0]  # same stroke lying flat, so the streak is visible from above too
        f.show(*step(t, table))
        f.ob.location, f.ob.rotation_euler, f.ob.scale = (0, START.y, 2.7), (0, math.radians(90), 0), (1, length, 1.1 * max(0.35, 1 - 0.09 * max(0, t - 1)))
        # slash arc
        table = [(0.5, 0, 1, 1), (HIT, 1, 1, 0.85), (2.5, 1, 1, 0), (3.5, 2, 1, 0), (5.5, 3, 0.95, 0), (7.5, 3, 0.5, 0), (9, None, 0, 0)]
        k = 1 + 0.025 * max(0, t - 1)
        self.arc.show(*step(t, table))
        self.arc.ob.scale = (k, k, 1)
        self.arc2.show(*step(t - 1, table))
        self.arc2.ob.scale, self.arc2.ob.location, self.arc2.ob.rotation_euler = (0.74 * k, 0.74 * k, 0.6), (0, 0, 1.5), (0, 0, math.radians(-14))
        # impact on the enemy
        self.star.show(*step(t, [(HIT, 1, 1, 1), (2, 1, 1, 0.3), (3, 2, 1, 0), (4, 3, 1, 0), (5, None, 0, 0)]))
        size = 2.4 + 0.45 * max(0, t - 1)
        self.star.ob.scale, self.star.ob.location = (size,) * 3, ENEMY + V((0, 0, 3)) + self.view @ V((0, 0, 3))
        self.star.ob.rotation_euler = self.view.to_euler()
        # splash radius of the technique, 6 studs
        grow = 1 - (1 - min(1, max(0, t - HIT) / 5)) ** 3
        self.ring.show(*step(t, [(HIT, 1, 1, 0.6), (3, 2, 1, 0), (5, 3, 0.9, 0), (7.5, None, 0, 0)]))
        r = 1.5 + 4.5 * grow
        self.ring.ob.scale, self.ring.ob.location = (r, r, 1), ENEMY + V((0, 0, 0.08))
        self.ring0.show(*step(t, [(0, 1, 1, 0), (1.5, 2, 1, 0), (3, 3, 0.8, 0), (5, None, 0, 0)]))
        r = 1.2 + 2.0 * min(1, t / 4) if t > 0 else 1.2
        self.ring0.ob.scale, self.ring0.ob.location = (r, r, 1), START + V((0, 0, 0.08))
        for ob, d, size, speed in self.shards:
            q = t - HIT
            ob.hide_render = not 0 <= q < 8
            ease = 1 - (1 - min(1, max(0, q) / 8)) ** 2.4
            ob.location = ENEMY + V((0, 0, 3)) + d * (0.8 + speed * ease) - V((0, 0, 0.03 * max(0, q) ** 2))
            ob.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
            ob.scale = (size * (1 - max(0, q) / 8),) * 3
        for s, where, d, size, roll, delay in self.puffs:
            q = t - delay - (0 if where == START else 0.5)
            s.show(*step(q, [(0, 0, 1, 0), (1, 1, 1, 0), (4, 2, 1, 0), (7, 3, 1, 0), (10, None, 0, 0)]))
            q = max(0, q)
            s.ob.location = where + d * (1.1 + 2.0 * (1 - (1 - min(1, q / 10)) ** 2.5)) + V((0, 0, 0.45 + 0.06 * q))
            s.ob.rotation_euler = (self.view @ Quaternion((0, 0, 1), roll)).to_euler()
            s.ob.scale = (size * (1 + 0.04 * q),) * 3
        for g in self.ghost:
            g.hide_render = not 0 <= t < 9
        self.ghost_alpha.default_value = 0.62 * max(0, 1 - max(0, t - 1) / 8)
        for o, m in self.foe_mats:
            o.material_slots[0].material = self.flash if HIT <= t < 2.5 else m
            base = o.get("home")
            if base is None:
                o["home"] = list(o.location)
                base = o["home"]
            push = 0.7 * (1 - math.exp(-max(0, t - HIT) / 1.5))
            o.location = V(base) + V((0, -push, 0))


def shoot(path, w, h):
    r = bpy.context.scene.render
    r.resolution_x, r.resolution_y, r.resolution_percentage, r.filepath = w, h, 100, path
    r.image_settings.file_format = "PNG"
    bpy.ops.render.render(write_still=True)


def main():
    tmp, element, mode, *times = sys.argv[sys.argv.index("--") + 1:]
    os.makedirs(tmp, exist_ok=True)
    sc = Scene(element)
    kinds = ("wide", "close") if mode == "sheet" else (mode,)
    ts = [float(t) for t in times] if times else [i / 2 for i in range(-12, 37)]
    size = {"wide": (960, 400), "close": (960, 620), "phone": (844, 390)}
    for kind in kinds:
        sc.camera(kind)
        for i, t in enumerate(ts):
            sc.at(t)
            w, h = size[kind]
            shoot(os.path.join(tmp, f"{element}_{kind}_{i:03d}.png"), w // (2 if mode == "sheet" else 1), h // (2 if mode == "sheet" else 1))
    print("DONE", len(ts) * len(kinds))


main()
