--!strict
-- Liga a tela StarterGui.HUD (feita no Studio, §16): barra de vida, barra de energia e
-- a barra de técnicas (nome, tecla, recarga). Layout e cores ficam no Studio; aqui só dados.
-- No toque, a barra de técnicas some (os botões Tech1..5 do MobileControls fazem esse papel)
-- e cada elemento com o Attribute UDim2 "TouchPosition" vai para essa posição.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Strings = require(ReplicatedStorage.Shared.Core.Strings.Strings)
local CombatRules = require(ReplicatedStorage.Shared.Domains.Combat.CombatRules)
local TechniqueRules = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueRules)
local TechniqueTypes = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueTypes)

type Bar = { fill: GuiObject?, label: TextLabel? }
type Slot = {
	frame: GuiObject,
	nameLabel: TextLabel?,
	keyLabel: TextLabel?,
	cooldown: GuiObject?,
	cooldownText: TextLabel?,
}

local HUDController = {
	name = "HUDController",
	SLOT_NAMES = (function()
		local names = {}
		for slot = 1, TechniqueTypes.BAR_SIZE do
			names[slot] = `Slot{slot}`
		end
		return names
	end)(),
}

local ctx: any
local input: any
local techniques: any
local healthBar: Bar
local energyBar: Bar
local slots: { [number]: Slot } = {}
local techniqueBar: GuiObject?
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

	refreshSlots()
	techniques.changed:connect(refreshSlots)
	UserInputService.LastInputTypeChanged:Connect(refreshSlots)
	RunService.RenderStepped:Connect(update)
end

return HUDController
