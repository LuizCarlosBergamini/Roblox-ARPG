--!strict
-- VFX dos ataques de monstro que não são aviso: projéteis (Spitter, anel do chefe).
-- O servidor lança pelo mesmo ProjectileSim das técnicas, com `techniqueId` = `vfxId` do ataque
-- (Data/Monsters). Aqui só tratamos os ids de monstro: clona Assets.VFX.<vfxId>.Projectile
-- (feito no Studio, §16) e o faz voar com a velocidade recebida até ProjectileEnded ou o fim do
-- alcance. Ids de técnica ficam com o TechniqueController.
-- O projétil voa no relógio dos monstros (MonsterRegistry.renderTime) a partir de `launchedAt`:
-- sai e acerta junto com o monstro desenhado. Cada frame testamos o trecho percorrido contra o
-- próprio personagem (mesma geometria do servidor): acertou → o projétil some e o flash/esquiva
-- perfeita aparecem na hora; o servidor confirma o dano e vence em divergência.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local HitShapes = require(ReplicatedStorage.Shared.Domains.Combat.HitShapes)
local Monsters = require(ReplicatedStorage.Shared.Domains.World.Data.Monsters)
local MonsterRegistry = require(script.Parent.Parent.Parent.Core.MonsterRegistry)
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

type Flight = {
	part: BasePart,
	origin: Vector3,
	direction: Vector3,
	speed: number,
	lifetime: number,
	radius: number?, -- raio do projétil, para a previsão do acerto
	launchedAt: number?, -- relógio dos monstros; nil = voa pelo relógio local (chegada do pacote)
	startedAt: number, -- os.clock() da chegada (voo sem launchedAt, ou sem relógio ainda)
	endAt: number?, -- o servidor disse que acabou neste instante (relógio dos monstros)
	lastPosition: Vector3?, -- posição do frame anterior (trecho testado contra o personagem)
}

local flights: { [number]: Flight } = {}
-- Eventos não-confiáveis podem chegar fora de ordem: "acabou" antes de "disparou".
local endedEarly: { [number]: boolean } = {}
local ENDED_EARLY_MEMORY = 5

local connection: RBXScriptConnection?
local ctx: Lifecycle.Context
-- Resolvidos no start (ctx.get só depois do init de todos).
local movement: typeof(require(script.Parent.Parent.Movement.MovementController))
local feedback: typeof(require(script.Parent.Parent.Combat.CombatFeedbackController))

local function destroy(id: number)
	local flight = flights[id]
	if flight then
		flights[id] = nil
		flight.part:Destroy()
	end
end

-- Há quanto tempo (s) o projétil voa, no relógio dele; nil se ainda não saiu na tela.
local function elapsedOf(flight: Flight, renderTime: number?): number
	local launchedAt = flight.launchedAt
	if launchedAt and renderTime then
		return renderTime - launchedAt
	end
	return os.clock() - flight.startedAt
end

local function update()
	local renderTime = MonsterRegistry.renderTime()
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	for id, flight in flights do
		local part = flight.part
		local endAt = flight.endAt
		if endAt and (renderTime == nil or renderTime >= endAt) then
			destroy(id)
			continue
		end
		local elapsed = elapsedOf(flight, renderTime)
		if elapsed >= flight.lifetime then
			destroy(id)
			continue
		end
		if elapsed < 0 then
			continue -- o monstro desenhado ainda não atirou: o projétil espera, escondido
		end
		local position = flight.origin + flight.direction * (flight.speed * elapsed)
		part.CFrame = CFrame.lookAt(position, position + flight.direction)
		if part.Parent == nil then
			part.Parent = workspace
		end
		-- Previsão do acerto: o trecho deste frame contra o próprio personagem.
		local previous = flight.lastPosition
		flight.lastPosition = position
		local radius = flight.radius
		if previous and radius and root and renderTime then
			if HitShapes.inSegment(previous, position, radius, root.Position, Constants.PLAYER_HIT_RADIUS) then
				destroy(id)
				if movement.resolveLocalStrike(renderTime) == "Hit" then
					feedback.predictLocalHit()
				end
			end
		end
	end
	if next(flights) == nil and connection then
		connection:Disconnect()
		connection = nil
	end
end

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
	-- Sem Parent até o relógio dos monstros alcançar o disparo (update liga).
	flights[payload.id] = {
		part = part,
		origin = payload.origin,
		direction = direction,
		speed = speed,
		lifetime = payload.range / speed,
		radius = payload.radius,
		launchedAt = payload.launchedAt,
		startedAt = os.clock(),
		endAt = nil,
		lastPosition = nil,
	}
	if not connection then
		connection = RunService.RenderStepped:Connect(update)
	end
end

local function ended(payload: Remotes.ProjectileEndedPayload)
	local flight = flights[payload.id]
	if flight then
		local at = payload.at
		if at and flight.launchedAt then
			-- Acabou num instante do servidor: some quando o relógio dos monstros chegar lá.
			flight.endAt = at
		else
			destroy(payload.id)
		end
		return
	end
	-- Pode ser de técnica (não é nosso) ou ter chegado antes do "disparou": lembra um pouco.
	endedEarly[payload.id] = true
	task.delay(ENDED_EARLY_MEMORY, function()
		endedEarly[payload.id] = nil
	end)
end

function MonsterVfxController:init(context: Lifecycle.Context)
	ctx = context
	ctx.net.onClient(Remotes.events.ProjectileFired, function(payload: Remotes.ProjectileFiredPayload)
		if table.find(VFX_IDS, payload.techniqueId) then
			fly(payload)
		end
	end)
	ctx.net.onClient(Remotes.events.ProjectileEnded, ended)
end

function MonsterVfxController:start()
	-- Quem decide o feedback do acerto previsto no próprio personagem.
	movement = ctx.get("MovementController")
	feedback = ctx.get("CombatFeedbackController")
end

return MonsterVfxController
