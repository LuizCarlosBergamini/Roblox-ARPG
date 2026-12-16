--!strict
-- VFX do Corte Vendaval: clona Assets.VFX.GaleSlash.Projectile e o faz voar com a velocidade
-- recebida do servidor, até ProjectileEnded ou o fim do alcance. Com o suporte Espiral vira uma
-- lâmina do anel: gira em torno do lançador (o modelo dele, como este cliente o vê) pela MESMA
-- conta do servidor (ProjectileRules.orbitPosition), até a duração ou o ProjectileEnded.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local ProjectileRules = require(ReplicatedStorage.Shared.Domains.Combat.ProjectileRules)
local VfxTemplates = require(script.Parent.Parent.Parent.Parent.Core.VfxTemplates)

-- Quanto adiante (s) a lâmina olha para se orientar pela tangente da órbita.
local ORBIT_LOOK_AHEAD = 0.05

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
	local orbit: ProjectileRules.Orbit? = if payload.orbitRadius
			and payload.orbitSpeed
			and payload.orbitDuration
		then { radius = payload.orbitRadius, angularSpeed = payload.orbitSpeed, duration = payload.orbitDuration }
		else nil
	local casterRoot: BasePart? = nil
	if orbit and payload.casterId then
		local model = VfxTemplates.findCombatantModel(payload.casterId)
		local root = model and model:FindFirstChild("HumanoidRootPart")
		casterRoot = if root and root:IsA("BasePart") then root else nil
	end
	part.CFrame = CFrame.lookAt(payload.origin, payload.origin + direction)
	part.Parent = workspace
	live[payload.id] = part

	local lifetime = if orbit then orbit.duration else payload.range / speed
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
		if orbit then
			local center = if casterRoot and casterRoot.Parent then casterRoot.Position else payload.origin
			local position = ProjectileRules.orbitPosition(center, direction, orbit, elapsed)
			-- Olha para onde a lâmina vai (tangente da órbita).
			local ahead = ProjectileRules.orbitPosition(center, direction, orbit, elapsed + ORBIT_LOOK_AHEAD)
			part.CFrame = CFrame.lookAt(position, ahead)
			return
		end
		local traveled = speed * elapsed
		local position = ProjectileRules.positionAt(payload.origin, direction, traveled)
		local ahead = ProjectileRules.positionAt(payload.origin, direction, traveled + 0.5)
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
