# Plan: technique rework, code changes

Scope: make the 5 existing techniques feel more "anime" (original designs, ARTSTYLE.md), driven by VFX
and R15 animations made in Blender. **No code in this document.** Names in `Data/` stay as ids; only the
pt-BR display names change.

Rules that apply to every step (CLAUDE.md): new branch first (`feat/technique-rework`, never delete MVP
branches), servidor autoridade, tudo data-driven, VFX e animações são assets do Studio clonados pelo código
(§16), toda regra nova tem spec na mesma mudança (§9 regra 11), tooltip com números junto com a mudança
(skill `new-game-skill`), `bash scripts/check.sh` termina em `OK`, Play termina em `[Tests] N passed, 0 failed`.

## Design principle: supports are general, never per technique

**No support is created for a single technique.** A support is defined by tags (`requiredTags`,
`excludedTags`) and modifiers, and `TagMatcher` decides which techniques it affects. If a support seems to need
a technique's id, the design is wrong: find the tag that describes the behavior (add a tag in
`Constants.TAGS` if none fits) and build the support on it. Techniques "own" nothing in `Data/Supports.luau`.
New effect hooks (such as the minion blast) go in the generic effect strategy for that kind of effect, not in
code named after one technique. This rule is also written in the `new-game-skill` skill, which is loaded before any technique or support
change. Review every new support against this rule (a spec iterates `Data/Supports.luau`
and fails if a support's `requiredTags` is empty and it has no modifier that applies to every technique, or if a
technique id appears in a support).

## 0. What the code looks like today (verified)

- 5 techniques in `Data/Techniques.luau`; effect kinds: `Projectile`, `MeleeArea`, `Beam`, `FlickerStrike`, `Summon`.
- VFX modules in `client/Domains/Techniques/VFX/<Id>.luau` clone a **single BasePart** template
  (`Assets.VFX.<Id>.Projectile`, `.Beam`, `.ChargeOrb`) and stretch it. No Models, no MeshParts, no pooling.
- **No player animation code exists.** Only monsters (`MonsterRenderer`) and the Echo ghosts
  (`PhantomEcho.mirrorAnimations`) load animations. The player uses the default Roblox `Animate` script.
- Payloads (`Remotes.luau`) carry geometry but **not the damage type**: `TechniqueCast`, `BeamFired` and
  `ProjectileFired` have no `damageType`, so the client cannot tint an effect when a support converts the element.
- `FlickerStruck` already carries `from`, `to`, `lookAt`, `echoIndex` (enough for afterimage and trail).
- No hitstop, no camera shake, no knockback in the codebase.
- ARTSTYLE colors are not in code yet (no palette module).

## 1. Shared infrastructure (do first; the 5 techniques depend on it)

### 1.1 Technique animations (new, client)

**Status: built, and the 18 clips are uploaded and connected (2026-12-27).** What differs from the text below:
clips per technique are listed in `Data/TechniqueAnimations.luau`; only the owner plays them, because the
character's Animator already replicates to the other players (checked: the server sees the same tracks and leg
weights); the attributes are only `FadeIn` and `FadeOut`; the legs partner always runs along with weight 0 or 1,
so it comes back when the player stops; `windupFits` was not needed (`clip.py` already checks the marker).
The editable clips are in `ServerStorage.Assets.AnimationSources`.

- **New module** `client/Domains/Techniques/TechniqueAnimator.luau`: plays Animation instances from
  `ReplicatedStorage.Assets.Animations.<TechniqueId>.<Clip>` on the local character's Animator (own casts, at
  press, same moment `OwnCastPredictor` draws) and on other players' characters (on `TechniqueCast` /
  `ChargeStarted` / `BeamFired`). Casts with a `castId` already drawn by the owner are not played twice
  (`PredictionRules`).
- Each Animation instance has Attributes (read through `Attributes.lua` with a SPEC): `Looped`, `Priority`
  (default Action), `FadeIn`, `FadeOut`, `SpeedScalesWithAttackSpeed` (bool).
- **New pure shared module** `Techniques/AnimationRules.luau` (testable): `pickVariant(lastIndex, count)`
  (alternates SlashA/SlashB), `playbackSpeed(clipLength, cooldown, attackSpeed, speedScales)` (clip never longer
  than the cooldown, clamped min/max), `windupFits(markerTime, maxWindup)` (data check for invariants).
