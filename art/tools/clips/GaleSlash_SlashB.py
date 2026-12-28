"""GaleSlash_SlashB: one-handed cut, high right to low left, across the path of SlashA. Frame 0 is the end of SlashA's hold."""
from GaleSlash_SlashA import POSES as A

# The left foot never leaves its spot, it only pivots; the right foot lifts and stamps down again on the hit.
POSES = {
    0: ("0 end of A", A[8][1]),
    1: ("1 furthest back", dict(hips=(34, 6, 3), shift=(0.02, -0.42, -0.42), chest=(74, 14, 12), head=(10, 6, 0),
        Right=dict(arm=((100, -5), (128, 28)), foot=(-0.75, -1.65, 0.25, 2, -8)), blade=(174, 34), edge=(84, -8),
        Left=dict(arm=((-80, -36), (-28, 0)), foot=(0.7, -0.1, 0, -14, 14)))),
    2: ("2 HIT", dict(hips=(-4, 7, 0), shift=(0.0, -1.0, -0.3), chest=(4, 12, 2), head=(0, 5, 0),
        Right=dict(arm=((15, -42), (11, -9)), foot=(-0.75, -2.2, 0, 2, 0)), blade=(8, 4), edge=(-82, -50),
        Left=dict(arm=((-95, -45), (-45, 0)), foot=(0.7, -0.1, 0, -12, 32)))),
    3: ("3 blade stops", dict(hips=(-24, 7, -2), shift=(0.08, -1.3, -0.3), chest=(-60, 8, -6), head=(-6, 4, 0),
        Right=dict(arm=((-42, -34), (-66, -26)), foot=(-0.75, -2.2, 0, 2, 0)), blade=(-79, -11), edge=(-169, -65),
        Left=dict(arm=((-138, -42), (-88, -12)), foot=(0.7, -0.1, 0, -14, 40)))),
    8: ("8 end of hold", dict(hips=(-28, 8, -2), shift=(0.1, -1.36, -0.34), chest=(-67, 9, -8), head=(-6, 4, 0),
        Right=dict(arm=((-49, -38), (-73, -31)), foot=(-0.75, -2.2, 0, 2, 0)), blade=(-87, -17), edge=(-177, -65),
        Left=dict(arm=((-144, -42), (-94, -14)), foot=(0.7, -0.1, 0, -14, 43)))),
    11: ("11 recovered", A[11][1]),
}

CLIP = dict(
    technique="GaleSlash", clip="SlashB", poses=POSES,
    marker=("Fire", 2), instant=True, max_length=0.4,  # the cooldown is 0.45 s
    continues=("GaleSlash_SlashA", 8),
    planted={"Left": (0, 11), "Right": (2, 8)},
    extra={
        # the hand turns over early while the blade lifts, or the wrist breaks
        ("edge", 0): {0.25: 160.0, 0.5: 130.0}, ("blade", 0): {0.5: 125.0}, ("blade", 1): {0.25: -4.0, 0.5: 14.0},
        ("Right", "foot", 1): {9.5: -1.45}, ("Right", "foot", 2): {9.5: 0.16}, ("Right", "foot", 4): {9.5: 14.0},
    },
    lead={"hips": 0.35, "shift": 0.25, "chest": 0.2}, hold_ends=8, fast=(0, 4),
)
