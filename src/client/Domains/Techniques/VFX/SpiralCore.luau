--!strict
-- VFX do Núcleo Espiral: clona Assets.VFX.SpiralCore (Sphere + Ring) no ponto do golpe,
-- gira e some. Duração e velocidade de giro são Attributes do template (§16).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local Techniques = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Techniques)
local VfxTemplates = require(script.Parent.Parent.Parent.Parent.Core.VfxTemplates)

local SpiralCore = {
	SPEC = table.freeze({
		Lifetime = { default = 0.35, min = 0.05 },
		SpinSpeed = { default = 720, min = 0 }, -- graus por segundo
	} :: Attributes.Spec),
}

function SpiralCore.cast(payload: Remotes.TechniqueCastPayload)
	local template = VfxTemplates.get("SpiralCore")
	if not template then
		return
	end
	local values = Attributes.read(template, SpiralCore.SPEC)
	local effect = Techniques.SpiralCore.effect
	local center = payload.origin + payload.direction * (effect.offset or 0)
	local diameter = (effect.radius or 5) * 2 * payload.areaScale

	-- O template (Model) é feito no tamanho de "raio 1"; escala para o raio real da técnica.
	local clone = template:Clone()
	local pivot = if clone:IsA("Model") then clone:GetPivot() else CFrame.new()
	local parts: { BasePart } = {}
	local baseSizes: { [BasePart]: Vector3 } = {}
	local rotations: { [BasePart]: CFrame } = {}
	for _, part in clone:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			table.insert(parts, part)
			baseSizes[part] = part.Size
			rotations[part] = pivot:ToObjectSpace(part.CFrame).Rotation
		end
	end
	clone.Parent = workspace
	local radius = diameter / 2

	local started = os.clock()
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - started
		if elapsed >= values.Lifetime then
			connection:Disconnect()
			clone:Destroy()
			return
		end
		local progress = elapsed / values.Lifetime
		local spin = CFrame.Angles(0, math.rad(values.SpinSpeed * elapsed), 0)
		for _, part in parts do
			part.Size = baseSizes[part] * radius * (0.4 + 0.6 * progress)
			part.CFrame = CFrame.new(center) * spin * rotations[part]
		end
	end)
	for _, part in parts do
		TweenService:Create(part, TweenInfo.new(values.Lifetime), { Transparency = 1 }):Play()
	end
end

return SpiralCore