- **Legs layer:** a clip may have a partner `<Clip>_Legs` (LowerTorso and legs, same length). `TechniqueAnimator` starts
  both together, but plays the legs one only while the character stands still, and fades it out as soon as they move, so
  the walk keeps the feet. The choice is a pure rule in `AnimationRules` (`legsLayerPlays(flatSpeed, minWalkSpeed)`)
  with its own spec (standing, exactly at the limit, walking). A missing partner is valid.
- Clips are **cosmetic only**: the server still judges the hit at the cast instant. So anticipation before the
  hit frame must stay short (target <= 0.12 s for Instant techniques; Charge uses Start/Loop/Release clips).
  This is the main design constraint handed to the Blender plan.
- Echo ghosts already mirror the owner's playing tracks, so the new clips appear on clones for free.
  Verify with the Echo spec/Play check.
- Keyframe markers (`Fire`, `Hit`, `End`) are optional hooks for VFX timing; VFX never depends on them for
  gameplay.
- **Tests:** `AnimationRules.spec` (variants wrap around, speed clamp, zero/negative cooldown, attack speed
  scaling); data invariant: every technique that lists clips has all of them in `Assets.Animations`
  (`StudioAssets.spec`).

### 1.2 Element palette and tint roles
- **New data** `shared/Domains/Combat/Data/ElementPalette.luau`: main and glow colors per damage type
  (Physical, Fire, Ice, Lightning, Shadow, pure Energy) copied from ARTSTYLE §4. Single source for VFX,
  damage numbers and UI rings (damage numbers may already have their own colors: reuse this table, do not
  keep two).
- **Pure rule** `ElementPalette.pick(damageType, isPureEnergy)` + three tint roles: `Outer` (glow color),
  `Mid` (main color), `Core` (white). VFX templates mark parts with a `TintRole` Attribute; the client
  tints them. This implements "a conversion swaps the effect colors automatically".
- **Payload change:** add `damageType: string` to `TechniqueCast`, `BeamFired`, `ProjectileFired` (the
  effective type after conversion, from `TechniqueRules`). Update `Remotes.luau`, `Net` validation, the server
  strategies that fire them, and the previsor (`OwnCastPredictor`) which already knows the stack.
- **Tests:** palette has all 6 entries, hex valid, conversion picks the converted type, payload type check.

**Status (FlashStep done, 2026-12-26):** `ElementPalette`, `PaintedEffect` (pool, tint, preload, reduced version for touch
or graphics level 1 to 3) and `VfxRules` (pure, with spec) exist and are the pattern for the next effects. Template:
`Assets.VFX.FlashStep.Strike`. `FlickerStruck` carries `damageType`; `TechniqueCast`, `BeamFired` and `ProjectileFired`
still need it. One texture (`Brush_base`, ink + white) is tinted by `SurfaceAppearance.Color`, so no image per element.
Images and shapes come from `art/tools/vfx/export_game.py`. Preload every template, or the first cast draws flat plates.

### 1.3 VFX template contract (MeshPart/Model instead of one BasePart)
- Templates become **Models** with a `PrimaryPart` and several MeshParts (Glow/Mid/Core), plus optional
  ParticleEmitters and Beams made in Studio. Update `VfxTemplates.prepare` (anchored, no collide, no query,
  no touch, no shadow) and add `VfxTemplates.cloneForTint(template, damageType)`.
- **Pool** (CLAUDE.md §8): small pool in `client/Core/VfxPool.luau` (acquire/release by template name, cap
  per name). Pure part: `PoolRules` (cap, oldest-first recycle). Mobile budget: cap simultaneous effects.
- Existing VFX modules keep their public functions (`chargeStarted`, `beamFired`, `projectileFired`, ...);
  only their internals change.
- **Tests:** `PoolRules.spec`; `StudioAssets.spec` cases for each new template (see 7).

### 1.4 Impact feel (hitstop + camera shake)
- **New module** `client/Domains/Combat/ImpactFeel.luau`, fed by `CombatFeedbackController` (own hits only).
  Hitstop = briefly slow the local character's playing tracks (cosmetic, never touches movement or
  server timing). Camera shake = additive offset in `CameraController`.
- **Pure shared rules** `Combat/ImpactRules.luau`: `hitstopSeconds(damage, maxHealth, isCrit)`, a cooldown
  between hitstops, a cap, `shakeAmplitude(...)` and shake decay. Config values (durations, amplitudes, a
  "reduce motion" option for mobile) are Attributes of `ReplicatedStorage.Config.ImpactFeel` (§16).
