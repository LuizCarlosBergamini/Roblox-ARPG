--!strict
-- Lado do cliente da poção de vida. O servidor é dono das cargas e da cura (PotionService); aqui:
--   • tecla 1 (PC), botão MobileControls.PotionButton ou direcional para baixo → `UsePotion`;
--   • `PotionState` do servidor vira o espelho local (cargas com fração, curando) e o desenho do
--     HUD.PotionSlot (peças em PARTS) e do botão de toque.
-- O cliente nunca gasta carga por conta própria: espera o servidor (a tela corrige em ~1 RTT).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local Signal = require(ReplicatedStorage.Shared.Core.Signal)
local Strings = require(ReplicatedStorage.Shared.Core.Strings.Strings)
local PotionConfig = require(ReplicatedStorage.Shared.Domains.Combat.Data.PotionConfig)
local PotionRules = require(ReplicatedStorage.Shared.Domains.Combat.PotionRules)
local PlaceConfig = require(ReplicatedStorage.Shared.Core.PlaceConfig)
local InputMode = require(script.Parent.Parent.Input.InputMode)

local PotionController = {
	name = "PotionController",
	-- Estado ou cargas mudaram (a HUD e o botão se redesenham).
	changed = Signal.new() :: Signal.Signal<>,
	-- Espelho do servidor: cargas com fração (2.5 = duas e meia) e cura em andamento.
	charges = PotionConfig.maxCharges,
	maxCharges = PotionConfig.maxCharges,
	healing = false,
	-- Peças que o código procura (o StudioAssets.spec confere): o slot da HUD e o botão de toque.
	HUD_SLOT = "PotionSlot",
	SLOT_PARTS = table.freeze({
		ChargesLabel = "TextLabel",
		KeyLabel = "TextLabel",
		Fill = "GuiObject", -- altura = fração da próxima carga já cheia
		HealingGlow = "GuiObject", -- aparece enquanto cura
		EmptyOverlay = "GuiObject", -- aparece sem nenhuma carga pronta
	} :: { [string]: string }),
	TOUCH_BUTTON = "PotionButton",
}

local ctx: Lifecycle.Context
type InputController = typeof(require(script.Parent.Parent.Input.InputController))
local widgets: { GuiObject } = {}

local function find(root: Instance, name: string): Instance?
	return root:FindFirstChild(name, true)
end

-- Desenha um slot/botão com o estado atual.
local function draw(root: GuiObject)
	local whole = PotionRules.wholeCharges(PotionController.charges)
	local label = find(root, "ChargesLabel")
	if label and label:IsA("TextLabel") then
		label.Text = Strings.format("potion.charges", { count = tostring(whole) })
	end
	local fill = find(root, "Fill")
	if fill and fill:IsA("GuiObject") then
		local fraction = PotionRules.partialFraction(PotionController.charges)
		fill.Size = UDim2.new(fill.Size.X.Scale, fill.Size.X.Offset, fraction, 0)
	end
	local glow = find(root, "HealingGlow")
	if glow and glow:IsA("GuiObject") then
		glow.Visible = PotionController.healing
	end
	local empty = find(root, "EmptyOverlay")
	if empty and empty:IsA("GuiObject") then
		empty.Visible = whole < 1
	end
end

local function redraw()
	for _, widget in widgets do
		draw(widget)
	end
end

-- Pede ao servidor para beber. Sem carga pronta nem manda (o servidor confere de novo).
function PotionController.use()
	if PotionRules.wholeCharges(PotionController.charges) < 1 or PotionController.healing then
		return
	end
	ctx.net.fireServer(Remotes.events.UsePotion, {})
end

local function bindSlot(slot: GuiObject, key: Enum.KeyCode)
	table.insert(widgets, slot)
	local nameLabel = find(slot, "NameLabel")
	if nameLabel and nameLabel:IsA("TextLabel") then
		nameLabel.Text = Strings.get("potion.name")
	end
	local keyLabel = find(slot, "KeyLabel")
	if keyLabel and keyLabel:IsA("TextLabel") then
		keyLabel.Text = UserInputService:GetStringForKeyCode(key)
	end
	draw(slot)
end

function PotionController:init(context)
	ctx = context
	ctx.net.onClient(Remotes.events.PotionState, function(payload: Remotes.PotionStatePayload)
		PotionController.charges = payload.charges
		PotionController.maxCharges = payload.maxCharges
		PotionController.healing = payload.healing
		redraw()
		PotionController.changed:fire()
	end)
end

function PotionController:start()
	local input: InputController = ctx.get("InputController")
	input.action:connect(function(action: string)
		if action == "Potion" then
			PotionController.use()
		end
	end)

	task.spawn(function()
		local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
		local hud = playerGui:WaitForChild("HUD", 10)
		local slot = hud and hud:FindFirstChild(PotionController.HUD_SLOT, true)
		if slot and slot:IsA("GuiObject") then
			bindSlot(slot, input.POTION_KEY)
			-- O slot da HUD é do PC (junto da barra de técnicas); no toque vale o botão.
			local function refreshVisibility()
				slot.Visible = InputMode.showsTechniqueBar(input.getMode(), PlaceConfig.current().allowsTechniques)
			end
			refreshVisibility()
			UserInputService.LastInputTypeChanged:Connect(refreshVisibility)
			PlaceConfig.onAllowsTechniquesChanged(refreshVisibility)
		else
			warn(`[PotionController] HUD.{PotionController.HUD_SLOT} não encontrado; sem poção na HUD`)
		end
		-- O botão de toque só aparece com os controles de toque (HUDController/InputMode).
		local mobile = playerGui:WaitForChild("MobileControls", 10)
		local button = mobile and mobile:FindFirstChild(PotionController.TOUCH_BUTTON, true)
		if button and button:IsA("GuiObject") then
			table.insert(widgets, button)
			draw(button)
		end
	end)
end

return PotionController
