--!strict
-- Monstros no servidor: clona o template do Studio (ServerStorage.Assets.Monsters.<templateName>),
-- registra no CombatService e roda a IA pura (MonsterAI) em ticks fixos.
-- Golpes de monstro em jogadores passam pela esquiva perfeita dentro de CombatService.dealHit.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local NetModule = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local Signal = require(ReplicatedStorage.Shared.Core.Signal)
local HitShapes = require(ReplicatedStorage.Shared.Domains.Combat.HitShapes)
local Monsters = require(ReplicatedStorage.Shared.Domains.World.Data.Monsters)
local MonsterAI = require(ReplicatedStorage.Shared.Domains.World.MonsterAI)
local MonsterLocomotion = require(ReplicatedStorage.Shared.Domains.World.MonsterLocomotion)
local CombatServiceModule = require(script.Parent.Parent.Combat.CombatService)

local TAG = "Monster"
local AI_TICK = 0.1
local CORPSE_TIME = 1

-- Estados do Humanoid que um monstro nunca usa. Desligar economiza a checagem de estado que o
-- Humanoid faz a cada frame (custo que cresce com o número de monstros).
local UNUSED_STATES: { Enum.HumanoidStateType } = {
	Enum.HumanoidStateType.Climbing,
	Enum.HumanoidStateType.Swimming,
	Enum.HumanoidStateType.Seated,
	Enum.HumanoidStateType.Ragdoll,
	Enum.HumanoidStateType.FallingDown,
	Enum.HumanoidStateType.Flying,
	Enum.HumanoidStateType.Jumping,
	Enum.HumanoidStateType.PlatformStanding,
	Enum.HumanoidStateType.GettingUp,
	Enum.HumanoidStateType.StrafingNoPhysics,
}

type Monster = {
	def: Monsters.MonsterDef,
	model: Model,
	humanoid: Humanoid,
	combatant: CombatServiceModule.Combatant,
	ai: MonsterAI.AIState,
	-- Animações do template (pasta Animations), tocadas no servidor e replicadas.
	tracks: { [MonsterLocomotion.Locomotion]: AnimationTrack },
	locomotion: MonsterLocomotion.Locomotion?,
}

local MonsterService = {
	name = "MonsterService",
	TAG = TAG,
	-- (model) — o monstro morreu e o corpo foi removido; o Spawner escuta para renascer.
	removed = Signal.new() :: Signal.Signal<Model>,
}

local net: NetModule.Net
local getModule: (name: string) -> any
local combat: typeof(CombatServiceModule)
local monsters: { [Model]: Monster } = {}
local folder: Folder

local function nearestPlayer(position: Vector3, range: number): CombatServiceModule.Combatant?
	local best, bestDistance = nil, range
	for _, target in combat.hostilesOf("Monsters") do
		if target.player then
			local distance = (HitShapes.flat(target.root.Position) - HitShapes.flat(position)).Magnitude
			if distance <= bestDistance then
				best, bestDistance = target, distance
			end
		end
	end
	return best
end

local function strike(monster: Monster, center: Vector3)
	local attack = monster.def.attack
	local hit = { baseDamage = attack.baseDamage, damageType = attack.damageType, tags = attack.tags }
	for _, target in combat.hostilesOf("Monsters") do
		if HitShapes.inSphere(center, attack.radius, target.root.Position, target.hitRadius) then
			combat.dealHit(monster.combatant, target, hit)
		end
	end
end

local function loadTracks(model: Model, humanoid: Humanoid): { [MonsterLocomotion.Locomotion]: AnimationTrack }
	local tracks: { [MonsterLocomotion.Locomotion]: AnimationTrack } = {}
	local animator = humanoid:FindFirstChildOfClass("Animator")
	local animations = model:FindFirstChild("Animations")
	if not animator or not animations then
		return tracks
	end
	for _, name: MonsterLocomotion.Locomotion in { "Idle", "Walk" } :: { MonsterLocomotion.Locomotion } do
		local animation = animations:FindFirstChild(name)
		if animation and animation:IsA("Animation") then
			local track = animator:LoadAnimation(animation)
			track.Looped = true
			tracks[name] = track
		end
	end
	return tracks
end

local function updateLocomotion(monster: Monster, root: BasePart)
	local velocity = root.AssemblyLinearVelocity
	local flatSpeed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	local wanted: MonsterLocomotion.Locomotion = MonsterLocomotion.pick(flatSpeed)
	if wanted ~= monster.locomotion then
		local previous = monster.locomotion and monster.tracks[monster.locomotion]
		if previous then
			previous:Stop(0.2)
		end
		local nextTrack = monster.tracks[wanted]
		if nextTrack then
			nextTrack:Play(0.2)
		end
		monster.locomotion = wanted
	end
	local walk = monster.tracks["Walk" :: MonsterLocomotion.Locomotion]
	if wanted == "Walk" and walk then
		walk:AdjustSpeed(MonsterLocomotion.walkPlaybackSpeed(flatSpeed))
	end
