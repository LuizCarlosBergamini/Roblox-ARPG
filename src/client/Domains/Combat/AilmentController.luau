--!strict
-- Lado do cliente dos efeitos elementais (Burn/Chill/Shock). O servidor decide tudo (AilmentService)
-- e avisa quem está perto com `AilmentApplied` / `AilmentEnded`; aqui só desenhamos:
--   • VFX: o template `ReplicatedStorage.Assets.VFX.Ailment_<Efeito>` (um Attachment com partículas,
--     feito no Studio, §16) é clonado no corpo do alvo, jogador ou monstro, e some quando o efeito acaba;
--   • HUD: se o alvo é o próprio personagem, o ícone do efeito (HUD.AilmentIcons.<Efeito>) acende com o
--     tempo que falta (AilmentTracker).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local Ailments = require(ReplicatedStorage.Shared.Domains.Combat.Data.Ailments)
local VfxTemplates = require(script.Parent.Parent.Parent.Core.VfxTemplates)
local AilmentTracker = require(script.Parent.AilmentTracker)

local AilmentController = {
	name = "AilmentController",
	-- Peças que o código procura (o StudioAssets.spec confere): a fileira de ícones na HUD e, em cada
	-- ícone, o símbolo e o tempo.
	ICONS = "AilmentIcons",
	ICON_PARTS = table.freeze({ Symbol = "TextLabel", Timer = "TextLabel" } :: { [string]: string }),
}

-- Nome do template de VFX de um efeito.
function AilmentController.vfxName(kind: string): string
	return `Ailment_{kind}`
end

local ctx: Lifecycle.Context
local tracker = AilmentTracker.new()
local icons: { [string]: GuiObject } = {}
-- alvo → efeito → clone do VFX e até quando o aviso de fim pode demorar (rede de segurança).
type Effect = { clone: Instance, giveUpAt: number }
local effects: { [number]: { [string]: Effect } } = {}

local function isMe(targetId: number): boolean
	local character = Players.LocalPlayer.Character
	return character ~= nil and character:GetAttribute("CombatantId") == targetId
end

-- Parte onde o VFX se prende: o centro do corpo.
local function bodyOf(model: Model): BasePart?
	local root = model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return model:FindFirstChildWhichIsA("BasePart")
end

local function removeEffect(targetId: number, kind: string)
	local byKind = effects[targetId]
	local effect = byKind and byKind[kind]
	if byKind and effect then
		effect.clone:Destroy()
		byKind[kind] = nil
		if next(byKind) == nil then
			effects[targetId] = nil
		end
	end
end

local function addEffect(targetId: number, kind: string, duration: number)
	local giveUpAt = os.clock() + duration + 1
	local existing = effects[targetId] and effects[targetId][kind]
	if existing then
		-- O servidor renovou: o mesmo visual continua (sem empilhar partículas), com prazo novo.
		existing.giveUpAt = giveUpAt
		return
	end
	local template = VfxTemplates.get(AilmentController.vfxName(kind))
	local model = VfxTemplates.findCombatantModel(targetId)
	local body = model and bodyOf(model)
	if not template or not body then
		return
	end
	local clone = template:Clone()
	clone.Parent = body
	local effect: Effect = { clone = clone, giveUpAt = giveUpAt }
	effects[targetId] = effects[targetId] or {}
	effects[targetId][kind] = effect
	-- Rede de segurança: se o aviso de fim se perder, o visual não fica preso.
	task.spawn(function()
		while effects[targetId] and effects[targetId][kind] == effect do
			local wait = effect.giveUpAt - os.clock()
			if wait <= 0 then
				removeEffect(targetId, kind)
				return
			end
			task.wait(wait)
		end
	end)
end

local function drawIcons()
	local now = os.clock()
	for kind, icon in icons do
		local seconds = AilmentTracker.remaining(tracker, kind, now)
		icon.Visible = seconds > 0
		local timer = icon:FindFirstChild("Timer", true)
		if timer and timer:IsA("TextLabel") then
			timer.Text = AilmentTracker.remainingText(seconds)
		end
	end
end

function AilmentController:init(context)
	ctx = context
	ctx.net.onClient(Remotes.events.AilmentApplied, function(payload: Remotes.AilmentAppliedPayload)
		addEffect(payload.targetId, payload.kind, payload.duration)
		if isMe(payload.targetId) then
			AilmentTracker.apply(tracker, payload.kind, payload.duration, os.clock())
			drawIcons()
		end
	end)
	ctx.net.onClient(Remotes.events.AilmentEnded, function(payload: Remotes.AilmentEndedPayload)
		removeEffect(payload.targetId, payload.kind)
		if isMe(payload.targetId) then
			AilmentTracker.ended(tracker, payload.kind)
			drawIcons()
		end
	end)
end

function AilmentController:start()
	task.spawn(function()
		local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
		local hud = playerGui:WaitForChild("HUD", 10)
		local row = hud and hud:FindFirstChild(AilmentController.ICONS, true)
		if not row then
			warn(`[AilmentController] HUD.{AilmentController.ICONS} não encontrado; sem ícones de efeito`)
			return
		end
		for _, kind in Ailments.KINDS do
			local icon = row:FindFirstChild(kind)
			if icon and icon:IsA("GuiObject") then
				icons[kind] = icon
				icon.Visible = false
			end
		end
		-- O tempo no ícone anda enquanto houver efeito ativo.
		local wasActive = false
		RunService.RenderStepped:Connect(function()
			local active = AilmentTracker.any(tracker, os.clock())
			-- Redesenha enquanto há efeito e uma vez mais quando o último acaba (o ícone apaga).
			if active or wasActive then
				drawIcons()
			end
			wasActive = active
		end)
	end)
	-- Personagem novo (renascer) começa sem efeitos.
	Players.LocalPlayer.CharacterAdded:Connect(function()
		AilmentTracker.clear(tracker)
		drawIcons()
	end)
end

return AilmentController
