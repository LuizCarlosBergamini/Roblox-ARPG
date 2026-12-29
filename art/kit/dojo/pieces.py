"""Indoor dojo kit, first batch. All designs are our own; no symbols or text on anything.

SPEC is the brief for each piece: size = (width X, depth Y, height Z) in studs without the outline, which the
checks hold the mesh to. Origin is at the bottom centre. Walls run along X and are one 16-stud module.
`low` pieces may stand on the camera side, so they must stay under 4 studs.
"""

import random

from mesh import Piece

PROP_LINE = 0.14  # outline on props; floors have none (ARTSTYLE §3: environment thinner than characters)

SPEC = {
    "Floor_Planks_A": {"size": (64, 64, 1), "triangles": 1500, "low": True, "collide": "box"},
    "Wall_Screen_Tall": {"size": (16, 1.6, 10), "triangles": 700, "low": False, "collide": "box"},
    "Wall_Rail_Low": {"size": (16, 1.6, 3.2), "triangles": 500, "low": True, "collide": "box"},
    "Post_Wood_Tall": {"size": (2.4, 2.4, 11), "triangles": 300, "low": False, "collide": "box"},
    "Post_Wood_Low": {"size": (2.4, 2.4, 3.8), "triangles": 300, "low": True, "collide": "box"},
    "Training_Post": {"size": (3.2, 3.2, 3.7), "triangles": 600, "low": True, "collide": "box"},
    "Staff_Rack": {"size": (6, 2.4, 3.8), "triangles": 600, "low": True, "collide": "box"},
    "Floor_Lamp": {"size": (2, 2, 3.4), "triangles": 350, "low": True, "collide": "none"},
}


def floor_planks(seed=1):
    """64 x 64 board floor with a darker border; top surface at z = 0 once placed (origin at the bottom)."""
    piece = Piece("Floor_Planks_A")
    rng = random.Random(seed)
    piece.box((0, 0, 0.35), (64, 64, 0.7), "wood_dark")
    rows, width = 12, 60 / 12
    for row in range(rows):
        x = -30 + width * (row + 0.5)
        y = -30.0
        length = rng.choice((15, 20, 25))
        while y < 30:
            end = min(y + length, 30)
            if 30 - end < 8:
                end = 30
            color = rng.choice(("plank_light", "plank_light", "plank_mid"))
            piece.box((x, (y + end) / 2, 0.85), (width - 0.25, end - y - 0.25, 0.3), color)
            y, length = end, rng.choice((15, 20, 25))
    for sign in (-1, 1):
        piece.box((sign * 31, 0, 0.85), (2, 64, 0.3), "wood")
        piece.box((0, sign * 31, 0.85), (60, 2, 0.3), "wood")
    return piece


def wall_screen_tall():
    """Sliding paper screens in a wooden frame: the far-side wall."""
    piece = Piece("Wall_Screen_Tall")
    piece.box((0, 0, 0.6), (16, 1.6, 1.2), "wood_dark", bevel=0.15, outline=PROP_LINE)
    piece.box((0, 0, 9.4), (16, 1.6, 1.2), "wood_dark", bevel=0.15, outline=PROP_LINE)
    for x in (-7.5, 0, 7.5):
        piece.box((x, 0, 5), (1, 1.2, 7.6), "wood", outline=PROP_LINE)
    for x in (-3.75, 3.75):
        piece.box((x, 0.1, 5), (6.5, 0.4, 7.6), "paper")
        for z in (3.4, 6.6):
            piece.box((x, -0.2, z), (6.5, 0.2, 0.25), "wood")
        piece.box((x, -0.22, 5), (0.25, 0.2, 7.6), "wood")
    return piece


def wall_rail_low():
    """Low plank wall for the camera side."""
    piece = Piece("Wall_Rail_Low")
    piece.box((0, 0, 0.4), (16, 1.4, 0.8), "wood_dark", bevel=0.1, outline=PROP_LINE)
    for index in range(8):
        piece.box((-7 + index * 2, 0, 1.7), (1.85, 0.8, 1.8), "wood", outline=PROP_LINE / 2)
    piece.box((0, 0, 2.85), (16, 1.6, 0.7), "wood_dark", bevel=0.2, outline=PROP_LINE)
    return piece


def post(name, height):
    piece = Piece(name)
    piece.box((0, 0, 0.3), (2.4, 2.4, 0.6), "stone", bevel=0.15, outline=PROP_LINE)
    piece.box((0, 0, height / 2), (1.6, 1.6, height - 1.0), "wood_dark", bevel=0.25, outline=PROP_LINE)
    piece.box((0, 0, height - 0.25), (2.1, 2.1, 0.5), "wood", bevel=0.12, outline=PROP_LINE)
    return piece


def training_post():
    piece = Piece("Training_Post")
    piece.prism((0, 0, 0.2), 1.6, 0.4, "wood_dark", sides=8, outline=PROP_LINE)
    piece.prism((0, 0, 1.95), 0.55, 3.3, "wood", sides=8, outline=PROP_LINE)
    piece.prism((0, 0, 2.35), 0.85, 1.6, "straw", sides=8, outline=PROP_LINE)
    for z in (1.8, 2.9):
        piece.prism((0, 0, z), 0.95, 0.22, "cloth", sides=8, outline=PROP_LINE / 2)
    return piece


def staff_rack():
    piece = Piece("Staff_Rack")
    for x in (-2.7, 2.7):
        piece.box((x, 0, 0.25), (0.6, 2.4, 0.5), "wood_dark", bevel=0.1, outline=PROP_LINE)
        piece.box((x, 0, 1.6), (0.5, 0.6, 2.8), "wood_dark", outline=PROP_LINE)
    piece.box((0, 0, 2.7), (6, 0.5, 0.5), "wood", bevel=0.1, outline=PROP_LINE)
    for index, x in enumerate((-1.7, -0.5, 0.7, 1.9)):
        color = "straw" if index % 2 else "plank_mid"
        piece.rod((x, -0.85, 0.15), (x, 0.15, 3.65), 0.17, color, outline=PROP_LINE / 2)
    return piece


def floor_lamp():
    piece = Piece("Floor_Lamp")
    piece.box((0, 0, 0.2), (2, 2, 0.4), "wood_dark", bevel=0.1, outline=PROP_LINE)
    piece.box((0, 0, 1.75), (1.5, 1.5, 2.7), "warm", bevel=0.2, outline=PROP_LINE)
    for x in (-0.72, 0.72):
        for y in (-0.72, 0.72):
            piece.box((x, y, 1.75), (0.22, 0.22, 2.7), "wood")
    piece.box((0, 0, 3.2), (1.9, 1.9, 0.4), "wood_dark", bevel=0.1, outline=PROP_LINE)
    return piece


BUILDERS = {
    "Floor_Planks_A": floor_planks,
    "Wall_Screen_Tall": wall_screen_tall,
    "Wall_Rail_Low": wall_rail_low,
    "Post_Wood_Tall": lambda: post("Post_Wood_Tall", 11),
    "Post_Wood_Low": lambda: post("Post_Wood_Low", 3.8),
    "Training_Post": training_post,
    "Staff_Rack": staff_rack,
    "Floor_Lamp": floor_lamp,
}
