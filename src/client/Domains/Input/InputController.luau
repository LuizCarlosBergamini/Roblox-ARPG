--!strict
-- Traduz teclado, mouse, toque e gamepad em ações do jogo. Outros controladores
-- escutam `action` e nunca leem input cru, para que trocar controles seja só aqui.
-- Os botões de toque são UI do Studio (StarterGui.MobileControls); aqui só ligamos os eventos.
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Signal = require(ReplicatedStorage.Shared.Core.Signal)
local Strings = require(ReplicatedStorage.Shared.Core.Strings.Strings)
local InteractionRules = require(ReplicatedStorage.Shared.Domains.World.InteractionRules)

local InputMode = require(script.Parent.InputMode)
local PinchTracker = require(script.Parent.PinchTracker)

export type ActionName =
	"Dodge"
	| "Zoom"
	| "Pinch"
	| "Technique"
	| "TechniqueRelease"
	| "SupportPanel"
	| "UnlockPanel"
	| "InventoryPanel"
	| "ForgePanel"
	| "Potion"

-- Botões simples (toque = ação) de StarterGui.MobileControls. Os botões de técnica
-- (Tech1..Tech5) têm mira por arrasto e ficam no TouchAimController.
local TOUCH_BUTTONS: { [string]: ActionName } = {
	DodgeButton = "Dodge",
	SupportButton = "SupportPanel",
	UnlockButton = "UnlockPanel",
	InventoryButton = "InventoryPanel",
	ForgeButton = "ForgePanel",
	PotionButton = "Potion",
}

-- Teclas dos painéis de suportes, de desbloqueios, de inventário e da forja.
local SUPPORT_PANEL_KEY = Enum.KeyCode.K
local UNLOCK_PANEL_KEY = Enum.KeyCode.L
local INVENTORY_PANEL_KEY = Enum.KeyCode.I
local FORGE_PANEL_KEY = Enum.KeyCode.G
-- Rolamento. Shift fica livre de propósito: o inventário o usa para comparar itens.
local DODGE_KEYS: { Enum.KeyCode } = {
	Enum.KeyCode.Space,
	Enum.KeyCode.ButtonB,
}
-- Poção de vida (a tecla 1 do PC; no controle, o direcional para baixo).
local POTION_KEY = Enum.KeyCode.One
local POTION_GAMEPAD = Enum.KeyCode.DPadDown

-- Teclas da barra de técnicas (slot = índice). Mudar controles = mudar só aqui.
local TECHNIQUE_KEYS: { Enum.KeyCode } = {
	Enum.KeyCode.Q,
	Enum.KeyCode.E,
	Enum.KeyCode.R,
	Enum.KeyCode.F,
	Enum.KeyCode.T,
}
local TECHNIQUE_GAMEPAD: { Enum.KeyCode } = {
	Enum.KeyCode.ButtonX,
	Enum.KeyCode.ButtonY,
	Enum.KeyCode.ButtonR1,
	Enum.KeyCode.ButtonL1,
	Enum.KeyCode.ButtonR2,
}

local InputController = {
	name = "InputController",
	TOUCH_BUTTONS = TOUCH_BUTTONS,
	TECHNIQUE_KEYS = TECHNIQUE_KEYS,
	DODGE_KEYS = DODGE_KEYS,
	POTION_KEY = POTION_KEY,
	-- (action, value, direction?):
	--   Dodge → 1; Zoom → +1 aproxima, −1 afasta;
	--   Pinch → zoom por pinça: quanto a distância entre os dedos mudou (> 1 = afastando);
	--   Technique → slot (1..5) ao apertar; TechniqueRelease → slot ao soltar (técnicas
	--   carregadas disparam ao soltar); direction só quando o jogador mirou (arrasto no mobile);
	--   fromTouch = veio de um botão de toque (sem direção → auto-mira no inimigo mais próximo);
	--   SupportPanel → abre/fecha o painel de suportes; UnlockPanel → a tela de desbloqueios;
	--   InventoryPanel → a tela de inventário; ForgePanel → a forja (com o inventário ao lado).
	action = Signal.new() :: Signal.Signal<ActionName, number, Vector3?, boolean?>,
}

-- Último tipo de input relevante: decide como mirar (cursor, auto-mira no toque, frente no
-- gamepad) e quais controles aparecem (regra em InputMode).
export type InputMode = InputMode.InputMode

function InputController.getMode(): InputMode
	return InputMode.fromLastInput(UserInputService:GetLastInputType(), UserInputService.TouchEnabled)
end

-- Quem diz se uma tecla está tomada por um prompt visível (InteractionController).
local keyClaim: ((keyCode: Enum.KeyCode) -> boolean)? = nil
-- Teclas de técnica cujo aperto foi para a técnica (InteractionRules.routeKey).
local heldKeys: { [Enum.KeyCode]: boolean } = {}

-- Tecla tomada não lança técnica e passa adiante: com Sink, o ProximityPrompt não a receberia.
function InputController.setKeyClaim(isClaimed: (keyCode: Enum.KeyCode) -> boolean)
	keyClaim = isClaimed
end

local function onTechniqueAction(
	_name: string,
	state: Enum.UserInputState,
	input: InputObject
): Enum.ContextActionResult
	local slot = table.find(TECHNIQUE_KEYS, input.KeyCode) or table.find(TECHNIQUE_GAMEPAD, input.KeyCode)
	if not slot or state == Enum.UserInputState.Change then
		return Enum.ContextActionResult.Sink
	end
	local phase: InteractionRules.KeyPhase = if state == Enum.UserInputState.Begin then "Begin" else "End"
	local claimed = keyClaim ~= nil and keyClaim(input.KeyCode)
	local outcome = InteractionRules.routeKey(heldKeys, input.KeyCode, phase, claimed)
	if outcome == "Pass" then
		return Enum.ContextActionResult.Pass
	end
	InputController.action:fire(if outcome == "Press" then "Technique" else "TechniqueRelease", slot, nil, false)
	return Enum.ContextActionResult.Sink
