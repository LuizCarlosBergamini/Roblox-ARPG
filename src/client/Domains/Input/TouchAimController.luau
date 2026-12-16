--!strict
-- Mira por toque (só mobile). Botões Tech1..Tech5 de StarterGui.MobileControls:
--   • segurar e arrastar → aparece o joystick de mira (MobileControls.AimStick) sobre o botão e
--     um indicador no chão (Assets.VFX.AimIndicator); soltar lança na direção arrastada;
--   • toque rápido (sem passar da zona morta) → lança sem direção; o TechniqueController
--     mira no inimigo mais próximo;
--   • técnica carregada (castType "Charge"): apertar começa a carregar e soltar dispara
--     (com a direção arrastada, se houver).
-- Cada botão segue SÓ o dedo que o apertou, então o polegar esquerdo pode andar ao mesmo tempo.
-- As contas ficam em AimMath (testado); aqui é só a cola de input e UI.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local PlaceConfig = require(ReplicatedStorage.Shared.Core.PlaceConfig)
local Strings = require(ReplicatedStorage.Shared.Core.Strings.Strings)
local TechniqueTypes = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueTypes)
local VfxTemplates = require(script.Parent.Parent.Parent.Core.VfxTemplates)
local AimMath = require(script.Parent.Parent.Techniques.AimMath)

-- Nome do botão em MobileControls → slot da barra.
local TECH_BUTTONS: { [string]: number } = {}
for slot = 1, TechniqueTypes.BAR_SIZE do
	TECH_BUTTONS[`Tech{slot}`] = slot
end

local TouchAimController = {
	name = "TouchAimController",
	TECH_BUTTONS = TECH_BUTTONS,
	STICK_SPEC = table.freeze({
		MaxRadius = { default = 70, min = 1 },
		DeadZone = { default = 12, min = 0 },
	} :: Attributes.Spec),
}

type Aim = {
	input: InputObject,
	slot: number,
	charging: boolean, -- técnica carregada: soltar manda TechniqueRelease
	pressPosition: Vector2,
	direction: Vector3?,
	indicator: BasePart?,
	indicatorTransparency: number, -- a do template (designer escolhe no Studio)
}

local ctx: Lifecycle.Context
type InputController = typeof(require(script.Parent.InputController))
type TechniqueController = typeof(require(script.Parent.Parent.Techniques.TechniqueController))
local input: InputController
local techniques: TechniqueController
local gui: ScreenGui
local stick: GuiObject?
local knob: GuiObject?
local active: Aim? = nil

local function cameraYaw(): number
	local look = workspace.CurrentCamera.CFrame.LookVector
	return math.deg(math.atan2(-look.X, -look.Z))
end

local function getRoot(): (BasePart?, Humanoid?)
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and root:IsA("BasePart") and humanoid then
		return root, humanoid
	end
	return nil, nil
end

local function makeIndicator(slot: number): BasePart?
	local def = techniques.getDef(slot)
	local template = VfxTemplates.get("AimIndicator")
	if not def or not template then
		return nil
	end
	local kind = def.effect.kind
	local partName = if kind == "Projectile" or kind == "Beam" then "Arrow" else "Circle"
	local partTemplate = template:FindFirstChild(partName)
	if not partTemplate or not partTemplate:IsA("BasePart") then
		return nil
	end
	local part = partTemplate:Clone()
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Parent = workspace
	return part
end

local function updateIndicator(aim: Aim)
	local part = aim.indicator
	local root, humanoid = getRoot()
	local def = techniques.getDef(aim.slot)
	if not part or not root or not humanoid or not def then
		return
	end
	local direction = aim.direction
	part.Transparency = if direction then aim.indicatorTransparency else 1
	if not direction then
		return
	end
	local groundY = root.Position.Y - humanoid.HipHeight - root.Size.Y / 2 + 0.1
	local origin = Vector3.new(root.Position.X, groundY, root.Position.Z)
	if part.Name == "Arrow" then
		local length = def.range
		part.Size = Vector3.new(part.Size.X, part.Size.Y, length)
		local middle = origin + direction * (length / 2)
		part.CFrame = CFrame.lookAt(middle, middle + direction)
	else
		local radius = def.effect.radius or 5
		local center = origin + direction * (def.effect.offset or 0)
		part.Size = Vector3.new(part.Size.X, radius * 2, radius * 2)
		part.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90))
	end
end

local function showStick(button: GuiObject)
	if not stick then
		return
	end
	local center = button.AbsolutePosition + button.AbsoluteSize / 2 - gui.AbsolutePosition
	stick.Position = UDim2.fromOffset(center.X, center.Y)
	stick.Visible = true
	if knob then
		knob.Position = UDim2.fromScale(0.5, 0.5)
	end
end

local function hideStick()
	if stick then
		stick.Visible = false
	end
end

local function finish(cancelled: boolean)
	local aim = active
	if not aim then
		return
	end
	active = nil
	hideStick()
	if aim.indicator then
		aim.indicator:Destroy()
	end
	local ending = AimMath.aimEnd(aim.charging, cancelled)
	if ending == "Release" then
		-- Cancelado (morreu, janela sem foco) também solta: o servidor encerra a carga.
		input.action:fire("TechniqueRelease", aim.slot, aim.direction, true)
	elseif ending == "Cast" then
		input.action:fire("Technique", aim.slot, aim.direction, true)
	end