end

local function think(monster: Monster, now: number)
	local root = monster.combatant.root :: BasePart
	local target = nearestPlayer(root.Position, monster.def.aggroRange)
	local action = MonsterAI.step(monster.ai, {
		alive = monster.combatant.alive,
		selfPosition = root.Position,
		targetId = target and target.id,
		targetPosition = target and target.root.Position,
	}, monster.def, now)

	if action.kind == "MoveTo" and action.position then
		monster.humanoid:MoveTo(action.position)
	elseif action.kind == "BeginWindup" and action.position then
		monster.humanoid:MoveTo(root.Position) -- para no lugar durante o aviso
		local face = Vector3.new(action.position.X, root.Position.Y, action.position.Z)
		if (face - root.Position).Magnitude > 0.1 then
			root.CFrame = CFrame.lookAt(root.Position, face)
		end
		net.fireNear(action.position, Remotes.events.MonsterTelegraph, {
			position = action.position,
			radius = monster.def.attack.radius,
			duration = monster.def.attack.windup,
		})
	elseif action.kind == "Strike" and action.position then
		strike(monster, action.position)
	elseif action.kind == "Idle" then
		monster.humanoid:MoveTo(root.Position)
	end
	updateLocomotion(monster, root)
end

local function onDied(combatant: CombatServiceModule.Combatant)
	local monster = monsters[combatant.model]
	if not monster then
		return
	end
	monsters[combatant.model] = nil
	combat.unregister(combatant)
	for _, track in monster.tracks do
		track:Stop(0.2)
	end
	monster.humanoid:MoveTo(combatant.root.Position)
	-- Some aos poucos e é removido; o Spawner decide quando renascer.
	for _, part in monster.model:GetDescendants() do
		if part:IsA("BasePart") then
			TweenService:Create(part, TweenInfo.new(CORPSE_TIME), { Transparency = 1 }):Play()
		end
	end
	task.delay(CORPSE_TIME, function()
		monster.model:Destroy()
		MonsterService.removed:fire(monster.model)
	end)
end

-- Cria um monstro em `cframe`. Devolve o Model (ou nil se o template não existir).
function MonsterService.spawn(monsterId: string, cframe: CFrame): Model?
	local def = Monsters[monsterId]
	if not def then
		warn(`[MonsterService] monstro desconhecido: {monsterId}`)
		return nil
	end
	local templates = ServerStorage:FindFirstChild("Assets")
	templates = templates and templates:FindFirstChild("Monsters")
	local template = templates and templates:FindFirstChild(def.templateName)
	if not template or not template:IsA("Model") then
		warn(`[MonsterService] template ServerStorage.Assets.Monsters.{def.templateName} não encontrado`)
		return nil
	end

	local model = template:Clone()
	model:PivotTo(cframe)
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.WalkSpeed = def.moveSpeed
	humanoid.BreakJointsOnDeath = false
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	for _, state in UNUSED_STATES do
		humanoid:SetStateEnabled(state, false)
	end
	model.Parent = folder
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	-- Servidor é dono da física: o cliente não consegue teleportar o monstro.
	root:SetNetworkOwner(nil)

	local combatant = combat.register(model, {
		team = "Monsters",
		maxHealth = def.maxHealth,
		mitigation = def.mitigation,
		hitRadius = 2,
	})
	CollectionService:AddTag(model, TAG)
	monsters[model] = {
		def = def,
		model = model,
		humanoid = humanoid,
		combatant = combatant,
		ai = MonsterAI.newState(os.clock()),
		tracks = loadTracks(model, humanoid),
		locomotion = nil,
	}
	return model
end

function MonsterService:init(ctx: Lifecycle.Context)
	net = ctx.net
	getModule = ctx.get
	folder = Instance.new("Folder") -- pasta de organização (exceção da §16)
	folder.Name = "Monsters"
	folder.Parent = workspace
end

function MonsterService:start()
	combat = getModule("CombatService")
	combat.died:connect(function(combatant)
		if combatant.team == "Monsters" then
			onDied(combatant)
		end
	end)

	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator < AI_TICK then
			return
		end
		accumulator = 0
		local now = os.clock()
		for _, monster in monsters do
			think(monster, now)
		end
	end)
end

return MonsterService
