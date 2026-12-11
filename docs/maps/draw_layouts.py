"""Draws the Act 1 layout candidates to scale (1 SVG unit = 1 stud) and checks the map rules.

Run: python docs/maps/draw_layouts.py
Writes act1-layout-a/b/c.svg and the approved layout's JSON next to this file. Coordinates are studs: x to the right, y down
(Roblox X and Z). The approved layout's coordinates are what the Studio greybox is built from.
"""
import json
import math
import os

HERE = os.path.dirname(os.path.abspath(__file__))
WALK = 16
ARENA_R = 50
BOSS_BACK = 15  # the boss stands this far behind the arena centre

# Pack contents by type: G = Grunt, S = Spitter, K = Skitter.
PACKS = {
    1: "3G", 2: "2G 2S", 3: "5K", 4: "2G 1S", 5: "4K",
    6: "3G 1S", 7: "5K", 8: "2G 2S", 9: "2G 2K", 10: "1G 3S",
    11: "3G 2S", 12: "4K 1S", 13: "2G 2S", 14: "3G", 15: "2G 2K",
}

# main: node ids in walking order. extra: other walkable links. width: studs.
# P<n> = pack, C<n> = checkpoint at the start of area n, AE = respawn outside the gate.
LAYOUTS = {
    "a": {
        "title": "A - The Old Road",
        "scale": 0.88,
        "nodes": {
            "START": (40, 660), "P1": (130, 640), "P2": (215, 690), "P3": (300, 640), "C2": (380, 600),
            "P4": (150, 540), "P5": (240, 790),
            "P6": (430, 520), "P7": (350, 450), "P8": (420, 370), "C3": (510, 330),
            "P9": (530, 560), "P10": (250, 400),
            "P11": (590, 270), "P12": (530, 190), "P13": (610, 120), "AE": (690, 90),
            "P14": (690, 300), "P15": (430, 150),
        },
        "main": ["START", "P1", "P2", "P3", "C2", "P6", "P7", "P8", "C3", "P11", "P12", "P13", "AE"],
        "extra": [("P1", "P4"), ("P2", "P5"), ("P6", "P9"), ("P7", "P10"), ("P11", "P14"), ("P12", "P15")],
        "width": {1: 34, 2: 30, 3: 28},
        "room": {1: 30, 2: 28, 3: 26},
        "rocks": [],
    },
    "b": {
        "title": "B - Three Rings",
        "scale": 0.75,
        "nodes": {
            "START": (40, 650), "F1": (110, 645), "P1": (170, 560), "P2": (270, 550), "P3": (170, 730),
            "P4": (280, 740), "P5": (350, 650), "C2": (430, 640),
            "F2": (490, 590), "P6": (590, 580), "P7": (620, 480), "P8": (430, 500), "P9": (470, 400),
            "P10": (565, 375), "C3": (600, 295),
            "F3": (570, 240), "P11": (470, 235), "P12": (430, 135), "P13": (680, 215), "P14": (660, 110),
            "P15": (545, 70), "AE": (545, -15),
        },
        "main": ["START", "F1", "P1", "P2", "P5", "C2", "F2", "P6", "P7", "P10", "C3", "F3", "P11", "P12", "P15", "AE"],
        "extra": [("F1", "P3"), ("P3", "P4"), ("P4", "P5"), ("F2", "P8"), ("P8", "P9"), ("P9", "P10"),
                  ("F3", "P13"), ("P13", "P14"), ("P14", "P15")],
        "width": {1: 34, 2: 30, 3: 28},
        "room": {1: 30, 2: 28, 3: 26},
        "rocks": [],
    },
    "c": {
        "title": "C - Grounds, Grove, Stair",
        "scale": 0.86,
        "nodes": {
            "START": (40, 625), "P1": (140, 600), "P2": (240, 540), "P3": (330, 610), "C2": (425, 560),
            "P4": (145, 490), "P5": (235, 690),
            "P6": (505, 510), "P7": (470, 410), "P8": (560, 355), "C3": (645, 310),
            "P9": (620, 470), "P10": (370, 375),
            "P11": (710, 230), "P12": (610, 190), "P13": (690, 110), "AE": (610, 60),
            "P14": (815, 250), "P15": (515, 215),
        },
        "main": ["START", "P1", "P2", "P3", "C2", "P6", "P7", "P8", "C3", "P11", "P12", "P13", "AE"],
        "extra": [("P1", "P4"), ("P4", "P2"), ("P1", "P5"), ("P5", "P3"), ("P2", "P5"),
                  ("P6", "P9"), ("P9", "P8"), ("P7", "P10"), ("P11", "P14"), ("P12", "P15")],
        # Area 1 is one open ground: very wide links that merge, with ruins standing inside it.
        "width": {1: 78, 2: 28, 3: 24},
        "room": {1: 56, 2: 28, 3: 26},
        "rocks": [(190, 595, 13), (285, 600, 12), (190, 515, 10), (180, 655, 10)],
    },
}

