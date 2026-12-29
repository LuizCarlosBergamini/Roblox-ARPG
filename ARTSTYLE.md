# ARTSTYLE.md — Art Direction

Visual rules for the Roblox anime ARPG. Applies to everyone making assets: artists, freelancers and Claude Code (UI, VFX, placeholder art).
Design source of truth: the GDD. Reference image: `concept_art_act1.png` (Act 1, "The Shattered Dojo").

## 1. Direction: "Vibrant Shonen"

Bright, stylized **cel-shaded low-poly**: chunky proportions, flat colors with one shadow tone, thick dark outlines and very saturated ability effects.

Why this direction:
- It reads clearly from an **isometric camera on a phone**.
- It fits the colorful shonen tone and the young Roblox audience defined in the GDD.
- It is **cheap to produce and to run**: simple shapes and flat textures instead of detailed materials.

Alternatives considered (not chosen): *Painted Fantasy Anime* (softer, more premium, but more texture work and worse readability) and *Graphic Ink* (very distinctive, but hard to keep consistent across many areas).

## 2. Non-negotiable rules

1. **Gameplay reads first.** At any moment the player must instantly see: their character, enemies, telegraphed attacks and loot.
2. **Value hierarchy.** The environment uses lower saturation and contrast. The strongest colors are reserved for abilities, enemies and drops.
3. **Copyright.** Use the genre's language (big hair, speed lines, glowing auras, impact frames), never a specific work's characters, outfits, symbols, technique shapes or names. If a design reminds people of a famous character, redesign it.
4. **One palette.** Use the colors in section 4. New colors need a reason (a new element, a new rarity).

## 3. Shapes and proportions

- **Characters:** heads about 1/4 of body height, big hands and weapons, simple faces (eyes are the main feature). Silhouettes must stay readable at about 80 px tall on screen.
- **Outlines:** thick and dark (ink `#1C1A2B`) on characters, props and loot. Environments get thinner or no outlines so characters pop.
- **Shading:** one flat shadow tone per color, no gradients on models. Soft gradients only in the sky. Ability effects are painted strokes, not glows (section 6).
- **Environment:** low-poly blocks with beveled or chipped edges, stylized trees with stacked crowns, stone ruins, lanterns. Levels are islands or arenas with a clear playable floor.

## 4. Color palette

### Damage types (abilities, effects, damage numbers)

| Element | Main | Highlight | Use |
| --- | --- | --- | --- |
| Physical | `#E9E4DA` | `#FFFFFF` | Slashes, impacts, bleed |
| Fire | `#FF6A2A` | `#FFB13B` | Burn, scorched ground |
| Ice | `#5AC8FF` | `#D8F6FF` | Chill, freeze, crystals |
| Lightning | `#FFE14A` | `#B98CFF` | Shock, arcs |
| Shadow | `#8B5CF6` | `#D7B8FF` | Corrosion, clones |
| Pure energy | `#38D9FF` | `#7FF6FF` | Neutral energy techniques (e.g., Celestial Cannon) |

When a support converts an element (e.g., Elemental Seal), the technique swaps to that element's colors automatically.

### Rarity (loot beams, labels, item frames)

| Rarity | Color | On-ground signal |
| --- | --- | --- |
| Normal | `#E9E4DA` | Label only |
| Magic | `#5AA8FF` | Short blue beam |
| Rare | `#FFD54A` | Gold beam + sound |
| Exalted | `#D66BFF` | Tall purple beam + distinct sound |
| Unique | `#FF8A3D` | Orange beam + unique sound |
| Legendary (post-MVP) | `#FF3B4A` | Red beam + screen-edge flash |

### Gameplay signals

| Signal | Color |
| --- | --- |
| Enemy threat / telegraphed attack | `#FF3B4A` (dashed ring, then filled) |
| Life | `#FF4D5E` |
| Energy | `#38D9FF` |
| Ink / outlines / UI panels | `#1C1A2B` |

### Environment (keep muted)

Grass `#97AD88`–`#A7BA95`, stone `#C1B6A4`–`#D1C7B6`, earth cliffs `#5F4747`–`#7A5D55`, accent trees `#F3A6C0` (blossom) and `#F7B9A0` (autumn). Each area can shift the hue, but must keep saturation below ability colors.

## 5. Classes and silhouettes

Each class must be recognizable from far away, even in default gear.

