--!strict
-- Liga a tela StarterGui.HUD (feita no Studio, §16): barra de vida, barra de energia, barra de
-- XP com o nível (e o aviso de nível novo) e a barra de técnicas (nome, tecla, recarga, custo). Layout e cores ficam no Studio; aqui só dados.
-- Cada slot da barra tem DOIS widgets que ficam sempre em dia (só um aparece por vez):
--   • PC: HUD.TechniqueBar.SlotN (quadrado, com nome e tecla);
--   • toque: MobileControls.TechN (redondo; o mesmo botão que lança e mira, TouchAimController).
-- Os dois têm as mesmas peças (TECHNIQUE_WIDGET_PARTS): custo, véu de desabilitado, brilho de
-- clique e véu/número de recarga. O aviso ("Energia insuficiente!") do PC fica dentro do slot;
-- no toque é um único MobileControls.TechniqueMessage acima dos botões, longe do polegar.
-- No toque, a barra de técnicas some e cada elemento com o Attribute UDim2 "TouchPosition" vai
-- para essa posição. Na zona segura (hub, PlaceConfig) ela também some, e no PC esses mesmos
-- elementos (vida, energia, XP) descem para o lugar dela.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local TweenService = game:GetService("TweenService")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local PlaceConfig = require(ReplicatedStorage.Shared.Core.PlaceConfig)
local Strings = require(ReplicatedStorage.Shared.Core.Strings.Strings)
local CombatRules = require(ReplicatedStorage.Shared.Domains.Combat.CombatRules)
local XpCurve = require(ReplicatedStorage.Shared.Domains.Progression.XpCurve)
local TechniqueRules = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueRules)
local TechniqueTypes = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueTypes)
local InputMode = require(script.Parent.Parent.Input.InputMode)
local TouchAimController = require(script.Parent.Parent.Input.TouchAimController)
local HudMath = require(script.Parent.HudMath)
local TooltipContent = require(script.Parent.Parent.Techniques.TooltipContent)
local TooltipHost = require(script.Parent.Parent.Techniques.TooltipHost)

