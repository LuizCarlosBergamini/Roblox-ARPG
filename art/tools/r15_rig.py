"""Standard block R15 rig, sword stand-in, posing, pose checks and contact sheets.

Blender space: faces -Y, up +Z, the character's own left is +X (left = blue, right = orange).
1 unit = 1 stud. Poses are part rotations in character space; a joint is always the parent's end point.
"""
import math

import bpy
import numpy as np
from mathutils import Matrix, Vector

V = Vector
# part: (parent, joint position at rest, block centre, block size)
PARTS = {
    "LowerTorso": ("HumanoidRootPart", (0, 0, 2.0), (0, 0, 2.2), (2, 1, 0.4)),
    "UpperTorso": ("LowerTorso", (0, 0, 2.4), (0, 0, 3.2), (2, 1, 1.6)),
    "Head": ("UpperTorso", (0, 0, 4.0), (0, 0, 4.6), (1.2, 1.2, 1.2)),
}
for side, s in (("Left", 1), ("Right", -1)):
    PARTS[side + "UpperArm"] = ("UpperTorso", (s, 0, 3.763), (1.5 * s, 0, 3.369), (1, 1, 1.169))
    PARTS[side + "LowerArm"] = (side + "UpperArm", (1.5 * s, 0, 3.035), (1.5 * s, 0, 2.776), (1, 1, 1.052))
    PARTS[side + "Hand"] = (side + "LowerArm", (1.5 * s, 0, 2.275), (1.5 * s, 0, 2.15), (1, 1, 0.3))
    PARTS[side + "UpperLeg"] = ("LowerTorso", (0.5 * s, 0, 2.0), (0.5 * s, 0, 1.579), (1, 1, 1.217))
    PARTS[side + "LowerLeg"] = (side + "UpperLeg", (0.5 * s, 0, 1.178), (0.5 * s, 0, 0.799), (1, 1, 1.193))
    PARTS[side + "Foot"] = (side + "LowerLeg", (0.5 * s, 0, 0.252), (0.5 * s, 0, 0.15), (1, 1, 0.3))
UPPER_BODY = ("UpperTorso", "Head", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand")
# Played only while standing (own clip): the walk animation keeps these parts while the player moves.
LOWER_BODY = ("LowerTorso", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot")
BALL = V((0, -0.4, -0.252))  # ball of the foot, seen from the ankle
GRIP = V((-1.5, 0, 2.12))  # fist centre at rest
# The blade lies slanted in the fist: 60 degrees from the forearm line, cutting edge outward.
SLANT = math.radians(60)
BLADE0 = V((0, -math.sin(SLANT), -math.cos(SLANT)))
EDGE0 = V((0, math.cos(SLANT), -math.sin(SLANT)))
BLADE_LENGTH = 2.6
# Anything a pose leaves out: standing still, hands in line with the forearms, no sword.
IDLE = dict(hips=(0, 0, 0), shift=(0, 0, 0), chest=(0, 0, 0), head=(0, 0, 0))
IDLE_FOOT = {"Left": (0.5, -0.4, 0, 0, 0), "Right": (-0.5, -0.4, 0, 0, 0)}


def complete(pose):
    """Fill in the parts a pose leaves out."""
    out = {**IDLE, **pose}
    for side in ("Left", "Right"):
        out[side] = {"foot": IDLE_FOOT[side], "hand": (0, 0), **pose[side]}
    return out


def material(name, color):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*color, 1)
    return m


def box(name, center, size, mat, rot=None):
    x, y, z = (v / 2 for v in size)
    vs = [V((a, b, c)) for a in (-x, x) for b in (-y, y) for c in (-z, z)]
    vs = [(rot @ v if rot else v) + V(center) for v in vs]
    me = bpy.data.meshes.new(name)
    me.from_pydata(vs, [], [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)])
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    return ob


