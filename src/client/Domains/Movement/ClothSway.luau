--!strict
--[[
	ClothSway.client.luau
	Makes the Swordsman's coat flaps and scarf tails float while the character moves.

	Where: StarterPlayer > StarterPlayerScripts (as a LocalScript).
	What it drives (Bones inside the character, created by the FBX rig):
		CoatFL_1/_2, CoatFR_1/_2, CoatBL_1/_2, CoatBR_1/_2   (coat flaps: front/back, left/right)
		ScarfL_1/_2/_3, ScarfR_1/_2/_3                       (scarf tails)

	How: every frame it reads each character's velocity and leg positions, then moves the
	cloth bones with damped springs. Purely visual: only Bone.Transform changes on this
	client, nothing is replicated. Every client animates every character it can see.

	Tuning: change the numbers in CONFIG.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local CONFIG = {
	speedForMax = 22, -- studs/s at which the cloth reaches its full trail (default WalkSpeed is 16)
	maxDistance = 150, -- characters farther than this from the camera are not animated
	coat = {
		stiffness = 70,
		damping = 10,
		trailBack = math.rad(55), -- back flaps at full speed
		trailFront = math.rad(18), -- front flaps at full speed
		legKick = 1.4, -- radians per stud of leg offset (legs push the flaps)
		maxKick = math.rad(50),
		fallLift = math.rad(45), -- flaps open up while falling
		sideRoll = math.rad(20), -- strafing swings the flaps sideways
		minPitch = math.rad(-70),
		maxPitch = math.rad(85),
		shares = { 0.65, 0.35 }, -- how the bend is split between the two bones
	},
	scarf = {
		stiffness = 40,
		damping = 6,
		trail = math.rad(80), -- tails stream almost horizontally at full speed
		fallLift = math.rad(40),
		sideRoll = math.rad(25),
		flutterAmp = math.rad(10),
		flutterSpeed = 10,
		flutterPhase = 0.9, -- phase offset between bones (makes a wave)
		idleBreeze = math.rad(4),
		shares = { 0.5, 0.3, 0.2 },
	},
}

type Joint = { bone: Bone, pitch: number, pitchVel: number, roll: number, rollVel: number }
type Chain = {
	joints: { Joint },
	kind: string, -- "coat" or "scarf"
	front: boolean,
	leg: BasePart?,
	phase: number,
}
type ChainDef = { prefix: string, count: number, kind: string, front: boolean, leg: BasePart?, phase: number }
type Rig = { model: Model, root: BasePart, lowerTorso: BasePart?, chains: { Chain } }

local rigs: { [Model]: Rig } = {}

local function findBone(model: Model, name: string): Bone?
	local found = model:FindFirstChild(name, true)
	if found and found:IsA("Bone") then
		return found
	end
	return nil
end

local function findPart(model: Model, name: string): BasePart?
	local found = model:FindFirstChild(name)
	if found and found:IsA("BasePart") then
		return found
	end
	return nil
end

local function makeChain(model: Model, def: ChainDef): Chain?
	local joints: { Joint } = {}
	for i = 1, def.count do
		local bone = findBone(model, def.prefix .. "_" .. i)
		if not bone then
			return nil
		end
		table.insert(joints, { bone = bone, pitch = 0, pitchVel = 0, roll = 0, rollVel = 0 })
	end
	return { joints = joints, kind = def.kind, front = def.front, leg = def.leg, phase = def.phase }
end

local function setup(model: Model)
	local root = model:WaitForChild("HumanoidRootPart", 10)
	if not (root and root:IsA("BasePart")) then
		return
	end
	model:WaitForChild("LowerTorso", 10)

	local chains: { Chain } = {}
	local leftLeg = findPart(model, "LeftLowerLeg")
	local rightLeg = findPart(model, "RightLowerLeg")
	local defs: { ChainDef } = {
		{ prefix = "CoatFL", count = 2, kind = "coat", front = true, leg = leftLeg, phase = 0.0 },
		{ prefix = "CoatFR", count = 2, kind = "coat", front = true, leg = rightLeg, phase = 1.3 },
		{ prefix = "CoatBL", count = 2, kind = "coat", front = false, leg = leftLeg, phase = 2.1 },
		{ prefix = "CoatBR", count = 2, kind = "coat", front = false, leg = rightLeg, phase = 3.4 },
		{ prefix = "ScarfL", count = 3, kind = "scarf", front = false, leg = nil, phase = 0.0 },
		{ prefix = "ScarfR", count = 3, kind = "scarf", front = false, leg = nil, phase = 1.7 },
	}
	for _, def in defs do
		local chain = makeChain(model, def)
		if chain then
			table.insert(chains, chain)
		end
	end
	if #chains == 0 then
		return -- not a character with cloth bones
	end

	rigs[model] = { model = model, root = root, lowerTorso = findPart(model, "LowerTorso"), chains = chains }
	model.Destroying:Connect(function()
		rigs[model] = nil
	end)
end

local function spring(x: number, v: number, target: number, k: number, c: number, dt: number): (number, number)
	local acc = k * (target - x) - c * v
	v += acc * dt
	return x + v * dt, v
end

local function step(dt: number)
	dt = math.min(dt, 1 / 30)
	local t = os.clock()
	local camera = Workspace.CurrentCamera
	local camPos = camera and camera.CFrame.Position or Vector3.zero

	for model, rig in rigs do
		local root = rig.root
		if not root.Parent then
			rigs[model] = nil
			continue
		end
		if (root.Position - camPos).Magnitude > CONFIG.maxDistance then
			continue
		end

		local rootCF = root.CFrame
		local v = rootCF:VectorToObjectSpace(root.AssemblyLinearVelocity)
		local forward = math.clamp(-v.Z / CONFIG.speedForMax, -1, 1) -- +1 = full speed forward
		local side = math.clamp(v.X / CONFIG.speedForMax, -1, 1) -- +1 = full speed to the right
		local fall = math.clamp(-v.Y / 40, 0, 1)
		local rightWorld, lookWorld = rootCF.RightVector, rootCF.LookVector

		for _, chain in rig.chains do
			local cfg = if chain.kind == "coat" then CONFIG.coat else CONFIG.scarf
			local pitchBack: number -- positive = the cloth's lower end moves toward the character's back
			local roll = cfg.sideRoll * side

			if chain.kind == "coat" then
				local c = CONFIG.coat
				pitchBack = (if chain.front then c.trailFront else c.trailBack) * forward
				if chain.leg and rig.lowerTorso then
					local legOffset = (chain.leg.Position - rig.lowerTorso.Position):Dot(lookWorld) -- + = leg forward
					if chain.front then
						pitchBack -= math.min(math.max(legOffset, 0) * c.legKick, c.maxKick)
					else
						pitchBack += math.min(math.max(-legOffset, 0) * c.legKick, c.maxKick)
					end
				end
				pitchBack += (if chain.front then -c.fallLift else c.fallLift) * fall
				pitchBack = math.clamp(pitchBack, c.minPitch, c.maxPitch)
			else
				local s = CONFIG.scarf
				pitchBack = s.trail * math.max(forward, 0) ^ 0.8
					+ s.fallLift * fall
					+ s.idleBreeze * (0.5 + 0.5 * math.sin(t * 1.3 + chain.phase))
			end

			local speedAbs = math.min(1, math.abs(forward) + math.abs(side))
			for i, joint in chain.joints do
				local share = cfg.shares[i] or 0
				local targetPitch = pitchBack * share
				local targetRoll = roll * share
				if chain.kind == "scarf" then
					local s = CONFIG.scarf
					local flutter = s.flutterAmp
						* (0.25 + speedAbs)
						* math.sin(t * s.flutterSpeed + i * s.flutterPhase + chain.phase)
					targetPitch += flutter
					targetRoll += flutter * 0.5
				end

				joint.pitch, joint.pitchVel =
					spring(joint.pitch, joint.pitchVel, targetPitch, cfg.stiffness, cfg.damping, dt)
				joint.roll, joint.rollVel =
					spring(joint.roll, joint.rollVel, targetRoll, cfg.stiffness, cfg.damping, dt)

				-- rotate around the character's right/look axes, expressed in the bone's own space
				local bone = joint.bone
				local restWorld = bone.WorldCFrame * bone.Transform:Inverse()
				local localRight = restWorld:VectorToObjectSpace(rightWorld)
				local localLook = restWorld:VectorToObjectSpace(lookWorld)
				bone.Transform = CFrame.fromAxisAngle(localRight, -joint.pitch)
					* CFrame.fromAxisAngle(localLook, joint.roll)
			end
		end
	end
end

local function watch(player: Player)
	if player.Character then
		task.spawn(setup, player.Character)
	end
	player.CharacterAdded:Connect(function(character)
		task.spawn(setup, character)
	end)
end

for _, player in Players:GetPlayers() do
	watch(player)
end
Players.PlayerAdded:Connect(watch)

RunService.PreRender:Connect(step)
