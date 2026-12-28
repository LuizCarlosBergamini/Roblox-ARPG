"""CelestialCannon_ChargeStart: weight drops back, chest turns away, the palms come up facing each other at chest height."""
from CelestialCannon_ChargeLoop import POSES as LOOP

POSES = {
    0: ("0 hands come up", dict(hips=(-6, 2, 0), shift=(0.02, 0.0, -0.12), chest=(-12, 6, 0), head=(-2, 3, 0),
        Right=dict(arm=((26, -76), (2, -48)), foot=(-0.72, -0.8, 0.08, 4, 8)),
        Left=dict(arm=((-26, -78), (-4, -50)), foot=(0.72, 0.1, 0, -20, 0)))),
    7: ("7 coiled = loop", LOOP[0][1]),
}

CLIP = dict(
    technique="CelestialCannon", clip="ChargeStart", poses=POSES, sword=False,
    max_length=0.25,  # charge.minTime: the earliest release never cuts it
    planted={"Left": (0, 7)}, lead={"hips": 0.4, "shift": 0.3}, hold_ends=7, phone=(0, 7),
)
