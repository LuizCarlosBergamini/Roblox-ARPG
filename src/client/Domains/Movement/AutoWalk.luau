--!strict
-- Caminhada automática até um ponto (usada para pegar loot). O personagem anda em linha reta
-- com `Humanoid:Move` (velocidade normal, então a checagem de deslocamento do servidor não muda).
--   • Roda DEPOIS dos controles padrão (RenderPriority.Last): sem isso eles zerariam o Move
--     a cada frame;
--   • qualquer comando de movimento do jogador (teclas, analógico) ou rolamento cancela;
--   • desiste por tempo (`AUTOWALK_TIMEOUT`) ou se o personagem morrer.
-- As contas (chegou? direção? cancelou? estourou o tempo?) são do PickupRules (testado).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local PickupRules = require(ReplicatedStorage.Shared.Domains.Loot.PickupRules)

local STEP_NAME = "AutoWalk"

local AutoWalk = {
	name = "AutoWalk",
}

type InputController = typeof(require(script.Parent.Parent.Input.InputController))

local active = false
local target = Vector3.zero
local radius = 0
local startedAt = 0
local onArrive: (() -> ())? = nil
local controls: any = nil
local ctx: Lifecycle.Context

local MOVE_KEYS: { Enum.KeyCode } = {
	Enum.KeyCode.W,
	Enum.KeyCode.A,
	Enum.KeyCode.S,
	Enum.KeyCode.D,
	Enum.KeyCode.Up,
	Enum.KeyCode.Down,
	Enum.KeyCode.Left,
	Enum.KeyCode.Right,
}

-- Acha o ControlModule padrão SEM esperar (esta função roda dentro do render step; yield ali
-- trava a caminhada). Sem ele (toque), o teclado e o gamepad ainda cancelam.
local function resolveControls()
	local scripts = Players.LocalPlayer:FindFirstChild("PlayerScripts")
	local module = scripts and scripts:FindFirstChild("PlayerModule")
	if module and module:IsA("ModuleScript") then
		local ok, result = pcall(function()
			return (require(module) :: any):GetControls()
		end)
		if ok then
			controls = result
		end
	end
end

-- Vetor de movimento que o JOGADOR está pedindo (não o que nós aplicamos).
local function playerMoveMagnitude(): number
	if not controls then
		resolveControls()
	end
	local magnitude = if controls then controls:GetMoveVector().Magnitude else 0
	for _, key in MOVE_KEYS do
		if UserInputService:IsKeyDown(key) then
			return math.max(magnitude, 1)
		end
	end
	for _, input in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
		if input.KeyCode == Enum.KeyCode.Thumbstick1 then
			magnitude = math.max(magnitude, input.Position.Magnitude)
		end
	end
	return magnitude
end

function AutoWalk.isActive(): boolean
	return active
end

function AutoWalk.cancel()
	if not active then
		return
	end
	active = false
	onArrive = nil
	RunService:UnbindFromRenderStep(STEP_NAME)
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid:Move(Vector3.zero, false)
	end
end

local function step()
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or not root:IsA("BasePart") or humanoid.Health <= 0 then
		AutoWalk.cancel()
		return
	end
	if
		PickupRules.cancelledByInput(playerMoveMagnitude(), Constants.AUTOWALK_CANCEL_INPUT)
		or PickupRules.timedOut(startedAt, os.clock(), Constants.AUTOWALK_TIMEOUT)
	then
		AutoWalk.cancel()
		return
	end
	if PickupRules.inRange(root.Position, target, radius) then
		local callback = onArrive
		AutoWalk.cancel()
		if callback then
			callback()
		end
		return
	end
	humanoid:Move(PickupRules.direction(root.Position, target), false)
end

-- Anda até chegar a `stopRadius` de `position` e então chama `arrived` (uma vez). Uma nova
-- caminhada substitui a anterior.
function AutoWalk.walkTo(position: Vector3, stopRadius: number, arrived: () -> ())
	AutoWalk.cancel()
	active = true
	target = position
	radius = stopRadius
	startedAt = os.clock()
	onArrive = arrived
	RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Last.Value, step)
end

function AutoWalk:init(context: Lifecycle.Context)
	ctx = context
end

function AutoWalk:start()
	local input: InputController = ctx.get("InputController")
	input.action:connect(function(action: string)
		if action == "Dodge" then
			AutoWalk.cancel()
		end
	end)
end

return AutoWalk
