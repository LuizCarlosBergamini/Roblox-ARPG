# Technique effects (VFX): what works in this game

Learned on `FlashStep`, whose style the user approved ("keep the style, add more secondary effects"), then reused for `GaleSlash`,
`SpiralCore`, `CelestialCannon` and `PhantomEcho`. Style rules are in
`docs/plans/technique-rework-blender.md` section 1 and ARTSTYLE section 6. Visible assets are made in Studio and cloned by code
(`CLAUDE.md` section 16). For a technique's data or numbers use the `new-game-skill` skill as well.

## The look

- **Flash, color, tear, gone.** About 2 frames nearly white, 2 in the element color, then torn, then wisps. A hit is over in about 0.3 s,
  its leftovers in about 0.5 s. A plain fade looks weak.
- **Dark ink edge on every stroke.** The floor is pale, so white glow disappears on it. Physical (off-white) is the faintest color: judge it first.
- **Main stroke first, then smaller secondary effects** 1 to 5 frames later (dust, thin outer arcs, floor marks, sparks). They never cover
  the player or an enemy for more than 2 frames, and never use the threat red.
- **Size tells the truth.** A ring or shell that shows the hit area uses the technique's real radius, including `areaScale`.
- Effects that last (charge, projectile, beam) loop between two torn stages every 2 to 3 frames, so they look drawn, not sliding.

## Building blocks already uploaded (reuse before asking for an upload)

Ids are in the template `ReplicatedStorage.Assets.VFX.FlashStep.Strike`; copy pieces from there. Uploading anything new is permanent and
needs the user's yes. The approval given for FlashStep covered only these files.

| Piece | Use |
| --- | --- |
| `Arc` stages 1 to 3 (+ white core) | slashes, crescents, spinning rings of blades |
| `Trail` stages 1 to 3 (+ core), length 1 along +Z | trails, beams, cuts, floor lines, inward charge lines |
| `Ring` stage 2, radius 1 | floor ring, shock ring |
| Star, puff flipbooks (2x2, OneShot) | impact, muzzle, dust, smoke |

Recipe: double-sided MeshPart + `SurfaceAppearance` (`AlphaMode` Transparency, one ink + white image tinted through `Color`, an emissive mask).
Without the mask strokes turn grey. The white core is a second mesh slightly toward the camera. Transparency stays at 0.02 or more, or the edges
turn jagged. Tint through `ElementPalette.main(damageType)`, so an element support recolors everything with one image.

## Code pattern

- `client/Core/PaintedEffect.luau`: pool with a cap, one shared RenderStepped, `play` / `stroke` / `anchor` / `emit` / `preload`. Never write
  a new RenderStepped loop per effect.
- `client/Core/VfxRules.luau`: pure timing (`strokeAt`, `easeOut`, `detail`, `recycleIndex`). New math goes here or in another pure module, with a spec.
- One module per technique in `VFX/<Id>.luau`: a `SPEC` of Attributes, `TEMPLATES` (effect name to its strokes and anchors; add the module
  to the painted-effect test in `StudioAssets.spec`), key tables `{frame, stage, alpha, white}`, a
  `preload` function. `tests/studio/StudioAssets.spec.luau` checks the template against those lists.
- The event must carry the **converted** `damageType` (`context.damageType` on the server). The player's own predicted cast must send it too.
- **Effects that last** (projectile, beam, charge): `VfxRules.loopAt` for the stages, `cycle` for strokes that travel, `stripFacing` to turn a
  strip to the camera. Keep `effect` and `effect.run` from `play`, and stop early with `PaintedEffect.finish(effect, run)`: models are reused,
  so without `run` a late message would stop someone else's effect. `emit(effect, 1, "AtName")` fires one anchor only.
- `DesktopOnly = true` on a stroke or emitter drops it on touch devices and on graphics levels 1 to 3. Mark the secondary ones.

## Traps (each cost time once)

- **First cast drew flat plates:** images were not loaded. Every module needs `preload`, which `TechniqueController` calls at start.
- **Particles ignore the effect's `TimeScale`** unless each emitter's `TimeScale` and delay are scaled too.
- **Dust cut by the floor:** raise the emitter about 0.7 stud.
- **Temporary images eat graphics memory** and are blocked in Play. Studio crashed with `OutOfMemoryGraphics` after many tests with them.
  Use uploaded images in Studio, draft in Blender, and save the place before a long test run.
- **`execute_luau` has its own `require` cache.** It cannot reach the running game's modules. Drive the game with `ReplicatedStorage.Remotes`.
- **An impact star can hide the ability itself.** The first sphere was invisible behind its own star. Show the main shape for about 5 frames,
  then a smaller star.
- **The beam texture is thin at both ends:** draw it wider than the hit (`BeamSwell`) and start it a little behind the hands.
- **A smooth ball in Neon turns white in every element.** Keep `white` at 0.25 or less and let the core do the white.
- **Faking events from the server:** a `ChargeEnded` for the player's own character is ignored without the right `chargeId`, so the orb stays.
  That is the test, not a bug. Use the real key for charges.
- **An unattended character dies** and the death screen covers the film. Film slow-motion shots far from monsters.
- A new Play starts at level 1. Unlock techniques through the `Unlock` remote first.

## Testing and showing it

1. Real casts through the server, in a fight, at real speed. Then all five elements in slow motion (Attribute `TimeScale`, Play client only).
   To film a fight, heal the character from a temporary spec in `tests/studio/` (delete it afterwards) and send every key in one
   `user_keyboard_input` call: pauses between calls got the character killed. Aim follows the real mouse, so place it first.
2. Simulated small phone, touch, graphics level 1. Check that monster warnings stay readable. Restore the simulator settings afterwards.
3. Five effects at once: compare draw calls and frame times. A simulated phone uses the PC's graphics card, so say it is not proof for a real one.
4. Look at frames of the film before sending it. Then send one mp4 with labels: the user reviews on a phone.
5. Remind the user to publish the `Assets` Package. Save the place after creating assets.
