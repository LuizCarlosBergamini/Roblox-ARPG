"""Preview only: FlashStep_Dash and FlashStep_Slash joined. Nothing in the game uses it."""
from FlashStep_Dash import CLIP as D
from FlashStep_Slash import CLIP as S

N = max(D["poses"])
POSES = {f: (("Dash " if f < N else "Slash ") + t, p) for f, (t, p) in D["poses"].items()}
POSES[N] = ("Slash " + S["poses"][0][0], S["poses"][0][1])
POSES.update({f + N: ("Slash " + t, p) for f, (t, p) in S["poses"].items() if f})
POSES = {f: (t.replace("Slash 0 end of Dash", "Dash 2 = Slash 0"), p) for f, (t, p) in POSES.items()}

CLIP = dict(
    technique="FlashStep", clip="DashSlash", poses=POSES, marker=("Fire", N + 1), instant=True,
    planted={"Left": (0, N + 15), "Right": (N + 1, N + 10)},
    extra={k: {f + N: v for f, v in e.items()} for k, e in S["extra"].items()},
    lead=S["lead"], hold_ends=S["hold_ends"] + N, fast=(0, N + 4), phone=(0, N, N + 1, N + 3),
)
