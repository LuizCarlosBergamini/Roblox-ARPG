# MVP progress: days 13-14

What is done, what is left in the plan, and what only you can do. Updated 2026-12-11.

Bugs still to fix and checks still to run are in [`known-issues.md`](known-issues.md).

## Where we are

| Phase | What | Status | Where |
| --- | --- | --- | --- |
| 1 | Bug fixes | **Done** | PR #23, merged |
| 2 | Tooltips and support compatibility | To do | |
| 3 | Map research, layout and style guide | **Done**, not on GitHub yet | local branch `docs/act1-map` |
| 4 | Pack respawn and XP, potion, forge level | To do | |
| 5 | Burn, Chill and Shock | To do | |
| 6 | Three-area map (greybox) | **Done**, waiting for merge | PR #24 |
| 7 | Balance | To do | |
| 8 | Player test | To do | |

Suggested order: 2, 4, 5, 7, 8. Balance comes after 4 and 5 because both change the numbers.
The phases left add up to about 6 working days in the original estimate.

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

### Phase 3 - Map on paper (branch `docs/act1-map`)

- Research on ARPG maps, with sources, in `docs/maps/act1-research.md`.
- Three layouts drawn to scale. **Layout C was approved**; its coordinates are in `docs/maps/act1-layout-c.json`.
- A 3D style guide for the three areas, in `docs/art/act1-style-guide.md`.

### Phase 6 - Three-area map (PR #24)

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

## Still to do

The numbers below are starting values. Phase 7 decides the final ones by playing.

### Phase 2 - Tooltips and support compatibility (about 1.5 days)

- Techniques and supports show final numbers, calculated by the same code as the server.
- A support shows before → after for each equipped technique it affects.
- The unlock screen says which techniques a support affects **before** the player spends a point.
- Hover on PC, tap to pin on mobile.
- Special cases get their own text: Eco Fantasma (clones), Canhão Celeste (charge range), Espiral.
- **Main spec:** for every technique × support pair, the tooltip equals the server's damage.

### Phase 4 - Progression, potion and forge level (about 1.5 days)

| Part | What it does |
| --- | --- |
| Pack respawn | A dead pack returns after about 180 s, if no player is near. Today packs in areas 1 and 2 never return |
| XP | Farming a lower area must never beat moving on. XP per monster level grows faster than monster health (5% → about 12%), and monsters well below the player's level give much less |
| Potion | 3 charges, about 40% of max health over 2 s. Kills refill it; checkpoints and respawning fill it completely. Key `1` on PC and a button on mobile |
| Forge level | The sum of an item's tier points can't go above the character's level. The level needed to equip the item doesn't change |

### Phase 5 - Elemental effects (about 1.5 days)

| Effect | Caused by | Starting value |
| --- | --- | --- |
| Burn | Fire hits | 30% of the hit's damage over 3 s |
| Chill | Ice hits | 20% slower movement for 2 s |
| Shock | Lightning hits | Target takes 15% more damage for 3 s |

- They work on players and monsters. Monsters get them from new rare modifiers: Burning, Frozen and Charged.
- They need VFX, small icons on the HUD and a line in the tooltips.
- Chill on players has to go through the movement check, and be tested with lag.

### Phase 7 - Balance (about 1 day)

Targets: 20-30 min to the first boss kill, 1-3 deaths to the boss, a boss fight of about 2 min, and 20-25 items per run.

- First, a spec that calculates a whole run from the real data, so later edits can't break the targets unnoticed.
- Then tune the boss's health, the supports Multiplicar, Carga Dupla and Sobrecarga, Núcleo Espiral, item and shard drops, and XP (level 3 / 5 / 7 at the end of areas 1 / 2 / 3).
- A technique with 2 good supports should deal about 2x its damage.
- Full runs with 3 different builds, recording time, deaths and level.
- Decide what to do about players who run past the monsters (see `known-issues.md`).

### Phase 8 - Player test (about half a day to prepare)

- Analytics events: level and time, deaths by area, supports equipped per technique, boss attempts and kills.
- An observation sheet and a short form in Portuguese, in `docs/playtest/`.
- Update the schedule and module list in `CLAUDE.md`.

**It worked if** most players change supports on their own, can explain one combo, and finish in 20-30 min.

**If time runs short**, cut in this order: monsters applying elemental effects to players, then analytics. Bugs, tooltips and balance stay.

## Your part

- [ ] On PR #24, change the base from `fix/mvp-bugs` to `main`, then merge. PR #23 is already merged, and without this the map code never reaches `main`.
- [ ] Publish the code and the Act 1 map together. With the old code, the new area 1 has no monsters.
- [ ] Update the Hub place with the same code. Client and server messages changed in PR #23.
- [ ] Decide whether `docs/act1-map` becomes a PR.
- [ ] Run the phone checks listed in `known-issues.md`.
- [ ] Phase 7: play at least one full run on PC and one on a phone.
- [ ] Phase 8: find 4-6 players, on PC and mobile, and watch them play.
