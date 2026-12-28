"""PhantomEcho_SummonCast: the hands clap in front of the chest, then sweep wide open while the chest lifts."""


def both(upper, fore):
    """The same arm on both sides, written for the right one."""
    return dict(arm=(upper, fore)), dict(arm=((-upper[0], upper[1]), (-fore[0], fore[1])))


def pose(hips, shift, chest, head, upper, fore, right_heel=0, left_heel=0):
    right, left = both(upper, fore)
    right["foot"], left["foot"] = (-0.68, 0.0, 0, 12, right_heel), (0.68, -0.75, 0, -8, left_heel)
    return dict(hips=hips, shift=shift, chest=chest, head=head, Right=right, Left=left)


POSES = {
    0: ("0 hands apart", pose((6, 0, 0), (0, 0.0, -0.18), (8, -6, 0), (2, 2, 0), (58, -22), (12, 8))),
    1: ("1 widest", pose((8, -2, 0), (0, 0.12, -0.14), (12, -14, 0), (2, -4, 0), (82, -8), (34, 16))),
    3: ("3 CLAP", pose((0, 10, 0), (0, -0.38, -0.5), (0, 22, 0), (0, 14, 0), (-10, -24), (-49, 4), 22)),
    7: ("7 thrown open", pose((-4, -2, 0), (0, -0.3, -0.16), (-6, -14, 0), (0, -8, 0), (76, 4), (62, 34), 14)),
    13: ("13 end of hold", pose((-5, -3, 0), (0, -0.34, -0.12), (-8, -18, 0), (0, -10, 0), (80, 9), (68, 40), 16)),
    18: ("18 recovered", pose((2, 0, 0), (0, -0.2, -0.08), (2, 1, 0), (0, 1, 0), (32, -72), (8, -34), 4)),
}

CLIP = dict(
    technique="PhantomEcho", clip="SummonCast", poses=POSES, sword=False,
    marker=("Fire", 3), instant=True, max_length=1.0, planted={"Left": (0, 18), "Right": (0, 18)},
    lead={"hips": 0.3, "shift": 0.3, "chest": 0.2}, hold_ends=13, fast=(0, 7), phone=(1, 3, 7),
)
