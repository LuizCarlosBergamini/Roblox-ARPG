---
name: roblox-character-animation
description: ALWAYS invoke this before creating, changing, checking or exporting any Roblox R15 character animation in this project. That covers technique clips (SlashA/B, Dash, Slash, Thrust, SummonCast, ChargeStart, ChargeLoop, Release), idles, walks, dodges, hit reactions, monster or NPC moves, and every animation step of docs/plans/technique-rework-blender.md. Use it for requests like "do the next animation", "animate this technique", "make the swing stronger", "the pose looks stiff", "start SlashB", even when the word animation is missing. It holds the approved method (key poses, user approval, in-betweens, checks, Studio test), the timing and body rules the user decided, and the scripts in art/tools. Also use it for the painted effect (VFX) of a technique: slashes, trails, beams, orbs, smoke, impacts, "make the effect", "next ability", "add secondary effects" (see references/effects.md). Not for cloth sway.
---

# Roblox character animation (R15) and technique effects

**Making or changing an effect? Read `references/effects.md` first.** An ability is done when both halves are: its clips (this file) and its effect.

Method proven on `GaleSlash_SlashA`, which the user approved. Clip specs (length, content, markers) are in
`docs/plans/technique-rework-blender.md` section 4, the reasons behind the rules in section 5. `CLAUDE.md` wins over
this file. Follow its branch rule, and its section 4 on originality: describe a pose by what the body does, never by
the name of a move, a character or a series.

## Workflow

One clip at a time by default, because each approval teaches something for the next. If the user asks for several abilities at once,
do not stop for the poses: finish every clip and effect, send all the videos together, and take the changes afterwards (the user
chose this for the last four abilities).

1. **Read the clip's row** in the plan and `castType`, `cooldown` and `charge` in `Data/Techniques.luau`. If the row
   breaks a rule below, fix the row and tell the user.
2. **Write the pose file** `art/tools/clips/<TechniqueId>_<Clip>.py`. Start from `GaleSlash_SlashA.py`.
3. **`check`** until it reports 0 problems, then **`poses`**. Open the pose sheet and judge it yourself first.
4. **Stop. Show the pose sheet and wait for approval.** Changing a pose here costs far less than changing a finished clip.
   Run `movie` too and send the draft `.mp4` with `SendUserFile`, labelled as a draft: the user reviews on a phone and asked
   for the video of every animation. The Studio test waits for the approval.
5. **`movie`**: in-betweens, every-frame checks, key data, preview video. Fix anything it reports and look at the video.
6. **Test in Studio**: `references/studio-test.md`. Right in Blender is not yet right in the engine.
7. **Show the video and ask if the hit feels strong.** No check can tell. If it feels weak, see "Making it stronger".

Uploading an animation to Roblox, committing and publishing Packages each need the user's go-ahead.

## Commands

Run from the repository root, with your scratchpad as `<temp>`:

```bash
"/c/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup -P art/tools/clip.py -- <TechniqueId>_<Clip> <temp> <mode>
```

| Mode | Does | Time |
| --- | --- | --- |
| `check` | Joints, clipping, timing, chaining, on the key poses | 3 s |
| `poses` | `check` + `art/review/<name>_poses.png` and `_phone.png` | 10 s |
| `animate` | In-betweens, `art/blender/anim/<name>.blend`, every-frame checks on the reopened file, `art/export/<name>.json` | 4 s |
| `movie` | `animate` + `art/review/<name>.mp4` | 50 s |

This runs its own background Blender, so the user's open Blender is not touched. The pose file is the source and each
run overwrites the `.blend`: if the user edited the `.blend` by hand, ask before running.

## Rules the user decided

- **Whole body.** The first version moved only the upper body and was rejected as unrealistic. Hips turn first, weight
  goes from the back foot to the front foot, then chest, arm and hand. A step or lunge lands on the hit.
- **Two layers.** Players walk while casting, and leg keys would stop the walk and make the feet slide. So the export has
  an upper layer (UpperTorso, Head, arms), which always plays, and a legs layer (LowerTorso, legs), which plays only while
  the player stands still. The scripts check the upper layer alone too. A clip that does not need legs uses `legs=False`.
- **Powerful.** Big chest twist and a real lunge, as far as the joint checks allow.
- **Standard R15 body**, arms straight down at rest. `Char_Swordsman.blend` rests with its arms angled out: do not author on it.
- **Monsters** use their own rigs without a Humanoid (`ReplicatedStorage.Assets.Monsters`). Compare their joints with
  `r15_rig.py` before authoring for one; this rig has only been proven on the player's R15.
- In place, no root motion, no scale keys. Coat and scarf are moved by `ClothSway` in code, so never key them.

## Timing (30 fps)

- **Instant techniques: the hit is at frame 3 or earlier** (0.12 s limit), because the server judges the hit at the
  cast. There is no time for a long wind-up, so start already wound at frame 0 and go furthest back at frame 1. Put the
  power in distance and in the hold. Charge techniques have a real wind-up: the charge itself.
- Strike 2 to 3 frames. Hold 5 to 12 frames, never frozen: the hold's last pose drifts a little further than its first.
- Stay under the cooldown (`max_length`). The game blends in over about 0.03 s and out over about 0.15 s.
- Clips that follow each other share the pose where they meet (`continues`): a repeated attack starts from the other one's end.

