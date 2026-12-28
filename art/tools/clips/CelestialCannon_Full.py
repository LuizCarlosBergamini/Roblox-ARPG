"""Preview only: CelestialCannon_ChargeStart, one ChargeLoop and Release joined. Nothing in the game uses it."""
from CelestialCannon_ChargeLoop import CLIP as L
from CelestialCannon_ChargeStart import CLIP as S
from CelestialCannon_Release import CLIP as R

A = max(S["poses"])
B = A + max(L["poses"])
POSES = {f: ("Start " + t, p) for f, (t, p) in S["poses"].items()}
POSES.update({f + A: ("Loop " + t, p) for f, (t, p) in L["poses"].items()})
POSES.update({f + B: ("Release " + t, p) for f, (t, p) in R["poses"].items()})

CLIP = dict(
    technique="CelestialCannon", clip="Full", poses=POSES, sword=False, marker=("Fire", B + 3),
    planted={"Left": (0, B + 21), "Right": (B + 3, B + 15)},
    extra={k: {f + B: v for f, v in e.items()} for k, e in R["extra"].items()},
    fast=(B, B + 5), phone=(A, B + 1, B + 3),
)
