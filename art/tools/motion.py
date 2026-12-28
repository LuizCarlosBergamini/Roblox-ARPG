"""In-betweens, every-frame checks on the saved file, preview frames and Roblox key data."""
import copy
import json
import math

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

import r15_rig as rig

V = Vector
TO_ROBLOX = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))


def key_times(last, fast):
    """A key every half frame, every quarter frame inside the strike. Roblox plays them back linearly."""
    a, b = fast
    return [i / 4 for i in range(int(last * 4) + 1) if i % 2 == 0 or a < i / 4 < b]


def pchip(xs, ys, x):
    """Smooth curve through the keys that never overshoots them."""
    if x <= xs[0]:
        return ys[0]
    if x >= xs[-1]:
        return ys[-1]
    h = [b - a for a, b in zip(xs, xs[1:])]
    d = [(b - a) / w for a, b, w in zip(ys, ys[1:], h)]
    m = [d[0]] + [0 if a * b <= 0 else (w0 + w1) * 3 / ((2 * w1 + w0) / a + (w1 + 2 * w0) / b)
                  for a, b, w0, w1 in zip(d, d[1:], h, h[1:])] + [0]
    i = max(j for j in range(len(h)) if xs[j] <= x)
    t = (x - xs[i]) / h[i]
    return ((1 + 2 * t) * (1 - t) ** 2 * ys[i] + t * (1 - t) ** 2 * h[i] * m[i]
            + t * t * (3 - 2 * t) * ys[i + 1] + t * t * (t - 1) * h[i] * m[i + 1])


def flatten(value, path=()):
    if isinstance(value, dict):
        for k, v in value.items():
            yield from flatten(v, path + (k,))
    elif isinstance(value, (tuple, list)):
        for i, v in enumerate(value):
            yield from flatten(v, path + (i,))
    else:
        yield path, float(value)


def sample(poses, extra, lead, f, until, loop=False):
    """Pose at time f. extra = {path: {frame: value}} adds breakdown keys; lead = {part: frames it runs ahead},
    used until the hold ends."""
    frames = sorted(poses)
    out = {}
    for path, _ in flatten(poses[frames[0]]):
        keys = {}
        for k in frames:
            v = poses[k]
            for p in path:
                v = v[p]
            keys[k] = float(v)
        keys.update(extra.get(path, {}))
        if loop:  # repeat the keys on both sides, so the curve passes smoothly through the seam
            keys = {k + n * frames[-1]: v for n in (-1, 0, 1) for k, v in keys.items()}
        xs = sorted(keys)
        ahead = lead.get(path[0], 0) if 0 < f < until else 0
        out[path] = pchip(xs, [keys[x] for x in xs], f + ahead)
    pose = copy.deepcopy(poses[frames[0]])

    def fill(v, path):
        if isinstance(v, dict):
            return {k: fill(x, path + (k,)) for k, x in v.items()}
        if isinstance(v, (tuple, list)):
            return tuple(fill(x, path + (i,)) for i, x in enumerate(v))
        return out[path]

    return fill(pose, ())


def animate(arm, poses, extra, lead, fast, until, loop=False, legs=True):
    for f in key_times(max(poses), fast):
        rig.apply(arm, sample(poses, extra, lead, f, until, loop), f, legs)
    for c in curves(arm):
        for k in c.keyframe_points:
            k.interpolation = "LINEAR"


def curves(arm):
    from bpy_extras import anim_utils
    ad = arm.animation_data
    return anim_utils.action_get_channelbag_for_slot(ad.action, ad.action_slot).fcurves


def at(f):
    bpy.context.scene.frame_set(int(f), subframe=f - int(f))


def read(arm, f, upper_only=False):
    """World rotations and hip shift, read back from the evaluated rig."""
    at(f)
    R = {n: Matrix.Identity(3) for n in rig.PARTS}
    for n in rig.PARTS:
        B = arm.data.bones[n].matrix_local.to_3x3()
        parent = rig.PARTS[n][0]
        local = B @ arm.pose.bones[n].matrix_basis.to_3x3() @ B.transposed()
        if upper_only and n in rig.LOWER_BODY:
            local = Matrix.Identity(3)
        R[n] = R.get(parent, Matrix.Identity(3)) @ local
    shift = V((0, 0, 0)) if upper_only else arm.pose.bones["LowerTorso"].matrix.translation - V((0, 0, 2.0))
    return R, shift