def build(sword=True):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.fps = 30
    arm = bpy.data.objects.new("R15", bpy.data.armatures.new("R15"))
    sc.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    b = eb.new("HumanoidRootPart")
    b.head, b.tail = (0, 0, 3), (0, 0, 3.3)
    for n, (parent, joint, _, size) in PARTS.items():
        b = eb.new(n)
        up = 1 if n in ("LowerTorso", "UpperTorso", "Head") else -1
        b.head, b.tail = joint, V(joint) + V((0, 0, up * max(0.25, size[2] * 0.6)))
        b.parent = eb[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    mats = {
        "Left": material("Left", (0.25, 0.62, 0.95)), "Right": material("Right", (1.0, 0.5, 0.12)),
        "Mid": material("Mid", (0.82, 0.83, 0.86)), "Face": material("Face", (0.1, 0.1, 0.16)),
        "Blade": material("Blade", (0.95, 0.97, 1)), "Grip": material("GripMat", (0.12, 0.1, 0.2)),
        "Edge": material("Edge", (0.95, 0.2, 0.35)),
    }

    def attach(ob, bone):
        g = ob.vertex_groups.new(name=bone)
        g.add(range(len(ob.data.vertices)), 1, "REPLACE")
        ob.modifiers.new("Rig", "ARMATURE").object = arm
        ob.parent = arm

    for n, (_, _, c, size) in PARTS.items():
        key = "Left" if n.startswith("Left") else "Right" if n.startswith("Right") else "Mid"
        attach(box("P_" + n, c, V(size) * 0.985, mats[key]), n)
    attach(box("Face", (0, -0.6, 4.65), (0.8, 0.06, 0.3), mats["Face"]), "Head")
    if not sword:
        return arm
    r = Matrix((BLADE0.cross(EDGE0), EDGE0, BLADE0)).transposed()
    for name, a, z, w, t, m in (("Grip", -0.35, 0.5, 0.16, 0.16, "Grip"), ("Guard", 0.5, 0.58, 0.42, 0.42, "Grip"),
                                ("Blade", 0.58, BLADE_LENGTH, 0.2, 0.07, "Blade")):
        attach(box("Sword_" + name, GRIP + BLADE0 * (a + z) / 2, (t, w, z - a), mats[m], r), "RightHand")
    attach(box("Sword_Edge", GRIP + BLADE0 * (0.58 + BLADE_LENGTH) / 2 + EDGE0 * 0.12, (0.075, 0.05, BLADE_LENGTH - 0.58), mats["Edge"], r), "RightHand")
    return arm


def frame(u, h):
    """Rotation taking (down, elbow axis -X) to (u, h)."""
    u, h = u.normalized(), (h - u * h.dot(u)).normalized()
    return Matrix((-h, u.cross(h) * 1.0, -u)).transposed()


def bearing(deg, pitch=0):
    """Direction in degrees: 0 = forward, + = the character's right; pitch + = up."""
    a, p = math.radians(deg), math.radians(pitch)
    return V((-math.sin(a) * math.cos(p), -math.cos(a) * math.cos(p), math.sin(p)))


def turn(yaw=0, lean=0, tilt=0):
    """yaw + = to the right, lean + = forward, tilt + = to the right."""
    r = math.radians
    return Matrix.Rotation(-r(yaw), 3, "Z") @ Matrix.Rotation(r(lean), 3, "X") @ Matrix.Rotation(-r(tilt), 3, "Y")


def solve(pose):
    """Pose description -> world rotation per part."""
    pose = complete(pose)
    R = {n: Matrix.Identity(3) for n in PARTS}
    R["LowerTorso"] = turn(*pose["hips"])
    pelvis = V((0, 0, 2.0)) + V(pose["shift"])
    for side in ("Left", "Right"):
        x, y, lift, yaw, heel = pose[side]["foot"]
        R[side + "Foot"] = turn(yaw, heel)
        ankle = V((x, y, lift)) - R[side + "Foot"] @ BALL
        hip = pelvis + R["LowerTorso"] @ (V(PARTS[side + "UpperLeg"][1]) - V((0, 0, 2.0)))
        a = PARTS[side + "UpperLeg"][1][2] - PARTS[side + "LowerLeg"][1][2]
        b = PARTS[side + "LowerLeg"][1][2] - PARTS[side + "Foot"][1][2]
        way = ankle - hip
        d = way.length
        assert d < a + b + 1e-3, f"{side} leg {d - a - b:.2f} studs too short"
        d = min(d, a + b)
        along = (a * a - b * b + d * d) / (2 * d)
        # the knee points halfway between the hips and the toes
        pole = R["LowerTorso"] @ V((0, -1, 0)) + R[side + "Foot"] @ V((0, -1, 0))
        n = way / d
        knee = hip + n * along + (pole - n * pole.dot(n)).normalized() * math.sqrt(max(0, a * a - along * along))
        u, l = knee - hip, ankle - knee
        h = l.cross(u)
        if h.length < 1e-4:
            h = pole.cross(V((0, 0, 1)))
        R[side + "UpperLeg"], R[side + "LowerLeg"] = frame(u, h), frame(l, h)
    R["UpperTorso"] = turn(*pose["chest"])
    R["Head"] = turn(*pose["head"])
    for side in ("Left", "Right"):
        u, l = (bearing(*d).normalized() for d in pose[side]["arm"])
        h = u.cross(l)
        assert h.length > 0.05, "bend the elbow a little, or its axis is undefined"
        R[side + "UpperArm"], R[side + "LowerArm"] = frame(u, h), frame(l, h)
        if side == "Right" and "blade" in pose:
            b, e = bearing(*pose["blade"]).normalized(), bearing(*pose["edge"])
            e = (e - b * e.dot(b)).normalized()
            now = Matrix((b.cross(e), e, b)).transposed()
            rest = Matrix((BLADE0.cross(EDGE0), EDGE0, BLADE0)).transposed()
            R["RightHand"] = now @ rest.transposed()
        else:
            bend, twist = (math.radians(v) for v in pose[side]["hand"])
            R[side + "Hand"] = R[side + "LowerArm"] @ Matrix.Rotation(twist, 3, "Z") @ Matrix.Rotation(bend, 3, "X")
    return R


def apply(arm, pose, f, legs=True):
    pose = complete(pose)
    R = solve(pose)
    for n in (LOWER_BODY if legs else ()) + UPPER_BODY:
        parent = PARTS[n][0]
        B = arm.data.bones[n].matrix_local.to_3x3()
        P = R.get(parent, Matrix.Identity(3))
        q = (B.transposed() @ P.transposed() @ R[n] @ B).to_quaternion()
        pb = arm.pose.bones[n]
        pb.rotation_mode = "QUATERNION"
        if f and q.dot(pb.rotation_quaternion) < 0:
            q.negate()
        pb.rotation_quaternion = q
        pb.keyframe_insert("rotation_quaternion", frame=f)
        if n == "LowerTorso":
            pb.location = B.transposed() @ V(pose["shift"])
            pb.keyframe_insert("location", frame=f)
    return R


def angle(a, b):
    return math.degrees(a.angle(b))


def check(R, shift, sword=True):
    """Joint numbers and block overlap for one pose. Returns (report, problems)."""
    D = V((0, 0, -1))
    pos = {"LowerTorso": V((0, 0, 2.0)) + V(shift)}
    for n, (parent, joint, _, _) in PARTS.items():
        if n != "LowerTorso":
            pos[n] = pos[parent] + R[parent] @ (V(joint) - V(PARTS[parent][1]))
    rep, bad = {}, []
    for s in ("Left", "Right"):
        rep[s[0] + " elbow"] = angle(R[s + "UpperArm"] @ D, R[s + "LowerArm"] @ D)
        rep[s[0] + " wrist"] = angle(R[s + "LowerArm"] @ D, R[s + "Hand"] @ D)
        rel = (R[s + "LowerArm"].transposed() @ R[s + "Hand"]).to_quaternion()
        rep[s[0] + " forearm twist"] = abs((math.degrees(2 * math.atan2(rel.z, rel.w)) + 180) % 360 - 180)
        rel = (R["UpperTorso"].transposed() @ R[s + "UpperArm"]).to_quaternion()
        rep[s[0] + " arm behind"] = max(0, math.degrees(math.asin(max(-1, min(1, (rel @ D).y)))))
        rep[s[0] + " knee"] = angle(R[s + "UpperLeg"] @ D, R[s + "LowerLeg"] @ D)
        rep[s[0] + " thigh"] = angle(R["LowerTorso"] @ D, R[s + "UpperLeg"] @ D)
        rep[s[0] + " ankle"] = angle(R[s + "LowerLeg"] @ D, R[s + "Foot"] @ D)
    rel = R["UpperTorso"].transposed() @ R["Head"]
    rep["neck"] = math.degrees(rel.to_quaternion().angle)
    rep["waist"] = math.degrees((R["LowerTorso"].transposed() @ R["UpperTorso"]).to_quaternion().angle)
    limits = {"elbow": 145, "wrist": 65, "forearm twist": 95, "arm behind": 55, "neck": 75, "waist": 55, "knee": 130, "thigh": 80, "ankle": 50}
    for k, v in rep.items():
        for name, lim in limits.items():
            if k.endswith(name) and v > lim:
                bad.append(f"{k} {v:.0f} > {lim}")
    # share of each block's (or the blade's) sample points inside another block
    g = np.linspace(-0.47, 0.47, 9)
    grid = np.array([(a, b, c) for a in g for b in g for c in g])

    def points(n):
        _, joint, c, size = PARTS[n]
        return (np.array(R[n]) @ (grid * np.array(size) + np.array(c) - np.array(joint)).T).T + np.array(pos[n])

    def inside(p, n):
        _, joint, c, size = PARTS[n]
        q = (np.array(R[n]).T @ (p - np.array(pos[n])).T).T + np.array(joint) - np.array(c)
        return float((np.abs(q) < np.array(size) / 2).all(1).mean())

    for s in ("Left", "Right"):
        low = points(s + "Foot")[:, 2].min()
        if low < -0.06:
            bad.append(f"{s}Foot {-low:.2f} studs through the floor")
    for n in ("RightUpperLeg", "RightLowerLeg", "RightFoot"):
        for t in ("LeftUpperLeg", "LeftLowerLeg", "LeftFoot"):
            x = inside(points(n), t)
            # thighs touch at rest, so a little more is tolerated there
            if x > (0.15 if "Upper" in n and "Upper" in t else 0.03):
                bad.append(f"{n} {x:.0%} inside {t}")
    grip = pos["RightHand"] + R["RightHand"] @ (GRIP - V(PARTS["RightHand"][1]))
    blade = np.array([grip + R["RightHand"] @ BLADE0 * t for t in np.linspace(0.6, BLADE_LENGTH, 60)])
    solid = ("UpperTorso", "LowerTorso", "Head", "LeftUpperLeg", "RightUpperLeg")
    for n in ("LeftLowerArm", "LeftHand", "RightLowerArm", "RightHand"):
        other = ("LeftUpperArm", "LeftLowerArm", "LeftHand") if n.startswith("Right") else ()
        for t in solid + other:
            x = inside(points(n), t)
            if x > 0.03:
                bad.append(f"{n} {x:.0%} inside {t}")
    for t in PARTS if sword else ():
        x = inside(blade, t)
        if x > 0 and t not in ("RightHand",):
            bad.append(f"blade {x:.0%} inside {t}")
    rep["tip"] = tuple(round(float(v), 2) for v in (blade[-1] if sword else grip))
    return rep, bad


def camera(kind, facing=0):
    """front / side / top, or game: pitch 55, yaw 45, fov 30, distance 70 (CameraConfig defaults)."""
    sc = bpy.context.scene
    cam = sc.camera or bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    if not sc.camera:
        sc.collection.objects.link(cam)
        sc.camera = cam
    target = V((0, 0, 2.7))
    if kind.startswith("game"):
        a, p = math.radians(45 + facing), math.radians(55)
        d = V((math.sin(a) * math.cos(p), -math.cos(a) * math.cos(p), math.sin(p)))
        cam.data.type, cam.data.sensor_fit = "PERSP", "VERTICAL"
        cam.data.angle = math.radians(30 if kind == "game" else 8)
        cam.location = target + d * 70
    else:
        d = {"front": V((0.0001, -1, 0.12)), "side": V((-1, -0.0001, 0.12)), "top": V((0, -0.01, 1))}[kind]
        cam.data.type, cam.data.ortho_scale = "ORTHO", 9.6
        cam.location = target + d.normalized() * 30
    cam.data.clip_end = 300
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()


def label():
    """Caption above the figure in the front view."""
    ob = bpy.data.objects.new("Caption", bpy.data.curves.new("Caption", "FONT"))
    ob.data.size, ob.data.align_x = 0.75, "CENTER"
    ob.data.materials.append(material("Caption", (1, 1, 1)))
    ob.location, ob.rotation_euler = (0, -4, 6.0), (math.radians(90), 0, 0)
    bpy.context.collection.objects.link(ob)
    return ob


def shoot(path, w, h):
    sc = bpy.context.scene
    r = sc.render
    r.engine = "BLENDER_WORKBENCH"
    r.resolution_x, r.resolution_y, r.resolution_percentage = w, h, 100
    s = sc.display.shading
    s.light, s.color_type, s.show_object_outline, s.show_cavity = "STUDIO", "MATERIAL", True, True
    s.show_shadows = False
    s.background_type, s.background_color = "VIEWPORT", (0.16, 0.18, 0.22)
    sc.view_settings.view_transform = "Standard"
    r.filepath = path
    bpy.ops.render.render(write_still=True)
    im = bpy.data.images.load(path)
    a = np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4)
    bpy.data.images.remove(im)
    return a


def save_image(a, path):
    im = bpy.data.images.new("sheet", a.shape[1], a.shape[0])
    im.pixels = a.ravel()
    im.filepath_raw, im.file_format = path, "PNG"
    im.save()
