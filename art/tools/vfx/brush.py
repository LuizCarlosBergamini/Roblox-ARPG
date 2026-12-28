"""Painted brush textures shared by the technique effects.

Each texture holds 4 stages: 0 half drawn, 1 full flash, 2 torn, 3 wisps. The game steps through them, so a stroke
breaks up instead of only fading. Three layers with the same shape: ink (dark edge), mid (element colour), core (white).
"""
import numpy as np

LAYERS = ("ink", "mid", "core")
# how much each layer grows (+) or shrinks (-) the stroke, per stage
GROW = {"ink": (0.36, 0.36, 0.26, 0.14), "mid": (0, 0, 0, 0), "core": (-0.34, -0.26, -0.75, -9)}


def noise(rng, u, v, nu, nv):
    g = rng.random((nv + 2, nu + 2))
    x, y = np.clip(u, 0, 1) * nu, np.clip(v, 0, 1) * nv
    i, j = x.astype(int), y.astype(int)
    fx, fy = (t * t * (3 - 2 * t) for t in (x - i, y - j))
    return (g[j, i] * (1 - fx) + g[j, i + 1] * fx) * (1 - fy) + (g[j + 1, i] * (1 - fx) + g[j + 1, i + 1] * fx) * fy


def cut(field, soft):
    return np.clip(field / soft + 0.5, 0, 1)


def stroke(seed=4, w=512, h=128):
    """u runs from the tail (0) to the head (1). Returns {layer: alpha, stages stacked, stage 0 first}."""
    rng = np.random.default_rng(seed)
    u, v = np.meshgrid((np.arange(w) + 0.5) / w, (np.arange(h) + 0.5) / h)
    hair = 0.65 * noise(rng, u, v, 4, 13) + 0.35 * noise(rng, u, v, 9, 30)
    body = 1.5 * (1 - np.abs(2 * v - 1)) - 0.2
    out = {k: [] for k in LAYERS}
    for stage, (rag, worn, reach) in enumerate(((1.5, 0.05, 0.62), (1.5, 0.05, 1.0), (2.7, 0.55, 1.0), (3.2, 1.1, 1.0))):
        ends = np.minimum(u / 0.45, np.maximum(0, reach - u) / 0.10)
        f = np.minimum(body, 0.9) + (hair - 0.5) * rag - worn - 1.5 * np.clip(1 - ends, 0, 1) ** 1.5
        border = np.minimum(np.minimum(u, 1 - u) * w, np.minimum(v, 1 - v) * h)
        for k in LAYERS:
            out[k].append(cut(f + GROW[k][stage], 0.14) * np.clip(border / 3, 0, 1))
    return {k: np.concatenate(a, 0) for k, a in out.items()}


def star(seed=9, n=256):
    """Impact burst with uneven spikes, 4 stages stacked."""
    rng = np.random.default_rng(seed)
    x, y = np.meshgrid(*[np.linspace(-1, 1, n)] * 2)
    r, a = np.hypot(x, y), np.arctan2(y, x)
    spikes = [(np.radians(k * 45 + rng.uniform(-11, 11)), rng.uniform(0.62, 0.97) if k % 2 else rng.uniform(0.4, 0.6), rng.uniform(0.10, 0.16)) for k in range(8)]
    out = {k: [] for k in LAYERS}
    for stage, (size, hole) in enumerate(((0.62, 0), (1.0, 0), (1.0, 0.42), (1.0, 0.72))):
        f = np.full_like(r, -9.0)
        for ang, length, width in spikes:
            d = np.abs((a - ang + np.pi) % (2 * np.pi) - np.pi)
            along, off = r * np.cos(d), r * np.sin(d)
            f = np.maximum(f, np.where(d < 1.5, (width * (1 - along / (length * size)) - off) * 9, -9))
        if hole:
            f = np.minimum(f, (r - hole) * 6)
        for k in LAYERS:
            out[k].append(cut(f + GROW[k][stage] * 1.1, 0.14) * np.clip((1 - np.maximum(abs(x), abs(y))) * n / 6, 0, 1))
    return {k: np.concatenate(v, 0) for k, v in out.items()}


def puff(seed=21, n=256):
    """Painted dust cloud, 4 stages stacked: small, full, hollow, crumbs."""
    rng = np.random.default_rng(seed)
    x, y = np.meshgrid(*[np.linspace(-1, 1, n)] * 2)
    blobs = [(0.42 * np.cos(a) * 1.15, 0.36 * np.sin(a), rng.uniform(0.27, 0.42)) for a in np.linspace(0, 2 * np.pi, 7)[:-1] + rng.uniform(-0.3, 0.3, 6)] + [(0, 0, 0.45)]
    grain = noise(rng, (x + 1) / 2, (y + 1) / 2, 7, 7)
    out = {k: [] for k in LAYERS}
    for size, hole in ((0.6, None), (1.0, None), (1.05, 0.62), (1.1, 0.95)):
        f = np.max([(r * size - np.hypot(x - a * size, y - c * size)) * 7 for a, c, r in blobs], 0)
        if hole:  # eaten away from the upper right, like a crescent
            f = np.minimum(f, (np.hypot(x - 0.28, y - 0.3) - hole + (grain - 0.5) * 0.5) * 7)
        for k, grow in (("ink", 0.36), ("mid", 0.0), ("core", -0.55)):
            g = f + grow if k != "core" else np.minimum(f + grow, (y + 0.35 + 0.25 * x) * 5)  # shadow tone stays below
            out[k].append(cut(g, 0.14) * np.clip((1 - np.maximum(abs(x), abs(y))) * n / 6, 0, 1))
    return {k: np.concatenate(v, 0) for k, v in out.items()}
