--!strict
-- Liga a tela StarterGui.HUD (feita no Studio, §16): barra de vida, barra de energia e
-- a barra de técnicas (nome, tecla, recarga, custo). Layout e cores ficam no Studio; aqui só dados.
-- Custo/desabilitado/aviso de energia valem tanto para os slots do PC quanto para os
-- botões Tech1..5 do MobileControls.
-- No toque, a barra de técnicas some (os botões Tech1..5 do MobileControls fazem esse papel)
-- e cada elemento com o Attribute UDim2 "TouchPosition" vai para essa posição.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local TweenService = game:GetService("TweenService")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local Strings = require(ReplicatedStorage.Shared.Core.Strings.Strings)
local CombatRules = require(ReplicatedStorage.Shared.Domains.Combat.CombatRules)
local TechniqueRules = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueRules)
local TechniqueTypes = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueTypes)
local TouchAimController = require(script.Parent.Parent.Input.TouchAimController)

type Bar = { fill: GuiObject?, label: TextLabel? }
type Slot = {
	frame: GuiObject,
	nameLabel: TextLabel?,
	keyLabel: TextLabel?,
	cooldown: GuiObject?,
	cooldownText: TextLabel?,
}
-- Peças de custo/desabilitado/aviso, iguais no slot do PC (HUD.TechniqueBar.SlotN) e no
-- botão de toque (MobileControls.TechN). Todas feitas no Studio (§16).
type CostWidget = {
	root: GuiObject,
	costLabel: TextLabel?,
	disabledOverlay: GuiObject?,
	pressHighlight: GuiObject?,
	pressTransparency: number, -- a do Studio, para voltar a ela
	message: TextLabel?,
	messageHome: UDim2?,
	messageBackground: number, -- transparência do fundo no Studio
	tweens: { Tween },
}

local HUDController = {
	name = "HUDController",
	-- ReplicatedStorage.Config.TechniqueButtons: tempos e brilho do aviso de energia.
	BUTTON_FEEDBACK_SPEC = table.freeze({
		PressDuration = { default = 0.25, min = 0.01, max = 2 },
		PressTransparency = { default = 0.45, min = 0, max = 1 },
		MessageDuration = { default = 1.2, min = 0.1, max = 5 },
		MessageRise = { default = 14, min = 0, max = 200 },
	} :: Attributes.Spec),
	-- Peças que cada slot/botão de técnica precisa ter (StudioAssets.spec usa).
	COST_WIDGET_PARTS = table.freeze({
		CostLabel = "TextLabel",
		DisabledOverlay = "GuiObject",
		PressHighlight = "GuiObject",
		Message = "TextLabel",
	} :: { [string]: string }),
	SLOT_NAMES = (function()
		local names = {}
		for slot = 1, TechniqueTypes.BAR_SIZE do
			names[slot] = `Slot{slot}`
		end
		return names
	end)(),
}

local ctx: Lifecycle.Context
type InputController = typeof(require(script.Parent.Parent.Input.InputController))
type TechniqueController = typeof(require(script.Parent.Parent.Techniques.TechniqueController))
local input: InputController
local techniques: TechniqueController
local healthBar: Bar
local energyBar: Bar
local slots: { [number]: Slot } = {}
local techniqueBar: GuiObject?
-- slot → widgets (o do PC e o do toque; só um aparece por vez, os dois ficam em dia)
local costWidgets: { [number]: { CostWidget } } = {}
-- Elemento → (posição do PC, posição no toque) para alternar quando o tipo de input muda.
local layouts: { [GuiObject]: { pc: UDim2, touch: UDim2 } } = {}

local function collectTouchLayouts(hud: Instance)
	for _, descendant in hud:GetDescendants() do
		local touch = descendant:GetAttribute("TouchPosition")
		if descendant:IsA("GuiObject") and typeof(touch) == "UDim2" then
			layouts[descendant] = { pc = descendant.Position, touch = touch }
		end
	end
end

local function applyLayout(isTouch: boolean)
	for gui, positions in layouts do
		gui.Position = if isTouch then positions.touch else positions.pc
	end
	if techniqueBar then
		techniqueBar.Visible = not isTouch
	end
end

