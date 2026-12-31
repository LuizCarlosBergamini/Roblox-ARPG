# MVP progress: days 13-14

What is done, what is left in the plan, and what only you can do. Updated 2026-12-16.

Bugs still to fix and checks still to run are in [`known-issues.md`](known-issues.md).

## Where we are

| Phase | What | Status | Where |
| --- | --- | --- | --- |
| 1 | Bug fixes | **Done** | PR #23, merged |
| 2 | Tooltips and support compatibility | **Done** | PRs #27 and #28, merged |
| 3 | Map research, layout and style guide | **Done** | `docs/maps/`, `docs/art/` |
| 4 | Pack respawn and XP, potion, forge level | **In review** | #29 merged; #30 and #31 open |
| 5 | Burn, Chill and Shock | **In review** | #32 and #33 open (#33 is based on #32) |
| 6 | Three-area map (greybox) | **Done** | PR #25, merged |
| 7 | Balance | **Done** (confirmed by the owner) | |
| 8 | Player test | **Done** (confirmed by the owner) | |

Suggested order from here: merge #30, #31, #32, #33, then 7, then 8. Balance comes after 4 and 5 because both changed the numbers.
Phases 7 and 8 add up to about 1.5 working days in the original estimate, plus your playing time.

## Done

### Phase 1 - Bug fixes (PR #23)

**Combat and techniques**
- A refused technique gives back the energy. Before, refusals could lock every technique.
- Attack speed from gear really shortens the cooldown.
- A monster hit from far away comes after whoever hit it.
- The boss only takes damage from, and only targets, players in its arena or already in the fight.

**Items and forge**
- Swapping gear no longer heals or refills energy.
- Dragging an item onto the forge opens it there, and its place in the bag looks empty.
- Dragging the item's header (name, type, potential) takes it back to the bag or to its slot.
- The forge buttons unlock after 2 s if the server doesn't answer.
- A second finger on the screen can't take over an item drag.

**World and network**
- A lag spike no longer pulls a walking player back.
- A monster going home walks around walls instead of getting stuck.
- If a character fails to load, the game keeps trying instead of leaving the player without a screen.

### Phase 2 - Tooltips (PRs #27 and #28, merged)

- **Numbers from the server's own code.** `TechniquePreview` calculates damage per hit, hit count, crit, cost, cooldown and area with the same functions the server uses; `TechniqueText` turns them into pt-BR lines. Damage is "before enemy defences".
- **Key spec:** for every technique × support (none, each alone, every pair) the preview equals the server's damage.
- **Support tooltip:** each modifier, the energy multiplier, and before → after per equipped technique it affects, e.g. `Corte Vendaval: 12 → 25 (3 × 8.4, if all hit)`.
- **Unlock screen:** support cards say "Afeta: …" (every technique it affects, on the bar or not) before the player spends a point.
- **Special cases:** Eco Fantasma shows clones and clone damage (never a hit), Canhão Celeste shows a damage range over the charge, Espiral reads differently on beams and projectiles. Descriptions no longer carry hand-typed numbers.
- **UI:** hover on PC, tap to pin on mobile (the HUD bar tooltip is PC only). Choosing a support highlights the techniques it affects and bolds the tags it requires.
- The charge, clone and splash modifiers moved from the server to shared code (`TechniqueModifiers`), so the server and the tooltip share one source.
- **Claude skill `new-game-skill`** (`.claude/skills/`): required whenever a technique or support is created; states the tooltip rule, a file map and what to ask first. Referenced in `CLAUDE.md` §13.

### Phase 3 - Map on paper

- Research on ARPG maps, with sources, in `docs/maps/act1-research.md`.
- Three layouts drawn to scale. **Layout C was approved**; its coordinates are in `docs/maps/act1-layout-c.json`.
- A 3D style guide for the three areas, in `docs/art/act1-style-guide.md`.

### Phase 6 - Three-area map (PR #25)

| Area | Name (provisional) | Monsters | Content |
| --- | --- | --- | --- |
| `Area1` | Pátio do Dojo Partido | Level 1-2 | 5 packs, 2 of them optional |
| `Area2` | Bambuzal dos Peregrinos | Level 3-4 | 5 packs, 2 of them optional |
| `Area3` | Santuário do Sino Rachado | Level 5-6, boss 7 | 5 packs, 2 of them optional, and the boss |

- 61 monsters plus the boss, up from 17. Just walking from the spawn to the boss gate takes about 70 s.
- Monsters in optional packs have a 35% chance of being rare, against 20% on the main path.
- There is a checkpoint at the start of each area and one outside the boss gate. Only one is active at a time.
- 30 s after the boss dies, only area 3 resets, and only players inside it go back to its entrance.
- An area without a boss no longer needs an arena in Studio.
- The old map was removed from the place. It is in version 192 of the place's history.

**Left for the 3D modelling:** the ground is flat, without the climb to the shrine, and the landmarks are plain blocks.

## In review

The numbers below are starting values. Phase 7 decides the final ones by playing.

### Phase 4 - Progression, potion and forge level

