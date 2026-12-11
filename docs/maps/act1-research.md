# Act 1 map: layout research

Purpose: find layout principles used by real ARPG campaigns and turn them into rules for our own map.
We use **principles only**. The Act 1 layout is original; no existing map is copied or traced.

## What the sources say

| Finding | Source |
| --- | --- |
| Path of Exile's Act 1 is mostly a chain of zones, and each zone has its own shape: "Linear", "a small, circular zone", "a wide open area", "a cave with tunnels connecting larger areas", "made up of several rooms" | [Maxroll PoE campaign guide][maxroll] |
| Optional side zones hang off the main chain and usually end in a boss "across from the entrance" | [Maxroll][maxroll] |
| Landmarks show the way: a large bridge, small stones along the path, a trail of blood, a whale skeleton beside an entrance | [Maxroll][maxroll] |
| Waypoints are usually right at the start of a zone, or about halfway through a long one | [Maxroll][maxroll] |
| Grim Dawn rewards exploring with "alternate routes through levels" and "remote side areas with unique boss encounters" | [Grim Dawn exploration guide][grimdawn] |
| Titan Quest II mixes "open roaming spaces and structured points of interest", with smaller side locations in between | [THQ Nordic dev diary][tq2] |
| "A dead end says 'Stop!' while a loop says, 'Go!'" A loop feels less like backtracking | [Game Developer, loopy design][loops] |
| Diablo II's team scrapped its Act IV layouts because they were "a bit too empty and similar" | [Game Developer, Diablo lessons][diablo] |
| Last Epoch players complained about zones that were too large and confusing, with many dead ends. Some suggested putting loot or mini-bosses in the dead ends. Others warned that more linear zones would feel like a corridor | [Zone layout thread][le1], [Are zones too big?][le2], [Leveling thread][le3] |
| Arena size should follow how far the player can move | [Game Developer, melee level design][melee] |

The Last Epoch rows and the arena row come from search summaries; I did not read those pages in full.
The other rows come from pages that were opened and read.

**Not found:** published numbers for pack spacing, path length or arena size in ARPGs. Those rules below come from our own game data.

## Rules for our map

From the research:

1. **One shape per area.** Open grounds, winding forest, tight shrine.
2. **The main path is always readable.** One continuous visual line (road, lanterns, stairs) and one landmark per area.
3. **No empty dead ends.** Every branch ends in a pack with better odds of a rare, or rejoins the main path.
4. **Short branches.** About 10 s of walking at most, so a wrong turn costs little.
5. **A checkpoint at the start of each area** and one outside the boss gate.

From our game data:

| Rule | Reason |
| --- | --- |
| Main path 900-1100 studs | 60-70 s of pure walking at 16 studs/s |
| 15 packs, about 60 monsters | XP and loot budget for 20-30 min |
| At least 70 studs between pack centres | Monsters notice players at 40-45 studs; the gap keeps packs from chaining |
| At least 50 studs between a checkpoint and a pack | Nobody respawns into a fight |
| Boss spawn more than 60 studs from the gate | The longest technique reaches 60 |
| Paths at least 24 studs wide | Room to roll (14 studs) and to leave a Grunt's 5-stud slam |
| No tall walls on the camera side of a fight | The camera is fixed at 35° yaw and 55° pitch, so it sits on the +X / +Z side |

[maxroll]: https://maxroll.gg/poe/getting-started/campaign-guide
[grimdawn]: https://www.grimdawn.com/guide/gameplay/exploration/
[tq2]: https://thqnordic.com/news/a-setting-of-mythic-proportions-new-titan-quest-ii-dev-diary-shows-the-mythological-level-design
[loops]: https://www.gamedeveloper.com/design/loopy-design-encourages-longer-play-sessions
[diablo]: https://www.gamedeveloper.com/design/7-design-lessons-from-the-history-of-diablo
[le1]: https://forum.lastepoch.com/t/zone-layout-and-graphical-style/18102
[le2]: https://forum.lastepoch.com/t/are-zones-too-big/13219
[le3]: https://forum.lastepoch.com/t/leveling-system/40446
[melee]: https://www.gamedeveloper.com/design/level-design-for-melee-combat-systems
