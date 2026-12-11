--!strict
-- Rolamento com predição local: o cliente rola na hora (sem esperar o servidor) e avisa
-- o servidor, que é quem decide a esquiva perfeita. As duas pontas usam as mesmas DodgeRules.
-- O instante do rolamento vai no relógio dos monstros que o cliente desenha (MonsterRegistry): a
-- esquiva perfeita compara esse instante com o do golpe do monstro desenhado, então vale o que o
-- jogador viu. Também manda a pose (PlayerPose, ~20 Hz) no mesmo relógio, para o servidor julgar
-- os golpes de monstro contra onde ele estava (StrikeJudgeRules). Quando o relógio dos monstros
-- alcança um golpe, `resolveLocalStrike` mostra na hora "Esquiva perfeita!" se foi o caso.
-- O feedback visual é um asset do Studio: ReplicatedStorage.Assets.VFX.PerfectDodge
-- (Highlight "Flash" + BillboardGui "Text"); aqui só clonamos e posicionamos.
-- Rolando (e por mais Dodge.collisionGrace), o personagem atravessa os monstros: os colisores
-- locais do MonsterRenderer são desligados. O dano não muda (decidido no servidor).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local Strings = require(ReplicatedStorage.Shared.Core.Strings.Strings)
local FlashDedupe = require(ReplicatedStorage.Shared.Domains.Combat.FlashDedupe)
local RewindConfig = require(ReplicatedStorage.Shared.Domains.Combat.Data.RewindConfig)
local MovementConfig = require(ReplicatedStorage.Shared.Domains.Movement.Data.MovementConfig)
local DodgeRules = require(ReplicatedStorage.Shared.Domains.Movement.DodgeRules)
local MonsterScheduler = require(ReplicatedStorage.Shared.Domains.World.MonsterScheduler)
local MonsterRegistry = require(script.Parent.Parent.Parent.Core.MonsterRegistry)

local MovementController = {
	name = "MovementController",
	-- Attributes esperados no template PerfectDodge.
	FEEDBACK_SPEC = table.freeze({
		FlashTime = { default = 0.3, min = 0 },
		TextTime = { default = 0.8, min = 0 },
		StringKey = { default = "movement.perfectDodge" },
	} :: Attributes.Spec),
}

type MonsterRenderer = typeof(require(script.Parent.Parent.World.MonsterRenderer))

local ctx: Lifecycle.Context
local localState = DodgeRules.newState()
local feedbackTemplate: Instance
local passingThrough = false
-- Quando (relógio dos monstros) cada rolamento recente começou: o mesmo que o servidor guarda.
local dodgeStarts: { number } = {}
-- "Esquiva perfeita!" já mostrada por previsão (o PerfectDodge do servidor não repete).
local predictedPerfect = FlashDedupe.new()
local PERFECT_KEY = 0
local poseElapsed = 0
local monsterRenderer: MonsterRenderer

local function getCharacterParts(): (Humanoid?, BasePart?)
	local character = Players.LocalPlayer.Character
	if not character then
		return nil, nil
	end
	return character:FindFirstChildOfClass("Humanoid"), character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- Só avisa o renderer quando muda (rolamentos seguidos emendam sem piscar).
local function refreshPassThrough()
	local passes = DodgeRules.passesThroughMonsters(localState, os.clock(), MovementConfig.Dodge)
	if passes ~= passingThrough then
		passingThrough = passes
		monsterRenderer.setCollidersEnabled(not passes)
	end
end

type Body = { center: Vector3, size: Vector3 }

-- Corpo que colide, medido no começo do rolamento (as pernas não colidem: o Humanoid sobe degraus).
local function measureBody(character: Instance, root: BasePart): Body
	local parts = {}
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") and part.CanCollide then
			table.insert(parts, { cframe = root.CFrame:ToObjectSpace(part.CFrame), size = part.Size })
		end
	end
	local center, size = DodgeRules.bodyBox(parts, root.Size)
	return { center = center, size = size }
end

-- Normal do obstáculo à frente: varre o corpo até onde ele chegaria em `dt`, mais a margem. Começa
-- um pouco atrás porque Blockcast ignora o que já encosta na caixa no início.
local function sweepNormal(root: BasePart, body: Body, params: RaycastParams, velocity: Vector3, dt: number): Vector3?
	local direction = velocity.Unit
	local back = body.size.Z / 2
	local origin = root.Position + body.center - direction * back
	local reach = back + velocity.Magnitude * dt + MovementConfig.RollCollision.margin
	local hit = workspace:Blockcast(CFrame.lookAt(origin, origin + direction), body.size, direction * reach, params)
	return if hit then hit.Normal else nil
end