- ARTSTYLE: 2 to 3 frames of freeze on big hits and crits; screen shake short.
- **Tests:** hitstop zero for small hits, capped for huge hits, crit bonus, no stacking inside the cooldown,
  shake decays to zero.

### 1.5 Strings
- New pt-BR display names (`technique.<Id>.name`, `.desc`; descriptions carry no digits, the spec enforces
  it). Ids do not change (saves store `techniqueId`; a rename would need a migration).

## 2. Celestial Cannon -> "Onda Celeste" (id stays `CelestialCannon`)

Goal: bigger charge-up read, beam that widens while firing, clear release.

- **Data / types:** `Effect.widthEnd?` (beam width multiplier at the end of the firing window) and
  `ChargeParams.stages?` (e.g. thresholds as fractions of `fullTime`, used by VFX and animation only).
- **Shared rule:** `EffectGeometry.beamWidthAt(def, stack, elapsed, duration)` (lerp, scales with
  `AreaOfEffect`). Used by `BeamSim` (hit shape each tick), by `OwnCastPredictor` (instant feedback) and by
  the tooltip. One formula, three callers (CLAUDE.md §9). `ChargeStage.at(fraction, stages)` pure helper.
- **Server:** `Effects/Beam.luau` passes `widthEnd` into `BeamSim.fire`; `BeamSim` judges each tick with
  `beamWidthAt`. Read `BeamSim` first: keep the rewind and `delay` rules untouched.
- **Network:** `BeamFiredPayload.widthEnd?`; update validation and clients.
- **Client VFX** (`VFX/CelestialCannon.luau`): charge orb changes look at each stage (stage 2 and 3 add inward
  speed-lines and a louder hum); beam scales width through `beamWidthAt`; end flare at the tip; camera shake
  on release proportional to charge fraction; painted ink strokes, no soft glow (ARTSTYLE §6).
- **Animation clips:** `ChargeStart`, `ChargeLoop` (loop), `Release`. Played by `TechniqueAnimator` on
  `ChargeStarted` / on release / `ChargeEnded`.
- **Tooltip** (`TechniquePreview`, `TechniqueText`): new line "Largura: X -> Y studs" for beams with `widthEnd`;
  the existing charge range line stays.
- **Tests:** `beamWidthAt` (t=0, t=duration, clamp, Area Ampliada, `widthEnd` nil); `ChargeStage.at` boundaries;
  `BeamSim` hits a target at the far edge only late in the window; preview fixture with fixed numbers;
  `TechniqueText` exact new line; Spiral + Double Charge combos still pass.
- **Combos to re-test in Play:** Echo + Cannon (each clone fires and animates), Spiral sweep with growing width.

## 3. Spiral Core -> "Esfera Turbilhao" (id stays `SpiralCore`)

Goal: a hand-held spinning sphere that hits several times, then bursts.

- **Data / types:** `Effect.hits?`, `Effect.hitInterval?`, `Effect.finalBurstMore?` (More of the last hit),
  `Effect.finalBurstRadiusMultiplier?`.
