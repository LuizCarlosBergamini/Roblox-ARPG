--!strict
-- VFX dos ataques de monstro que não são aviso: projéteis (Spitter, anel do chefe).
-- O servidor lança pelo mesmo ProjectileSim das técnicas, com `techniqueId` = `vfxId` do ataque
-- (Data/Monsters). Aqui só tratamos os ids de monstro: clona Assets.VFX.<vfxId>.Projectile
-- (feito no Studio, §16) e o faz voar com a velocidade recebida até ProjectileEnded ou o fim do
-- alcance. Ids de técnica ficam com o TechniqueController.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local Monsters = require(ReplicatedStorage.Shared.Domains.World.Data.Monsters)
local VfxTemplates = require(script.Parent.Parent.Parent.Core.VfxTemplates)

-- Todos os vfxId de projétil de monstro (o spec de dados garante que não colidem com técnicas).
local VFX_IDS: { string } = {}
for _, def in Monsters do
	for _, attack in def.attacks do
		local vfxId = attack.vfxId
		if vfxId and not table.find(VFX_IDS, vfxId) then
			table.insert(VFX_IDS, vfxId)
		end
	end
end
table.sort(VFX_IDS)

local MonsterVfxController = {
	name = "MonsterVfxController",
	VFX_IDS = table.freeze(VFX_IDS),
}

local live: { [number]: BasePart } = {}
-- Eventos não-confiáveis podem chegar fora de ordem: "acabou" antes de "disparou".
local endedEarly: { [number]: boolean } = {}
local ENDED_EARLY_MEMORY = 5

local function fly(payload: Remotes.ProjectileFiredPayload)
	if endedEarly[payload.id] then
		endedEarly[payload.id] = nil
		return
	end
	local template = VfxTemplates.get(payload.techniqueId)
	local projectileTemplate = template and template:FindFirstChild("Projectile")
	local speed = payload.velocity.Magnitude
	if not projectileTemplate or not projectileTemplate:IsA("BasePart") or speed <= 0 then
		return
	end
	local part = projectileTemplate:Clone()
	VfxTemplates.prepare(part)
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
			if live[payload.id] == part then
				live[payload.id] = nil
			end
			part:Destroy()
			return
		end
		local position = payload.origin + direction * (speed * elapsed)
		part.CFrame = CFrame.lookAt(position, position + direction)
	end)
end

local function ended(payload: Remotes.ProjectileEndedPayload)
	local part = live[payload.id]
	if part then
		live[payload.id] = nil
		part:Destroy()
		return
	end
	-- Pode ser de técnica (não é nosso) ou ter chegado antes do "disparou": lembra um pouco.
	endedEarly[payload.id] = true
	task.delay(ENDED_EARLY_MEMORY, function()
		endedEarly[payload.id] = nil
	end)
end

function MonsterVfxController:init(ctx: Lifecycle.Context)
	ctx.net.onClient(Remotes.events.ProjectileFired, function(payload: Remotes.ProjectileFiredPayload)
		if table.find(VFX_IDS, payload.techniqueId) then
			fly(payload)
		end
	end)
	ctx.net.onClient(Remotes.events.ProjectileEnded, ended)
end

function MonsterVfxController:start() end

return MonsterVfxController
