# Act 1 style guide for 3D modelling

For anyone modelling the Act 1 map: dojo grounds → bamboo forest → mountain shrine.
Layout: [`../maps/act1-layout-c.svg`](../maps/act1-layout-c.svg). Scale: 1 Blender unit = 1 stud in the final size.

The hub map (`Map_Act1_ShatteredDojo` in the Hub place) is the reference for the look. Act 1 must feel like the same world.

## 1. The look in five rules

1. **Faceted low-poly.** Flat shading, big planes, few small details. Chunky shapes read best from the game camera.
2. **Dark outline.** Navy, never pure black, the same thickness on every piece of similar size. Copy the hub's outline method.
3. **Flat colours from one shared palette texture.** The whole hub uses a single texture. Act 1 does the same: no painted detail, no photo textures.
4. **Pastel ground, stronger props, brightest effects.** The floor is the calmest thing on screen, so monsters and attack warnings stand out.
5. **Broken, not grim.** Ruins are sunny and overgrown. The mood is a lost school, not horror.

## 2. The camera decides everything

The camera is fixed: 55° down, 35° yaw, field of view 30, 45-100 studs away. It sits on the **+X / +Z side** of the player, mostly +Z. On the diagram that is below and slightly right.

| Rule | Why |
| --- | --- |
| On the +Z and +X sides of paths and clearings, keep props under **4 studs** | Anything taller hides the player and monsters |
| Tall pieces (walls, trees, cliffs) go on the −Z and −X sides | They become the backdrop |
| No roofs, arches or canopies over walkable ground | The player disappears underneath. Exception: gates up to 3 studs deep |
| Model tops carefully, bottoms barely | Tops are what players see |
| On the camera side, drop the ground away instead of raising a wall | It still marks the edge and hides nothing |

Player height: about 5.7 studs. Use a 2 × 5.7 × 2 block as a scale reference in every Blender file.

## 3. Colours

Hub values are estimated from screenshots. Sample the real palette texture before starting.

| Use | Area 1: Dojo grounds | Area 2: Bamboo forest | Area 3: Mountain shrine |
| --- | --- | --- | --- |
| Walkable ground | Mint grass `#B5D6C0`, pale stone `#C9C7D6` | Moss `#A9C99A`, packed earth `#CDBE9A` | Cool slate `#BFC6DA`, light snow `#E9EEF6` |
| Edges and cliffs | Warm grey `#8E8A99` | Deep green `#4F7A5B` | Blue grey `#6B7596` |
| Main prop colour | Dark wood `#5A3E3A` | Bamboo `#7FB069` | Faded blue-green roof tiles `#4E8C8A` |
| Accent | Blossom pink `#E3A6CF` | Lantern amber `#F2B552` | Prayer-cloth white and gold `#E8C860` |
| Outline | Navy `#1E2440` | Navy `#1E2440` | Navy `#1E2440` |

**Colours reserved for gameplay.** Don't use them on large or glowing scenery.

| Colour | Meaning in the game |
| --- | --- |
| Bright red `#FF2828` | Monster attack warnings |
| Light blue `#78DCFF` | Player aim and portals |
| Bright orange `#FF781E` | Boss projectiles |
| Purple `#BE5AFF` | Spitter projectiles |
| Purple, green and orange bodies | Grunt, Spitter and Skitter |

Area 2 is green and so is the Spitter (`#569646`), so keep forest ground **lighter and less saturated** than the monster.

## 4. The three areas

### Area 1 - Dojo grounds (monsters level 1-2)
- **Shape:** one open courtyard, with ruins standing inside it as islands.
- **Story:** a training school broken long ago. Cracked floor slabs, fallen beams, abandoned training posts.
- **Landmark:** a **broken great gate** at the exit to area 2, the tallest thing in the area. It answers "where do I go?" in an open space.
- **Path line:** pale stone slabs through the grass, from the spawn to the gate.

### Area 2 - Bamboo forest (monsters level 3-4)
- **Shape:** winding path with one loop and one hidden clearing.
- **Story:** the students' old pilgrim road, swallowed by the forest.
- **Landmark:** a **giant hollow stump with a lantern inside**, in the middle of the loop, visible from both routes.
- **Path line:** amber lanterns on the main path only. The hidden clearing (pack 10) has one *unlit* lantern as a hint.
- **Bamboo:** dense clumps behind the path, cut stumps under 4 studs in front of it.

### Area 3 - Mountain shrine (monsters level 5-6, boss 7)
- **Shape:** tight zigzag climb ending in a round arena.
- **Story:** whatever broke the dojo came from here.
- **Landmark:** a **huge cracked bronze bell** behind the arena, on the far side from the camera. It shows between the rocks during the climb.
- **Path line:** wide stone steps and rope posts with white cloth.
- **Height:** each turn rises a little, with ramps or shallow steps. Monsters must be able to walk them.
- **Arena:** 100 studs across and flat. No props inside: the boss needs the space and so do the attack warnings. Floor markings stay low-contrast.
- **Boss gate:** it stands on the camera side of the arena, so it must stay low. The barrier that closes it during the fight is see-through.

## 5. Modular kit

**Reuse from the hub**, measured in Studio (width × height × depth, studs):

