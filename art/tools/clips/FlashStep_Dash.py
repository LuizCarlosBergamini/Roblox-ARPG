"""FlashStep_Dash: the body shoots forward, sword drawn back low across the left hip. It is the wind-up of FlashStep_Slash."""

# The left foot pushes off and stays down; the right foot flies forward.
POSES = {
    0: ("0 push off", dict(hips=(-14, 12, 0), shift=(0.08, -0.25, -0.4), chest=(-42, 24, -4), head=(-4, 2, 0),
        Right=dict(arm=((-28, -42), (-92, -22)), foot=(-0.75, -0.9, 0.1, 0, 12)), blade=(-142, -6), edge=(-52, 10),
        Left=dict(arm=((-72, -14), (-24, 14)), foot=(0.7, -0.1, 0, -20, 22)))),
    2: ("2 flying forward", dict(hips=(-22, 22, 0), shift=(0.1, -1.15, -0.32), chest=(-66, 36, -8), head=(-4, 6, 0),
        Right=dict(arm=((-44, -36), (-112, -16)), foot=(-0.75, -1.75, 0.2, 0, 14)), blade=(-160, -4), edge=(-70, 10),
        Left=dict(arm=((-98, -6), (-48, 20)), foot=(0.7, -0.1, 0, -22, 44)))),
}

CLIP = dict(
    technique="FlashStep", clip="Dash", poses=POSES,
    max_length=0.1,  # the hit of FlashStep_Slash lands 1 frame after this clip
    planted={"Left": (0, 2)}, lead={"hips": 0.2, "shift": 0.2}, hold_ends=2, fast=(0, 2), phone=(0, 2),
)
