"""Builds one animation clip from its pose file, art/tools/clips/<TechniqueId>_<Clip>.py.

    blender -b --factory-startup -P art/tools/clip.py -- <TechniqueId>_<Clip> <temp dir> <mode>

check    joint and clipping checks on the key poses only (about 3 s)
poses    check, then the pose sheet and the phone-size picture for approval
animate  in-betweens, .blend, every-frame checks on the reopened file, Roblox key data
movie    animate, then the preview video (about 50 s)

The pose file is the source: every run overwrites the .blend.
"""
import importlib
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path[:0] = [HERE, os.path.join(HERE, "clips")]
import bpy
import numpy as np

import motion
import r15_rig as rig

ART = os.path.dirname(HERE)
WINDUP_CAP = 0.12  # seconds: the server judges an Instant technique at the cast
DEFAULTS = dict(marker=None, instant=False, max_length=None, loop=False, sword=True, legs=True, planted={}, extra={},
                lead={}, hold_ends=0, fast=(0, 0), continues=None, phone=None)


def rules(c, last):
    """Problems with the clip's timing and with how it joins the clip before it."""
    bad = []
    if c["marker"] and c["instant"] and c["marker"][1] / 30 > WINDUP_CAP:
        bad.append(f"{c['marker'][0]} at {c['marker'][1] / 30:.3f} s, the limit is {WINDUP_CAP}")
    if c["max_length"] and last / 30 >= c["max_length"]:
        bad.append(f"clip lasts {last / 30:.2f} s, it must stay under {c['max_length']}")
    if c["loop"] and c["poses"][0][1] != c["poses"][last][1]:
        bad.append("a loop's last pose must equal its first")
    if not c["legs"] and any(k in p for _, p in c["poses"].values() for k in ("hips", "shift")):
        bad.append("legs=False, but a pose moves the hips")
    if c["continues"]:
        name, frame = c["continues"]
        before = rig.solve(importlib.import_module(name).CLIP["poses"][frame][1])
        now = rig.solve(c["poses"][0][1])
        for n in rig.PARTS:
            gap = np.degrees((before[n].transposed() @ now[n]).to_quaternion().angle)
            if gap > 5:
                bad.append(f"frame 0 does not continue {name} frame {frame}: {n} is {gap:.0f} degrees off")
    return bad


def main():
    name, tmp, mode = sys.argv[sys.argv.index("--") + 1:][:3]
    assert mode in ("check", "poses", "animate", "movie"), mode
    c = {**DEFAULTS, **importlib.import_module(name).CLIP}
    assert name == f"{c['technique']}_{c['clip']}", "the file name must be <TechniqueId>_<Clip>"
    for folder in ("blender/anim", "export", "review"):
        os.makedirs(os.path.join(ART, folder), exist_ok=True)
    blend = os.path.join(ART, "blender", "anim", name + ".blend")
    poses, sword = c["poses"], c["sword"]
    last = max(poses)

    arm = rig.build(sword)
    arm.animation_data_create()
    arm.animation_data.action = bpy.data.actions.new(name)
    sc = bpy.context.scene
    sc.frame_start, sc.frame_end = 0, last
    bpy.context.preferences.filepaths.save_version = 0
    total = rules(c, last)
    for f, (title, pose) in poses.items():
        rep, bad = rig.check(rig.apply(arm, pose, f, c["legs"]), rig.complete(pose)["shift"], sword)
        total += [f"frame {f}: {b}" for b in bad]
        print(f"[{f:>2}] {title}: " + ", ".join(f"{k} {v:.0f}" if isinstance(v, float) else f"{k} {v}" for k, v in rep.items() if v))
        sc.timeline_markers.new(title, frame=f)
    if c["marker"]:
        sc.timeline_markers.new(c["marker"][0], frame=c["marker"][1])
    for b in total:
        print("  PROBLEM", b)
    print("KEY POSE PROBLEMS", len(total))

    if mode == "poses":
        sheets(c, poses, name, tmp)
        bpy.ops.wm.save_as_mainfile(filepath=blend, compress=True)
    elif mode != "check":
        motion.animate(arm, {f: rig.complete(p) for f, (_, p) in poses.items()}, c["extra"], c["lead"], c["fast"],
                       c["hold_ends"], c["loop"], c["legs"])
        rig.camera("front")
        bpy.ops.wm.save_as_mainfile(filepath=blend, compress=True)
        bpy.ops.wm.open_mainfile(filepath=blend)
        arm = bpy.data.objects["R15"]
        total += motion.verify(arm, last, c["planted"], sword, c["legs"], c["loop"])
        motion.export(arm, last, os.path.join(ART, "export", name + ".json"), c["marker"], c["fast"], c["loop"], c["legs"])
        if mode == "movie":
            order = motion.preview(arm, last, tmp, c["loop"])
            motion.movie(order, tmp, os.path.join(ART, "review", name + ".mp4"))
    sys.exit(1 if total else 0)


def sheets(c, poses, name, tmp):
    sc, label, shot = bpy.context.scene, rig.label(), os.path.join(tmp, "shot.png")
    rows = []
    for kind in ("front", "side", "top", "gamezoom"):
        row = []
        for f in poses:
            sc.frame_set(f)
            rig.camera(kind)
            label.data.body, label.hide_render = poses[f][0], kind != "front"
            row.append(rig.shoot(shot, 300, 300))
        rows.append(np.concatenate(row, 1))
    rig.save_image(np.concatenate(rows[::-1], 0), os.path.join(ART, "review", name + "_poses.png"))
    bpy.data.objects.remove(label)
    # real size on a 19.5:9 phone, 844x390 points
    row = []
    for f in c["phone"] or list(poses)[1:4]:
        sc.frame_set(f)
        rig.camera("game")
        row.append(rig.shoot(shot, 844, 390)[95:295, 322:522])
    rig.save_image(np.concatenate(row, 1), os.path.join(ART, "review", name + "_phone.png"))


if __name__ == "__main__":
    main()
