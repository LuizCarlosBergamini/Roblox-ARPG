"""The kit's shared palette (ARTSTYLE.md §4 and §8): flat colours, each with one baked shadow tone.

One row of swatches per tone: row 0 = lit, row 1 = shadow. Every mesh UV points at the centre of a swatch.
PROVISIONAL until the hub's own palette texture is in the repository: replace these values with it.
"""

SWATCH = 32  # pixels per swatch side

# name: (lit, shadow)
COLORS = {
    "ink": ("#1C1A2B", "#1C1A2B"),
    "plank_light": ("#BBAC96", "#A08F79"),
    "plank_mid": ("#AC9C87", "#91806D"),
    "wood": ("#7A5D55", "#604842"),
    "wood_dark": ("#5F4747", "#493636"),
    "paper": ("#E9E4DA", "#CFC8BA"),
    "stone": ("#A9A3AE", "#8B8593"),
    "mat": ("#A7BA95", "#8CA07B"),
    "straw": ("#D8C48A", "#B9A46C"),
    "cloth": ("#6E7FA6", "#586789"),
    "warm": ("#F7B9A0", "#D79880"),
}

# Saturated gameplay colours scenery must not use (ARTSTYLE §4).
RESERVED = ["#FF3B4A", "#38D9FF", "#FF4D5E", "#FF6A2A", "#FFE14A", "#8B5CF6"]

NAMES = list(COLORS)


def rgb(value):
    value = value.lstrip("#")
    return tuple(int(value[i:i + 2], 16) / 255 for i in (0, 2, 4))


def uv(name, shadow=False):
    """UV of the centre of a swatch (Blender convention: v up)."""
    return ((NAMES.index(name) + 0.5) / len(NAMES), 0.25 if shadow else 0.75)


def write_png(path):
    import bpy

    width, height = SWATCH * len(NAMES), SWATCH * 2
    image = bpy.data.images.new("palette", width, height, alpha=True)
    pixels = []
    for y in range(height):
        tone = 1 if y < SWATCH else 0  # image rows go bottom-up: bottom half = shadow
        for x in range(width):
            pixels.extend((*rgb(COLORS[NAMES[x // SWATCH]][tone]), 1.0))
    image.pixels = pixels
    image.filepath_raw = path
    image.file_format = "PNG"
    image.save()
    return image