| Class | Silhouette | Default palette |
| --- | --- | --- |
| Fighter (Strength) | Wide shoulders, wrapped fists, short coat | Red and dark brown |
| Swordsman (Dexterity) | Lean, long blade, flowing scarf or coattails | White and indigo |
| Mystic (Intelligence) | Long coat or robes, floating seals or talismans | Indigo with gold trim, teal accents |

Gear is designed in layers so upgrades are visible: **base outfit → armor pieces → capes and accessories → rarity effects**. Transmog keeps a favorite look.

## 6. VFX language: painted ink strokes

Approved on 2026-12-26 with the `FlashStep` draft. Ability effects look **painted with a dry brush**, not like glowing light. Act 1's floor is almost white, so a glow disappears on it and a dark edge does not.

### The stroke

- **Three flat layers:** a ragged ink edge `#1C1A2B`, the element's main color, and a white core.
- **Shape:** curved, thick in the middle and pointed at the ends, with torn edges. Mix 2 or 3 sizes in one effect.
- **No** soft outer glow, smooth gradients, full-screen light or broken ground. Techniques repeat every second or two, so these would hide the fight.

### The timing

1. **Flash:** the stroke appears white for about 2 frames (at 30 fps).
2. **Color:** it takes the element's color.
3. **Tear:** it breaks into thin wisps and is gone in about 0.3 s. It tears apart instead of fading evenly.

### Main and secondary effects

- One **main stroke** shows what the technique does and where it hits. It is always the largest shape.
- **Secondary effects** start 1 to 5 frames later and are smaller: wind coils, thin outer arcs, floor lines, ink drops, a glint on the blade, dust, rising sparks.
- Nothing covers the player or the enemy for more than about 2 frames. Everything is gone in about 0.5 s.
- On weak phones, remove secondary effects first and never the main stroke.

### By situation

- **Charge-up:** strokes and speed lines pulled inward around a painted orb before release.
- **Release:** a thick beam or projectile made of the same three layers: ink edge, color, white core.
- **Impact:** star-shaped burst with an ink edge, short screen shake, brief impact freeze (2-3 frames) on big hits and crits.
- **Dust:** small painted clouds, pale grey with an ink edge, that hollow out into crescents.
- **Clones and summons:** semi-transparent shadow tint (`#8B5CF6`), same shapes as the caster.
- **Perfect dodge:** white afterimages and a short slow-motion flash.
- **Damage numbers:** heavy italic font with dark outline; crits bigger and yellow; ailments in the element color.
- **Enemy warnings** keep their own flat look (section 4). Never draw them as ink strokes, so players can tell a threat from their own effects.

## 7. UI

- Flat panels in ink `#1C1A2B` at 75–85% opacity, rounded corners, element and rarity colors as accents.
- Mobile layout (from the GDD): virtual stick on the left, 5 ability buttons plus the roll button on the right, each ability ringed in its element color.
- Tooltips always show real numbers and which techniques a support affects.

## 8. Roblox implementation notes

- **No custom shaders on Roblox:** the cel look comes from flat textures with a baked shadow tone, simple materials and lighting tuned for soft contrast (`ColorCorrection`, moderate shadows, warm sky).
- **Outlines:** the `Highlight` object only supports a limited number active at once. Use it for the player, bosses and the selected target. Model or paint outlines into everything else (inverted-hull mesh or painted edges).
- **Painted VFX:** ink, color and core are separate grayscale textures, so one set can be tinted for every element. Reuse the shared brush, star and puff textures (`art/export/vfx`) before making new ones.
- **Performance:** fights put many units on screen and mobile is a big share of players. Keep enemy models low in parts and texture size, reuse textures across enemies, and pool VFX.
- **Where the budget goes:** most of the "wow" goes into particles and Beams for abilities and loot. They are cheap and look great at isometric distance.
- **Camera:** isometric, fixed angle around 45°; test every asset at gameplay zoom on a phone before approving it.

## 9. Asset checklist (before approving any asset)

- [ ] Readable at gameplay zoom on a phone screen.
- [ ] Uses palette colors; environment stays below ability saturation.
- [ ] Outline and single shadow tone applied.
- [ ] Effects: ink edge visible on a pale floor, main stroke clearly the largest, gone in about 0.5 s, enemy warnings still readable.
- [ ] Original design: no resemblance to a specific existing character, outfit or symbol.
- [ ] Within performance budget (parts, texture size, particle count).
