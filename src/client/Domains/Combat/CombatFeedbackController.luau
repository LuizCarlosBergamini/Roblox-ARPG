--!strict
-- Feedback de combate no cliente, tudo clonado de templates do Studio (§16):
--   números de dano (Assets.VFX.DamageNumber), flash de acerto (Assets.VFX.HitFlash) e o aviso
--   do golpe de monstro (Assets.VFX.MonsterTelegraph: Disc para círculos, Line para faixas e
--   anéis). As barras de vida dos monstros ficam no
--   MonsterRenderer (os monstros são modelos locais).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local FlashDedupe = require(ReplicatedStorage.Shared.Domains.Combat.FlashDedupe)
local RewindConfig = require(ReplicatedStorage.Shared.Domains.Combat.Data.RewindConfig)
local MonsterAttacks = require(ReplicatedStorage.Shared.Domains.World.MonsterAttacks)
local MonsterRegistry = require(script.Parent.Parent.Parent.Core.MonsterRegistry)
local VfxTemplates = require(script.Parent.Parent.Parent.Core.VfxTemplates)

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

-- Âncora invisível no mundo para o BillboardGui (infraestrutura, não visual).
local function anchorAt(position: Vector3): Attachment
	local attachment = Instance.new("Attachment")
	attachment.WorldPosition = position
	attachment.Parent = workspace.Terrain
	return attachment
end

local function showDamageNumber(payload: Remotes.DamageDealtPayload)
	local template = VfxTemplates.get("DamageNumber")
	if not template or not template:IsA("BillboardGui") then
		return
	end
	local values = Attributes.read(template, CombatFeedbackController.DAMAGE_NUMBER_SPEC)
	local billboard = template:Clone()
	local anchor = anchorAt(payload.position + Vector3.new(0, 2, 0))
	billboard.Adornee = anchor
	local label = billboard:FindFirstChild("Label")
	if label and label:IsA("TextLabel") then
		label.Text = tostring(math.floor(payload.amount + 0.5)) .. (if payload.isCrit then "!" else "")
		label.TextColor3 = values[`{payload.damageType}Color`] or values.PhysicalColor
		if payload.isCrit then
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

local function showTelegraph(payload: Remotes.MonsterTelegraphPayload)
	local template = VfxTemplates.get("MonsterTelegraph")
	if not template then
		return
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
	local fade = TweenInfo.new(payload.duration, Enum.EasingStyle.Linear)
	for _, part in parts do
		part.Transparency = values.StartTransparency
		part.Parent = workspace
		TweenService:Create(part, fade, { Transparency = values.EndTransparency }):Play()
	end
	task.delay(payload.duration + 0.1, function()
		for _, part in parts do
			part:Destroy()
		end
	end)
end

function CombatFeedbackController:init(context)
	ctx = context
	ctx.net.onClient(Remotes.events.DamageDealt, function(payload: Remotes.DamageDealtPayload)
		showDamageNumber(payload)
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
	ctx.net.onClient(Remotes.events.MonsterTelegraph, showTelegraph)
end

function CombatFeedbackController:start()
	-- Acerto que o próprio jogador vê na hora que lança a técnica (previsão; o servidor confirma).
	local techniques =
		ctx.get("TechniqueController") :: typeof(require(script.Parent.Parent.Techniques.TechniqueController))
	techniques.predictedHit:connect(function(targetId: number)
		local model = VfxTemplates.findCombatantModel(targetId)
		if model then
			FlashDedupe.mark(predictedFlashes, targetId, os.clock())
			flash(model)
		end
	end)
end

return CombatFeedbackController
