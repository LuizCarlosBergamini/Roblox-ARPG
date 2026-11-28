--!strict
-- VFX do Corte Vendaval: clona Assets.VFX.GaleSlash.Projectile e o faz voar com a velocidade
-- recebida do servidor, até ProjectileEnded ou o fim do alcance.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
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
		local position = payload.origin + payload.velocity * elapsed
		part.CFrame = CFrame.lookAt(position, position + direction)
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