| Part | PR | What it does |
| --- | --- | --- |
| Pack respawn and XP | #29, **merged** | A dead pack returns after 180 s if no living player is within 90 studs (more than any monster's aggro range). XP per monster level grows 12% (health grows 6%), base XP was lowered to keep today's pace, and a player more than 2 levels above a monster loses 30% of its XP per extra level (floor 5%). A spec on the real data checks that the next area pays more XP per point of health than the current one, from its intended level up |
| Forge level | #30 | An item's forge level is the sum of its affix tier points (T1 0, T2 2, T3 5, T4 9, T5 14). A craft that would pass the character's level is refused (`ForgeLevelTooHigh`). Adding at T1 and salvaging are never blocked; items already above the limit keep working but can't be upgraded. The panel shows `Nível de forja: X / Y` and the level a blocked upgrade needs |
| Potion | #31 | 3 charges, 40% of max health over 2 s. Kills refill it (1/12 of a charge, 1/3 for a rare, a full one for the boss); a new checkpoint and respawning fill it. Key `1`, d-pad down, and a mobile button. Charges aren't saved. Refuses at full health, with no charge, or while a heal is running |

### Phase 5 - Elemental effects (PRs #32 and #33)

| Effect | Caused by | Starting value |
| --- | --- | --- |
| Burn | Fire hits | 30% of the hit's damage over 3 s |
| Chill | Ice hits | 20% slower movement for 2 s |
| Shock | Lightning hits | Target takes 15% more damage for 3 s |

- **#32, rules and server.** Only the strongest instance of each effect counts. Resistance weakens Chill and Shock, not Burn (it is born from damage already resisted). A perfect dodge avoids the effect. Shock is one more multiplier in `DamageCalculator`. Burn ticks credit XP and kills to whoever burned the target and can't crit, leech or cause other effects. Chill goes through `MovementService` (players) and `MonsterService` (monsters). New rare monster modifiers Burning, Frozen and Charged (at most one per monster; 10% / 35% / 50% of rares by area). Technique tooltips show the effect line and Selo do Fogo says it makes the technique cause Queimadura.
- **#33, visuals.** Three VFX templates (`Assets.VFX.Ailment_*`) attached to the target's body and `HUD.AilmentIcons` with the time left. Based on #32.

**Checked in Play:** Burn ticks, Chill 16 → 12.8 walk speed and back, Shock ×1.15 on the next hits, the VFX on the player and on a monster, the HUD countdown, the potion (charges, heal, refusal while healing, the `1` key). Forge level and pack respawn are covered by specs only.

## Still to do

### Phase 7 - Balance (about 1 day)

Targets: 20-30 min to the first boss kill, 1-3 deaths to the boss, a boss fight of about 2 min, and 20-25 items per run.

- First, a spec that calculates a whole run from the real data, so later edits can't break the targets unnoticed.
- Then tune the boss's health, the supports Multiplicar, Carga Dupla and Sobrecarga, Núcleo Espiral, item and shard drops, and XP (level 3 / 5 / 7 at the end of areas 1 / 2 / 3).
- A technique with 2 good supports should deal about 2x its damage.
- Also tune what Phases 4 and 5 added: pack respawn delay, potion refill and healing, forge level points, ailment values and the elemental modifier chances.
- Full runs with 3 different builds, recording time, deaths and level.
- Decide what to do about players who run past the monsters (see `known-issues.md`).

### Phase 8 - Player test (about half a day to prepare)

- Analytics events: level and time, deaths by area, supports equipped per technique, boss attempts and kills.
- An observation sheet and a short form in Portuguese, in `docs/playtest/`.
- Update the schedule and module list in `CLAUDE.md`.

**It worked if** most players change supports on their own, can explain one combo, and finish in 20-30 min.

**If time runs short**, cut analytics first. Bugs, tooltips and balance stay.

## Your part

- [x] **Review and merge** #30, #31, #32, then #33 (#33 builds on #32; GitHub will retarget it to `main`).
- [x] **Publish to Package** (right-click in the Act 1 Studio), so the Hub gets the new assets: the tooltip templates in `SupportPanel`, `UnlockPanel` and `HUD` (Phase 2); `HUD` and `MobileControls` for the potion (#31); `ReplicatedStorage.Assets` and `HUD` for the ailments (#33). Say which ones you already did.
- [x] Publish the code and the Act 1 map together. With the old code, the new area 1 has no monsters.
- [x] Update the Hub place with the same code. Client and server messages changed in PR #23, and again with the potion and the ailments.
- [ ] Run the phone checks listed in `known-issues.md`, plus: tap-to-pin tooltips, the potion button, and the ailment icons on the smallest screen.
- [ ] Look at the new visuals (potion slot and button, ailment particles and icons). They were built by number only and need your eye.
- [ ] **Decide:** should bosses be immune to Chill? Today they are not.
- [x] Phase 7: play at least one full run on PC and one on a phone.
- [x] Phase 8: find 4-6 players, on PC and mobile, and watch them play.

## Not checked yet

- Respawning a pack in Play (kill it, wait, see it return) and a real craft in the forge panel. Both are covered by specs only.
- Chill with 150 ms of latency plus jitter. It uses the same speed path as the Canhão charge, which already passes the movement check, but latency could not be simulated.
- Refilling the potion on kills and checkpoints end to end (specs only).

## Working notes

- The Phase 4 and 5 branches were built in a separate worktree (`Roblox-ARPG-phase4`) so your Studio could keep testing the earlier PRs. Its Rojo server (port 34873) is stopped; the Act 1 Studio plugin may still point at it, so reconnect it to your usual port.