AREA_NAMES = {1: "1 Dojo grounds", 2: "2 Bamboo forest", 3: "3 Mountain shrine"}
AREA_LEVELS = {1: "monsters lv 1-2", 2: "monsters lv 3-4", 3: "monsters lv 5-6"}
FLOOR = {1: "#d9c9a3", 2: "#b5d1a0", 3: "#c3c8da"}
EDGE = {1: "#8c7648", 2: "#557a3f", 3: "#666f94"}


def area_of(node):
    if node.startswith("P"):
        return (int(node[1:]) - 1) // 5 + 1
    return {"START": 1, "F1": 1, "C2": 2, "F2": 2, "C3": 3, "F3": 3, "AE": 3}[node]


def build(layout):
    s = layout["scale"]
    nodes = {k: (x * s, y * s) for k, (x, y) in layout["nodes"].items()}
    # The arena sits straight ahead of the last walking step; AE is 14 studs outside the gate.
    ax, ay = nodes[layout["main"][-2]]
    bx, by = nodes["AE"]
    d = math.hypot(bx - ax, by - ay)
    ux, uy = (bx - ax) / d, (by - ay) / d
    gate = (bx + ux * 14, by + uy * 14)
    arena = (gate[0] + ux * ARENA_R, gate[1] + uy * ARENA_R)
    boss = (arena[0] + ux * BOSS_BACK, arena[1] + uy * BOSS_BACK)
    return nodes, (ux, uy), gate, arena, boss


def segment_distance(p, a, b):
    dx, dy = b[0] - a[0], b[1] - a[1]
    t = max(0, min(1, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / (dx * dx + dy * dy)))
    return math.hypot(p[0] - a[0] - t * dx, p[1] - a[1] - t * dy)


def check(key, layout):
    nodes, _, gate, arena, boss = build(layout)
    main = layout["main"]
    length = sum(math.dist(nodes[a], nodes[b]) for a, b in zip(main, main[1:]))
    per_area = {1: 0.0, 2: 0.0, 3: 0.0}
    for a, b in zip(main, main[1:]):
        per_area[area_of(a)] += math.dist(nodes[a], nodes[b])
    packs = [n for n in nodes if n.startswith("P")]
    pairs = sorted((math.dist(nodes[a], nodes[b]), a, b) for i, a in enumerate(packs) for b in packs[i + 1:])
    safe = [n for n in nodes if n.startswith("C") or n in ("START", "AE")]
    rest = sorted((math.dist(nodes[a], nodes[b]), a, b) for a in safe for b in packs)
    problems = []
    if not 900 <= length <= 1100:
        problems.append(f"main path {length:.0f} outside 900-1100")
    if pairs[0][0] < 70:
        problems.append(f"packs {pairs[0][1]}-{pairs[0][2]} only {pairs[0][0]:.0f} apart")
    if rest[0][0] < 50:
        problems.append(f"{rest[0][1]} only {rest[0][0]:.0f} from {rest[0][2]}")
    if math.dist(gate, boss) <= 60:
        problems.append("boss reachable from the gate")
    for n in packs:
        if math.dist(nodes[n], arena) < ARENA_R + 30:
            problems.append(f"{n} too close to the arena")
    edges = list(zip(main, main[1:])) + layout["extra"]
    for a, b in edges:  # the arena must not sit on top of another path
        if "AE" not in (a, b) and segment_distance(arena, nodes[a], nodes[b]) < ARENA_R + 20:
            problems.append(f"path {a}-{b} touches the arena")
    monsters = sum(int(part[0]) for text in PACKS.values() for part in text.split())
    on_main = [n for n in main if n.startswith("P")]
    stats = {
        "length": length, "walk": length / WALK, "per_area": per_area, "monsters": monsters,
        "main_packs": len(on_main), "min_pack": pairs[0][0], "min_rest": rest[0][0],
    }
    areas = " / ".join(f"{v:.0f}" for v in per_area.values())
    print(f"{key.upper()}: main {length:.0f} studs ({length / WALK:.0f} s; {areas}), {monsters} monsters, "
          f"{len(on_main)}/15 packs on the main path, closest packs {pairs[0][0]:.0f}, "
          f"closest rest point {rest[0][0]:.0f} -> {'OK' if not problems else problems}")
    return stats


