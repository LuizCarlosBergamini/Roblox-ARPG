--!strict
-- Feedback de combate no cliente, tudo clonado de templates do Studio (§16):
--   números de dano (Assets.VFX.DamageNumber), flash de acerto (Assets.VFX.HitFlash) e o aviso
--   do golpe de monstro (Assets.VFX.MonsterTelegraph: Disc para círculos, Line para faixas e
--   anéis). As barras de vida dos monstros ficam no
--   MonsterRenderer (os monstros são modelos locais).
-- O aviso e o golpe são desenhados no relógio dos monstros (MonsterRegistry.renderTime, TelegraphTiming):
-- o aviso acaba quando o monstro desenhado golpeia. Nesse instante rodamos a MESMA geometria do
-- servidor (MonsterAttacks.hits) contra o próprio personagem: acertou → flash na hora (ou "Esquiva
-- perfeita!"); o número e a vida continuam vindo do servidor, que confirma e vence em divergência.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local Strings = require(ReplicatedStorage.Shared.Core.Strings.Strings)
local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local FlashDedupe = require(ReplicatedStorage.Shared.Domains.Combat.FlashDedupe)
local RewindConfig = require(ReplicatedStorage.Shared.Domains.Combat.Data.RewindConfig)
local MonsterAttacks = require(ReplicatedStorage.Shared.Domains.World.MonsterAttacks)
local TelegraphTiming = require(ReplicatedStorage.Shared.Domains.World.TelegraphTiming)
local MonsterRegistry = require(script.Parent.Parent.Parent.Core.MonsterRegistry)
local VfxTemplates = require(script.Parent.Parent.Parent.Core.VfxTemplates)
local ImpactFeel = require(script.Parent.ImpactFeel)

local CombatFeedbackController = {
	name = "CombatFeedbackController",
	DAMAGE_NUMBER_SPEC = table.freeze({
		Lifetime = { default = 0.8, min = 0.05 },
		Rise = { default = 3, min = 0 },
		CritScale = { default = 1.5, min = 1 },
		PhysicalColor = { default = Color3.fromRGB(255, 255, 255) },
		FireColor = { default = Color3.fromRGB(255, 140, 40) },
		IceColor = { default = Color3.fromRGB(120, 210, 255) },
		LightningColor = { default = Color3.fromRGB(255, 240, 90) },
		ShadowColor = { default = Color3.fromRGB(190, 110, 255) },
		ImmuneColor = { default = Color3.fromRGB(170, 170, 170) }, -- texto "Imune"
	} :: Attributes.Spec),
	HIT_FLASH_SPEC = table.freeze({
		Duration = { default = 0.12, min = 0 },
	} :: Attributes.Spec),
	TELEGRAPH_SPEC = table.freeze({
		StartTransparency = { default = 0.8, min = 0, max = 1 },
		EndTransparency = { default = 0.3, min = 0, max = 1 },
	} :: Attributes.Spec),
}

local ctx: Lifecycle.Context
-- Flashes de acerto já mostrados por previsão (o DamageDealt do servidor não pisca de novo).
local predictedFlashes = FlashDedupe.new()

-- Golpe de área de monstro esperando o relógio dos monstros alcançar `strikeAt`.
type PendingStrike = {
	monsterId: number,
	strikeAt: number,
	-- A posição (do próprio personagem) está dentro da área do golpe?
	inside: (position: Vector3) -> boolean,
}
local pendingStrikes: { PendingStrike } = {}
-- Resolvido no start: o MovementController decide a esquiva perfeita prevista.
local movement: typeof(require(script.Parent.Parent.Movement.MovementController))

-- Âncora invisível no mundo para o BillboardGui (infraestrutura, não visual).
local function anchorAt(position: Vector3): Attachment
	local attachment = Instance.new("Attachment")
	attachment.WorldPosition = position
	attachment.Parent = workspace.Terrain
	return attachment
end

-- Número flutuante em `position`: dano (cor do tipo, "!" e tamanho maior no crítico) ou "Imune".
local function showFloatingText(position: Vector3, text: string, colorName: string, isCrit: boolean)
	local template = VfxTemplates.get("DamageNumber")
	if not template or not template:IsA("BillboardGui") then
		return
	end
	local values = Attributes.read(template, CombatFeedbackController.DAMAGE_NUMBER_SPEC)
	local billboard = template:Clone()
	local anchor = anchorAt(position + Vector3.new(0, 2, 0))
	billboard.Adornee = anchor
	local label = billboard:FindFirstChild("Label")
	if label and label:IsA("TextLabel") then
		label.Text = text .. (if isCrit then "!" else "")
		label.TextColor3 = values[colorName] or values.PhysicalColor
		if isCrit then
			billboard.Size = UDim2.new(
				billboard.Size.X.Scale * values.CritScale,
				billboard.Size.X.Offset * values.CritScale,
				billboard.Size.Y.Scale * values.CritScale,
				billboard.Size.Y.Offset * values.CritScale
			)
		end
		TweenService:Create(label, TweenInfo.new(values.Lifetime), { TextTransparency = 1, TextStrokeTransparency = 1 })
			:Play()
	end
	billboard.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	TweenService:Create(billboard, TweenInfo.new(values.Lifetime), {
		StudsOffsetWorldSpace = billboard.StudsOffsetWorldSpace + Vector3.new(0, values.Rise, 0),
	}):Play()
	task.delay(values.Lifetime, function()
		billboard:Destroy()
		anchor:Destroy()
	end)
end

local function showDamageNumber(payload: Remotes.DamageDealtPayload)
	showFloatingText(
		payload.position,
		tostring(math.floor(payload.amount + 0.5)),
		`{payload.damageType}Color`,
		payload.isCrit
	)
end

local function flash(model: Model)
	local template = VfxTemplates.get("HitFlash")
	if not template then
		return
	end
	local values = Attributes.read(template, CombatFeedbackController.HIT_FLASH_SPEC)
	local highlight = template:Clone()
	highlight.Parent = model -- Highlight sem Adornee destaca o pai
	task.delay(values.Duration, function()
		highlight:Destroy()
	end)
end

local function telegraphPart(template: BasePart): BasePart
	local part = template:Clone()
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	return part
end

-- Partes do aviso no chão: Disc (Circle) ou uma faixa Line por direção (Line/Projectile/Nova),
-- com os MESMOS números do golpe do servidor (World/MonsterAttacks).
local function telegraphParts(
	template: Instance,
	payload: Remotes.MonsterTelegraphPayload,
	groundY: number
): { BasePart }
	local parts: { BasePart } = {}
	local position = payload.position
	if payload.shape == "Circle" then
		local discTemplate = template:FindFirstChild("Disc")
		if discTemplate and discTemplate:IsA("BasePart") then
			local disc = telegraphPart(discTemplate)
			disc.Size = Vector3.new(disc.Size.X, payload.radius * 2, payload.radius * 2)
			disc.CFrame = CFrame.new(position.X, groundY + 0.05, position.Z) * CFrame.Angles(0, 0, math.rad(90))
			table.insert(parts, disc)
		end
		return parts
	end
	local lineTemplate = template:FindFirstChild("Line")
	local direction, length = payload.direction, payload.length
	if not (lineTemplate and lineTemplate:IsA("BasePart") and direction and length and length > 0) then
		return parts
	end
	local directions: { Vector3 } = if payload.shape == "Nova"
		then MonsterAttacks.novaDirections(direction, payload.count or 1)
		else { direction }
	local origin = Vector3.new(position.X, groundY + 0.06, position.Z)
	for _, along in directions do
		local line = telegraphPart(lineTemplate)
		line.Size = Vector3.new(payload.radius * 2, line.Size.Y, length)
		local middle = origin + along * (length / 2)
		line.CFrame = CFrame.lookAt(middle, middle + along)
		table.insert(parts, line)
	end
	return parts
end

-- A área do golpe como a função de acerto do servidor (só Circle/Line acertam na hora; Projectile e
-- Nova viram projéteis, previstos pelo MonsterVfxController).
local function insideFor(payload: Remotes.MonsterTelegraphPayload): ((position: Vector3) -> boolean)?
	local attack: MonsterAttacks.HitShape = { shape = payload.shape :: any, radius = payload.radius }
	local origin = payload.position
	local direction, length = payload.direction, payload.length
	if payload.shape == "Circle" then
		return function(position: Vector3): boolean
			return MonsterAttacks.hits(attack, origin, origin, origin, position, Constants.PLAYER_HIT_RADIUS)
		end
	elseif payload.shape == "Line" and direction and length then
		local reachEnd = origin + direction * length
		return function(position: Vector3): boolean
			return MonsterAttacks.hits(attack, origin, origin, reachEnd, position, Constants.PLAYER_HIT_RADIUS)
		end
	end
	return nil
end

local function showTelegraph(payload: Remotes.MonsterTelegraphPayload)
	local template = VfxTemplates.get("MonsterTelegraph")
	if not template then
		return
	end
	-- O pacote chega antes de o relógio dos monstros alcançar o começo do aviso: espera o resto.
	local plan = TelegraphTiming.plan(payload.windupStart, payload.strikeAt, MonsterRegistry.renderTime())
	if plan.expired then
		return -- o monstro desenhado já golpeou; o DamageDealt do servidor cuida do feedback
	end
	local values = Attributes.read(template, CombatFeedbackController.TELEGRAPH_SPEC)
	local ignore: { Instance } = MonsterRegistry.models()
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	local groundY = VfxTemplates.groundY(payload.position, ignore)
	local parts = telegraphParts(template, payload, groundY)
	local startTransparency = values.StartTransparency
		+ (values.EndTransparency - values.StartTransparency) * plan.progress
	local fade = TweenInfo.new(plan.remaining, Enum.EasingStyle.Linear)
	task.delay(plan.delay, function()
		for _, part in parts do
			part.Transparency = startTransparency
			part.Parent = workspace
			TweenService:Create(part, fade, { Transparency = values.EndTransparency }):Play()
		end
	end)
	task.delay(plan.delay + plan.remaining + 0.1, function()
		for _, part in parts do
			part:Destroy()
		end
	end)

	local inside = insideFor(payload)
	if inside then
		table.insert(pendingStrikes, { monsterId = payload.monsterId, strikeAt = payload.strikeAt, inside = inside })
	end
end

local function myCombatantId(): number?
	local character = Players.LocalPlayer.Character
	local id = character and character:GetAttribute("CombatantId")
	return if type(id) == "number" then id else nil
end

-- O próprio personagem foi acertado na tela por um golpe de monstro (previsão): flash na hora; o
-- DamageDealt do servidor traz o número e não pisca de novo.
function CombatFeedbackController.predictLocalHit()
	local character = Players.LocalPlayer.Character
	if not character then
		return
	end
	local now = os.clock()
	FlashDedupe.prune(predictedFlashes, now, RewindConfig.PREDICTED_FLASH_WINDOW)
	local combatantId = myCombatantId()
	if combatantId then
		FlashDedupe.mark(predictedFlashes, combatantId, now)
	end
	flash(character)
end

-- Chamado a cada frame: golpes cujo instante o relógio dos monstros já alcançou.
local function resolveStrikes()
	if #pendingStrikes == 0 then
		return
	end
	local renderTime = MonsterRegistry.renderTime()
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	for index = #pendingStrikes, 1, -1 do
		local pending = pendingStrikes[index]
		if TelegraphTiming.isDue(pending.strikeAt, renderTime) then
			table.remove(pendingStrikes, index)
			local monster = MonsterRegistry.get(pending.monsterId)
			-- Monstro que morreu ou sumiu no aviso não golpeia (o servidor também descarta).
			if root and monster and monster.alive and monster.hp > 0 and pending.inside(root.Position) then
				if movement.resolveLocalStrike(pending.strikeAt) == "Hit" then
					CombatFeedbackController.predictLocalHit()
				end
			end
		end
	end
end

function CombatFeedbackController:init(context)
	ctx = context
	ctx.net.onClient(Remotes.events.DamageDealt, function(payload: Remotes.DamageDealtPayload)
		showDamageNumber(payload)
		-- Só os MEUS golpes pesam na minha tela.
		if payload.attackerId ~= nil and payload.attackerId == myCombatantId() then
			ImpactFeel.landed(payload.amount, payload.targetMaxHealth, payload.isCrit)
		end
		local now = os.clock()
		FlashDedupe.prune(predictedFlashes, now, RewindConfig.PREDICTED_FLASH_WINDOW)
		-- Se a previsão já piscou este alvo, o acerto não pisca duas vezes; o número vem do servidor.
		if FlashDedupe.consume(predictedFlashes, payload.targetId, now, RewindConfig.PREDICTED_FLASH_WINDOW) then
			return
		end
		local model = VfxTemplates.findCombatantModel(payload.targetId)
		if model then
			flash(model)
		end
	end)
	-- Golpe recusado pela regra do alvo (chefe fora da arena): só o texto, sem piscar nem dano.
	ctx.net.onClient(Remotes.events.HitImmune, function(payload: Remotes.HitImmunePayload)
		showFloatingText(payload.position, Strings.get("combat.immune"), "ImmuneColor", false)
	end)
	ctx.net.onClient(Remotes.events.MonsterTelegraph, showTelegraph)
end

function CombatFeedbackController:start()
	movement = ctx.get("MovementController")
	RunService.RenderStepped:Connect(resolveStrikes)
	-- Acerto que o próprio jogador vê na hora que lança a técnica (previsão; o servidor confirma).
	local techniques =
		ctx.get("TechniqueController") :: typeof(require(script.Parent.Parent.Techniques.TechniqueController))
	local areas = ctx.get("AreaController") :: typeof(require(script.Parent.Parent.World.AreaController))
	techniques.predictedHit:connect(function(targetId: number)
		if not areas.canHitMonster(targetId) then
			return
		end
		local model = VfxTemplates.findCombatantModel(targetId)
		if model then
			FlashDedupe.mark(predictedFlashes, targetId, os.clock())
			flash(model)
		end
	end)
	-- Por último: espera a config do Studio.
	local camera = ctx.get("CameraController") :: typeof(require(script.Parent.Parent.Camera.CameraController))
	ImpactFeel.start(camera.shake)
end

return CombatFeedbackController
