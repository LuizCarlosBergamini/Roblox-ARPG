# Plan: 3D map kit pipeline with Claude

Status: **waiting for approval**. Companion to [`map-generation.md`](map-generation.md).

The idea is the one that already works for your animations: **a Python script is the source of each asset**, Blender runs it headless, checks catch the errors, a render from the game camera goes to you for approval, and only then does it reach Studio.

The look and budgets come from [`../art/act1-style-guide.md`](../art/act1-style-guide.md).

## 1. What runs where

| Step | Cloud session | Your PC |
| --- | --- | --- |
| Write piece scripts, build meshes, run checks | Yes | Yes |
| Render review images, export FBX | Yes | Yes |
| Import into Studio, assemble, play-test | No | Yes (Studio MCP or 3D Importer) |

Tested in a cloud session on 2026-12-29: `pip install bpy==5.3.1` (your Blender version), a Cycles CPU render at the game's camera angle (under a second for a tiny scene), and an FBX export. Importing that FBX into Roblox is not tested.

## 2. What I need from you once

1. The hub's **palette texture** as a PNG.
2. **One or two hub pieces** exported (FBX or `.blend`), so the outline and shading match.
3. `ARTSTYLE.md`: the animation plan cites it, but it is not in the repository.

## 3. What gets made

The generator needs floor pieces (rotated freely) and props (placed by camera side).

| Group | Pieces | Count |
| --- | --- | --- |
| Floors, 64 × 64 | end, straight, corner, T, cross, 2 variants each | 10 |
| Special floors | entrance, chest room, boss arena (128 × 128) | 3 |
| Edges | drop edge, low border | 2 |
| Tall props | wall, broken wall, large tree, large rock | 4-6 |
| Low props | rubble, fallen beam, stumps, grass, small rock | 5-8 |
| Gameplay | boss gate, checkpoint, chest, portal | 4 |

For a dojo theme, many props already exist in the hub (walls, pillars, rubble, rocks, trees), which makes it the cheapest first theme.

## 4. Files

```
art/
  kit/
    palette.png              # the shared palette
    dojo/theme.json          # piece list: size, budget, colours, collision, sockets
    dojo/pieces/<Name>.py    # one script per mesh (seeded variants)
    dojo/floors/<Name>.json  # recipe: which meshes where, colliders, sockets
  tools/mapkit/
    build.py                 # script → mesh (palette UVs, outline)
    check.py                 # automatic checks
    render.py                # review sheets
    export.py                # FBX + manifest
    studio_assemble.luau     # run in Studio: recipes → templates
  review/kit/<theme>/        # images you approve
  ASSET_MANIFEST.md          # name, triangles, MeshId, date
```

## 5. Stages for each piece

1. **Brief.** A row in `theme.json`: what it is, size, budget, colours, collision. You can add a reference picture or a sentence.
2. **Build.** Claude writes the script. Variants come from a seed.
3. **Check** (must report 0 problems):
   - triangles within budget, watertight, one material, UVs inside palette swatches;
   - size matches the brief, origin at bottom centre, floors fit the grid and their openings line up;
   - low props under 4 studs; no reserved gameplay colours.
4. **Render.** A sheet from the game camera (55° down, 35° yaw, FOV 30) at 70 and 100 studs, with the player block and a monster, plus a phone-sized version. Claude looks at it first.
5. **Approve.** You approve or ask for changes. Nothing is uploaded before this.
6. **Export** FBX and add the manifest row.
7. **Import** on your PC; uploads need your go-ahead each time.
8. **Assemble.** The Studio script builds floor templates from the recipes in `ServerStorage.Assets.Map.<Theme>`: meshes, simple colliders, sockets and markers with their Attributes. This happens at edit time, so it follows `CLAUDE.md` §16.
9. **Verify** in Play and with `StudioAssets.spec`; save the place.

## 6. Previewing whole maps

Single pieces can look good and still tile badly. A preview would render a **whole generated map** in Blender from a layout file, with the same camera.

To avoid a second copy of the generator in Python, `LayoutRules` stays free of Roblox types and a small runner dumps its layout as JSON. Running Luau outside Studio needs **Lune**, a new development tool in `rokit.toml`. It is optional: without it, previews use a few layouts exported from Studio.

## 7. Order of work

| Step | Delivers | You approve |
| --- | --- | --- |
| 1 | `tools/mapkit`, and one existing hub piece reproduced to match its style | The match |
| 2 | One straight floor + 3 props, imported and walked on in Studio | Scale, collision, look |
| 3 | The other floors | Review sheets, in groups |
| 4 | Props and gameplay pieces | Review sheets, in groups |
| 5 | A `.claude/skills/roblox-map-kit` skill recording what worked | The written method |

Step 2 goes first on purpose: it finds import and scale problems while there is only one floor to redo.

## 8. Limits

- Scripted modelling suits faceted low-poly kits. It is weak for organic shapes such as detailed creatures; monster models for phase F may need another route.
- `.blend`, `.fbx` and `art/**/*.png` use Git LFS. Pushing LFS files from a cloud session is untested; scripts and recipes are plain text and are enough to rebuild them.