local function textLabel(parent: Instance?, name: string): TextLabel?
	local child = parent and parent:FindFirstChild(name, true)
	return if child and child:IsA("TextLabel") then child else nil
end

local function guiObject(parent: Instance?, name: string): GuiObject?
	local child = parent and parent:FindFirstChild(name, true)
	return if child and child:IsA("GuiObject") then child else nil
end

local function setBar(bar: Bar, current: number, max: number, labelKey: string)
	if bar.fill then
		bar.fill.Size = UDim2.fromScale(CombatRules.healthFraction(current, max), bar.fill.Size.Y.Scale)
	end
	if bar.label then
		bar.label.Text = `{Strings.get(labelKey)} {math.floor(current + 0.5)}/{math.floor(max + 0.5)}`
	end
end

local function refreshSlots()
	local mode = input.getMode()
	local showKeys = mode == "MouseKeyboard"
	applyLayout(mode == "Touch")
	for index, slot in slots do
		local def = techniques.getDef(index)
		if slot.nameLabel then
			slot.nameLabel.Text = if def then Strings.get(def.displayNameKey) else ""
		end
		if slot.keyLabel then
			local key = input.TECHNIQUE_KEYS[index]
			slot.keyLabel.Text = if key then UserInputService:GetStringForKeyCode(key) else ""
			slot.keyLabel.Visible = showKeys
		end
	end
end

local function feedbackConfig(): { [string]: any }
	local config = ReplicatedStorage:FindFirstChild("Config")
	local instance = config and config:FindFirstChild("TechniqueButtons")
	if instance then
		return Attributes.read(instance, HUDController.BUTTON_FEEDBACK_SPEC)
	end
	return (Attributes.sanitize({}, HUDController.BUTTON_FEEDBACK_SPEC))
end

local function makeCostWidget(root: GuiObject): CostWidget
	local press = guiObject(root, "PressHighlight")
	local message = textLabel(root, "Message")
	if press then
		press.Visible = false
	end
	if message then
		message.Visible = false
	end
	return {
		root = root,
		costLabel = textLabel(root, "CostLabel"),
		disabledOverlay = guiObject(root, "DisabledOverlay"),
		pressHighlight = press,
		pressTransparency = if press then press.BackgroundTransparency else 1,
		message = message,
		messageHome = if message then message.Position else nil,
		messageBackground = if message then message.BackgroundTransparency else 1,
		tweens = {},
	}
end

local function addCostWidget(slot: number, root: GuiObject)
	local list = costWidgets[slot] or {}
	costWidgets[slot] = list
	table.insert(list, makeCostWidget(root))
end

-- Custo no canto e "desabilitado" enquanto a energia não paga o custo.
local function refreshCosts()
	for slot, list in costWidgets do
		local def = techniques.getDef(slot)
		local affordable = techniques.canAfford(slot)
		for _, widget in list do
			if widget.costLabel then
				widget.costLabel.Visible = def ~= nil
				widget.costLabel.Text = if def then TechniqueRules.formatCost(techniques.energyCost(slot)) else ""
			end
			if widget.disabledOverlay then
				widget.disabledOverlay.Visible = def ~= nil and not affordable
			end
		end
	end
end

-- Motivos de recusa que viram aviso no botão → chave da tabela de strings.
local REJECTION_MESSAGES: { [string]: string } = {
	Energy = "hud.notEnoughEnergy",
	NoTarget = "technique.reject.NoTarget",
}

