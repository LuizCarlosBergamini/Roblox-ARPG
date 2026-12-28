"""CelestialCannon_Release: from the coil, hips and chest drive forward and both palms push the beam out."""
from CelestialCannon_ChargeLoop import POSES as LOOP

POSES = {
    0: ("0 = loop", LOOP[0][1]),
    1: ("1 furthest back", dict(hips=(-24, -4, 0), shift=(0.1, 0.38, -0.46), chest=(-42, -10, -6), head=(-4, 6, 0),
        Right=dict(arm=((4, -38), (-62, 18)), foot=(-0.72, -1.25, 0.18, 4, -6)),
        Left=dict(arm=((-40, -20), (20, 10)), foot=(0.72, 0.1, 0, -26, 6)))),
    3: ("3 FIRE", dict(hips=(4, 12, 0), shift=(0, -0.72, -0.5), chest=(2, 24, 0), head=(0, 10, 0),
        Right=dict(arm=((-6, -8), (-24, 2)), foot=(-0.72, -1.75, 0, 3, 0)),
        Left=dict(arm=((6, -12), (24, -2)), foot=(0.72, 0.1, 0, -12, 40)))),
    15: ("15 end of hold", dict(hips=(3, 9, 0), shift=(0, -0.62, -0.5), chest=(0, 17, 0), head=(0, 9, 0),
        Right=dict(arm=((-4, -4), (-26, 7)), foot=(-0.72, -1.75, 0, 3, 0)),
        Left=dict(arm=((4, -8), (26, 3)), foot=(0.72, 0.1, 0, -13, 34)))),
    21: ("21 recovered", dict(hips=(0, 1, 0), shift=(0, -0.08, -0.1), chest=(0, 3, 0), head=(0, 2, 0),
        Right=dict(arm=((20, -72), (4, -36)), foot=(-0.72, -0.7, 0.05, 3, 8)),
        Left=dict(arm=((-20, -72), (-4, -36)), foot=(0.72, 0.1, 0, -10, 8)))),
}

CLIP = dict(
    technique="CelestialCannon", clip="Release", poses=POSES, sword=False,
    marker=("Fire", 3), instant=True, max_length=3.0, continues=("CelestialCannon_ChargeLoop", 24),
    planted={"Left": (0, 21), "Right": (3, 15)},
    extra={("Right", "foot", 1): {18: -1.2}, ("Right", "foot", 2): {18: 0.16}, ("Right", "foot", 4): {18: 14.0}},
    lead={"hips": 0.35, "shift": 0.25, "chest": 0.2}, hold_ends=15, fast=(0, 5), phone=(1, 3, 15),
)