def svg(layout, stats):
    nodes, (ux, uy), gate, arena, boss = build(layout)
    main = layout["main"]
    main_edges = list(zip(main, main[1:]))
    edges = main_edges + layout["extra"]
    xs = [p[0] for p in nodes.values()] + [arena[0] - ARENA_R, arena[0] + ARENA_R]
    ys = [p[1] for p in nodes.values()] + [arena[1] - ARENA_R, arena[1] + ARENA_R]
    pad = 60
    x0, y0 = min(xs) - pad, min(ys) - pad - 34
    w, h = max(xs) + pad - x0, max(ys) + pad + 62 - y0
    o = [f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{x0:.0f} {y0:.0f} {w:.0f} {h:.0f}" '
         f'font-family="Segoe UI, Arial, sans-serif" role="img" aria-label="{layout["title"]}">',
         f'<rect x="{x0:.0f}" y="{y0:.0f}" width="{w:.0f}" height="{h:.0f}" fill="#f7f8f6"/>']

    def text(x, y, value, size=11, weight=400, fill="#22282b", anchor="middle"):
        # Light halo so the dashed path never hides a label.
        halo = "" if fill == "#ffffff" else ' stroke="#f7f8f6" stroke-width="3" paint-order="stroke"'
        o.append(f'<text x="{x:.1f}" y="{y:.1f}" font-size="{size}" font-weight="{weight}" fill="{fill}" '
                 f'text-anchor="{anchor}"{halo}>{value}</text>')

    # Floor: the outline pass first, then the fill pass, so touching pieces merge into one shape.
    for grow, colors in ((5, EDGE), (0, FLOOR)):
        for a, b in edges:
            area = area_of(a)
            (xa, ya), (xb, yb) = nodes[a], nodes[b]
            o.append(f'<line x1="{xa:.1f}" y1="{ya:.1f}" x2="{xb:.1f}" y2="{yb:.1f}" stroke="{colors[area]}" '
                     f'stroke-width="{layout["width"][area] + grow}" stroke-linecap="round"/>')
        for n, (x, y) in nodes.items():
            area = area_of(n)
            r = layout["room"][area] if n.startswith("P") else layout["width"][area] / 2 if n[0] == "F" else 20
            o.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r + grow / 2}" fill="{colors[area]}"/>')
        o.append(f'<line x1="{nodes["AE"][0]:.1f}" y1="{nodes["AE"][1]:.1f}" x2="{arena[0]:.1f}" y2="{arena[1]:.1f}" '
                 f'stroke="{colors[3]}" stroke-width="{24 + grow}"/>')
        o.append(f'<circle cx="{arena[0]:.1f}" cy="{arena[1]:.1f}" r="{ARENA_R + grow / 2}" fill="{colors[3]}"/>')
    s = layout["scale"]
    for x, y, r in layout["rocks"]:
        o.append(f'<rect x="{x * s - r:.1f}" y="{y * s - r * .7:.1f}" width="{2 * r}" height="{1.4 * r:.1f}" '
                 f'fill="#8c7648"/>')

    points = " ".join(f"{nodes[n][0]:.1f},{nodes[n][1]:.1f}" for n in main)
    o.append(f'<polyline points="{points} {gate[0]:.1f},{gate[1]:.1f}" fill="none" stroke="#22282b" '
             f'stroke-width="2.5" stroke-dasharray="7 6"/>')

    for n, (x, y) in nodes.items():
        if n.startswith("P"):
            optional = n not in main
            fill = "#8a4fb0" if optional else "#b8322a"
            o.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="10" fill="{fill}"/>')
            text(x, y + 4, n[1:], 11, 700, "#ffffff")
            text(x, y + 21, PACKS[int(n[1:])], 9.5, 600)
        elif n[0] == "C" or n == "AE":
            o.append(f'<rect x="{x - 8:.1f}" y="{y - 8:.1f}" width="16" height="16" fill="#1672a8" '
                     f'transform="rotate(45 {x:.1f} {y:.1f})"/>')
    sx, sy = nodes["START"]
    o.append(f'<circle cx="{sx:.1f}" cy="{sy:.1f}" r="11" fill="#1f7a4d"/>')
    text(sx, sy + 4, "S", 11, 700, "#ffffff")
    px, py = -uy, ux
    o.append(f'<line x1="{gate[0] - px * 15:.1f}" y1="{gate[1] - py * 15:.1f}" x2="{gate[0] + px * 15:.1f}" '
             f'y2="{gate[1] + py * 15:.1f}" stroke="#22282b" stroke-width="6"/>')
    o.append(f'<circle cx="{boss[0]:.1f}" cy="{boss[1]:.1f}" r="14" fill="#22282b"/>')
    text(boss[0], boss[1] + 4, "B", 13, 700, "#ffffff")
    text(arena[0] - ux * 22, arena[1] - uy * 22 + 4, "Arena", 11, 700)

    text(x0 + 20, y0 + 30, layout["title"], 20, 700, anchor="start")
    text(x0 + 20, y0 + 48, f'Main path {stats["length"]:.0f} studs, {stats["walk"]:.0f} s of walking', 12,
         anchor="start")
    for area in (1, 2, 3):
        y = y0 + 68 + (area - 1) * 18
        o.append(f'<rect x="{x0 + 20:.1f}" y="{y - 10:.1f}" width="13" height="13" fill="{FLOOR[area]}" '
                 f'stroke="{EDGE[area]}" stroke-width="1.5"/>')
        text(x0 + 39, y + 1, f"{AREA_NAMES[area]}, {AREA_LEVELS[area]}", 12, anchor="start")

    by = y0 + h - 18
    items = [("#1f7a4d", "Start"), ("#b8322a", "Pack on main path"), ("#8a4fb0", "Optional pack"),
             ("#1672a8", "Checkpoint"), ("#22282b", "Boss")]
    x = x0 + 20
    for color, label in items:
        o.append(f'<circle cx="{x + 6:.1f}" cy="{by - 4:.1f}" r="6" fill="{color}"/>')
        text(x + 17, by, label, 11, anchor="start")
        x += 34 + len(label) * 6
    o.append(f'<line x1="{x0 + 20:.1f}" y1="{by - 24:.1f}" x2="{x0 + 120:.1f}" y2="{by - 24:.1f}" '
             f'stroke="#22282b" stroke-width="2.5"/>')
    text(x0 + 128, by - 20, "100 studs (6 s of walking)", 11, anchor="start")
    o.append("</svg>")
    return "\n".join(o)