| Piece | Size | Piece | Size |
| --- | --- | --- | --- |
| `Wall_Ruin_Long` | 19.3 × 11.5 × 2.3 | `Pillar_Full` | 4 × 12.5 × 4 |
| `Wall_Ruin_Short` | 10.6 × 8.2 × 3.8 | `Pillar_Broken` | 7.9 × 8.4 × 6.1 |
| `Gate_WoodFrame` | 19.7 × 19.2 × 2.7 | `Lantern_Stone` | 3.4 × 7.2 × 3.4 |
| `Beam_Fallen` | 12.6 × 1.3 × 5.7 | `Rubble_Pile` | 6.5 × 1.6 × 3.5 |
| `Tree_Blossom` / `Tree_Autumn` | about 14 × 16.4 × 12 | `Rock_Small` / `Medium` / `Large` | 2.8 / 4.8 / 8.8 wide |
| `Floor_Slab_Loose` | 5 × 0.7 × 4.8 | `Grass_Tuft` | 1.7 × 1.9 × 1.8 |

**New pieces to model.** Triangle budgets are my targets for this game, not Roblox limits. They include the outline.

| Priority | Piece | Size (studs) | Triangles | Area |
| --- | --- | --- | --- | --- |
| 1 | `Ground_Path` straight, 45° bend, T-junction, end | 28 wide, 32 long | 300 | 2, 3 |
| 1 | `Ground_Clearing` | 56 across | 600 | 2, 3 |
| 1 | `Ground_Courtyard` pieces | 64 × 64 | 600 | 1 |
| 1 | `Edge_Cliff` straight, inner and outer corner (drops **down**) | 16 × 12 × 4 | 250 | all |
| 1 | `Arena_Shrine` floor | 100 across | 1500 | 3 |
| 1 | `Gate_Boss`: two low posts, **no crossbeam** | 30 wide opening, posts under 4 high | 800 | 3 |
| 2 | `Landmark_GreatGate` (broken, crossbeam fallen beside the path) | 36 × 28 × 3 | 2500 | 1 |
| 2 | `Landmark_HollowStump` | 18 × 14 × 18 | 2000 | 2 |
| 2 | `Landmark_Bell` (cracked) | 20 × 26 × 20 | 2500 | 3 |
| 2 | `Bamboo_Clump` tall (3 variants) | 8 × 18 × 8 | 500 | 2 |
| 2 | `Bamboo_Stumps` low (2 variants) | 6 × 3 × 4 | 200 | 2 |
| 2 | `Stairs_Stone` | 24 wide, rises 4 over 12 | 200 | 3 |
| 2 | `Checkpoint_Shrine` | 5 × 7 × 5 | 800 | all |
| 3 | `Lantern_Post` lit and unlit | 2 × 7 × 2 | 400 | 2 |
| 3 | `Training_Post`, `Weapon_Rack` (broken) | up to 6 wide, under 4 high | 400 | 1 |
| 3 | `Rope_Post` with cloth | 3 × 5 × 1 | 250 | 3 |
| 3 | `Rock_Snow` small, medium, large | 3 / 5 / 9 wide | 150-400 | 3 |

Most pieces should fit a 4-stud grid and have their origin at the bottom centre.

## 6. Technical rules

**Roblox limits** (from the official docs, read in December 2026):
- At most 20,000 triangles per mesh. Our pieces stay far below that, because the game must run on phones.
- One material and one UV set per mesh, with UVs inside 0-1. Overlapping UVs are allowed, which is what a palette texture needs.
- Meshes must be watertight, with no zero-thickness planes. Give leaves and cloth some thickness.
- Suggested texture sizes by object: 256 px for 5 studs, 512 px for 10, 1024 px for 20. The docs disagree on the maximum (1024 or 4096), but one shared palette of 1024 px or less avoids the question.

**Our rules:**
- **Reuse a few meshes many times**, rotated and scaled. Don't export the whole map as one mesh.
- **Collision:** simple boxes or hulls. Every hub piece now uses precise collision, which is heavier and lets characters snag on corners while rolling. Small decoration and grass have collision off.
- **Walls block attacks.** Anything with collision on can stop projectiles and beams, so keep solid props out of the middle of fights.
- Everything is anchored and has no scripts.
- **Names:** `Category_Name_Variant` in English, like the hub (`Wall_Ruin_Long`).
- **Walkable widths** are at least those in the layout: 24 studs in area 3, 28 in area 2.
- **Never move gameplay markers** (packs, checkpoints, gate, arena, spawn). Art replaces the greybox blocks around them.

## 7. Originality

All designs are our own. No symbols, uniforms, buildings, crests or colour combinations that identify an existing anime or game.
General East Asian architecture is fine as inspiration. Don't put real religious text or symbols on props; use simple invented marks.

## 8. Checklist for each piece

- [ ] Looks right from 55° down at 70 and 100 studs away, not just up close
- [ ] Readable as a plain dark silhouette
- [ ] Uses only the shared palette texture and no reserved gameplay colours
- [ ] Within the triangle budget, watertight, origin at the bottom centre
- [ ] Under 4 studs tall if it can stand on the camera side
- [ ] A Grunt, a Spitter and a red attack warning are clearly visible on top of or next to it
- [ ] Simple collision, or none for decoration

## Sources

- [Roblox general mesh specifications](https://create.roblox.com/docs/art/modeling/specifications)
- [Roblox texture specifications](https://create.roblox.com/docs/art/modeling/texture-specifications)
- Hub and Act 1 places: sizes, colours, camera and collision settings read in Studio
