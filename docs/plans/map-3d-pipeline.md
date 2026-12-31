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

## 2. What is still missing from your side

1. The hub's **palette texture** as a PNG. Until then `art/kit/palette.py` holds provisional colours taken from [`ARTSTYLE.md`](../../ARTSTYLE.md).
2. **One or two hub pieces** exported (FBX or `.blend`), so the outline and shading match.
3. `concept_art_act1.png`, which `ARTSTYLE.md` cites.

## 3. What gets made (indoor dojo)

Every room shares one floor, and walls are 16-stud modules placed by the generator.

| Group | Pieces | State |
| --- | --- | --- |
| Floors, 64 × 64 | plank floor, later a second one and a mat floor | 1 built |
| Walls | tall screen (far sides), low rail (camera sides) | built |
| Posts | tall, low | built |
| Low props | training post, staff rack, floor lamp; later cushions, broken pieces | 3 built |
| Boss arena | 128 × 128 floor | to do |
| Gameplay | boss gate, checkpoint, chest, portal | to do |

## 4. Files and commands

```
art/
  kit/palette.py             # the shared palette
  kit/dojo/pieces.py         # the briefs (size, budget, collision) and one builder per piece
  tools/mapkit/mesh.py       # low-poly shapes, palette UVs, baked shadow tone, outline
  tools/mapkit/kit.py        # check, review renders, FBX export
  review/kit/dojo/           # images you approve
  export/kit/dojo/           # FBX, palette.png, manifest.json
```

```bash
# In a cloud session (pip install bpy==5.3.1)
python art/tools/mapkit/kit.py dojo check|render|export
# With Blender on your PC
blender -b --factory-startup -P art/tools/mapkit/kit.py -- dojo check|render|export
```

Still to write: `studio_assemble.luau` (builds the Studio templates from the exported meshes), and `art/ASSET_MANIFEST.md` once there are MeshIds.

## 5. Stages for each piece

1. **Brief.** A row in the theme's `SPEC`: size, budget, collision, and whether it is a low piece. You can add a reference picture or a sentence.
2. **Build.** Claude writes the builder function. Variants come from a seed.
3. **Check** (must report 0 problems):
   - triangles within budget, watertight, one material, UVs inside palette swatches;
   - size matches the brief, origin at bottom centre, floors fit the grid and their openings line up;
   - low props under 4 studs; no reserved gameplay colours.
4. **Render.** A sheet from the game camera (55° down, 35° yaw, FOV 30) at 70 and 100 studs, with the player block and a monster, plus a phone-sized version. Claude looks at it first.
5. **Approve.** You approve or ask for changes. Nothing is uploaded before this.
6. **Export** FBX and add the manifest row.
7. **Import** on your PC; uploads need your go-ahead each time.
8. **Assemble.** A Studio script builds the templates in `ServerStorage.Assets.Map.<Theme>`: meshes, simple colliders and Attributes. This happens at edit time, so it follows `CLAUDE.md` §16.
9. **Verify** in Play and with `StudioAssets.spec`; save the place.

## 6. Previewing whole maps

Single pieces can look good and still tile badly. A preview would render a **whole generated map** in Blender from a layout file, with the same camera.

To avoid a second copy of the generator in Python, `LayoutRules` stays free of Roblox types and a small runner dumps its layout as JSON. Running Luau outside Studio needs **Lune**, a new development tool in `rokit.toml`. It is optional: without it, previews use a few layouts exported from Studio.

## 7. Order of work

| Step | Delivers | State |
| --- | --- | --- |
| 1 | `tools/mapkit` and the first floor, walls, posts and props | Built, waiting for your approval |
| 2 | Import into Studio and walk on it: scale, collision, look | Next, on your PC |
| 3 | Match the hub pieces; boss arena and gameplay pieces | Needs section 2 |
| 4 | A `.claude/skills/roblox-map-kit` skill recording what worked | After step 3 |

## 8. Limits

- Scripted modelling suits faceted low-poly kits. It is weak for organic shapes such as detailed creatures; monster models for phase F may need another route.
- `.blend`, `.fbx` and `art/**/*.png` use Git LFS. Pushing LFS files from a cloud session is untested; scripts and recipes are plain text and are enough to rebuild them.