## Pose file

Angles in degrees. **Bearing: 0 = forward, + = the character's right, - = left. Pitch: + = up.** Directions are relative to
the character, not to the chest, so when the chest turns further, move the arms with it.

| Key | Meaning |
| --- | --- |
| `hips`, `chest`, `head` | `(yaw, lean, tilt)`: + = right, forward, right |
| `shift` | Hip offset in studs `(x, y, z)`: +x = **left**, -y = **forward**, -z = down |
| `Right` / `Left` `arm` | `((bearing, pitch), (bearing, pitch))` of upper arm and forearm. Keep the elbow slightly bent |
| `Right` / `Left` `foot` | `(x, y, lift, yaw, heel)` of the ball of the foot; heel + = heel up. Standing is `(±0.5, -0.4, 0, 0, 0)`, left is + |
| `Right` / `Left` `hand` | `(bend, twist)` from the forearm, for clips without a sword |
| `blade`, `edge` | `(bearing, pitch)` of the blade and of its cutting edge. The edge points where the blade is moving |

Parts left out stay at rest. `CLIP` options (defaults in `clip.py`): `marker` as `("Fire", frame)`, `instant`,
`max_length`, `loop`, `sword`, `legs`, `planted` (frames each foot stays put), `continues` as `("<other clip>", frame)`,
`fast` (frames with extra keys: cover the strike), `extra` (breakdown keys), and `lead` + `hold_ends` (how many frames
hips and chest run ahead, and until when). For a loop, repeat the first pose as the last.

## Posing notes

- Chest at most about 40 degrees past the hips. Wind-up about -68, end about +65 in SlashA.
- Head stays on the target, against the chest.
- The free arm guards or counterbalances. Never leave it hanging.
- **R15 arms are thick blocks.** Point the upper arm further forward or out than on a human, or the forearm ends up in the chest.
- **Sword:** it sits slanted in the fist. Late in a swing, keep the blade's bearing close to the forearm's, or the wrist
  breaks (this was the first real failure). Cut slightly downward, so the arm stays clear of the face.
- **Forehand cuts (right to left) go downward.** A rising one needs about 160 degrees of forearm twist. Cock the arm up beside
  the right shoulder first. After a backhand cut the hand must turn over: give `edge` and `blade` keys at frames 0.25 and 0.5,
  or the wrist breaks between two good poses.
- **Lunge:** in SlashA the front foot goes about 1.4 studs forward and the hips 0.6 to 0.9. Dropping the hips without
  moving them forward bends the back leg too much, and it stops looking like a push. Lift the back heel 20 to 40 degrees.
- Place the feet about 0.7 to 0.75 studs from the middle, or the legs cross. One foot keeps its spot and only pivots.
- "Leg too short" means bring the foot closer or lower the hips.
- When a joint fails, repair from the hips outward, not only the joint it names.
- In-betweens: a blade needs a breakdown key halfway through a big swing so that it trails the hand (`extra`); a returning
  foot needs one with `lift`, or it drags.

## Reading the results

- Fix the pose, not the limit, when a check fails. If a limit is really wrong, tell the user you changed it.
- On the pose sheet, rows are front, right side, top and game camera. Judge the game camera first: that is how players see it.
- Blue is the character's left, orange the right. The sword is a stand-in, so its grip must be matched to the real one later.

## Making it stronger

In this order: more hip and chest turn in the wind-up; bigger step and weight shift; longer hold; blade or fist further
back at frame 1. Do not slow the strike or move the hit later.

## Putting an approved clip on its button

1. List it in `src/shared/Domains/Techniques/Data/TechniqueAnimations.luau`. `TechniqueAnimator` does the rest: it plays the
   clip at the press, adds `<Clip>_Legs` only while the player stands still, and the clones and other players copy it.
2. In Studio, put the two KeyframeSequences in `ServerStorage.Assets.AnimationSources.<TechniqueId>` and two `Animation`s with
   the same names in `ReplicatedStorage.Assets.Animations.<TechniqueId>` (`FadeIn` and `FadeOut` Attributes on the main one).
3. An `Animation` without an id does not play, and `StudioAssets.spec` fails until the clip is uploaded. To test before
   that, copy the sources to the client in a test run, register them there and set the ids on that client only.
4. **Upload, only after the user says yes** (it cannot be fully undone). Studio in Edit:
   `AssetService:CreatePlatformContentAsync(sequence, Enum.AssetType.Animation, { Name = "<TechniqueId>_<Clip>" })`. Do one
   clip first and read it back with `AnimationClipProvider:GetAnimationClipAsync`, then the rest. Write each id into
   `AnimationId` right away and skip clips that already have one, so a retry never uploads twice. To change a clip that is
   already uploaded, pass `{ UpdateTarget = <its id> }` instead of `Name`. Save the place.
5. Test with real key presses: standing, walking, stopping mid-charge, rolling out of a charge, and after a respawn. On the simulated
   phone, scripted taps land 47 px left of a button's `AbsolutePosition`: add it to x.

## Reporting to the user

Say what the body does on each frame, what was checked and what was not. Until these are done, say so: which clips are not
uploaded yet, and that the Act1 character has no sword in its hand.
