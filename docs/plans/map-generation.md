# Plan: procedurally generated maps

Status: **phases A and B played in Studio** (greybox, seed 7, level 1: map built, monsters fought, boss gate opened and locked). **Phase C built** (played solo at level 1; party rules covered by specs only). **Phase D built**: chests tried in Studio (Act1 test mode); the `Run` place exists and the teleport from the hub was played by the user.
Art side: [`map-3d-pipeline.md`](map-3d-pipeline.md).

## 1. Decisions

| # | Topic | Decision |
| --- | --- | --- |
| 1 | Run | One map ending in a boss, 8-12 minutes |
| 2 | Start | A portal in the hub, where the player picks a theme |
| 3 | Progression | No map tiers; only character level |
| 4 | Death | Respawn at a checkpoint |
| 5 | Map feel | Indoor dojo for the first theme |
| 6 | Boss gate | Opens after about 60% of the packs are dead |
| 7 | Events | Chest rooms, with more rare monsters |
| 8 | Carrying | XP: a party whose highest player is at most 3 levels above you pays more than solo; 4 or more pays less than solo. Loot is capped, and equip level comes from item level |
| 9 | Party | +50% monster health per extra player; loot stays per player |
| 10 | Zone level | Highest level in the party, locked when the run starts |
| 11 | Zone rewards | Rarity odds and rare monster chance grow with zone level, with caps |
| 11b | Loot scarcity (phase C) | Good loot is hard to find at every level, to give players a reason to keep playing |
| 12 | Content | 6 monsters, 2 bosses, 1 theme |
| 13 | Player test | Done |

### Assumptions (say if any is wrong)

- Until the party system exists, the players standing on the hub portal pad go together, up to 4, with no late join. See section 6.1.
- Each run gets its own reserved server.
- Packs do not respawn inside a run.
- After the boss dies, the return portal stays open and the map does not reset.
- A new place, `Run`, is created for generated maps. `Act1` keeps working until `Run` replaces it.
- "More rares" in chest rooms means rare monsters. The chest itself gives each player 2 extra items at normal odds (decided in phase D; a guaranteed Rare would break the target in section 5).

## 2. Flow

```
hub portal pad ─▶ reserved server (place "Run") ─▶ wait for the party (15 s at most)
  ─▶ zone level = highest level in the saved profiles ─▶ seed ─▶ layout ─▶ checks
  ─▶ build ─▶ populate ─▶ wait for the navmesh ─▶ spawn players at the entrance
```

The level comes from the server's saved profiles. The hub writes the run's roster to `MemoryStoreService`, keyed by the reserved server, and the run server reads it there. Teleport data is not trusted, because a client can tamper with it.