end

local function onMove(position: Vector2)
	local aim = active
	if not aim or not stick then
		return
	end
	local values = Attributes.read(stick, TouchAimController.STICK_SPEC)
	local offset, aiming = AimMath.stickVector(aim.pressPosition, position, values.MaxRadius, values.DeadZone)
	if knob then
		knob.Position = UDim2.new(0.5, offset.X, 0.5, offset.Y)
	end
	aim.direction = if aiming then AimMath.stickToWorld(offset, cameraYaw()) else nil
end

local function isPress(inputObject: InputObject): boolean
	-- MouseButton1 cobre o Device Emulator do Studio clicando com o mouse.
	return inputObject.UserInputType == Enum.UserInputType.Touch
		or inputObject.UserInputType == Enum.UserInputType.MouseButton1
end

local function bindButton(button: GuiButton, slot: number)
	button.InputBegan:Connect(function(inputObject)
		if active or not isPress(inputObject) or inputObject.UserInputState ~= Enum.UserInputState.Begin then
			return
		end
		if not techniques.canAfford(slot) then
			-- Botão desabilitado: não abre a mira; a tentativa vai pelo caminho normal, que recusa
			-- com "Energy" e o HUD mostra o aviso.
			input.action:fire("Technique", slot, nil, true)
			return
		end
		local charging = techniques.castType(slot) == "Charge"
		if charging then
			input.action:fire("Technique", slot, nil, true)
		end
		local indicator = makeIndicator(slot)
		local aim: Aim = {
			input = inputObject,
			slot = slot,
			charging = charging,
			pressPosition = Vector2.new(inputObject.Position.X, inputObject.Position.Y),
			direction = nil,
			indicator = indicator,
			indicatorTransparency = if indicator then indicator.Transparency else 1,
		}
		active = aim
		showStick(button)
		updateIndicator(aim)
	end)
end

-- Nome da técnica em cada botão; slot vazio e zona segura (hub) escondem o botão.
local function refreshLabels()
	local allowsTechniques = PlaceConfig.current().allowsTechniques
	for name, slot in TECH_BUTTONS do
		local button = gui:FindFirstChild(name, true)
		if button and button:IsA("TextButton") then
			local def = techniques.getDef(slot)
			button.Text = if def then Strings.get(def.displayNameKey) else Strings.get("input.technique")
			button.Visible = def ~= nil and allowsTechniques
		end
	end
end

function TouchAimController:init(context)
	ctx = context
end

function TouchAimController:start()
	input = ctx.get("InputController")
	techniques = ctx.get("TechniqueController")
	if not UserInputService.TouchEnabled then
		return
	end
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local found = playerGui:WaitForChild("MobileControls", 10)
	if not found or not found:IsA("ScreenGui") then
		warn("[TouchAimController] StarterGui.MobileControls não encontrado")
		return
	end
	gui = found
	local stickInstance = gui:FindFirstChild("AimStick", true)
	if stickInstance and stickInstance:IsA("GuiObject") then
		stick = stickInstance
		local knobInstance = stickInstance:FindFirstChild("Knob", true)
		knob = if knobInstance and knobInstance:IsA("GuiObject") then knobInstance else nil
		stickInstance.Visible = false
	else
		warn("[TouchAimController] MobileControls.AimStick não encontrado; só toque simples")
	end

	for name, slot in TECH_BUTTONS do
		local button = gui:FindFirstChild(name, true)
		if button and button:IsA("GuiButton") then
			bindButton(button, slot)
		else
			warn(`[TouchAimController] botão {name} não encontrado em MobileControls`)
		end
	end
	refreshLabels()
	techniques.changed:connect(refreshLabels)
	PlaceConfig.onAllowsTechniquesChanged(refreshLabels)

	UserInputService.InputChanged:Connect(function(inputObject: InputObject)
		local aim = active
		if not aim then
			return
		end
		local sameFinger = inputObject == aim.input
		local emulatedMouse = aim.input.UserInputType == Enum.UserInputType.MouseButton1
			and inputObject.UserInputType == Enum.UserInputType.MouseMovement
		if sameFinger or emulatedMouse then
			onMove(Vector2.new(inputObject.Position.X, inputObject.Position.Y))
		end
	end)
	UserInputService.InputEnded:Connect(function(inputObject: InputObject)
		local aim = active
		if
			aim
			and (
				inputObject == aim.input
				or inputObject.UserInputType == aim.input.UserInputType
					and aim.input.UserInputType == Enum.UserInputType.MouseButton1
			)
		then
			finish(false)
		end
	end)
	RunService.RenderStepped:Connect(function()
		local aim = active
		if aim then
			updateIndicator(aim)
		end
	end)
	-- Trocou de app com o dedo no botão: o InputEnded nunca chega, então cancela a mira ao perder o foco.
	UserInputService.WindowFocusReleased:Connect(function()
		finish(true)
	end)
	-- Morreu/renasceu no meio da mira: cancela.
	Players.LocalPlayer.CharacterAdded:Connect(function()
		finish(true)
	end)
end

return TouchAimController
