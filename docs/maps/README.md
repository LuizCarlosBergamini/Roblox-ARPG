# Act 1 map

**Approved layout: C - Grounds, Grove, Stair** ([`act1-layout-c.svg`](act1-layout-c.svg)).
A and B are kept as history.

| File | What it is |
| --- | --- |
| `act1-research.md` | Layout research, sources and the rules we derived |
| `act1-layout-a/b/c.svg` | Candidates from round 1, to scale (1 unit = 1 stud) |
| `act1-layout-c.json` | Coordinates of the approved layout, for building the greybox |
| `draw_layouts.py` | Draws the files above and checks spacing, path length and boss range |
| [`../art/act1-style-guide.md`](../art/act1-style-guide.md) | Style guide for the 3D models |

## Decisions

- **Base layout:** C. Each area has its own shape: open courtyard, forest with a loop, zigzag climb.
- **Optional packs:** 6 of 15 packs (4, 5, 9, 10, 14, 15) are off the main path. They give better odds of rares and loot but are never required. A player who skips them reaches the boss about one level lower and must still be able to win.
- **No shortcut** from the boss gate back to the start of area 3 in the MVP. The checkpoint outside the gate covers retries.

## Coordinates

In the JSON, `x` is Roblox X and `z` is Roblox Z, in studs, with the player spawn at (0, 0). The camera looks from the +X / +Z side.
Change the layout in `draw_layouts.py` and run `python docs/maps/draw_layouts.py`. Never edit the SVG or JSON by hand.
