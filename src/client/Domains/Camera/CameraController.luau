--!strict
-- Câmera isométrica fixa que segue o personagem. Os valores vêm dos Attributes de
-- ReplicatedStorage.Config.Camera e podem ser ajustados AO VIVO durante o Play.
-- Os controles padrão do Roblox andam relativos à câmera, então W já significa "para cima na tela".
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local CameraConfig = require(script.Parent.CameraConfig)
local CameraMath = require(script.Parent.CameraMath)

local CameraController = {
	name = "CameraController",
}

local ctx: Lifecycle.Context
local cfg: CameraConfig.CameraConfig
local distance: number

local function reload(configInstance: Instance)
	local newCfg, problems = CameraConfig.fromAttributes(configInstance:GetAttributes())
	for _, problem in problems do
		warn(`[CameraController] {configInstance:GetFullName()}.{problem}`)
	end
	-- Se o designer mudou a distância inicial, aplica; senão mantém o zoom atual dentro dos novos limites.
	local distanceChanged = cfg == nil or newCfg.distance ~= cfg.distance
	cfg = newCfg
	distance = if distanceChanged then cfg.distance else CameraMath.clampDistance(distance, cfg)
end

local function update()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	-- Reaplica todo frame: o CameraModule padrão pode voltar para Custom ao renascer.
	if camera.CameraType ~= Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Scriptable
	end
	if camera.FieldOfView ~= cfg.fieldOfView then
		camera.FieldOfView = cfg.fieldOfView
	end
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		camera.CFrame = CameraMath.cameraCFrame(root.Position, cfg, distance)
	end
end

function CameraController:init(context)
	ctx = context
end

function CameraController:start()
	local configInstance = ReplicatedStorage:WaitForChild("Config"):WaitForChild("Camera")
	reload(configInstance)
	configInstance.AttributeChanged:Connect(function()
		reload(configInstance)
	end)

	local input = ctx.get("InputController")
	input.action:connect(function(action: string, value: number)
		if action == "Zoom" then
			distance = CameraMath.applyZoom(distance, value, cfg)
		elseif action == "Pinch" then
			distance = CameraMath.pinchZoom(distance, value, cfg)
		end
	end)

	RunService:BindToRenderStep("IsometricCamera", Enum.RenderPriority.Camera.Value + 1, update)
end

return CameraController