When you press Play directly in the `Run` place, it generates as soon as your save loads, using the Workspace Attributes `MapSeed` and `MapTheme`. `MapLevel` above 0 forces the zone level (Studio only; 0 = the party's).

Until phase D there is no roster: the run server waits for the saves of the players already in it (15 s at most), and they are the party.

## 3. Layout

A grid of 64-stud cells. Each cell is one room; rooms connect through their sides.

1. **Main path:** a random walk that never crosses itself, 6-8 cells from the entrance to the boss. On a dead end it steps back.
2. **Boss arena:** takes a free 2 × 2 block at the end (128 studs, enough for the 100-stud arena).
3. **Branches:** 2-3 side paths of 1-2 cells. 1-2 of them end in a chest room.
4. **Loop:** with some chance, connect two neighbouring cells that are not connected, so the player does not walk back.
5. **Checks:** boss and every chest reachable, nothing overlapping, loop does not skip most of the main path. On failure, try the next derived seed; after 20 failures use a straight fallback layout.

This is a randomized depth-first search (the "recursive backtracker") limited to a few cells, plus one braiding step. It gives routes without the dead-end maze feel.

Every cell has the same floor. Walls are separate 16-stud modules that the generator places along closed sides, with a wide doorway where two cells connect, so rooms need no per-shape pieces.

### Dressing and the camera

The camera is fixed on the +X / +Z side, so a room with tall walls all round would hide the player. Floors carry no walls; they are placed per side:

| Closed side of a cell | What goes there |
| --- | --- |
| Faces −X or −Z, with no cell behind it | Tall wall (paper screens) |
| Faces +X or +Z, or has a cell behind it | Low rail, under 4 studs |

The wall modules carry their own collision. Markers and decoration must not block attacks.

## 4. Population

| Field | Rule |
| --- | --- |
| Monster pool | `Data/Themes` lists monster ids; a monster appears only if `zone level ≥ minLevel` |
| Boss | Drawn from the theme's bosses with `minLevel` met |
| Packs | One or two per cell, about 14 per run, built from pack recipes (for example 3 melee + 1 ranged); none in the entrance cell |
| Level offset | +0 near the entrance, +1 past the middle and in branches, +2 for the boss |
| Chest room | Rare chance 60%, at least one rare. The chest opens when its pack is dead; one roll per player |

`minLevel` defaults to 1. The first roster is Grunt, Spitter, Skitter (level 1) and three new monsters (suggested levels 5, 10 and 15); bosses are Colossus (1) and one new (10). Names and behaviours of the new ones are still to be designed.

## 5. Scaling

All numbers are starting values and live in `Data/`.

| What | Rule |
| --- | --- |
| Monster level | zone level + pack offset, using the existing curves |
| Party health | `More` +50% per extra player, a `Modifier` with source `party`, through the same `ModifierStack` |
| Item rarity | Normal 73.9 / Magic 25 / Rare 1.1 at item level 1; Rare + 0.125 per level, cap 13.5 (Normal gives up the same amount). Target per solo run: level 1 about 1 Rare in 3 runs; level 100 about 5 |
| Drops | Normal monster 25% for 1 item; rare monster 1-2; boss 4, no guaranteed Rare |
| Affix tiers | Weights 10 / 7 / 4 / 2 / 1 for T1-T5 among the unlocked ones |
| Rare monsters | 20% + 0.2 per level, cap 35% (chest rooms 60%) |
| XP | By the gap to the zone level, see 5.1 |
| Far below the zone: loot | That player's item level and rarity odds use at most `player level + 3` |
| Equip level | The highest of the base's and every affix tier's level requirement |

Items already equipped stay equipped under the new equip rule; it applies on the next equip.

### 5.1 XP in a party

`gap` = zone level − the player's **current** level. It is measured from the party, not from the monster, so the +1 and +2 pack and boss offsets never trigger it. A solo player always has gap 0 (or less, after levelling up inside a run).

| Situation | XP per kill |
| --- | --- |
| Solo | Today's rule, unchanged |
| Party, gap 0-3 | The monster's normal XP, +10% per extra player (max +30%) |
| Party, gap 4 or more | **A solo kill at the player's own level** × 25%, minus 5 points per level above 4, floor 5%, never below 1 XP |

The monster's own level is ignored from gap 4 up, because XP grows 12% per level and would cancel any percentage penalty. The 25% leaves room for a strong friend killing up to 3× faster than the player would alone and still paying less. That speed factor is a guess to confirm by playing.

The step from gap 3 to gap 4 is large on purpose.

## 6. Code changes

| Part | File | Change |
| --- | --- | --- |
| Layout | `shared/Domains/World/LayoutRules.luau` | New, pure: seed → cells and connections. No Roblox types, RNG injected |
| Dressing | `shared/Domains/World/DressingRules.luau` | New, pure: layout → which side gets tall or low props |
| Population | `shared/Domains/World/PopulationRules.luau` | New, pure: layout + theme + level → area definition |
| Scaling | `shared/Domains/World/RunScalingRules.luau` | New, pure: the table in section 5 |
| Data | `shared/Domains/World/Data/Themes.luau` | New: pool, bosses, pack recipes, sizes, limits |
| Data | `Monsters.luau`, `LootTables.luau`, `Places.luau` | `minLevel`, chest source, `Run` place |
| Build | `server/Domains/World/InstanceService.luau` | New: seed, clone templates into `Workspace.Run`, hand the area to `AreaService` |
| Areas | `AreaService`, `AreaRules` | Accept an area built at runtime; no respawn; new `Locked` phase for the boss until 60% |
| Client | `AreaController` | Receives the run's boss id and gate state instead of reading `Data/Areas`; shows gate progress |
| Travel | `TravelService`, `TravelRules` | Reserved server; sends the whole roster in one teleport |
| Items, XP, loot | `ItemFactory.levelReq`, `XpRules`, `LootService` | Section 5 |

Generated maps use the same parts `AreaService` already looks for (`AreaEntrance`, `Packs`, `Checkpoints`, `BossArena`, `BossGate`, `BossSpawn`, and so on), so combat and boss code stay.

### 6.1 Room for the party system (the next feature)

Map generation only knows a **run roster**, never how the group was formed.

| Piece | Now | With the party system |
| --- | --- | --- |
| `server/Domains/Party/PartyService.membersFor(player)` | Players on the portal pad | The player's party, from invites |
| `shared/Domains/Party/PartyRules` | Size cap (4), no duplicates | Also leader, invite, leave, kick |
| Roster `{ partyId, leaderId, userIds }` | Built at departure | Same shape, kept between runs |
| Travel, zone level, scaling, XP, loot | Take the roster | Unchanged |

Rules that keep the later change small:

- Zone level, party health and the XP bonus take the **list of members**, not "everyone in the server".
- The roster is fixed when the run starts. The reserved server's access code is stored with it, so rejoin or late join can be added without a new flow.
- The leader field exists from the start (the first player on the pad) although nothing uses it yet.

Left for the party plan: invites and UI, late join and rejoin, what happens when the leader leaves, and whether parties can form across hub servers.

## 7. Phases

Each phase is its own branch, ends with `bash scripts/check.sh` green, and the specs listed.

| Phase | Delivers | Specs |
| --- | --- | --- |
| A | Layout and dressing rules, with a text drawing of any seed in Studio | `LayoutRules`: same seed same map; path length, boss reachable, no overlap, loop limit, fallback, 500 seeds keep all rules. `DressingRules`: no tall prop on a camera side or in front of a neighbour, for every rotation |
| B | `Run` place plays with greybox floor templates and today's 3 monsters | `PopulationRules`: `minLevel` filter, pack counts, offsets, empty entrance, chest rares. `AreaRules`: 60% gate boundaries, no respawn. `StudioAssets`: floor template contract |
| C | Zone level, party health, rarity, limits for low players | `RunScalingRules`: caps, party of 1 and 4. `XpRules`: solo unchanged; gap 3 and 4 edges; on the real data, for levels 1-100, a party kill at gap 0-3 pays more than solo and at gap 4+ pays less; levelling up mid-run changes the gap. `ItemFactory.levelReq` |
| D | Hub portal pad as the first `PartyService`, roster, reserved server, chests, return portal | `PartyRules`: size cap, duplicates, a member who left. `TravelRules`: missing member timeout. Chest: opens once per player, only after its pack dies |
| E | First theme's art (see the pipeline doc) | `StudioAssets`: every theme template and socket prop exists |
| F | 3 new monsters and 1 new boss | Data invariants for the new entries |

Phase 0, after approval: update `CLAUDE.md` (scope, §14, §17) so it no longer describes the three fixed areas as the plan. The GDD may need the same change.

## 8. To check while building

- `StreamingEnabled` on the `Run` place: markers and the gate may reach the client late.
- How long the navmesh takes to include freshly cloned floors.
- Phone frame rate with a whole map loaded.
- Private server limits for teleports in the published game.

## 9. Phase B: how to try it

In Act1, without a new place: paste `art/tools/mapkit/studio_testmode.luau` into the command bar, press Play, then paste it again to get the fixed areas back. The greybox templates are already there.

In a new place with the Rojo plugin connected:

1. Paste `art/tools/mapkit/studio_greybox.luau` into the command bar (edit mode). It creates the greybox templates and the Workspace Attributes.
2. Delete the Baseplate and any SpawnLocation in Workspace. The place still needs the shared Packages (`Config`, `Assets`, screens).
3. Press Play. The Output prints the seed and a drawing of the map. Set `MapSeed` to replay a map and `MapLevel` (above 0) to force the zone level.

To use the dojo art instead of the greybox floor and walls, paste `art/tools/mapkit/studio_assemble.luau` after the greybox script. It loads the uploaded kit, so the place must belong to the same account. The props are built into `Dojo.Props`; the generator does not place them yet.

Built differently from the table in section 6: `BuildRules` (positions of pieces and markers) is its own pure module, Not in yet: gate progress on screen (needs a HUD label made in Studio), chests, and a way back to the hub (phase D).

## 10. Phase D: what is left to do by hand

Done: the `Run` place exists (placeId in `World/Data/Places.luau`) and the teleport was tried.

To recreate it (or add another generated place): publish a copy of `Act1` as a new place, which keeps the Packages, the `Spectre` collision group and the dojo templates; delete `Area1` to `Area3` and the `Baseplate`; run `art/tools/mapkit/studio_greybox.luau` to set the Workspace Attributes; add the placeId to `Places.luau`. The hub portal comes from `art/tools/mapkit/studio_runportal.luau`.

Not built: picking a theme on the portal (there is one theme) and the gate progress label.

Differences from section 6: the reserved server is chosen with `TeleportOptions.ReservedServerId` (a GUID, also the roster's MemoryStore key), and the leader is whoever used the portal, not the first on the pad.

