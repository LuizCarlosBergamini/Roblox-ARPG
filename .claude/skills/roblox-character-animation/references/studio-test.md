# Test a clip in Studio without uploading it

Everything happens in a test run, so nothing is saved to the place. Uses the Studio MCP and Rojo.

1. `list_roblox_studios`, pick the place whose name matches Act1 (it may show as "Ato 1"). The hub blocks techniques. If it is not open, ask the
   user to open it.
2. Copy `art/export/<name>.json` to `tests/studio/TempClip.json`. Rojo turns it into a ModuleScript. In Edit, check that
   `ServerStorage.Tests` has `TempClip` (`FindFirstChild("TempClip", true)`). If not, Rojo is not connected to this place: ask the user to connect it.
3. `start_stop_play` with `is_start = true`, then run the two scripts below.
4. Optional picture: `screen_capture` with `datamodel_type = "Client"`, right after a script that leaves the clip paused.
5. Stop the test, **delete `tests/studio/TempClip.json`**, and check in Edit that `TempClip` is gone.

Expected: worst error under 0.1 degrees, marker at its planned time, and with the upper layer alone the same walking speed
as "walk only" and a thigh swing that is still large (50 to 80 degrees is normal; near 0 means the clip froze the legs). Read `get_console_output` too, but failing game specs may be older than your work.

## Server: build the clips

```luau
local data = require(game:GetService("ServerStorage").Tests:FindFirstChild("TempClip", true))
local PARENT = { LowerTorso = "HumanoidRootPart", UpperTorso = "LowerTorso", Head = "UpperTorso" }
for _, s in { "Left", "Right" } do
	PARENT[s .. "UpperArm"] = "UpperTorso"; PARENT[s .. "LowerArm"] = s .. "UpperArm"; PARENT[s .. "Hand"] = s .. "LowerArm"
	PARENT[s .. "UpperLeg"] = "LowerTorso"; PARENT[s .. "LowerLeg"] = s .. "UpperLeg"; PARENT[s .. "Foot"] = s .. "LowerLeg"
end
local lower = {}
for _, n in data.lower do lower[n] = true end
local function build(name, wantLower)
	local seq = Instance.new("KeyframeSequence")
	seq.Name, seq.Loop, seq.Priority = name, data.loop, Enum.AnimationPriority.Action
	for _, key in data.keys do
		local kf = Instance.new("Keyframe")
		kf.Time = key.t
		local poses = {}
		local function pose(n)
			if poses[n] then return poses[n] end
			local p = Instance.new("Pose")
			-- weight 0: only there to hold the hierarchy, leaves that joint to other animations
			p.Name, p.EasingStyle, p.Weight = n, Enum.PoseEasingStyle.Linear, 0
			local q = key.parts[n]
			if q and (lower[n] == true) == wantLower then
				local o = if n == "LowerTorso" then key.parts.shift else { 0, 0, 0 }
				p.CFrame, p.Weight = CFrame.new(o[1], o[2], o[3], q[1], q[2], q[3], q[4]), 1
			end
			poses[n] = p
			if PARENT[n] then pose(PARENT[n]):AddSubPose(p) else kf:AddPose(p) end
			return p
		end
		for n in PARENT do
			if (lower[n] == true) == wantLower then pose(n) end
		end
		if data.marker and not wantLower and math.abs(key.t - data.marker.t) < 1e-3 then
			local m = Instance.new("KeyframeMarker")
			m.Name = data.marker.name
			kf:AddMarker(m)
		end
		seq:AddKeyframe(kf)
	end
	seq.Parent = game:GetService("ReplicatedStorage")
end
build("Tmp_Clip", false)
if data.legs then build("Tmp_Clip_Legs", true) end
return "built, legs layer: " .. tostring(data.legs)
```

## Client: compare with Blender, marker time, walking

`FRAMES` = the key frames to compare. Keep the `BindToRenderStep` way of walking: `MoveTo` is cancelled by the player
controls, and requiring `PlayerModule` hangs the tool until it times out.

