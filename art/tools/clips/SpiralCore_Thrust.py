"""SpiralCore_Thrust: chest wound to the right, then the open right hand drives the sphere straight into the target."""

# The left foot never leaves its spot; the right foot steps through and lands on the hit.
POSES = {
    0: ("0 start, wound", dict(hips=(22, 2, 0), shift=(-0.12, 0.12, -0.24), chest=(44, 6, 4), head=(6, 4, 0),
        Right=dict(arm=((112, -34), (44, -2)), foot=(-0.75, -0.6, 0.12, 10, 12), hand=(-30, 0)),
        Left=dict(arm=((-6, -18), (8, 2)), foot=(0.7, -0.2, 0, -6, 0)))),
    1: ("1 furthest back", dict(hips=(32, 4, 0), shift=(-0.16, 0.2, -0.34), chest=(64, 8, 8), head=(6, 5, 0),
        Right=dict(arm=((134, -28), (68, 2)), foot=(-0.75, -0.95, 0.22, 8, -8), hand=(-35, 0)),
        Left=dict(arm=((2, -10), (14, 6)), foot=(0.7, -0.2, 0, -6, 4)))),
    3: ("3 HIT", dict(hips=(-24, 12, 0), shift=(0.04, -0.95, -0.46), chest=(-46, 20, -4), head=(-4, 8, 0),
        Right=dict(arm=((-4, -8), (3, 2)), foot=(-0.75, -1.95, 0, 2, 0), hand=(-55, 0)),
        Left=dict(arm=((-128, -40), (-62, -28)), foot=(0.7, -0.2, 0, -14, 42)))),
    14: ("14 end of hold", dict(hips=(-28, 13, 0), shift=(0.05, -1.03, -0.52), chest=(-52, 22, -6), head=(-4, 8, 0),
        Right=dict(arm=((-8, -5), (1, 5)), foot=(-0.75, -1.95, 0, 2, 0), hand=(-58, 0)),
        Left=dict(arm=((-134, -38), (-68, -26)), foot=(0.7, -0.2, 0, -14, 46)))),
    21: ("21 recovered", dict(hips=(-3, 1, 0), shift=(0.0, -0.15, -0.1), chest=(-6, 3, 0), head=(0, 2, 0),
        Right=dict(arm=((20, -70), (4, -34)), foot=(-0.75, -0.75, 0.06, 2, 8)),
        Left=dict(arm=((-40, -72), (-8, -36)), foot=(0.7, -0.2, 0, -8, 8)))),
}

CLIP = dict(
    technique="SpiralCore", clip="Thrust", poses=POSES, sword=False,
    marker=("Hit", 3), instant=True, max_length=2.0, planted={"Left": (0, 21), "Right": (3, 14)},
    extra={("Right", "foot", 1): {17.5: -1.4}, ("Right", "foot", 2): {17.5: 0.18}, ("Right", "foot", 4): {17.5: 14.0}},
    lead={"hips": 0.35, "shift": 0.25, "chest": 0.2}, hold_ends=14, fast=(0, 5), phone=(1, 3, 14),
)