-- O LinearVelocity é física invisível de runtime, não um asset visual: fica no código.
-- Bug: a velocidade era fixa e a força, infinita; de frente para uma parede o rolamento entrava
-- nela e a física derrubava ou arremessava o personagem.
local function performRoll(humanoid: Humanoid, root: BasePart, direction: Vector3)
	local cfg = MovementConfig.Dodge
	local collision = MovementConfig.RollCollision
	local desired = direction * (cfg.distance / cfg.duration)

	local attachment = Instance.new("Attachment")
	attachment.Parent = root

	-- Velocidade só no plano XZ: a gravidade continua agindo normalmente.
	local velocity = Instance.new("LinearVelocity")
	velocity.Attachment0 = attachment
	velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	velocity.PrimaryTangentAxis = Vector3.xAxis
	velocity.SecondaryTangentAxis = Vector3.zAxis
	velocity.MaxForce = root.AssemblyMass * collision.maxAcceleration

	humanoid.AutoRotate = false
	root.CFrame = CFrame.lookAt(root.Position, root.Position + direction)

	local character = humanoid.Parent :: Instance
	local body = measureBody(character, root)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	params.CollisionGroup = root.CollisionGroup

	local function steer(dt: number)
		local safe = DodgeRules.rollVelocity(desired, function(candidate: Vector3): Vector3?
			return sweepNormal(root, body, params, candidate, dt)
		end, collision.walkableNormalY)
		velocity.PlaneVelocity = Vector2.new(safe.X, safe.Z)
	end
	steer(1 / 60)
	velocity.Parent = root
	local steering = RunService.PreSimulation:Connect(steer)

	task.delay(cfg.duration, function()
		steering:Disconnect()
		velocity:Destroy()
		attachment:Destroy()
		if humanoid.Parent then
			humanoid.AutoRotate = true
		end
	end)
end

local function tryDodge()
	local humanoid, root = getCharacterParts()
	if not humanoid or not root or humanoid.Health <= 0 then
		return
	end
	local now = os.clock()
	if not DodgeRules.canStart(localState, now, MovementConfig.Dodge) then
		return
	end
	local direction = DodgeRules.resolveDirection(humanoid.MoveDirection, root.CFrame.LookVector)
	DodgeRules.start(localState, now, MovementConfig.Dodge)
	local renderTime = MonsterRegistry.renderTime()
	if renderTime then
		DodgeRules.recordStart(dodgeStarts, renderTime, renderTime - DodgeRules.MEMORY)
	end
	ctx.net.fireServer(Remotes.events.Dodge, { direction = direction, t = renderTime })
	refreshPassThrough() -- antes do primeiro passo: senão um monstro encostado barraria o rolamento
	performRoll(humanoid, root, direction)
end

local function showPerfectDodge()
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not root or not feedbackTemplate then
		return
	end
	local values = Attributes.read(feedbackTemplate, MovementController.FEEDBACK_SPEC)

	local flashTemplate = feedbackTemplate:FindFirstChild("Flash")
	if flashTemplate then
		local flash = flashTemplate:Clone()
		flash.Parent = character -- Highlight sem Adornee destaca o pai
		task.delay(values.FlashTime, function()
			flash:Destroy()
		end)
	end

	local textTemplate = feedbackTemplate:FindFirstChild("Text")
	if textTemplate and textTemplate:IsA("BillboardGui") then
		local billboard = textTemplate:Clone()
		billboard.Adornee = root
		local label = billboard:FindFirstChild("Label")
		if label and label:IsA("TextLabel") then
			label.Text = Strings.get(values.StringKey)
		end
		billboard.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
		task.delay(values.TextTime, function()
			billboard:Destroy()
		end)
	end
end

-- Um golpe de monstro que acertaria este personagem aconteceu na tela (relógio dos monstros em
-- `strikeT`). Esquiva perfeita se um rolamento nosso começou até `perfectWindow` antes: mostra o
-- texto na hora e o PerfectDodge do servidor não repete. Devolve o resultado previsto.
function MovementController.resolveLocalStrike(strikeT: number): DodgeRules.HitOutcome
	local outcome: DodgeRules.HitOutcome = DodgeRules.resolveStrike(dodgeStarts, strikeT, MovementConfig.Dodge)
	if outcome == "PerfectDodge" then
		local now = os.clock()
		FlashDedupe.prune(predictedPerfect, now, RewindConfig.PREDICTED_FLASH_WINDOW)
		FlashDedupe.mark(predictedPerfect, PERFECT_KEY, now)
		showPerfectDodge()
	end
	return outcome
end

-- Previsão local: técnicas ficam bloqueadas enquanto rola (o servidor confirma).
function MovementController.isRolling(): boolean
	return DodgeRules.isRolling(localState, os.clock(), MovementConfig.Dodge)
end

function MovementController:init(context)
	ctx = context
	ctx.net.onClient(Remotes.events.PerfectDodge, function(_payload: Remotes.PerfectDodgePayload)
		-- Se a previsão já mostrou o texto para este golpe, não repete.
		if FlashDedupe.consume(predictedPerfect, PERFECT_KEY, os.clock(), RewindConfig.PREDICTED_FLASH_WINDOW) then
			return
		end
		showPerfectDodge()
	end)
end

function MovementController:start()
	feedbackTemplate = ReplicatedStorage:WaitForChild("Assets"):WaitForChild("VFX"):WaitForChild("PerfectDodge")

	local input = ctx.get("InputController")
	monsterRenderer = ctx.get("MonsterRenderer")
	input.action:connect(function(action: string)
		if action == "Dodge" then
			tryDodge()
		end
	end)

	RunService.Heartbeat:Connect(function(dt: number)
		-- Desconta o intervalo em vez de zerar: zerar jogava fora a sobra de cada frame e, a 60 FPS,
		-- mandava a ~15 Hz (a cada 4 frames) em vez de 20 Hz.
		local due
		due, poseElapsed = MonsterScheduler.tick(poseElapsed, dt, MovementConfig.Pose.interval)
		if due then
			-- Pose no relógio dos monstros: "enquanto eu via o instante t, estava aqui".
			local renderTime = MonsterRegistry.renderTime()
			local _, root = getCharacterParts()
			if renderTime and root then
				ctx.net.fireServer(Remotes.events.PlayerPose, { t = renderTime, position = root.Position })
			end
		end
		refreshPassThrough()
	end)
end

return MovementController
