---
name: new-game-skill
description: ALWAYS invoke this before creating, adding, or changing an in-game "skill" of the ARPG, meaning a technique (TechniqueDef, e.g. Canhão Celeste) or a support (SupportDef, e.g. Multiplicar). Use it for any request like "add a technique", "new support", "new skill for the game", "new effect kind", or when editing Data/Techniques.luau or Data/Supports.luau. It holds the mandatory tooltip rule, the condensed file map, and the information to collect before writing code.
---

# New in-game skill (technique or support)

"Skill" here means a **technique** or a **support** of the game, not a Claude skill. Read `CLAUDE.md` §2, §9 and §16 as well; if they disagree with this file, `CLAUDE.md` wins.

## The rule (not optional)

**Every new technique and every new support ships with its tooltip, in the same change.** The tooltip numbers come from `TechniquePreview`, which calls the same functions as the server (`SupportResolver.resolve`, `DamageCalculator.preview`, `EffectGeometry`, `TechniqueRules`). Never type a number in a description string and never write a second damage formula for the UI.

A new skill is done only when all of these hold:

1. The `TechniquePreview` key spec passes for it. The spec iterates `Data/`, so a new entry is covered automatically; it must stay green.
2. A technique tooltip shows: damage per hit (before enemy defences), hits per use, crit, shape (area, beam width, projectile count, pierce), cost, cooldown, range. Special behaviour has its own text (clones, charge range, spiral). Ask for possible new lines if the effect is new.
3. A support tooltip shows every modifier as a **dedicated line** (no `Stat: value` fallback), the energy multiplier, and `before → after` for each equipped technique it affects.
4. The unlock screen shows the support's "Afeta: ..." line before the player spends a point (automatic through `SupportRules.affectedTechniques`; check it reads well).
5. `descriptionKey` text has **no digits** (the spec `descriptions no longer carry hand-typed numbers` enforces it).

## Supports are general, never per technique (not optional)

**No support is created for a single technique.** A support is defined by tags (`requiredTags`, `excludedTags`) and modifiers, and `TagMatcher` decides which techniques it affects.

- A support's data, strings, code and VFX never mention a technique id. If a support seems to need one, the design is wrong: find the tag that describes the behavior and build the support on it. If no tag fits, add one in `Constants.TAGS` and say so.
- A new effect hook for a support (for example a blast when a minion disappears) goes into the generic effect strategy for that kind of effect (`Effects/<Kind>.luau`), keyed on the stack's modifiers, never into code named after one technique.
- Ask: "which other techniques, today or in the future, would this support work on?" Write the answer in the plan. A support that fits only one technique is a sign the tag or the technique design is missing something.
- Test it with a fixture technique that is not the one that motivated the support (it must be affected), and with one that lacks the tag (it must be rejected by `TagMatcher`).
- The same applies when changing an existing support: do not add a condition on a technique id.

## Information to collect before coding (ask the user for anything missing)

Technique: id (PascalCase, original name, no existing anime names, CLAUDE.md §4) and pt-BR name; archetype and tags (`Constants.TAGS`); `damageType`; `baseDamage`; `energyCost`; `cooldown`; `range`; `castType` (Instant / Channel / Charge, plus `charge` params); `effect.kind` and its parameters; `unlock = { level, cost }`; whether the starting class kit owns it; `repeatableByEcho`; priority (P0/P1, CLAUDE.md §2.1); VFX idea.
Support: id, pt-BR name, `requiredTags` (empty = any technique) and `excludedTags`; the `modifiers` list (stat, kind, value); `costMultiplier`; `unlock`; any `overrides`.

## File map (what to touch)

| Step | File |
| --- | --- |
| Technique data | `src/shared/Domains/Techniques/Data/Techniques.luau` |
| Support data | `src/shared/Domains/Techniques/Data/Supports.luau` |
| Strings: `technique.<Id>.name/desc` or `support.<Id>.name/desc` | `src/shared/Core/Strings/pt-BR.luau` |
| New effect kind (only if no existing kind fits) | type in `TechniqueTypes.luau` (`EffectKind`, `EFFECT_KINDS`, `Effect` fields), server strategy `src/server/Domains/Combat/Effects/<Kind>.luau`, register it in `EFFECTS` in `TechniqueService.luau`, shape math in `EffectGeometry.luau` |
| Extra modifiers the cast adds itself (like charge, clones, splash) | `TechniqueModifiers.luau` (shared); the server and the preview both call it |
| New modifier stat used by a support | read it in the effect strategy through `TechniqueRules.effectStat`; add its line to `TechniqueText.modifierLine` |
| Tooltip: new effect kind | a branch in `TechniquePreview.compute` (hit count, shape) and in `TechniqueText.technique` (lines) |
| Class kit / unlocks | `Progression/Data/Classes.luau` (starting kit), `unlock` in the def (`UnlockRules`) |
| VFX (technique) | client module `src/client/Domains/Techniques/VFX/<Id>.luau` that clones the template; the template `ReplicatedStorage.Assets.VFX.<Id>` is made in Studio via the MCP, never with `Instance.new` (CLAUDE.md §16). Tell the user to Publish to Package |
| Studio contract | add the asset case to `tests/studio/StudioAssets.spec.luau` |

The UI needs no change for a plain new technique or support: the panels, the HUD bar and the unlock screen read `Data/` and `TooltipContent`. Touch UI only if the skill needs a new kind of line.

## Tests to write in the same change (CLAUDE.md §9 rule 11)

- `tests/shared/Domains/Techniques/Techniques.spec.luau` / `Supports.spec.luau`: data invariants (ids match keys, strings exist, known tags, unlock level and cost).
- `TechniquePreview.spec.luau`: a fixture with fixed numbers for any new shape or special case (a new effect kind needs its own case, not only the data sweep).
- `TechniqueText.spec.luau`: the exact text for new lines, and that every modifier has a dedicated line.
- Effect strategy or new rule: a spec for each pure function; time (`now`) and RNG are injected.
- Run `bash scripts/check.sh` (must end in `OK`, ignoring errors in files you did not touch), then Play and expect `[Tests] N passed, 0 failed`. Confirm Rojo synced the new code to that Studio before trusting the result.

## Workflow

1. Create a new branch (never reuse an old one, never delete MVP branches).
2. Present a short plan with the tests to be written and wait for confirmation if the change is large.
3. Data first, then rules, then strings, then tooltip branches, then VFX and Studio assets.
4. Compare the tooltip numbers with damage dealt to a monster without defences in Play.
5. Balance values are provisional (CLAUDE.md §15); keep them in `Data/` only.