def verify(arm, last, planted, sword=True, legs=True, loop=False):
    """planted = {side: (first frame, last frame)}. Prints and returns the problems."""
    bad, tips, spins, balls = set(), [], {n: [] for n in rig.PARTS}, {"Left": [], "Right": []}
    n_checks = int(last * 4) + 1
    for i in range(n_checks):
        f = i / 4
        for upper in (False, True) if legs else (False,):
            R, shift = read(arm, f, upper)
            rep, problems = rig.check(R, shift, sword)
            bad |= {(f, ("walking layer: " if upper else "") + p) for p in problems}
        R, shift = read(arm, f)
        tips.append(np.array(rig.check(R, shift, sword)[0]["tip"], dtype=float))
        for n in rig.PARTS:
            spins[n].append(arm.pose.bones[n].matrix_basis.to_quaternion())
        for s in balls:
            pb = arm.pose.bones[s + "Foot"]
            B = arm.data.bones[s + "Foot"].matrix_local
            balls[s].append(pb.matrix @ B.inverted() @ (V(rig.PARTS[s + "Foot"][1]) + rig.BALL))
    for s, (a, b) in planted.items():
        spots = balls[s][int(a * 4):int(b * 4) + 1]
        slide = max((p - q).length for p in spots for q in spots)
        print(f"{s} foot planted {a}-{b}: moves {slide:.3f} studs")
        if slide > 0.05:
            bad.add((a, f"{s} foot slides {slide:.2f}"))
    if loop:
        for n, q in spins.items():
            gap = math.degrees(q[0].rotation_difference(q[-1]).angle)
            if min(gap, 360 - gap) > 0.5:
                bad.add((last, f"loop seam: {n} is {gap:.1f} degrees off"))
    # twitch: a part that swings one way, then back, within two frames
    for n, q in spins.items():
        v = [np.array((a.rotation_difference(b)).to_exponential_map()) for a, b in zip(q, q[1:])]
        w = [np.sum(v[i:i + 4], 0) for i in range(0, len(v) - 3, 4)]
        for i in range(1, len(w) - 1):
            a, b, c = w[i - 1], w[i], w[i + 1]
            if min(map(np.linalg.norm, (a, b, c))) > 0.15 and a @ b < 0 and b @ c < 0:
                bad.add((i, f"{n} twitches"))
    step = [np.linalg.norm(b - a) for a, b in zip(tips, tips[1:])]
    print("blade tip (or right hand) studs per frame:", [round(float(sum(step[i:i + 4])), 1) for i in range(0, len(step), 4)])
    print("tip:", [tuple(np.round(t, 1).tolist()) for t in tips[0:17:2]])
    for f, p in sorted(bad):
        print(f"  PROBLEM frame {f}: {p}")
    print("PROBLEMS", len(bad), "in", n_checks, "samples")
    return bad


def export(arm, last, path, marker, fast, loop, legs):
    """Joint rotations in Roblox axes: (qx, qy, qz, qw) per part, plus the hip offset."""
    M, keys = TO_ROBLOX, []
    for f in key_times(last, fast):
        at(f)
        row = {}
        for n in rig.PARTS:
            B = arm.data.bones[n].matrix_local.to_3x3()
            q = (M @ (B @ arm.pose.bones[n].matrix_basis.to_3x3() @ B.transposed()) @ M.transposed()).to_quaternion()
            row[n] = [round(v, 5) for v in (q.x, q.y, q.z, q.w)]
        B = arm.data.bones["LowerTorso"].matrix_local.to_3x3()
        row["shift"] = [round(v, 4) for v in M @ (B @ arm.pose.bones["LowerTorso"].location)]
        keys.append({"t": round(f / 30, 5), "parts": row})
    with open(path, "w", newline="\n") as out:
        json.dump({"length": last / 30, "marker": marker and {"name": marker[0], "t": round(marker[1] / 30, 5)}, "loop": loop,
                   "legs": legs, "lower": rig.LOWER_BODY, "keys": keys}, out, separators=(",", ":"))


def preview(arm, last, folder, loop=False, fade_in=0.03, fade_out=0.15):
    """Idle -> clip -> idle at 60 pictures a second: twice at full speed, then once at a quarter."""
    import os
    basis = {}
    for i in range(int(last * 4) + 1):
        at(i / 4)
        basis[i] = {n: (arm.pose.bones[n].matrix_basis.to_quaternion(), arm.pose.bones[n].location.copy()) for n in rig.PARTS}
    arm.animation_data.action = None
    length = last / 30 * (3 if loop else 1)
    times = [t / 60 for t in range(-12, int((length + 0.35) * 60))]
    seen, order = {}, []
    for t in times if loop else times * 2 + [t / 240 for t in range(-12, int((length + 0.2) * 240))]:
        weight = 0 if t < 0 else min(1, t / fade_in) * max(0, min(1, (length + fade_out / 2 - t) / fade_out))
        key = round(t * 240) if weight > 0 else None
        if key not in seen:
            seen[key] = len(seen)
            pose = basis[max(0, round(t * 120) % int(last * 4) if loop else min(int(last * 4), round(t * 120)))]
            for n, (q, loc) in pose.items():
                pb = arm.pose.bones[n]
                pb.rotation_mode = "QUATERNION"
                pb.rotation_quaternion = Quaternion().slerp(q, weight)
                pb.location = loc * weight
            bpy.context.view_layer.update()
            tiles = []
            for kind in ("gamezoom", "side", "front"):
                rig.camera(kind)
                tiles.append(rig.shoot(os.path.join(folder, "shot.png"), 360, 360))
            rig.save_image(np.concatenate(tiles, 1), os.path.join(folder, f"p{seen[key]:04d}.png"))
        order.append(seen[key])
    return order


def movie(order, folder, path):
    sc = bpy.data.scenes.new("Movie")
    bpy.context.window.scene = sc
    ed = sc.sequence_editor_create()
    strip = ed.strips.new_image("Preview", f"{folder}/p{order[0]:04d}.png", 1, 1)
    for i in order[1:]:
        strip.elements.append(f"p{i:04d}.png")
    strip.frame_final_duration = len(order)
    r = sc.render
    sc.frame_start, sc.frame_end, r.fps = 1, len(order), 60
    r.resolution_x, r.resolution_y, r.resolution_percentage = 1080, 360, 100
    sc.view_settings.view_transform = "Standard"
    r.image_settings.media_type = "VIDEO"
    r.image_settings.file_format = "FFMPEG"
    r.ffmpeg.format, r.ffmpeg.codec, r.ffmpeg.constant_rate_factor = "MPEG4", "H264", "HIGH"
    r.filepath = path
    bpy.ops.render.render(animation=True)