-- Uso recusado (sem energia, sem alvo...): brilho de "apertado" + aviso subindo acima do botão.
local function playRejection(slot: number, messageKey: string)
	local list = costWidgets[slot]
	if not list then
		return
	end
	local config = feedbackConfig()
	for _, widget in list do
		for _, tween in widget.tweens do
			tween:Cancel()
		end
		table.clear(widget.tweens)

		local press = widget.pressHighlight
		if press then
			press.BackgroundTransparency = config.PressTransparency
			press.Visible = true
			local tween =
				TweenService:Create(press, TweenInfo.new(config.PressDuration), { BackgroundTransparency = 1 })
			tween.Completed:Connect(function(state)
				if state == Enum.PlaybackState.Completed then
					press.Visible = false
					press.BackgroundTransparency = widget.pressTransparency
				end
			end)
			tween:Play()
			table.insert(widget.tweens, tween)
		end

		local message = widget.message
		local home = widget.messageHome
		if message and home then
			message.Text = Strings.get(messageKey)
			message.Position = home
			message.TextTransparency = 0
			message.BackgroundTransparency = widget.messageBackground
			message.Visible = true
			local info = TweenInfo.new(config.MessageDuration, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			local tween = TweenService:Create(message, info, {
				Position = home - UDim2.fromOffset(0, config.MessageRise),
				TextTransparency = 1,
				BackgroundTransparency = 1,
			})
			tween.Completed:Connect(function(state)
				if state == Enum.PlaybackState.Completed then
					message.Visible = false
					message.Position = home
				end
			end)
			tween:Play()
			table.insert(widget.tweens, tween)
		end
	end
end

local function update()
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		setBar(healthBar, humanoid.Health, humanoid.MaxHealth, "hud.health")
	end
	setBar(energyBar, techniques.energy, techniques.maxEnergy, "hud.energy")

	local now = os.clock()
	for index, slot in slots do
		local def = techniques.getDef(index)
		local remaining = TechniqueRules.cooldownRemaining(techniques.cooldowns, index, now)
		local fraction = if def and def.cooldown > 0 then math.clamp(remaining / def.cooldown, 0, 1) else 0
		if slot.cooldown then
			slot.cooldown.Visible = fraction > 0
			slot.cooldown.Size = UDim2.fromScale(slot.cooldown.Size.X.Scale, fraction)
		end
		if slot.cooldownText then
			slot.cooldownText.Visible = remaining > 0
			slot.cooldownText.Text = string.format("%.1f", remaining)
		end
	end
end

function HUDController:init(context)
	ctx = context
end

function HUDController:start()
	input = ctx.get("InputController")
	techniques = ctx.get("TechniqueController")

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local hud = playerGui:WaitForChild("HUD", 10)
	if not hud then
		warn("[HUDController] StarterGui.HUD não encontrado")
		return
	end
	local health = hud:FindFirstChild("HealthBar", true)
	local energy = hud:FindFirstChild("EnergyBar", true)
	healthBar = { fill = guiObject(health, "Fill"), label = textLabel(health, "Label") }
	energyBar = { fill = guiObject(energy, "Fill"), label = textLabel(energy, "Label") }

	local bar = hud:FindFirstChild("TechniqueBar", true)
	techniqueBar = if bar and bar:IsA("GuiObject") then bar else nil
	collectTouchLayouts(hud)
	for index, name in HUDController.SLOT_NAMES do
		local frame = bar and bar:FindFirstChild(name)
		if frame and frame:IsA("GuiObject") then
			slots[index] = {
				frame = frame,
				nameLabel = textLabel(frame, "NameLabel"),
				keyLabel = textLabel(frame, "KeyLabel"),
				cooldown = guiObject(frame, "Cooldown"),
				cooldownText = textLabel(frame, "CooldownText"),
			}
		else
			warn(`[HUDController] HUD.TechniqueBar.{name} não encontrado`)
		end
	end

	for index, slot in slots do
		addCostWidget(index, slot.frame)
		-- Clique num slot do PC sem energia mostra o aviso (com energia, o clique não faz nada:
		-- no PC as técnicas saem pelas teclas, mirando no cursor).
		slot.frame.InputBegan:Connect(function(inputObject)
			if inputObject.UserInputType == Enum.UserInputType.MouseButton1 and not techniques.canAfford(index) then
				techniques.rejected:fire(index, "Energy")
			end
		end)
	end
	local mobile = playerGui:FindFirstChild("MobileControls")
	if mobile then
		for name, index in TouchAimController.TECH_BUTTONS do
			local button = mobile:FindFirstChild(name, true)
			if button and button:IsA("GuiObject") then
				addCostWidget(index, button)
			end
		end
	end

	refreshSlots()
	refreshCosts()
	techniques.changed:connect(refreshSlots)
	techniques.changed:connect(refreshCosts)
	techniques.rejected:connect(function(index: number, reason: string)
		local messageKey = REJECTION_MESSAGES[reason]
		if messageKey then
			playRejection(index, messageKey)
		end
	end)
	UserInputService.LastInputTypeChanged:Connect(refreshSlots)
	RunService.RenderStepped:Connect(update)
end

return HUDController