```luau
local FRAMES = { 1, 2, 3, 8 }
local RS, Run = game:GetService("ReplicatedStorage"), game:GetService("RunService")
local KSP = game:GetService("KeyframeSequenceProvider")
local char = game:GetService("Players").LocalPlayer.Character
local hum, root = char.Humanoid, char.HumanoidRootPart
RS:WaitForChild("Tmp_Clip", 5)
local function track(name)
	local seq = RS:FindFirstChild(name)
	if not seq then return nil end
	local a = Instance.new("Animation")
	a.AnimationId = KSP:RegisterKeyframeSequence(seq)
	local t = hum.Animator:LoadAnimation(a)
	t.Priority = Enum.AnimationPriority.Action
	return t, seq
end
local up, upSeq = track("Tmp_Clip")
local legs, legSeq = track("Tmp_Clip_Legs")
local tracks = { up, legs }
local J, out = {}, {}
for _, d in char:GetDescendants() do
	if d:IsA("AnimationConstraint") then J[d.Attachment1.Parent.Name] = d elseif d:IsA("Motor6D") and d.Part1 then J[d.Part1.Name] = d end
end
local function freeze(f)
	for _, t in tracks do t:Play(0); t:AdjustSpeed(0); t.TimePosition = f / 30 end
	task.wait(0.25)
end
for _, f in FRAMES do
	freeze(f)
	local worst, who, n = 0, "", 0
	for _, seq in { upSeq, legSeq } do
		for _, kf in seq:GetKeyframes() do
			if math.abs(kf.Time - f / 30) < 1e-3 then
				for _, p in kf:GetDescendants() do
					if p:IsA("Pose") and p.Weight > 0 and J[p.Name] then
						n += 1
						local _, a = (p.CFrame:Inverse() * J[p.Name].Transform):ToAxisAngle()
						a = math.deg(math.abs(a))
						if a > worst then worst, who = a, p.Name end
					end
				end
			end
		end
	end
	table.insert(out, `frame {f}: {n} joints, worst error {string.format("%.2f", worst)} deg {who}`)
end
for _, t in tracks do t:Stop(0) end
task.wait(0.3)
for _, kf in upSeq:GetKeyframes() do
	for _, m in kf:GetMarkers() do
		up:GetMarkerReachedSignal(m.Name):Once(function() table.insert(out, `{m.Name} at {string.format("%.3f", up.TimePosition)} s`) end)
	end
end
for _, t in tracks do t:Play(0.03) end
task.wait(0.8)
for _, t in tracks do t:Stop(0) end
local dir = root.CFrame.LookVector
Run:BindToRenderStep("TmpWalk", Enum.RenderPriority.Input.Value + 1, function() hum:Move(dir) end)
for _, case in { { "walk only", {} }, { "walk + upper layer", { up } } } do
	dir = -dir
	task.wait(0.8)
	for _, t in case[2] do t:Play(0.03) end
	local lo, hi, slow, t0 = 1e9, -1e9, 1e9, os.clock()
	while os.clock() - t0 < 0.35 do
		local x = J.RightUpperLeg.Transform:ToOrientation()
		lo, hi = math.min(lo, x), math.max(hi, x)
		slow = math.min(slow, root.AssemblyLinearVelocity.Magnitude)
		task.wait()
	end
	table.insert(out, `{case[1]}: min speed {math.round(slow)}, thigh swing {math.round(math.deg(hi - lo))} deg`)
	for _, t in case[2] do t:Stop(0.1) end
	task.wait(0.3)
end
dir = Vector3.zero
task.wait(0.5)
Run:UnbindFromRenderStep("TmpWalk")
freeze(FRAMES[#FRAMES]) -- left paused for a picture
return table.concat(out, "\n")
```

## Optional: film a real fight (the user reviews on a phone)

- **A minimized Studio does not draw the 3D world**: pictures and videos show only the interface on a dark background.
  Restore the window first, and minimize it again afterwards if it was minimized.
- Build both clips as above. On the client, play them from `UserInputService.InputBegan` on Q, so the real technique and the
  clip start together, and weld a stand-in sword to `RightHand`. Set `MinDistance` and `Distance` on `Config.Camera` (Client
  only, lost when the test stops) to zoom in.
- Walk to about 50 studs from the enemies (they notice the player at 40 to 50), start `video_capture`, then go to 22 studs and press Q every
  0.48 s with the mouse on the enemy side. Three Grunts kill a level 1 player in a few seconds, so start hitting early.
- Use a key the game does not use to start walking (KeypadNine). L opens the unlock panel.
