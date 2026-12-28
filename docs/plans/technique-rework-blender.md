# Plan: Blender assets for the technique rework (VFX meshes + R15 animations)

Source of the rules: `ARTSTYLE.md` ("Vibrant Shonen", cel-shaded low-poly). Companion plan for the code side:
`technique-rework-code.md`. Animation method: section 5, adapted from the YorusDevs video
(https://www.youtube.com/watch?v=k4PxHIhvAz8) and its written guide. **For every animation clip, use the skill
`roblox-character-animation`** (`.claude/skills/`): it holds the working method and scripts, proven on `GaleSlash_SlashA`. Everything here must **export to Roblox**: meshes as FBX, animations on an R15 rig.

## 1. What ARTSTYLE.md decides for these assets

| ARTSTYLE rule | What it means for the Blender work |
| --- | --- |
| Gameplay reads first (§2.1) | Every effect is tested at isometric gameplay zoom on a phone-sized view before approval. The player, enemies and telegraphs must stay readable through the effect. |
| Strongest colors are for abilities (§2.2) | Effects use the most saturated colors of the scene. Nothing else competes. |
| No resemblance to specific works (§2.3, §9) | Original shapes and poses (see section 8 guardrails). |
| One palette (§2.4, §4) | Fixed hex list below; new colors need a reason. |
| VFX language (§6) | Painted ink strokes in **3 layers**: ragged ink edge, element color, white core. Flash, color, tear. Charge-up = painted orb + inward strokes. Impact = star-shaped burst. Clones = semi-transparent `#8B5CF6`. |
| Flat colors, one shadow tone, no gradients on models (§3) | Meshes: flat texture colors. Effects use painted textures without soft glows. |
| Thick dark outlines (`#1C1A2B`) on characters, props, loot (§3) | Applies to the character/weapon. Effects have their own ragged ink edge (§6). |
| Elements swap color automatically (§4) | VFX meshes are authored **neutral (white/light grey + alpha)** and tinted in Studio/code by role. Only "pure energy" has its own default. |
| Performance (§8) | Particles and Beams carry the "wow"; meshes stay tiny; pooled. |

### Palette (from ARTSTYLE §4; save as a Blender palette `ARTSTYLE_Palette`)
Physical `#E9E4DA`/`#FFFFFF`, Fire `#FF6A2A`/`#FFB13B`, Ice `#5AC8FF`/`#D8F6FF`, Lightning `#FFE14A`/`#B98CFF`,
Shadow `#8B5CF6`/`#D7B8FF`, Pure energy `#38D9FF`/`#7FF6FF`, ink `#1C1A2B`, threat `#FF3B4A`.

### Effect style (reference and draft style approved by the user, 2026-12-26)

Reference: "Wind Moveset | Roblox Studio VFX" by Pew (https://youtu.be/-RYr9ZNJPGM). Take the method, not its shapes or moves:

- **Flash, then color, then tear.** About 2 frames almost white, 2 frames in the element color, then the stroke breaks into
  wisps. A slash is gone in about 0.3 s. Fading alone looks weak.
- **Painted strokes** with ragged, tapering ends, two or three at different sizes, never one clean shape.
- **Small leftovers** (shards, dust) outlive the flash by a few frames.
- **Our floor is pale, the reference's is nearly black.** White glow disappears on it, so every stroke has a dark ink edge
  (`#1C1A2B`). ARTSTYLE §6 has this rule since 2026-12-26.
- **Left out on purpose:** broken ground and debris that stay for seconds, and full-screen light. Our camera is far away,
  casts repeat every second or so, and enemy warnings must stay readable.
- **Secondary effects** (user request) follow the main stroke by 1 to 5 frames, are smaller than it, and never cover the enemy or
  the player for more than 2 frames. For `FlashStep`: wind coils around the trail, push-off strokes and dust at the start,
  thin outer arcs, floor lines at the 6 stud radius, a late second cut on the enemy, ink drops, a glint on the sword tip,
  rising sparks and slivers along the trail. All are gone in about 0.5 s. On phones, drop them first if the frame rate suffers.
- **Tested in Studio (Act1, edit mode, nothing uploaded):** a double-sided MeshPart with a `SurfaceAppearance` (`AlphaMode`
  Transparency, ink + color + core in one color map, `mid` texture as `EmissiveMaskContent`, `EmissiveStrength` 1) keeps the ink
  dark and the core white in the scene's light. Without the emissive mask the strokes turn grey. Three stacked Decals on a transparent
  MeshPart did not show. Temporary images (`EditableImage`) are blocked in Play unless the experience's security setting is on, so the
  in-game version needs uploaded textures. At game distance thin strokes look speckled with temporary images: check again after upload.
- **How:** strips of 24 to 64 triangles share one set of brush textures (`Shared_Brush_{ink,mid,core}`, 512x512, 4 stages:
  half drawn, flash, torn, wisps). The code steps through the stages. Scripts: `art/tools/vfx/`.

## 2. Pipeline and export conventions (decide once, verify with a test asset)

**Step 0, before any production asset: a calibration scene.** Export a 1x1x1 cube, an arrow pointing forward
and the R15 rig in T-pose; import into Studio; confirm size, forward direction and bone names. Fix the
convention from what Studio shows, then write it at the top of `art/README.md`. Proposed convention to verify:
1 Blender unit = 1 stud; Blender +Y forward -> Roblox -Z (LookVector); Blender Z up -> Roblox Y up.

- **Files:** `art/blender/vfx/<TechniqueId>.blend` and `art/blender/anim/<TechniqueId>_<Clip>.blend` (one VFX file
  per technique, one file per clip, plus `Shared_VFX.blend`). Exports in `art/export/` (FBX, PNG), not committed if large; keep the
  `.blend` in git (consider Git LFS) so the history stays like the rest of the project.
- **Naming:** meshes `VFX_<TechniqueId>_<Part>_<Layer>` (e.g. `VFX_CelestialCannon_Beam_Glow`); clips
  `<TechniqueId>_<Clip>` (e.g. `CelestialCannon_Release`). The names map 1:1 to the Studio templates and to the
  `Animation` instances the code looks for.
- **Mesh rules:** apply all transforms (scale 1, rotation 0), origin at the logical pivot (table in section 4),
  triangulate, flat shading, one UV map in 0..1, one texture per mesh, no modifiers left unapplied, no
  hidden/extra objects in the export collection.
- **Budgets (starting values, adjust after a phone test):** small meshes (burst, ring, trail) <= 300 triangles;
  hero meshes (orb, crescent, sphere) <= 800 triangles; textures 256x256 for single effects, 512x512 for
  flipbook sheets, never above 1024 (Roblox cap); PNG with alpha, sRGB. Roblox accepts much more; the limit
  is mobile cost with many units on screen.
- **Three layers = three meshes.** A Roblox MeshPart has one texture, so each effect exports `_Glow`,
  `_Mid`, `_Core` separately (slightly different scales: glow largest, core smallest). In Studio they are
  grouped in a Model; each part gets the Attribute `TintRole = Outer | Mid | Core` (the code plan, section 1.2).
  Core stays white. Glow uses the Neon material and a soft radial gradient texture.
- **Tint test:** confirm in Studio that the chosen way of tinting (MeshPart Color vs particle/beam color) works
  with the exported texture. If MeshPart Color does not tint the texture, tint through texture channels or use
  ParticleEmitter/Beam colors instead. Settle this in the calibration step.
- **Import:** FBX through Studio's 3D Importer or the Open Cloud import skill from the Studio MCP (`rbx-import-asset`).
  Meshes must be uploaded to the same owner as the experience. Record every asset in `art/ASSET_MANIFEST.md`
  (name, triangles, texture size, MeshId/TextureId, date).
- **Studio side (not Blender):** Models, Attributes, materials, ParticleEmitters (flipbook layout), Beams with
  strip textures, attachments, and the Packages publish. Blender delivers meshes, textures and animations only.

## 3. Review scene (use for every approval)

Create `art/blender/Review_Iso.blend`: an orthographic-like camera at the game's fixed angle (about 45 degrees,
CLAUDE.md/ARTSTYLE §8), a reference R15 figure scaled to **about 80 px tall** on a phone-sized render, a
flat floor in environment colors (muted, ARTSTYLE §4), and a dark enemy silhouette. Each effect is rendered here
in its default color and in all 5 element tints. It fails if the character or enemy is hidden, the effect is
unreadable at that size, or it uses colors outside the palette.

## 4. Asset list per technique (names are the interface with the code)

Frame counts assume 30 fps. "Pivot" = mesh origin.

### 4.1 Shared kit (build first; every technique uses it)
| Asset | Type | Spec | Pivot |
| --- | --- | --- | --- |
| `Shared_Burst_Star` | 3-layer mesh | Star-shaped impact burst, 8 points, flat; <= 200 tris/layer | center |
| `Shared_Burst_Ring` | 3-layer mesh | Thin expanding ring (scaled in code) | center |
| `Shared_SpeedLines_In` | mesh + texture | Cone/ring of inward-pointing lines for charge-up (ARTSTYLE §6) | center |
| `Shared_Smoke_Flipbook` | texture sheet 512x512 | 4x4 grid (16 frames), cel smoke puff, white + one shadow tone, soft alpha | n/a |
| `Shared_Glow_Radial` | texture 128x128 | White radial gradient with alpha, for Neon glow layers | n/a |

### 4.2 Onda Celeste (`CelestialCannon`)
| Asset | Spec | Pivot |
| --- | --- | --- |
| `VFX_CelestialCannon_ChargeOrb_{Glow,Mid,Core}` | Sphere layers (<= 300 tris), mid layer with simple swirl texture | center |
| `VFX_CelestialCannon_Beam_{Glow,Mid,Core}` | Open cylinder, length 1 along forward, radius 1; ends open; **uniform along its length** so code can scale width and length separately | start of the beam |
| `VFX_CelestialCannon_Beam_EndFlare` | Small burst at the tip | center |
| Beam strip texture | 256x64 seamless horizontal strip for the Studio Beam object | n/a |

Animation clips (in place, two layers, see 5.2):
| Clip | Length | Loop | Content |
| --- | --- | --- | --- |
| `ChargeStart` | 0.23 s (7 f) | no | Chest leans back and turns away, both palms come up and face each other in front of the chest. Shorter than `charge.minTime` (0.25 s), so the earliest release never cuts it |
| `ChargeLoop` | 0.80 s (24 f) | yes | The long wind-up of this technique: hold the coiled pose, slow drift plus a small tremble, shoulders tense (speed up with charge stage in code is optional) |
| `Release` | 0.70 s (21 f) | no | Starts on the `ChargeLoop` pose. Chest, then shoulders, then palms drive forward; marker `Fire` at frame 3; arms stay extended with a small drift until frame 15, because the beam lasts 0.4 s (12 f); recover 15 to 21 |

### 4.3 Esfera Turbilhao (`SpiralCore`)
| Asset | Spec | Pivot |
| --- | --- | --- |
| `VFX_SpiralCore_Sphere_{Glow,Mid,Core}` | Sphere with spiral ridges on the mid layer (<= 400 tris), meant to spin around its forward axis | center |
| `VFX_SpiralCore_Burst_{Glow,Mid}` | Hollow shell for the final burst, ridged | center |
| `Shared_Burst_Star` | Used per hit as small spark | center |

| Clip | Length | Loop | Content |
| --- | --- | --- | --- |
| `Thrust` | 0.70 s (21 f) | no | Frame 0 already half wound: chest turned away, right hand behind the shoulder, left arm toward the target. Furthest back at frame 1, sphere hand reaches the target at frame 3 (marker `Hit`), hold with drift 3 to 14, recover 14 to 21. Final hold length = the multi-hit plan (`hits`, `hitInterval`) of the code plan, once those values exist |

The sphere is attached in Studio to an Attachment on the right hand; the clip must keep the hand's palm
facing forward during the push so the sphere does not clip the body.

### 4.4 Eco Fantasma (`PhantomEcho`)
| Asset | Spec | Pivot |
| --- | --- | --- |
| `Shared_Smoke_Flipbook` | Spawn and despawn puff (used by Studio ParticleEmitters) | n/a |
| `Shared_MinionBlast_Ring_{Glow,Mid}` | Flat ring/disc for the general Minion support "Detonacao" (works for any Minion technique, so it belongs to the shared kit, neutral color, tinted by the technique's element; Shadow for Phantom Echo) | center |
| `VFX_PhantomEcho_Glyph` | Optional floor glyph disc (circle with simple marks), 256 texture | center |

| Clip | Length | Loop | Content |
| --- | --- | --- | --- |
| `SummonCast` | 0.60 s (18 f) | no | Frame 0 hands already apart at chest height, clap at frame 3 (marker `Fire`), spread outward 4 to 7 with the chest lifting, hold open with drift 7 to 13, recover 13 to 18. No hop: a small knee dip in the legs layer instead (5.2) |

Clones mirror this clip automatically (code plan, section 4). The clone look (semi-transparent Shadow tint) is
done in Studio/code, no separate model in Blender.

### 4.5 Passo Cintilante (`FlashStep`)
| Asset | Spec | Pivot |
| --- | --- | --- |
| `VFX_FlashStep_Trail_{Glow,Mid,Core}` | Long tapered ribbon (length 1 along forward, thicker in the middle, pointed ends); code stretches it from origin to destination | one end |
| `VFX_FlashStep_SlashArc_{Glow,Mid,Core}` | Short crescent slash mark | center |
| `Shared_Burst_Star` | Hit impact | center |

| Clip | Length | Loop | Content |
| --- | --- | --- | --- |
| `Dash` (+ `Dash_Legs`) | 0.07 s (2 f) | no | The left foot pushes off, the body shoots forward, the sword is drawn back low across the left hip. This pose **is** the wind-up of `Slash`. Full body allowed (mostly hidden by the teleport) |
| `Slash` (+ `Slash_Legs`) | 0.50 s (15 f) | no | Starts on the last pose of `Dash`; rising cut from low left to high right (so it differs from `SlashA/B`), the right foot lands on the hit, marker `Fire` at frame 1, blade stops at frame 3, hold with drift 3 to 10, recover 10 to 15. `Dash` + `Slash` reach the hit at 3 f = 0.10 s |

The afterimage is a transparent copy of the character made by code; nothing to model.

### 4.6 Lua Cortante (`GaleSlash`)
| Asset | Spec | Pivot |
| --- | --- | --- |
| `VFX_GaleSlash_Crescent_{Glow,Mid,Core}` | Thin crescent (<= 250 tris/layer), unit radius, opening toward travel direction (forward), thickness tapering at the tips; scaled in code by the growing hit radius | center of the arc |
| `VFX_GaleSlash_Scar` | 256x256 flat texture of a short ground slash mark (Studio Decal/SurfaceGui), optional | n/a |
| `Shared_Burst_Star` | Small hit spark | center |

| Clip | Length | Loop | Content |
| --- | --- | --- | --- |
| `SlashA` (+ `SlashA_Legs`) | 0.37 s (11 f) | no | One-handed slash left to right, slightly downward, with a right-foot lunge that lands on the hit. Frame 0 wound, furthest back at frame 1, marker `Fire` at frame 2 (mid-swing), blade stops at frame 3, hold with drift 3 to 8, recover 8 to 11 |
| `SlashB` (+ `SlashB_Legs`) | 0.37 s (11 f) | no | Right to left. **Not an exact mirror:** frame 0 is the end of A's hold, so repeated casts chain. The arm cocks up beside the right shoulder at frame 1, then cuts high right to low left, crossing A's path; the right foot stamps down again on the hit. `Fire` at frame 2, same timing as A |

The code plan requires these clips to be shorter than 0.4 s (cooldown 0.45 s).


The weapon is a rigid accessory welded to the right hand; swords are not part of this plan.

## 5. Animation: method, R15 rules and export

### 5.1 Method (six steps per clip)

1. **Body and pictures.** Model the poses on the R15 rig in `Review_Iso`. Color the body's own left side blue and
   right side orange in the working file only, so left and right are never confused. Put the sword in the hand
   first: decide what it does in the two-handed gestures (`ChargeStart`, `SummonCast`) and in `Thrust`, where the
   right hand carries the sphere, before posing them.
2. **Timing sheet.** Before keying, write the frame of each part: wind-up, hit, hold, recovery (5.3).
3. **Key poses only.** Pose the wind-up, hit, hold and recovery poses. Describe each by what the body does (which
   way the chest turns, where each hand is, where the blade points), never by a move, character or series name.
   This also serves section 8.
4. **Stop and approve.** Render the key poses from the front, the side and the game camera. Change poses here; it
   costs far less than changing a finished clip. Nothing is keyed in between before the user approves.
5. **In-betweens.** Key them by hand, with as few keys as hold the motion:
   - Order of movement: hips, chest, shoulder, elbow, hand, blade tip, each slightly after the one before. In clips this
     short the offset is 1 frame or a sub-frame key.
   - The blade tip and the leading hand follow **one clean curve** (check with Motion Paths).
   - A strike is fastest at contact: no easing just before it.
   - The hold is not frozen: it drifts slightly.
6. **Checks (5.4), then watch it** at full speed, from the side and from the game camera. No check can tell whether
   a hit feels weak; that is the user's call. If it is weak, go back to step 5 and pull the arm further back.

**Optional, not needed for this scope:** the video gets its key poses from an image model (one sheet of twelve poses,
about US$ 0.12 to 0.21 according to its author). Our nine clips are short and have few poses, so pose them directly in Blender. Try
the sheet only if the approved poses stay weak, and ask the user before spending. If used: draw on a body with human proportions (the author found most
block-body poses unusable), then fit the poses to R15.

### 5.2 Rig and body parts

- **Rig:** use the R15 rig exported from Studio (Avatar tab, Rig Builder), so bone names and hierarchy match
  exactly (HumanoidRootPart, LowerTorso, UpperTorso, Head, both arms/legs with hands and feet). Do not add
  bones. The hub Swordsman uses a scaled character (x0.22): test every clip at that scale in Play.
  **Rest pose:** the standard R15 rests with its arms straight down, `Char_Swordsman.blend` with its arms angled out.
  Author on the standard rig (`art/tools/r15_rig.py`, poses in `art/tools/clips/`); check in Studio whether the Swordsman needs its own version.
- **R15 only.** No R6 version. The video's R6 step does not apply.
- **Allowed:** rotation and translation of the 15 R15 parts. **Not available:** scale animation (no
  squash and stretch on the body) and root motion. Get the anime "snap" from poses and timing, and put
  smear/speed in the VFX meshes instead.
- **Whole body, in two layers (user decision).** Clips are posed with the whole body: hips turn first, weight moves
  from the back foot to the front foot, then chest, arm and blade. But the player can keep walking while casting, and
  Action keys on the legs would replace the walk and make the feet slide. So each full-body clip is exported as two:
  - `<Clip>`: UpperTorso, Head and arms. Always plays.
  - `<Clip>_Legs`: LowerTorso and legs. Plays only while the player stands still; fades out as soon as they move.
  The upper clip must also look right alone. `GaleSlash_SlashA` is the first one; decide for each other clip whether
  it needs a legs layer. `Dash` needs no split. Confirm in the test clip that the import keeps each layer's
  tracks separate.
- **Feet:** no root motion. One foot keeps its spot and only pivots; the other steps and returns before the clip ends.
- **Room for the blocks.** R15 arms are thick: keep elbows further out than on a human, so hands and forearms never
  enter the chest. Critical in `ChargeStart`, `SummonCast` and `SlashB`.
- **Free hand.** Never leave it hanging: in `SlashA`, `SlashB` and `Slash` it guards or counterbalances; in `Thrust`
  it points at the target, then pulls back.
- **Cloth:** the coat and scarf are already moved by `ClothSway` in code. Do not key them.

### 5.3 Timing

The video's numbers are for 60 fps cinematic combos. Converted to our 30 fps and limited by the server rule:

| Part | Video (60 fps) | Same at 30 fps | This plan |
| --- | --- | --- | --- |
| Wind-up | 8 to 14 f | 4 to 7 f | Instant: hit at <= 3 f. Cannon: the real charge time |
| Strike | 4 to 6 f | 2 to 3 f | 2 to 3 f |
| Hold after the hit | 18 to 27 f; 12 to 17 f in fast combos | 9 to 13 f; 6 to 8 f | 5 f (`SlashA/B`), 6 to 7 f (`Slash`, `SummonCast`), 11 to 12 f (`Thrust`, `Release`) |

- **Windup cap:** for Instant techniques the hit frame (`Fire`/`Hit`) must be at <= 0.12 s, which is **frame 3 at
  30 fps** (matches the code plan): the server judges the hit at the cast instant. Clips are longer than that only
  in follow-through.
- **Charge with distance, not time.** The video's strongest fix is a bigger wind-up, but its 4 to 7 frames would make our hits
  look late. So the clip starts already wound, the arm goes as far back as the rig allows, and the
  weight goes into the hold.
- **Fade-in:** a long blend erases a 2-frame wind-up. Start with `FadeIn` = 0.03 s on Instant clips and 0.1 s on
  `ChargeStart`, then tune in Play. Let `FadeOut` (about 0.15 s) finish the recovery.
- **Hold and hitstop are different things.** The hold is in the clip; the freeze on big hits comes from `ImpactFeel`
  in code. Do not bake a full freeze into the clip.
- **Interpolation:** verify whether Bezier and stepped keys survive the FBX import; if not, bake the curve. If a
  2-frame swing shows a straight cut instead of an arc at 30 fps, add a sub-frame key or bake at 60 fps for that clip.

### 5.4 Checks (every frame, on the saved and reopened file)

- [ ] **Joints:** elbows and knees bend only one way and never past straight; no wrist, shoulder or neck turn a
      person could not do. Repair from the hips outward, not only the joint that looks wrong.
- [ ] **Twitches:** no bone snaps, flicks or turns the long way round between two keys.
- [ ] **Clipping:** no arm, hand, sphere or sword inside the body.
- [ ] **Feet:** a planted foot does not slide or sink, and no leg passes through the other.
- [ ] **Sword:** the grip stays fixed in the fist, and the blade tip draws one curve.
- [ ] **Reach:** the blade or hand points along the technique's direction at the marker frame.
- [ ] **Chains:** `ChargeStart` -> `ChargeLoop` -> `Release`, `Dash` -> `Slash` and `SlashA` -> `SlashB` meet on the
      same pose; the loop ends exactly where it starts.
- [ ] **File:** its own Action, starts at frame 0, 30 fps, in place, named `<TechniqueId>_<Clip>`, only the bones
      allowed in 5.2 have keys.
- [ ] **While moving:** in Play, cast while standing, walking in every direction and turning. Feet do not slide.

`art/tools/clip.py` runs these checks the same way on every clip (all but reach and the last one, which need eyes and Studio). The video author's free `prompt-to-animation` skill has similar scripts, but it needs companion skills, and
the reuse license of some of them is not stated. Do not copy its files into this repository without checking that.

### 5.5 Export and Studio

- **Export:** `art/tools/clip.py` writes the joint keys to `art/export/<name>.json`, already in Roblox axes. In Studio they
  become a `KeyframeSequence` with priority **Action**, Looped if needed, and the marker. This replaces the FBX import
  for animations (meshes still use FBX): on `SlashA` it matched Blender within 0.03 degrees.
- **Test before publishing:** `KeyframeSequenceProvider:RegisterKeyframeSequence` gives a temporary id that plays the
  clip in Studio without an upload. Compare with Blender at the marker frame. A clip that looks right in Blender is
  not approved until it plays right in Studio.
- **Publish** under the experience owner -> put the resulting `Animation` under
  `ReplicatedStorage.Assets.Animations.<TechniqueId>.<Clip>` with the Attributes the code plan lists. Publish the
  Package.

## 6. Order of work (matches the code plan's order)

1. Calibration scene + `ARTSTYLE_Palette` + `Review_Iso.blend` (unblocks everything).
2. Shared kit (4.1), then a **single test clip** (`GaleSlash_SlashA`) through the whole pipeline to Play.
   This proves rig, import, priority, markers and Animation ids before spending time on the rest. Also settle here:
   curve interpolation, `FadeIn`, separate legs layer, casting while walking. **Done for `SlashA` in a Studio test run; publishing it and the real Animation id are still open.**
3. Lua Cortante assets (4.6).
4. Passo Cintilante (4.5).
5. Eco Fantasma (4.4).
6. Onda Celeste (4.2).
7. Esfera Turbilhao (4.3).
Each clip stops once for approval of its key poses (5.1, step 4) before the in-betweens.
Each technique ends with: Review_Iso screenshots in the 5 tints, phone zoom check, asset manifest updated,
import to Studio, Play check by the code side.

## 7. Approval checklist (ARTSTYLE §9, one per asset)

- [ ] Readable at gameplay zoom on a phone-sized view.
- [ ] Palette colors only; effects are the most saturated thing in the scene.
- [ ] Meshes in neutral colors tint correctly to all 5 elements (and pure energy default).
- [ ] Flat color, no gradients on meshes (gradients only in glow textures/flipbooks).
- [ ] Original design (see guardrails below).
- [ ] Triangle and texture budget respected; named and pivoted per the table; recorded in the manifest.
- [ ] Animation: all 5.4 checks pass, hit frame within the windup cap, at x0.22 scale it still looks right.
- [ ] Animation: watched at full speed from the game camera, and the user agrees that the hit feels strong.

## 8. Originality guardrails (ARTSTYLE §2.3)

The techniques are generic archetypes, but some poses are strongly tied to specific works. Avoid them:
- Charge-up: **palms facing each other at chest height**, not hands cupped at the hip.
- Summon: **clap and spread**, not crossed-finger hand seals.
- Sphere: thrust with a torso twist and a spiral-ridged sphere with our own ridge pattern; no recognizable
  swirl motif.
- Crescent: thin, tapering, our own silhouette; no signature shape or color from a known technique.
- Do not use signature color combos with recognizable framing; stay with the element palette.
If a reviewer says it reminds them of a specific work, redesign it.

## 9. Decisions (all closed)

1. **Weapon:** no new sword model in this scope. The Swordsman sword stays a rigid accessory on the right hand;
   a sword plan can come later.
2. **Files:** `.blend` files live in git with **Git LFS** under `art/blender/` (history stays next to the code).
   Animations are published under the user's own account. Setup step before the first commit of art:
   `git lfs install` and track `*.blend`, `*.fbx` and large `*.png` in `.gitattributes`.
3. **Phone reference:** a medium phone, about 6.1" at 19.5:9 (landscape), in `Review_Iso`. The smallest-phone
   layout of the touch buttons is already covered by `StudioAssets.spec`.
4. **Animation fps:** author at **30 fps** (5.3 has the only exception: a swing that loses its arc).
