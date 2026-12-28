"""CelestialCannon_ChargeLoop: the coiled pose while the orb grows between the palms. Slow drift, small tremble."""


def coil(d=0.0, t=0.0):
    """d = how much deeper the coil is (0 to 1), t = tremble in degrees."""
    return dict(hips=(-20 - 2 * d, -2, 0), shift=(0.08, 0.34 + 0.1 * d, -0.42 - 0.1 * d), chest=(-34 - 9 * d + t, -6 - 3 * d, -4), head=(-4, 6 + 2 * d, 0),
                Right=dict(arm=((2 - 2 * d + t, -30), (-56 + t, 12 + 3 * d)), foot=(-0.72, -1.15, 0, 6, 0)),
                Left=dict(arm=((-40, -20 + t), (20, 10 + t)), foot=(0.72, 0.1, 0, -26, 0)))


POSES = {
    0: ("0 coiled", coil()),
    5: ("5", coil(0.5, 2.5)),
    8: ("8", coil(0.8, -2.5)),
    12: ("12 deepest", coil(1.0, 2.0)),
    16: ("16", coil(0.8, -2.5)),
    20: ("20", coil(0.35, 2.5)),
    24: ("24 = 0", coil()),
}

CLIP = dict(
    technique="CelestialCannon", clip="ChargeLoop", poses=POSES, sword=False, loop=True,
    planted={"Left": (0, 24), "Right": (0, 24)}, phone=(0, 12),
)
