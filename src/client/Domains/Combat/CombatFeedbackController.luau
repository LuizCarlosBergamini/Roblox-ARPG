--!strict
-- Feedback de combate no cliente, tudo clonado de templates do Studio (§16):
--   números de dano (Assets.VFX.DamageNumber), flash de acerto (Assets.VFX.HitFlash),
--   barras de vida dos monstros (HealthBar dentro do template do monstro) e o aviso
--   do golpe de monstro (Assets.VFX.MonsterTelegraph).
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Trove = require(ReplicatedStorage.Packages.trove)
local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local CombatRules = require(ReplicatedStorage.Shared.Domains.Combat.CombatRules)
local VfxTemplates = require(script.Parent.Parent.Parent.Core.VfxTemplates)

-- O pacote do Wally não reexporta o tipo; derivamos do construtor.
type TroveObject = typeof(Trove.new())

local MONSTER_TAG = "Monster"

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

local function findCombatant(id: number): Model?
	for _, model in CollectionService:GetTagged(MONSTER_TAG) do
		if model:GetAttribute("CombatantId") == id then
			return model
		end
	end
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character and character:GetAttribute("CombatantId") == id then
			return character
		end
	end
	return nil
end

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

-- Conexões de cada monstro na tela. Com StreamingEnabled o modelo pode sair do cliente sem ser
-- destruído (só desparentado); sem limpar, as conexões seguram o modelo na memória.
local monsterTroves: { [Instance]: TroveObject } = {}

local function unbindHealthBar(model: Instance)
	local trove = monsterTroves[model]
	if trove then
		monsterTroves[model] = nil
		trove:Destroy()
	end
end

-- Com StreamingEnabled, partes do modelo (ex.: a Head com a HealthBar) podem chegar depois da tag
-- ou sair e voltar como instâncias novas. Por isso a barra é (re)encontrada sempre que um "Fill"
-- aparece dentro do modelo, em vez de procurar uma única vez.
local function bindHealthBar(model: Instance)
	unbindHealthBar(model)
	local trove = Trove.new()
	monsterTroves[model] = trove
	local fill: GuiObject? = nil

	local function update()
		local current = fill
		if not current or not current:IsDescendantOf(model) then
			return
		end
		local health = model:GetAttribute("Health")
		local maxHealth = model:GetAttribute("MaxHealth")
		if type(health) == "number" and type(maxHealth) == "number" then
			current.Size = UDim2.fromScale(CombatRules.healthFraction(health, maxHealth), current.Size.Y.Scale)
		end
	end

	local function tryAdopt(candidate: Instance)
		if candidate.Name == "Fill" and candidate:IsA("GuiObject") and candidate:FindFirstAncestor("HealthBar") then
			fill = candidate
			update()
		end
	end

	local bar = model:FindFirstChild("HealthBar", true)
	local existing = bar and bar:FindFirstChild("Fill", true)
	if existing then
		tryAdopt(existing)
	end
	trove:Connect(model.DescendantAdded, tryAdopt)
	trove:Connect(model:GetAttributeChangedSignal("Health"), update)
	trove:Connect(model:GetAttributeChangedSignal("MaxHealth"), update)
	-- Destruído sem passar pela remoção da tag: limpa também.
	trove:Connect(model.Destroying, function()
		unbindHealthBar(model)
	end)
end

local function showTelegraph(payload: Remotes.MonsterTelegraphPayload)
	local template = VfxTemplates.get("MonsterTelegraph")
	local discTemplate = template and template:FindFirstChild("Disc")
	if not template or not discTemplate or not discTemplate:IsA("BasePart") then
		return
	end
	local values = Attributes.read(template, CombatFeedbackController.TELEGRAPH_SPEC)
	local disc = discTemplate:Clone()
	disc.Anchored = true
	disc.CanCollide = false
	disc.CanQuery = false
	disc.CanTouch = false
	local ignore: { Instance } = CollectionService:GetTagged(MONSTER_TAG)
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	local groundY = VfxTemplates.groundY(payload.position, ignore)
	disc.Size = Vector3.new(disc.Size.X, payload.radius * 2, payload.radius * 2)
	disc.CFrame = CFrame.new(payload.position.X, groundY + 0.05, payload.position.Z) * CFrame.Angles(0, 0, math.rad(90))
	disc.Transparency = values.StartTransparency
	disc.Parent = workspace
	TweenService:Create(disc, TweenInfo.new(payload.duration, Enum.EasingStyle.Linear), {
		Transparency = values.EndTransparency,
	}):Play()
	task.delay(payload.duration + 0.1, function()
		disc:Destroy()
	end)
end

function CombatFeedbackController:init(context)
	ctx = context
	ctx.net.onClient(Remotes.events.DamageDealt, function(payload: Remotes.DamageDealtPayload)
		showDamageNumber(payload)
		local model = findCombatant(payload.targetId)
		if model then
			flash(model)
		end
	end)
	ctx.net.onClient(Remotes.events.MonsterTelegraph, showTelegraph)
end

function CombatFeedbackController:start()
	CollectionService:GetInstanceAddedSignal(MONSTER_TAG):Connect(bindHealthBar)
	-- A tag "some" no cliente quando o modelo é destruído ou sai pelo streaming.
	CollectionService:GetInstanceRemovedSignal(MONSTER_TAG):Connect(unbindHealthBar)
	for _, model in CollectionService:GetTagged(MONSTER_TAG) do
		bindHealthBar(model)
	end
end

return CombatFeedbackController