- **Shared rule:** `EffectGeometry.meleeHitPlan(def, stack)` returns the list `{ delay, damageMore, radiusMultiplier }`.
  Hit count goes through the stack so a future support can add hits. Preview uses the same list ("N hits
  + burst").
- **Server:** `Effects/MeleeArea.luau` runs the plan. **Decided:** the first hit keeps rewind
  (`EffectTypes.positionOf`); later hits are judged where the monster is at that moment (rewind belongs to the
  cast instant). Documented in the code comment and in `known-issues.md`.
- **Echo:** clones repeat the same plan (`repeatableByEcho` stays true). Check that clone casts reuse the plan.
- **Knockback is out of this change.** It does not exist (no `applyImpulse` on virtual combatants, monsters move
  through `MonsterSteering`). The burst deals damage only. Separate plan afterwards: `KnockbackRules` (pure) +
  `CombatService.knockback` + `MonsterSteering` input; bosses immune.
- **Client VFX:** sphere attached to the right hand (Attachment from the animation rig in Studio), spin speed
  as Attribute; per-hit small spark; burst shell on the last hit; hitstop only on the last hit.
- **Animation clip:** `Thrust` (short anticipation, then forward push, hold, recover). Cooldown 2 s so length
  is not an issue.
- **Tooltip:** hits per use already a documented line; add "golpe final" line.
- **Tests:** plan with 1, 3 and 0 hits (0 treated as 1), last hit damage, radius scaling with Area Ampliada,
  total damage sum equals formula, plan identical for Echo clones, spec for tooltip text.

## 4. Phantom Echo -> smoke clones, plus the general Minion support "Detonacao"

Goal: clones appear and vanish in a smoke puff; optional blast whenever a clone disappears (expiry or death).

- **Client VFX** (`VFX/PhantomEcho.luau`): smoke flipbook at each ghost spawn and at expiry; keep the Shadow
  tint `#8B5CF6` from ARTSTYLE, driven by Attribute. Extract the ghost-model clone code into
  `client/Core/CharacterGhost.luau` (reused by section 5 afterimage and later by the perfect-dodge afterimage).
- **Animation clip:** `SummonCast` (two-hand clap and spread; original gesture, see Blender plan).
- **New support `MinionBlast`** (pt-BR "Detonacao", provisional). **It is a general Minion support, not an
  Echo support:** `requiredTags = { "Minion" }`, so it applies to **any** technique with the `Minion` tag,
  today only Phantom Echo (which counts as a Minion technique) and any future minion technique with no extra
  work. Nothing in its data, strings, code or VFX mentions Phantom Echo. It adds a Flat "added damage" modifier
  and an `AreaOfEffect` radius through the normal stack. **Verify the exact existing stat names for added
  damage and `AreaOfEffect` before coding** (CLAUDE.md §9 regra 6: no parallel calculation).
- **Server:** `Effects/Summon.luau` **whenever a clone disappears (natural expiry or death; decided)** deals
  one hit through `CombatService.dealHit` (damage type of the technique that summoned it, so Phantom Echo blasts Shadow and a future fire minion
  blasts Fire; from the minion position), once per minion. The hook lives in the generic `Summon` strategy, which
  already serves every summon, and fires for any summoned minion when its stack has the blast modifier. A pure rule
  `MinionBlastRules.shouldBlast(removedReason, alreadyBlasted)` keeps it to one blast per minion (also when
  the owner dies or the summon is replaced). Watch boss fights: clones dying to boss attacks can double the damage
  in balance. Damage comes from the formula only (base 0 + added). Hook is a
  strategy function, not an `if` in the service.
- **Network:** reuse the existing summon-end event (`EchoEnded`; add `blastRadius?` if the VFX needs it). If the
  event name is Echo-specific, consider a generic name in the same change, since other minion techniques will
  use it.
- **Verify before coding:** whether summoned minions can die today or only expire. If they only expire, the
  "death" path is implemented and tested in the pure rule, and becomes live when minions can take damage.
- **Tooltip:** support gets a dedicated line per modifier, "antes -> depois" for each equipped Minion technique
  it affects, and the automatic "Afeta: ..." list (computed from tags, never typed). Unlock level/cost in `Data/Supports.luau` (balance later).
- **Tests:** blast triggers exactly once per clone on expiry and on death (and not twice if both happen),
  not when the support is absent, blast uses the formula (crit, increased), support matches **any** technique
  with the `Minion` tag (test with a fixture minion technique that is not Phantom Echo, and with a non-Minion
  technique that must be rejected via `TagMatcher`), blast element follows the technique (and a conversion
  support), one-copy-per-build still holds, tooltip lines. Echo + Cannon reference combo stays green.

## 5. Flash Step -> "Passo Cintilante" (id stays `FlashStep`)

Goal: visible afterimage and trail, snappy slash. **Server rule unchanged** (`FlickerStrike`).

- **Client VFX** (`VFX/FlashStep.luau`): on `FlickerStruck`: afterimage at `from` (ghost clone from
  `CharacterGhost`, transparent, fades in ~0.3 s), streak/trail mesh from `from` to `to`, slash arc at `to`
  facing `lookAt`, impact star. Handles `echoIndex` (clones get a smaller, shorter version).
- **Animation clips:** `Dash` (1 to 2 frames, very short) and `Slash`. Since the character teleports, the pose
  at `from` is nearly invisible; keep the clips in place (no root motion).
  `Dash` starts on the key press and must **hold its last pose** until `FlickerStruck` arrives (network delay; about
  50 ms in Studio), then `Slash` starts. If the server rejects the cast, `Dash` fades out.
- **Hitstop:** via `ImpactFeel` on the splash hit.
- **Tooltip:** unchanged numbers; check the description string still has no digits.
- **Tests:** mostly asset contract (`StudioAssets.spec`) and `ImpactRules`; geometry of from/to is already
  covered. If trail length/thickness become formulas, a pure helper with a spec.

## 6. Gale Slash -> "Lua Cortante" (id stays `GaleSlash`)

Goal: a big crescent that grows with distance and pierces.

- **Data / types:** `Effect.radiusGrowth?` (studs of hit radius per stud traveled, cap `radiusMax?`);
  `pierce` already exists in the data (set a balance value, e.g. 2; tooltip already shows pierce).
- **Shared rule:** `ProjectileRules.radiusAt(base, growth, cap, traveled)`; used by `ProjectileSim` (server
  hit test), `EffectGeometry.projectilePlan` / `OwnCastPredictor` (cliente), and the VFX scale. Same
  function in the three places.
- **Server:** `ProjectileSim` hit test uses `radiusAt` per step; Spiral orbit mode keeps the base radius
  (decision: orbit blades do not grow; document).
- **Client VFX** (`VFX/GaleSlash.luau`): crescent Model (Glow/Mid/Core), orientation convention "opening
  toward travel direction", scaled by `radiusAt`. Optional ground scar (decal, short fade) as a later step.
- **Animation clips:** `SlashA` and `SlashB`, alternated by `AnimationRules.pickVariant` (cooldown is only
  0.45 s so clips must be shorter than 0.4 s).
- **Tooltip:** hit radius "inicial -> final" line, pierce line (existing).
- **Tests:** `radiusAt` (0 traveled, cap, negative growth rejected), previsor hit matches server hit at the
  same distance, pierce count with growing radius, Multiply fan keeps spread, preview fixture, text.

## 7. Studio assets, contract and delivery

- New assets (Studio, via MCP, in one `ChangeHistoryService` recording, reuse before duplicating):
  - `ReplicatedStorage.Assets.VFX.<Id>` Models with `TintRole` parts (see the asset list in the Blender plan).
  - `ReplicatedStorage.Assets.Animations.<Id>.<Clip>` Animation instances with Attributes.
  - `ReplicatedStorage.Config.ImpactFeel` (Attributes).
- `tests/studio/StudioAssets.spec.luau`: one case per template and per clip (exists, correct class, required
  children, valid Attributes).
- **Animations must be published under the same owner (user or group) as the experience** or they will not
  play in-game. IDs live in the `Animation` instances; they are not in git.
- Shared assets are Roblox Packages: publish to Package after editing, and open Hub/Act1 so AutoUpdate pulls
  them (CLAUDE.md §17). The Rojo plugin must be connected in each place to receive new code.

## 8. Order of work (one branch, small commits, each step ends with check.sh + Play)

1. 1.2 palette + payload `damageType` (touches network, do early, small).
2. 1.1 `AnimationRules` + `TechniqueAnimator` with a placeholder clip (proves the pipeline end to end).
3. 1.3 template contract + pool, migrate `GaleSlash` VFX to the new contract.
4. 6 Lua Cortante (self-contained rule, tests, tooltip).
5. 5 Passo Cintilante (client only; extract `CharacterGhost` from `PhantomEcho` here, section 4 reuses it).
6. 1.4 `ImpactFeel`.
7. 4 Eco Fantasma smoke + the general support `MinionBlast`.
8. 2 Onda Celeste (touches `BeamSim`; the riskiest server change).
9. 3 Esfera Turbilhao (multi-hit plan; decide hit judging first).
10. Knockback plan separately.

Blender deliveries unblock steps 2, 3, 4-9 in this order; see `technique-rework-blender.md`.

## 9. Decisions

Decided:
1. Esfera Turbilhao later hits: judged at the instant of each hit (only the first uses rewind).
2. Support "Detonacao" (`MinionBlast`): a general Minion support (tag `Minion`, works on every minion
   technique, including Phantom Echo); the minion blasts whenever it disappears (expiry or death), once per minion.
3. Lua Cortante orbiting blades (Spiral): fixed base radius, no growth.
4. Technique animations: played for all players. Future option, logged in `known-issues.md`: play the
   other players' animations only on mobile-friendly settings (see that entry).

Still open (default proposal, change if you disagree):
5. Knockback: separate plan after this one; the final burst deals damage only for now.

## 10. Risks

- Animation anticipation longer than the server cast delay makes the hit look early. Mitigation: clip length
  and marker limits in `AnimationRules` + the Blender timing table.
- Mesh VFX and particles cost on mobile with 4 players + monsters: pool, caps, and a phone test at gameplay zoom.
- Echo clones multiply every effect (animations, VFX). Check performance with Echo + Cannon + Multiply.
- A payload change touches server, client and previsor at once: land it in one small commit with its spec.