end

local function onDodgeAction(_name: string, state: Enum.UserInputState, _input: InputObject): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin then
		InputController.action:fire("Dodge", 1, nil, false)
	end
	-- Sink: impede que o Espaço também acione o pulo padrão.
	return Enum.ContextActionResult.Sink
end

local function bindTouchControls()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = playerGui:WaitForChild("MobileControls", 10)
	if not gui or not gui:IsA("ScreenGui") then
		warn("[InputController] StarterGui.MobileControls não encontrado; sem controles de toque")
		return
	end
	-- Só aparece no modo toque, e segue a troca de controle (teclado/gamepad num celular ou
	-- tablet esconde; tocar de novo mostra). A HUD troca a barra do PC no mesmo evento.
	-- Bug: antes olhava só TouchEnabled, uma vez, e os botões ficavam junto com a barra do PC.
	local function refreshVisibility()
		gui.Enabled = InputMode.showsTouchControls(InputController.getMode())
	end
	refreshVisibility()
	UserInputService.LastInputTypeChanged:Connect(refreshVisibility)

	for buttonName, actionName in TOUCH_BUTTONS do
		local button = gui:FindFirstChild(buttonName, true)
		if button and button:IsA("GuiButton") then
			local stringKey = button:GetAttribute("StringKey")
			if type(stringKey) == "string" and button:IsA("TextButton") then
				button.Text = Strings.get(stringKey)
			end
			button.Activated:Connect(function()
				InputController.action:fire(actionName :: ActionName, 1, nil, false)
			end)
		else
			warn(`[InputController] botão {buttonName} não encontrado em MobileControls`)
		end
	end
end

-- Zoom por pinça. `gameProcessed` = o dedo começou num botão ou no analógico: não conta.
local function bindPinch()
	local pinch = PinchTracker.new()
	local function at(touch: InputObject): Vector2
		return Vector2.new(touch.Position.X, touch.Position.Y)
	end
	UserInputService.TouchStarted:Connect(function(touch, gameProcessed)
		if not gameProcessed then
			PinchTracker.began(pinch, touch, at(touch))
		end
	end)
	UserInputService.TouchMoved:Connect(function(touch)
		local scale = PinchTracker.moved(pinch, touch, at(touch))
		if scale then
			InputController.action:fire("Pinch", scale, nil, true)
		end
	end)
	UserInputService.TouchEnded:Connect(function(touch)
		PinchTracker.ended(pinch, touch)
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		PinchTracker.clear(pinch)
	end)
end

function InputController:init(_ctx)
	-- Nada a preparar: o Signal já existe para quem quiser se conectar no start.
end

function InputController:start()
	ContextActionService:BindActionAtPriority(
		"Dodge",
		onDodgeAction,
		false, -- botão de toque vem do Studio (MobileControls), não do ContextActionService
		Enum.ContextActionPriority.High.Value,
		table.unpack(DODGE_KEYS)
	)

	local techniqueInputs: { Enum.KeyCode } = table.clone(TECHNIQUE_KEYS)
	for _, keyCode in TECHNIQUE_GAMEPAD do
		table.insert(techniqueInputs, keyCode)
	end
	ContextActionService:BindActionAtPriority(
		"Technique",
		onTechniqueAction,
		false, -- botões de toque vêm do Studio (MobileControls.Tech1..5)
		Enum.ContextActionPriority.High.Value,
		table.unpack(techniqueInputs)
	)

	ContextActionService:BindAction("SupportPanel", function(_name, state, _input)
		if state == Enum.UserInputState.Begin then
			InputController.action:fire("SupportPanel", 1, nil, false)
		end
		return Enum.ContextActionResult.Sink
	end, false, SUPPORT_PANEL_KEY)

	ContextActionService:BindAction("UnlockPanel", function(_name, state, _input)
		if state == Enum.UserInputState.Begin then
			InputController.action:fire("UnlockPanel", 1, nil, false)
		end
		return Enum.ContextActionResult.Sink
	end, false, UNLOCK_PANEL_KEY)

	ContextActionService:BindAction("InventoryPanel", function(_name, state, _input)
		if state == Enum.UserInputState.Begin then
			InputController.action:fire("InventoryPanel", 1, nil, false)
		end
		return Enum.ContextActionResult.Sink
	end, false, INVENTORY_PANEL_KEY)

	ContextActionService:BindAction("Potion", function(_name, state, _input)
		if state == Enum.UserInputState.Begin then
			InputController.action:fire("Potion", 1, nil, false)
		end
		return Enum.ContextActionResult.Sink
	end, false, POTION_KEY, POTION_GAMEPAD)

	ContextActionService:BindAction("ForgePanel", function(_name, state, _input)
		if state == Enum.UserInputState.Begin then
			InputController.action:fire("ForgePanel", 1, nil, false)
		end
		return Enum.ContextActionResult.Sink
	end, false, FORGE_PANEL_KEY)

	UserInputService.InputChanged:Connect(function(input, gameProcessed)
		if not gameProcessed and input.UserInputType == Enum.UserInputType.MouseWheel then
			InputController.action:fire("Zoom", input.Position.Z, nil, false)
		end
	end)

	bindPinch()
	task.spawn(bindTouchControls)
end

return InputController