APPROVED = "c"


def export(layout):
    """Coordinates for the Studio greybox, in studs, with the spawn at the origin."""
    nodes, (ux, uy), gate, arena, boss = build(layout)
    ox, oy = nodes["START"]

    def at(p):
        return {"x": round(p[0] - ox, 1), "z": round(p[1] - oy, 1)}

    main = layout["main"]
    links = list(zip(main, main[1:])) + layout["extra"]
    s = layout["scale"]
    return {
        "layout": layout["title"],
        "spawn": at(nodes["START"]),
        "checkpoints": {n: at(nodes[n]) for n in ("C2", "C3")},
        "arenaEntrance": at(nodes["AE"]),
        "packs": {n: {**at(nodes[n]), "area": area_of(n), "monsters": PACKS[int(n[1:])], "optional": n not in main,
                      "roomRadius": layout["room"][area_of(n)]} for n in nodes if n.startswith("P")},
        "links": [{"from": a, "to": b, "width": layout["width"][area_of(a)], "main": (a, b) in zip(main, main[1:])}
                  for a, b in links],
        "gate": {**at(gate), "facing": {"x": round(ux, 3), "z": round(uy, 3)}, "width": 30},
        "arena": {**at(arena), "radius": ARENA_R},
        "bossSpawn": at(boss),
        "ruins": [{**at((x * s, y * s)), "width": 2 * r, "depth": round(1.4 * r, 1)} for x, y, r in layout["rocks"]],
    }


if __name__ == "__main__":
    for key, layout in LAYOUTS.items():
        stats = check(key, layout)
        with open(os.path.join(HERE, f"act1-layout-{key}.svg"), "w", encoding="utf-8") as f:
            f.write(svg(layout, stats))
    with open(os.path.join(HERE, f"act1-layout-{APPROVED}.json"), "w", encoding="utf-8") as f:
        json.dump(export(LAYOUTS[APPROVED]), f, indent=2)
        f.write("\n")
