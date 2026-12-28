# Plan: technique rework, code changes

Scope: make the 5 existing techniques feel more "anime" (original designs, ARTSTYLE.md), driven by VFX
and R15 animations made in Blender. **No code in this document.** Names in `Data/` stay as ids; only the
pt-BR display names change.

## Start here: where this stands (2026-12-28)

**The looks are done, the gameplay is not started.** All 5 techniques have their animation and painted effect, approved
by the user and merged into `main` ([PR 47](https://github.com/LuizCarlosBergamini/Roblox-ARPG/pull/47), branch
`feat/technique-vfx`). No number in `Data/` changed and no technique behaves differently.

| Part | State |
| --- | --- |
| 1.1 Animations on the buttons | **Done.** 18 clips uploaded and connected |
| 1.2 Element colors, `damageType` in the payloads | **Done** for effects. Damage numbers keep their own colors |
| 1.3 Painted effects, pool, reduced version for phones | **Done**, with a different design from the first plan |
| 1.4 Hitstop and camera shake (`ImpactFeel`) | Not started |
| 1.5 New display names | Not started: the game still says Canhão Celeste, Núcleo Espiral, Eco Fantasma, Passo Relâmpago, Corte Vendaval |
| 2 Cannon: beam that widens, charge stages | Looks done, rules not started |
| 3 Spiral Core: several hits and a final burst | Looks done for **one** hit, rules not started |
| 4 Echo: smoke. General support `MinionBlast` | Smoke done, support not started |
| 5 Flash Step | Looks done, except hitstop, the afterimage and a ring size bug with Área Ampliada |
| 6 Gale Slash: crescent that grows and pierces | Looks done at a fixed size, rules not started |

Before you start:
1. Load the skills: `new-game-skill` (technique or support data), `roblox-character-animation` (clips **and** effects; its
   `references/effects.md` lists the traps already paid for), `roblox-game` (any code).
2. The visible assets are **not in git**. They live in the Act1 place: `ReplicatedStorage.Assets.VFX`,
   `ReplicatedStorage.Assets.Animations`, `ServerStorage.Assets.AnimationSources`. Blender sources are in `art/` (Git LFS).
3. The other places only get these assets after the user does Publish to Package on `ReplicatedStorage.Assets`, which was
   not done as of 2026-12-28. Ask before testing in another place.
4. Known red results that are **not** yours, as of PR 47:
   - Play: `1354 passed, 6 failed` (3 `MonsterAI` leash, 1 `ProjectileRules` rounding, 2 missing Studio Attributes: `LongPressTime`
     and `ImmuneColor`).
   - `scripts/check.sh` and CI stop at a selene warning in `InventoryPanelController.luau:753`. Behind it, luau-lsp has type
     errors in `ClothSway.luau`. Run the three tools separately to see your own files.
5. Never tested: a real phone, a second real player, and attack-speed gear in Play (only in the unit test).

Rules that apply to every step (CLAUDE.md): new branch first (from an updated `main`, never delete MVP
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
change. Review every new support against this rule. **Not written yet:** a spec that iterates `Data/Supports.luau`
and fails if a support's `requiredTags` is empty and it has no modifier that applies to every technique, or if a
technique id appears in a support. Write it together with `MinionBlast`.

## 0. What the code looks like today (checked on 2026-12-28)

- 5 techniques in `Data/Techniques.luau`; effect kinds: `Projectile`, `MeleeArea`, `Beam`, `FlickerStrike`, `Summon`.
- `TechniqueController` calls three things for the player's own cast, in the same frame as the press: `OwnCastPredictor`
  (geometry and predicted hits), `VFX/<Id>` (painted effect) and `TechniqueAnimator` (clip).
- `TechniqueCast`, `ProjectileFired`, `BeamFired`, `ChargeStarted` and `FlickerStruck` carry `damageType`, **already converted**
  by the supports.
- `FlickerStruck` also carries `from`, `to`, `lookAt`, `echoIndex`.
- Phantom Echo clones are not combatants: only an entry in `EchoSystem` (server) and models on the client. They take no
  damage and cannot die alone. All clones of a caster end together, when the time runs out or the caster dies.
- No hitstop, no camera shake, no knockback, no technique sounds.

## 1. Shared infrastructure (do first; the 5 techniques depend on it)

### 1.1 Technique animations: DONE

- **Which clips:** `shared/Domains/Techniques/Data/TechniqueAnimations.luau` (`cast` list, `chargeStart`, `chargeLoop`, `strike`).
- **Pure rules:** `Techniques/AnimationRules.luau`, with spec. `pickVariant` (alternates), `playbackSpeed(length, cooldown)`
  (fits the clip in the cooldown, 1x to 2.5x), `legsLayerPlays`, `handsOver` (one clip into the next), `clipNames`.
- **Player:** `client/Domains/Techniques/TechniqueAnimator.luau`. `cast`, `cancel` (server refused), `chargeStarted`, `struck`
  (server confirmed the Flash Step hit), `stop`, `preload`. Attributes on each main Animation: only `FadeIn` and `FadeOut`.
- **Two layers per clip:** `<Clip>` (chest, head, arms) always plays. `<Clip>_Legs` (hips and legs) plays along with it, at
  weight 1 while the player stands still on the ground and 0.001 otherwise, so the walk keeps the feet.
- **Only the owner's client plays clips.** The character's Animator replicates to the other players, and Echo clones copy the
  owner's tracks. Do not play them again on `TechniqueCast`. So the "option B" in `known-issues.md` (phones skip other
  players' animations) cannot be done by not playing them: it would have to stop the replicated tracks on that client.
- Clips are **cosmetic only**: the server judges the hit at the cast. For instant techniques the hit pose comes at 0.12 s or
  earlier (frame 3 at 30 fps); `art/tools/clip.py` checks it.
- An Animation with an empty id is skipped without an error; `StudioAssets.spec` fails for it.

Clips (uploaded 2026-12-27, asset ids; the second id is the `_Legs` layer):

| Technique | Clip | Length | Hit marker | Ids |
| --- | --- | --- | --- | --- |
| GaleSlash | SlashA | 0.37 s | `Fire`, frame 2 | 82845967249424, 79436437668007 |
| GaleSlash | SlashB | 0.37 s | `Fire`, frame 2 | 97233173142018, 98311976205650 |
| SpiralCore | Thrust | 0.70 s | `Hit`, frame 3 | 139557269921063, 98342833013151 |
| CelestialCannon | ChargeStart | 0.23 s | none | 104108698420404, 82400772315526 |
| CelestialCannon | ChargeLoop | 0.80 s, loops | none | 120460955022726, 114278485977633 |
| CelestialCannon | Release | 0.70 s | `Fire`, frame 3 | 111891240996892, 76600988744436 |
| PhantomEcho | SummonCast | 0.60 s | `Fire`, frame 3 | 115275548732946, 88628754608433 |
| FlashStep | Dash | 0.07 s, then holds its last pose up to 1 s | none | 74207904870167, 124340643662459 |
| FlashStep | Slash | 0.50 s | `Fire`, frame 1 | 137563507456656, 101988982862693 |

To change a clip, edit its pose file in `art/tools/clips/` and follow the skill. Upload over the same id (`UpdateTarget`), after
the user's yes. No code reads the markers.

### 1.2 Element colors: DONE for effects

- `shared/Domains/Combat/Data/ElementPalette.luau`, with spec: `ElementPalette.main(damageType)`, one color per damage type.
  An unknown type falls back to Physical.
- One main color was enough, so `pick(damageType, isPureEnergy)`, the Outer/Mid/Core roles and the "pure Energy" color were not
  built. The drawing itself carries the ink edge and the white core, and code tints the rest through `SurfaceAppearance.Color`.
  `TintRole = "Main"` exists only on particle emitters.
- **Any new event that draws an effect must carry the converted `damageType`** (`context.damageType` on the server, `resolved.damageType`
  in the predictor).
- Left over, optional: damage numbers still read their colors from Attributes on their own template
  (`CombatFeedbackController`), so there are two color tables.

### 1.3 Painted effects: DONE, instead of the "Glow/Mid/Core" template

- `client/Core/PaintedEffect.luau` plays a Studio Model made of **strokes** (each with torn stages 1 to 3) and **anchors**
  (particles). It has the pool, the cap per template, one shared RenderStepped, the tint, the preload and the reduced version for
  touch or graphics level 1 to 3. `VfxPool`, `PoolRules` and `cloneForTint` were not needed: do not create them.
- `client/Core/VfxRules.luau`, with spec: pure timing (stage by frame, loops, easing, detail level, which effect to recycle).
- `VfxTemplates.painted(<Id>, <effect>)` finds the template.
- Templates in `ReplicatedStorage.Assets.VFX`: `GaleSlash` (Swing, Blade, Impact), `SpiralCore` (Burst), `CelestialCannon` (Charge,
  Shot), `PhantomEcho` (Clap, Puff), `FlashStep` (Strike). Each `VFX/<Id>.luau` lists the strokes and anchors it needs, and
  `StudioAssets.spec` checks the template against that list.
- **Old templates left over:** `GaleSlash.Projectile`, `SpiralCore.Sphere` and `Ring`, `CelestialCannon.ChargeOrb` and `Beam`,
  `FlashStep.Streak` and `Burst` are the looks from before. The technique effects no longer use them, but `StudioAssets.spec` still
  requires some of them. Do not build on them. Removing them means changing that test, so ask the user first.
- Images and shapes come from `art/tools/vfx/export_game.py`. Reuse the uploaded ones; a new upload needs the user's yes.
- Every effect module needs `preload`, or the first cast draws flat plates.

### 1.4 Impact feel (hitstop + camera shake): NOT STARTED
- **New module** `client/Domains/Combat/ImpactFeel.luau`, fed by `CombatFeedbackController` (own hits only).
  Hitstop = briefly slow the local character's playing tracks (cosmetic, never touches movement or
  server timing). The tracks belong to `TechniqueAnimator`: add a function there (for example `hold(seconds)`) instead of
  touching them from outside, and restore the speed that `playbackSpeed` chose, not 1. Painted effects do not freeze by
  themselves: decide if they should. Camera shake = additive offset in `CameraController`.
- **Pure shared rules** `Combat/ImpactRules.luau`: `hitstopSeconds(damage, maxHealth, isCrit)`, a cooldown
  between hitstops, a cap, `shakeAmplitude(...)` and shake decay. Config values (durations, amplitudes, a
  "reduce motion" option for mobile) are Attributes of `ReplicatedStorage.Config.ImpactFeel` (§16).
- ARTSTYLE: 2 to 3 frames of freeze on big hits and crits; screen shake short.
- **Tests:** hitstop zero for small hits, capped for huge hits, crit bonus, no stacking inside the cooldown,
  shake decays to zero.

### 1.5 Strings: NOT STARTED
- New pt-BR display names (`technique.<Id>.name`, `.desc`; descriptions carry no digits, the spec enforces
  it). Ids do not change (saves store `techniqueId`; a rename would need a migration).

## 2. Celestial Cannon -> "Onda Celeste" (id stays `CelestialCannon`)

Goal: bigger charge-up read, beam that widens while firing, clear release.

**Done:** the three clips; the painted charge (orb that grows, inward lines, a star at full charge) and the painted beam.
**Left:** everything below, except where it says done.

- **Data / types:** `Effect.widthEnd?` (beam width multiplier at the end of the firing window) and
  `ChargeParams.stages?` (e.g. thresholds as fractions of `fullTime`, used by VFX and animation only).
- **Shared rule:** `EffectGeometry.beamWidthAt(def, stack, elapsed, duration)` (lerp, scales with
  `AreaOfEffect`). Used by `BeamSim` (hit shape each tick), by `OwnCastPredictor` (instant feedback) and by
  the tooltip. One formula, three callers (CLAUDE.md §9). `ChargeStage.at(fraction, stages)` pure helper.
- **Server:** `Effects/Beam.luau` passes `widthEnd` into `BeamSim.fire`; `BeamSim` judges each tick with
  `beamWidthAt`. Read `BeamSim` first: keep the rewind and `delay` rules untouched.
- **Network:** `BeamFiredPayload.widthEnd?`; update validation and clients.
- **Client VFX** (`VFX/CelestialCannon.luau`), what is left: the beam is drawn at one constant width (`payload.width` x the
  `BeamSwell` Attribute), so it must follow `beamWidthAt` every frame; the charge has no steps in between, only "full" (`fullTime`), so
  stages 2 and 3 need their own look; camera shake on release; sounds.
- **Animation clips:** done. The clip does not know about stages.
- **Tooltip** (`TechniquePreview`, `TechniqueText`): new line "Largura: X -> Y studs" for beams with `widthEnd`;
  the existing charge range line stays.
- **Tests:** `beamWidthAt` (t=0, t=duration, clamp, Area Ampliada, `widthEnd` nil); `ChargeStage.at` boundaries;
  `BeamSim` hits a target at the far edge only late in the window; preview fixture with fixed numbers;
  `TechniqueText` exact new line; Spiral + Double Charge combos still pass.
- **Combos to re-test in Play:** Echo + Cannon (each clone fires and animates), Spiral sweep with growing width.

## 3. Spiral Core -> "Esfera Turbilhao" (id stays `SpiralCore`)

Goal: a hand-held spinning sphere that hits several times, then bursts.

**Done:** the `Thrust` clip and a painted effect for the current single hit: a core that spins, tightens and bursts at the real hit
radius. **Left:** everything below, except where it says done.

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
- **Client VFX** (`VFX/SpiralCore.luau`), what is left: the whole effect starts from `TechniqueCast` and bursts once. With several hits it
  must follow the shared hit plan: core alive for the whole plan, a small spark per hit, the burst on the **last** hit with its bigger radius.
  The core sits in front of the character, not on the hand Attachment planned before.
- **Animation clip:** done for one hit (0.70 s, the hand is out from frame 3). If the plan lasts longer than the hold, the hand drops before
  the burst: compare the plan's length with the clip first and change the clip only with the user's approval.
- **Tooltip:** hits per use already a documented line; add "golpe final" line.
- **Tests:** plan with 1, 3 and 0 hits (0 treated as 1), last hit damage, radius scaling with Area Ampliada,
  total damage sum equals formula, plan identical for Echo clones, spec for tooltip text.

## 4. Phantom Echo -> smoke clones, plus the general Minion support "Detonacao"

Goal: clones appear and vanish in a smoke puff; optional blast whenever a clone disappears (expiry or death).

**Done:** the `SummonCast` clip; the painted summon wave (`Clap`) and smoke on every clone when it appears and when it goes (`Puff`); clones
copy the player's clips. **Left:** the support `MinionBlast`, and `CharacterGhost` if the afterimage is wanted (section 5).

- **Client VFX, what is left:** the blast itself (reuse `Puff` and the star pieces, drawn at the real blast radius). The clone model code is still
  inside `VFX/PhantomEcho.luau` (`makeGhost`, `anchorLoose`); extract it to `client/Core/CharacterGhost.luau` only when a second user needs it.
- **New support `MinionBlast`** (pt-BR "Detonacao", provisional). **It is a general Minion support, not an
  Echo support:** `requiredTags = { "Minion" }`, so it applies to **any** technique with the `Minion` tag,
  today only Phantom Echo (which counts as a Minion technique) and any future minion technique with no extra
  work. Nothing in its data, strings, code or VFX mentions Phantom Echo. It adds a Flat "added damage" modifier
  and an `AreaOfEffect` radius through the normal stack. Stat names, verified: added damage is `Damage` with `kind = "Flat"` (or
  `<Type>Damage`, such as `FireDamage`); area is `AreaOfEffect` (CLAUDE.md §9 regra 6: no parallel calculation). **Careful:** the Echo's
  support modifiers are handed to what the clones cast (`TechniqueModifiers.echoCloneSet`), so a plain Flat `Damage` on this support would
  also raise every cast of the clones. The blast needs its own way to carry its damage.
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
- **Verified: minions cannot die today.** `EchoSystem.finish` ends all clones of a caster at once (time over, or the caster died) and sends one
  `EchoEnded` with no positions; the client hides them all. So the "death" path is only the pure rule plus its test, until minions can
  take damage. **A renewed summon sends nothing today:** `EchoSystem.summon` replaces the entry without calling `finish`, so the blast of the replaced
  clones (see `MinionBlastRules` above) needs its own call there.
- **Tooltip:** support gets a dedicated line per modifier, "antes -> depois" for each equipped Minion technique
  it affects, and the automatic "Afeta: ..." list (computed from tags, never typed). Unlock level/cost in `Data/Supports.luau` (balance later).
- **Tests:** blast triggers exactly once per clone on expiry and on death (and not twice if both happen),
  not when the support is absent, blast uses the formula (crit, increased), support matches **any** technique
  with the `Minion` tag (test with a fixture minion technique that is not Phantom Echo, and with a non-Minion
  technique that must be rejected via `TagMatcher`), blast element follows the technique (and a conversion
  support), one-copy-per-build still holds, tooltip lines. Echo + Cannon reference combo stays green.

## 5. Flash Step -> "Passo Cintilante" (id stays `FlashStep`)

Goal: visible afterimage and trail, snappy slash. **Server rule unchanged** (`FlickerStrike`).

**Done:** both clips (`Dash` at the press, `Slash` on `FlickerStruck`, `Dash` fades out if the cast is refused) and the painted effect: trail, double
arc, impact star, floor ring at the splash radius. Clones jump to the target and strike too. **Left:** hitstop, the afterimage, and one small bug.

- **Ring size with Área Ampliada (bug):** the server grows the splash with `AreaOfEffect`, but the ring always uses the base `splashRadius`,
  because `FlickerStruck` does not carry the area scale. Add `areaScale` to that payload, as `TechniqueCast` already has.
- **Afterimage at `from`:** not built. The user approved the effect without it, so ask before adding it.
- **Hitstop:** via `ImpactFeel` on the splash hit.
- **Tooltip:** unchanged numbers; check the description string still has no digits.
- **Tests:** mostly asset contract (`StudioAssets.spec`) and `ImpactRules`; geometry of from/to is already
  covered. If trail length/thickness become formulas, a pure helper with a spec.

## 6. Gale Slash -> "Lua Cortante" (id stays `GaleSlash`)

Goal: a big crescent that grows with distance and pierces.

**Done:** `SlashA` and `SlashB`, which alternate; the painted sword arc, flying crescent and impact star. **Left:** everything below, except where it
says done.

- **Data / types:** `Effect.radiusGrowth?` (studs of hit radius per stud traveled, cap `radiusMax?`);
  `pierce` already exists in the data (set a balance value, e.g. 2; tooltip already shows pierce).
- **Shared rule:** `ProjectileRules.radiusAt(base, growth, cap, traveled)`; used by `ProjectileSim` (server
  hit test), `EffectGeometry.projectilePlan` / `OwnCastPredictor` (cliente), and the VFX scale. Same
  function in the three places.
- **Server:** `ProjectileSim` hit test uses `radiusAt` per step; Spiral orbit mode keeps the base radius
  (decision: orbit blades do not grow; document).
- **Client VFX** (`VFX/GaleSlash.luau`), what is left: the crescent has a fixed width (`BladeWidth` Attribute, 7.5 studs) that does not follow the hit
  radius (1.5). It must scale with `radiusAt`, starting at today's size. Optional ground scar as a later step.
- **Animation clips:** done (0.37 s each, cooldown 0.45 s).
- **Tooltip:** hit radius "inicial -> final" line, pierce line (existing).
- **Tests:** `radiusAt` (0 traveled, cap, negative growth rejected), previsor hit matches server hit at the
  same distance, pierce count with growing radius, Multiply fan keeps spread, preview fixture, text.

## 7. Studio assets, contract and delivery

- Done: the painted templates in `Assets.VFX.<Id>`, the Animations in `Assets.Animations.<Id>` and their cases in `StudioAssets.spec`.
- Left: `ReplicatedStorage.Config.ImpactFeel` (Attributes) with its case in the spec, and any template for `MinionBlast` (in one
  `ChangeHistoryService` recording, reuse before duplicating).
- **Animations must be published under the same owner (user or group) as the experience** or they will not
  play in-game. They are: the experience belongs to the user's own account. The ids live in the `Animation` instances in the place, and the
  table in 1.1 is their copy in git: update it when a clip changes.
- Shared assets are Roblox Packages: publish to Package after editing, and open Hub/Act1 so AutoUpdate pulls
  them (CLAUDE.md §17). The Rojo plugin must be connected in each place to receive new code.

## 8. Order of work for what is left (small commits, each step ends with the three checks + Play)

Done: palette and payloads, animations, painted effects for the 5 techniques.

1. 6 Lua Cortante (self-contained rule, tests, tooltip, then scale the crescent).
2. 1.4 `ImpactFeel` (hitstop needs a function in `TechniqueAnimator`).
3. 4 The general support `MinionBlast`.
4. 2 Onda Celeste (touches `BeamSim`; the riskiest server change).
5. 3 Esfera Turbilhao (multi-hit plan, then the effect follows the plan).
6. 1.5 display names, together with the technique they belong to.
7. Knockback plan separately.

No new Blender delivery blocks these steps. `technique-rework-blender.md` is the original art spec: where it and the uploaded clips or templates
differ (for example its `VFX_<Id>_..._{Glow,Mid,Core}` meshes), the game is right.

**Testing in Play:** a new Play starts at level 1 with only Corte Vendaval, and Studio saves are not kept, so this is not a bug. Give XP from a
temporary script or spec, then fire the `Unlock` remote for each technique. After a death the player must pick an option on the death screen.
Remove the temporary script before saving the place.

## 9. Decisions

Decided:
1. Esfera Turbilhao later hits: judged at the instant of each hit (only the first uses rewind).
2. Support "Detonacao" (`MinionBlast`): a general Minion support (tag `Minion`, works on every minion
   technique, including Phantom Echo); the minion blasts whenever it disappears (expiry or death), once per minion.
3. Lua Cortante orbiting blades (Spiral): fixed base radius, no growth.
4. Technique animations: seen by all players, through the Animator's own replication (1.1). Future option, logged in
   `known-issues.md`: hide the other players' animations on phones.
5. Looks (2026-12-27): the user approved the clips and the painted style of all 5 techniques. Do not restyle them while doing the rules.

Still open (default proposal, change if you disagree):
6. Knockback: separate plan after this one; the final burst deals damage only for now.

## 10. Risks

- Animation anticipation longer than the server cast delay makes the hit look late. Mitigation, in place: `clip.py` refuses a hit after
  0.12 s.
- Painted effects cost on mobile with 4 players + monsters. In place: pool, caps, reduced version. Still missing: a test on a real phone.
- An effect that no longer matches the hit once the rules change (beam width, crescent size, burst radius). The effect must call the same
  shared function as the server, never its own number.
- Echo clones multiply every effect (animations, VFX). Check performance with Echo + Cannon + Multiply.
- A payload change touches server, client and previsor at once: land it in one small commit with its spec.
