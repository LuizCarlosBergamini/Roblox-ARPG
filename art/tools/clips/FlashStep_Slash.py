"""FlashStep_Slash: rising one-handed cut, low left to high right. Frame 0 is the end of FlashStep_Dash."""
from FlashStep_Dash import POSES as DASH
from GaleSlash_SlashA import POSES as A

# The right foot lands with the hit; the left foot never leaves its spot, it only pivots.
POSES = {
    0: ("0 end of Dash", DASH[2][1]),
    1: ("1 HIT", dict(hips=(6, 14, 0), shift=(0.02, -1.1, -0.4), chest=(2, 22, 0), head=(0, 8, 0),
        Right=dict(arm=((14, -36), (0, -14)), foot=(-0.75, -2.1, 0, 3, 0)), blade=(-8, -6), edge=(82, 25),
        Left=dict(arm=((-78, -45), (-32, 8)), foot=(0.7, -0.1, 0, -14, 44)))),
    3: ("3 blade stops", dict(hips=(32, 7, 2), shift=(-0.06, -0.96, -0.44), chest=(70, 6, 6), head=(6, 5, 0),
        Right=dict(arm=((116, -4), (106, 10)), foot=(-0.75, -2.1, 0, 3, 0)), blade=(104, 26), edge=(194, 15),
        Left=dict(arm=((-96, -40), (-42, -4)), foot=(0.7, -0.1, 0, -14, 44)))),
    10: ("10 end of hold", dict(hips=(35, 8, 2), shift=(-0.07, -1.0, -0.49), chest=(76, 7, 8), head=(6, 5, 0),
        Right=dict(arm=((122, -2), (112, 13)), foot=(-0.75, -2.1, 0, 3, 0)), blade=(110, 30), edge=(200, 15),
        Left=dict(arm=((-99, -38), (-44, -4)), foot=(0.7, -0.1, 0, -13, 47)))),
    15: ("15 recovered", {**A[11][1], "Left": {**A[11][1]["Left"], "foot": (0.7, -0.1, 0, -8, 12)}}),
}

CLIP = dict(
    technique="FlashStep", clip="Slash", poses=POSES,
    marker=("Fire", 1), instant=True, max_length=1.5,  # the cooldown is 1.5 s
    continues=("FlashStep_Dash", 2),
    planted={"Left": (0, 15), "Right": (1, 10)},
    extra={("Right", "foot", 1): {0.5: -1.82, 12.5: -1.45}, ("Right", "foot", 2): {12.5: 0.18}, ("Right", "foot", 4): {12.5: 14.0}},
    lead={"hips": 0.3, "shift": 0.2, "chest": 0.15}, hold_ends=10, fast=(0, 4),
)