type Bar = { fill: GuiObject?, label: TextLabel? }
-- Só o slot do PC tem nome e tecla escritos (o botão de toque mostra o nome no próprio texto).
type Slot = {
	frame: GuiObject,
	nameLabel: TextLabel?,
	keyLabel: TextLabel?,
}
-- Peças de um widget de técnica, iguais no slot do PC e no botão de toque (feitas no Studio, §16).
type Widget = {
	root: GuiObject,
	costLabel: TextLabel?,
	disabledOverlay: GuiObject?,
	pressHighlight: GuiObject?,
	pressTransparency: number, -- a do Studio, para voltar a ela
	cooldown: GuiObject?,
	cooldownFull: UDim2, -- tamanho do véu no Studio = cheio
	cooldownFill: HudMath.CooldownFill,
	cooldownText: TextLabel?,
	message: TextLabel?, -- no toque, o TechniqueMessage compartilhado pelos 5 botões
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
	-- Peças que cada slot do PC e cada botão de toque precisam ter (StudioAssets.spec usa).
	TECHNIQUE_WIDGET_PARTS = table.freeze({
		CostLabel = "TextLabel",
		DisabledOverlay = "GuiObject",
		PressHighlight = "GuiObject",
		Cooldown = "GuiObject",
		CooldownText = "TextLabel",
	} :: { [string]: string }),
	-- Aviso de recusa: dentro de cada slot do PC; no toque, um só em MobileControls.
	SLOT_MESSAGE = "Message",
	TOUCH_MESSAGE = "TechniqueMessage",
	-- Attributes do véu de recarga (Cooldown) de cada widget.
	-- Peças da progressão na HUD (StudioAssets.spec usa). XpBar tem Fill e Label como as outras.
	PROGRESS_PARTS = table.freeze({
		XpBar = "GuiObject",
		LevelLabel = "TextLabel",
		LevelUp = "TextLabel",
	} :: { [string]: string }),
	-- Attributes do aviso HUD.LevelUp (sobe e some).
	LEVEL_UP_SPEC = table.freeze({
		Duration = { default = 2, min = 0.1, max = 10 },
		Rise = { default = 30, min = 0, max = 300 },
	} :: Attributes.Spec),
	COOLDOWN_SPEC = table.freeze({
		FillMode = { default = "Vertical", oneOf = HudMath.COOLDOWN_FILLS },
	} :: Attributes.Spec),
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
type ProgressionController = typeof(require(script.Parent.Parent.Progression.ProgressionController))
type InventoryController = typeof(require(script.Parent.Parent.Items.InventoryController))
local input: InputController
local techniques: TechniqueController
local progression: ProgressionController
local healthBar: Bar
local energyBar: Bar
local xpBar: Bar
local levelLabel: TextLabel?
local levelUp: TextLabel?
local levelUpHome: UDim2?
local levelUpTween: Tween?
local slots: { [number]: Slot } = {}
local techniqueBar: GuiObject?
-- slot → widgets (o do PC e o do toque; só um aparece por vez, os dois ficam em dia)
local widgets: { [number]: { Widget } } = {}
-- Elemento → (posição do PC, posição no toque) para alternar quando o tipo de input muda.
local layouts: { [GuiObject]: { pc: UDim2, touch: UDim2 } } = {}
-- Quanto os elementos descem no PC sem a barra de técnicas (calculado das posições do Studio).
local dropWithoutBar = 0

local function collectTouchLayouts(hud: Instance)
	for _, descendant in hud:GetDescendants() do
		local touch = descendant:GetAttribute("TouchPosition")
		if descendant:IsA("GuiObject") and typeof(touch) == "UDim2" then
			layouts[descendant] = { pc = descendant.Position, touch = touch }
		end
	end
	local bar = techniqueBar
	if bar then
		local bottoms: { number } = {}
		for gui in layouts do
			table.insert(bottoms, HudMath.bottomOffset(gui.Position, gui.Size, gui.AnchorPoint.Y))
		end
		local barBottom = HudMath.bottomOffset(bar.Position, bar.Size, bar.AnchorPoint.Y)
		dropWithoutBar = HudMath.dropWithoutBar(barBottom, bottoms)
	end
end

local function applyLayout(mode: InputMode.InputMode)
	local isTouch = InputMode.showsTouchControls(mode)
	local barVisible = InputMode.showsTechniqueBar(mode, PlaceConfig.current().allowsTechniques)
	for gui, positions in layouts do
		gui.Position = HudMath.layoutPosition(positions.pc, positions.touch, isTouch, barVisible, dropWithoutBar)
	end
	if techniqueBar then
		techniqueBar.Visible = barVisible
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
	local mode: InputMode.InputMode = input.getMode()
	local showKeys = mode == "MouseKeyboard"
	applyLayout(mode)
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

local function hide(piece: GuiObject?)
	if piece then
		piece.Visible = false
	end
end

local function makeWidget(root: GuiObject, message: TextLabel?): Widget
	local press = guiObject(root, "PressHighlight")
	local cooldown = guiObject(root, "Cooldown")
	local cooldownText = textLabel(root, "CooldownText")
	hide(press)
	hide(message)
	hide(cooldown)
	hide(cooldownText)
	local fill: HudMath.CooldownFill = "Vertical"
	if cooldown then
		fill = Attributes.read(cooldown, HUDController.COOLDOWN_SPEC).FillMode
	end
	return {
		root = root,
		costLabel = textLabel(root, "CostLabel"),
		disabledOverlay = guiObject(root, "DisabledOverlay"),
		pressHighlight = press,
		pressTransparency = if press then press.BackgroundTransparency else 1,
		cooldown = cooldown,
		cooldownFull = if cooldown then cooldown.Size else UDim2.fromScale(1, 1),
		cooldownFill = fill,
		cooldownText = cooldownText,
		message = message,
		messageHome = if message then message.Position else nil,
		messageBackground = if message then message.BackgroundTransparency else 1,
		tweens = {},
	}
end

local function addWidget(slot: number, root: GuiObject, message: TextLabel?)
	local list = widgets[slot] or {}
	widgets[slot] = list
	table.insert(list, makeWidget(root, message))
end

-- Custo no canto e "desabilitado" enquanto a energia não paga o custo.
local function refreshCosts()
	for slot, list in widgets do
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
	local list = widgets[slot]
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

	-- Recarga nos dois widgets de cada slot (PC e toque).
	local now = os.clock()
	for slot, list in widgets do
		local remaining = TechniqueRules.cooldownRemaining(techniques.cooldowns, slot, now)
		local fraction = TechniqueRules.cooldownFraction(remaining, techniques.cooldownDurations[slot] or 0)
		for _, widget in list do
			local cooldown = widget.cooldown
			if cooldown then
				cooldown.Visible = fraction > 0
				cooldown.Size = HudMath.cooldownSize(widget.cooldownFull, fraction, widget.cooldownFill)
			end
			local cooldownText = widget.cooldownText
			if cooldownText then
				cooldownText.Visible = remaining > 0
				cooldownText.Text = string.format("%.1f", remaining)
			end
		end
	end
end

-- Barra de XP (fração do nível atual) e "Nv. N".
local function refreshProgress()
	if xpBar.fill then
		local fraction = XpCurve.fraction(progression.xp, progression.xpToNext)
		xpBar.fill.Size = UDim2.fromScale(fraction, xpBar.fill.Size.Y.Scale)
	end
	if xpBar.label then
		xpBar.label.Text = if progression.xpToNext > 0
			then Strings.format("hud.xp", {
				xp = tostring(math.floor(progression.xp)),
				next = tostring(progression.xpToNext),
			})
			else Strings.get("hud.xpMax")
	end
	if levelLabel then
		levelLabel.Text = Strings.format("hud.level", { level = tostring(progression.level) })
	end
end

-- "Nível N!" sobe e some (tempos nos Attributes de HUD.LevelUp).
local function playLevelUp(level: number)
	local label, home = levelUp, levelUpHome
	if not label or not home then
		return
	end
	if levelUpTween then
		levelUpTween:Cancel()
	end
	local values = Attributes.read(label, HUDController.LEVEL_UP_SPEC)
	label.Text = Strings.format("hud.levelUp", { level = tostring(level) })
	label.Position = home
	label.TextTransparency = 0
	label.Visible = true
	local info = TweenInfo.new(values.Duration, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	local tween = TweenService:Create(label, info, {
		Position = home - UDim2.fromOffset(0, values.Rise),
		TextTransparency = 1,
	})
	tween.Completed:Connect(function(state)
		if state == Enum.PlaybackState.Completed then
			label.Visible = false
			label.Position = home
		end
	end)
	levelUpTween = tween
	tween:Play()
end

-- Botões de toque: espera o MobileControls (pode chegar ao cliente depois da HUD; sem esperar,
-- os botões ficavam sem custo/aviso/recarga). Não trava o start: roda à parte e redesenha.
local function bindTouchButtons(playerGui: Instance)
	local mobile = playerGui:WaitForChild("MobileControls", 10)
	if not mobile then
		warn("[HUDController] StarterGui.MobileControls não encontrado; botões de toque sem HUD")
		return
	end
	local message = textLabel(mobile, HUDController.TOUCH_MESSAGE)
	if not message then
		warn(`[HUDController] MobileControls.{HUDController.TOUCH_MESSAGE} não encontrado; sem aviso no toque`)
	end
	for name, index in TouchAimController.TECH_BUTTONS do
		local button = mobile:FindFirstChild(name, true)
		if button and button:IsA("GuiObject") then
			addWidget(index, button, message)
		end
	end
	refreshCosts()
end

function HUDController:init(context)
	ctx = context
end

function HUDController:start()
	input = ctx.get("InputController")
	techniques = ctx.get("TechniqueController")
	progression = ctx.get("ProgressionController")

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
	local xp = hud:FindFirstChild("XpBar", true)
	xpBar = { fill = guiObject(xp, "Fill"), label = textLabel(xp, "Label") }
	levelLabel = textLabel(hud, "LevelLabel")
	levelUp = textLabel(hud, "LevelUp")
	if levelUp then
		levelUpHome = levelUp.Position
		levelUp.Visible = false
	end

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
			}
		else
			warn(`[HUDController] HUD.TechniqueBar.{name} não encontrado`)
		end
	end

	for index, slot in slots do
		addWidget(index, slot.frame, textLabel(slot.frame, HUDController.SLOT_MESSAGE))
		-- Clique num slot do PC sem energia mostra o aviso (com energia, o clique não faz nada:
		-- no PC as técnicas saem pelas teclas, mirando no cursor).
		slot.frame.InputBegan:Connect(function(inputObject)
			if inputObject.UserInputType == Enum.UserInputType.MouseButton1 and not techniques.canAfford(index) then
				techniques.rejected:fire(index, "Energy")
			end
		end)
	end
	task.spawn(bindTouchButtons, playerGui)

	-- Tooltip da barra: só no PC (passar o mouse). No celular o toque no botão lança a técnica, e os
	-- números estão nos painéis de suportes e desbloqueios.
	if hud:IsA("ScreenGui") then
		local tooltips = TooltipHost.new(hud, function(id: string)
			local instance = techniques.loadout[tonumber(id) :: number]
			return instance and TooltipContent.technique(instance, techniques.currentModifiers())
		end)
		for index, slot in slots do
			TooltipHost.bind(tooltips, slot.frame, tostring(index))
		end
		local function refreshTooltip()
			TooltipHost.refresh(tooltips)
		end
		techniques.loadoutChanged:connect(refreshTooltip)
		progression.changed:connect(refreshTooltip)
		local inventory: InventoryController = ctx.get("InventoryController")
		inventory.changed:connect(refreshTooltip)
	end

	refreshSlots()
	refreshCosts()
	refreshProgress()
	progression.changed:connect(refreshProgress)
	progression.leveledUp:connect(playLevelUp)
	techniques.changed:connect(refreshSlots)
	techniques.changed:connect(refreshCosts)
	techniques.rejected:connect(function(index: number, reason: string)
		local messageKey = REJECTION_MESSAGES[reason]
		if messageKey then
			playRejection(index, messageKey)
		end
	end)
	UserInputService.LastInputTypeChanged:Connect(refreshSlots)
	PlaceConfig.onAllowsTechniquesChanged(refreshSlots)
	RunService.RenderStepped:Connect(update)
end

return HUDController
