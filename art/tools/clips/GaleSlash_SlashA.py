"""GaleSlash_SlashA: one-handed cut, high left to low right, with a right-foot lunge. Run it with clip.py's commands."""
# hips, chest, head = (yaw, lean, tilt); shift = hip offset in studs (+x = the character's left, -y = forward).
# arm = (upper arm, forearm) as (bearing, pitch): 0 = forward, + = right.
# foot = ball x, y, lift, yaw, heel angle (+ = heel up). The left foot never leaves its spot, it only pivots.
POSES = {
    0: ("0 start, wound", dict(hips=(-20, 2, 0), shift=(0.14, 0.15, -0.2), chest=(-50, 8, -5), head=(-8, 4, 0),
        Right=dict(arm=((-30, -26), (-98, -2)), foot=(-0.75, -0.7, 0.12, 0, 12)), blade=(-142, 24), edge=(-70, -20),
        Left=dict(arm=((-85, -50), (-30, 5)), foot=(0.7, -0.1, 0, -25, 0)))),
    1: ("1 furthest back", dict(hips=(-30, 4, 0), shift=(0.18, 0.2, -0.28), chest=(-68, 12, -9), head=(-6, 5, 0),
        Right=dict(arm=((-44, -22), (-120, 6)), foot=(-0.75, -1.15, 0.28, 0, -8)), blade=(-168, 30), edge=(-80, -20),
        Left=dict(arm=((-110, -50), (-55, 0)), foot=(0.7, -0.1, 0, -25, 0)))),
    2: ("2 HIT", dict(hips=(8, 6, 0), shift=(0.0, -0.6, -0.32), chest=(8, 16, 0), head=(0, 6, 0),
        Right=dict(arm=((16, -30), (-4, -16)), foot=(-0.75, -1.8, 0, 4, 0)), blade=(-8, -8), edge=(82, -8),
        Left=dict(arm=((-72, -45), (-30, 10)), foot=(0.7, -0.1, 0, -10, 22)))),
    3: ("3 blade stops", dict(hips=(28, 8, 2), shift=(-0.08, -0.82, -0.36), chest=(62, 14, 9), head=(6, 6, 0),
        Right=dict(arm=((114, -32), (102, -24)), foot=(-0.75, -1.8, 0, 4, 0)), blade=(104, -16), edge=(194, -8),
        Left=dict(arm=((-96, -38), (-42, -4)), foot=(0.7, -0.1, 0, -12, 36)))),
    8: ("8 end of hold", dict(hips=(31, 9, 2), shift=(-0.09, -0.88, -0.4), chest=(68, 16, 11), head=(6, 6, 0),
        Right=dict(arm=((120, -37), (108, -30)), foot=(-0.75, -1.8, 0, 4, 0)), blade=(110, -22), edge=(200, -8),
        Left=dict(arm=((-98, -36), (-44, -4)), foot=(0.7, -0.1, 0, -11, 40)))),
    11: ("11 recovered", dict(hips=(5, 1, 0), shift=(0.02, -0.12, -0.1), chest=(14, 3, 2), head=(2, 2, 0),
        Right=dict(arm=((70, -72), (15, -30)), foot=(-0.75, -0.75, 0.08, 2, 8)), blade=(25, 15), edge=(20, -75),
        Left=dict(arm=((-80, -76), (-15, -40)), foot=(0.7, -0.1, 0, -8, 8)))),
}

CLIP = dict(
    technique="GaleSlash", clip="SlashA", poses=POSES,
    marker=("Fire", 2), instant=True, max_length=0.4,  # the cooldown is 0.45 s
    planted={"Left": (0, 11), "Right": (2, 8)},
    # breakdown keys: the blade trails the hand into the cut, the right foot lifts on its way back
    extra={
        ("blade", 0): {1.5: -112.0},
        ("Right", "foot", 1): {9.5: -1.35}, ("Right", "foot", 2): {9.5: 0.14}, ("Right", "foot", 4): {9.5: 14.0},
    },
    # hips first, then chest; arm and blade follow
    lead={"hips": 0.35, "shift": 0.25, "chest": 0.2}, hold_ends=8, fast=(0, 4),
)
