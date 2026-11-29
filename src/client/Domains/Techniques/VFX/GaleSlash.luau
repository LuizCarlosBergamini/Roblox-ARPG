--!strict
-- VFX do Corte Vendaval: clona Assets.VFX.GaleSlash.Projectile e o faz voar com a velocidade
-- recebida do servidor, até ProjectileEnded ou o fim do alcance. Com o suporte Espiral, segue a
-- MESMA trajetória do servidor (ProjectileRules.positionAt).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local ProjectileRules = require(ReplicatedStorage.Shared.Domains.Combat.ProjectileRules)
local VfxTemplates = require(script.Parent.Parent.Parent.Parent.Core.VfxTemplates)

local GaleSlash = {}

local live: { [number]: BasePart } = {}
local endedEarly: { [number]: boolean } = {}

function GaleSlash.projectileFired(payload: Remotes.ProjectileFiredPayload)
	if endedEarly[payload.id] then
		endedEarly[payload.id] = nil
		return
	end
	local template = VfxTemplates.get("GaleSlash")
	local projectileTemplate = template and template:FindFirstChild("Projectile")
	if not projectileTemplate or not projectileTemplate:IsA("BasePart") then
		return
	end
	local part = projectileTemplate:Clone()
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	local speed = payload.velocity.Magnitude
	if speed <= 0 then
		return
	end
	local direction = payload.velocity / speed
	local spiral: ProjectileRules.Spiral? = if payload.spiralAmplitude and payload.spiralWavelength
		then { amplitude = payload.spiralAmplitude, wavelength = payload.spiralWavelength }
		else nil
	part.CFrame = CFrame.lookAt(payload.origin, payload.origin + direction)
	part.Parent = workspace
	live[payload.id] = part

	local lifetime = payload.range / speed
	local started = os.clock()
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - started
		if part.Parent == nil or elapsed >= lifetime then
			connection:Disconnect()
			live[payload.id] = nil
			part:Destroy()
			return
		end
		local traveled = speed * elapsed
		local position = ProjectileRules.positionAt(payload.origin, direction, traveled, spiral)
		local ahead = ProjectileRules.positionAt(payload.origin, direction, traveled + 0.5, spiral)
		part.CFrame = CFrame.lookAt(position, ahead)
	end)
end

function GaleSlash.projectileEnded(payload: Remotes.ProjectileEndedPayload)
	local part = live[payload.id]
	if part then
		live[payload.id] = nil
		part:Destroy()
	else
		-- Eventos não-confiáveis podem chegar fora de ordem.
		endedEarly[payload.id] = true
		task.delay(5, function()
			endedEarly[payload.id] = nil
		end)
	end
end

return GaleSlash
