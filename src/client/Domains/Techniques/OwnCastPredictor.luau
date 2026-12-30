--!strict
-- Previsão do próprio lançamento: a técnica aparece na hora em que aperto, saindo do meu
-- personagem como eu o vejo, em vez de esperar a ida e volta até o servidor.
--   • `begin()` dá o castId que vai no UseTechnique/TechniqueRelease;
--   • `play()` desenha o lançamento com os MESMOS módulos de VFX e as mesmas contas do servidor
--     (EffectGeometry.projectilePlan, beamShape): visual do golpe (`cast`), projéteis e feixes;
--   • os projéteis previstos andam aqui contra os monstros como desenhados (ProjectileRules, a
--     mesma regra do servidor) e param no acerto ou na parede sem esperar o ProjectileEnded;
--   • os feixes previstos também julgam cada quadro da janela (BeamRules.hitsAt, a mesma regra do
--     servidor), então quem é pego pelo alargamento ou pelo giro pisca na hora;
--   • quando o eco do servidor chega (meu casterId + castId pendente), não é desenhado de novo:
--     o projétil do servidor "adota" o previsto (o fim dele encerra o previsto) se saiu do mesmo
--     lugar; se o servidor não aceitou minha origem, o previsto some e o dele é desenhado;
--   • `cancel()` (TechniqueRejected) desfaz o que ainda dá: projéteis e disparos atrasados.
-- O dano continua sendo do servidor; isto é só o desenho (CLAUDE.md §9.1). Regras puras em
-- PredictionRules (testadas); aqui só a cola com o VFX e o raycast de parede do cliente.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local BeamRules = require(ReplicatedStorage.Shared.Domains.Combat.BeamRules)
local ProjectileRules = require(ReplicatedStorage.Shared.Domains.Combat.ProjectileRules)
local PredictionConfig = require(ReplicatedStorage.Shared.Domains.Techniques.Data.PredictionConfig)
local EffectGeometry = require(ReplicatedStorage.Shared.Domains.Techniques.EffectGeometry)
local PredictionRules = require(ReplicatedStorage.Shared.Domains.Techniques.PredictionRules)
local SupportResolver = require(ReplicatedStorage.Shared.Domains.Techniques.SupportResolver)
local TechniqueRules = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueRules)

type Flight = {
	localId: number,
	castId: number,
	techniqueId: string,
	origin: Vector3,
	direction: Vector3,
	projectile: ProjectileRules.Projectile,
	ended: boolean,
	adopted: boolean,
}

-- Feixe do primeiro disparo, julgado até o fim da janela. Os feixes do leque dividem `alreadyHit`: cada
-- alvo pisca uma vez na hora (os disparos extras da Carga Dupla piscam com a confirmação do servidor).
type LiveBeam = {
	castId: number,
	beam: BeamRules.Beam,
	startedAt: number,
	alreadyHit: { [number]: boolean },
}

local OwnCastPredictor = {}

local book = PredictionRules.new()
local vfx: { [string]: any } = {}
local onHit: (number) -> () = function(_id: number) end
local getTargets: () -> { EffectGeometry.Target } = function()
	return {}
end

local flights: { [number]: Flight } = {} -- id local (negativo) → projétil previsto
local byCast: { [number]: { Flight } } = {} -- castId → projéteis previstos dele
local liveBeams: { LiveBeam } = {}
local aliases: { [number]: Flight } = {} -- id do projétil no servidor → previsto que ele adotou
local cancelled: { [number]: boolean } = {} -- castId recusado (disparos atrasados não saem)
local nextLocalId = 0
local connection: RBXScriptConnection?

-- Paredes como o servidor as vê: ignora personagens e os monstros desenhados (colisor local).
local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Exclude

local function refreshWallFilter()
	local ignore: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	local monsters = workspace:FindFirstChild("ClientMonsters")
	if monsters then
		table.insert(ignore, monsters)
	end
	wallParams.FilterDescendantsInstances = ignore
end

local function wallDistance(from: Vector3, delta: Vector3): number?
	if delta.Magnitude <= 0 then
		return nil
	end
	local result = workspace:Raycast(from, delta, wallParams)
	return result and (result.Position - from).Magnitude
end

local function callVfx(techniqueId: string, method: string, payload: any)
	local module = vfx[techniqueId]
	local fn = module and module[method]
	if fn then
		task.spawn(fn, payload)
	end
end

local function endFlight(flight: Flight, position: Vector3)
	if flight.ended then
		return
	end
	flight.ended = true
	local payload: Remotes.ProjectileEndedPayload = { id = flight.localId, position = position }
	callVfx(flight.techniqueId, "projectileEnded", payload)
end

-- Esquece lançamentos expirados cujos projéteis já acabaram.
local function prune(now: number)
	PredictionRules.prune(book, now)
	for castId, list in byCast do
		if not PredictionRules.isPending(book, castId, now) then
			local running = false
			for _, flight in list do
				running = running or not flight.ended
			end
			if not running then
				byCast[castId] = nil
				for _, flight in list do
					flights[flight.localId] = nil
				end
			end
		end
	end
	for serverId, flight in aliases do
		if flights[flight.localId] == nil then
			aliases[serverId] = nil
		end
	end
end

-- Quem o feixe passa a tocar agora, cortado pela parede na direção dele neste instante.
local function beamHits(live: LiveBeam, elapsed: number, targets: { EffectGeometry.Target }): { number }
	local beam = live.beam
	local direction = BeamRules.sweepDirection(beam.direction, elapsed, beam.duration, beam.sweepDegrees)
	local wall = wallDistance(beam.origin, direction * beam.length)
	return BeamRules.hitsAt(beam, elapsed, targets, wall, live.alreadyHit)
end

local function step(dt: number)
	local running = false
	local targets: { EffectGeometry.Target }? = nil
	refreshWallFilter()
	local now = os.clock()
	for index = #liveBeams, 1, -1 do
		local live = liveBeams[index]
		local elapsed = now - live.startedAt
		if cancelled[live.castId] then
			table.remove(liveBeams, index)
			continue
		end
		running = true
		local drawn = targets or getTargets()
		targets = drawn
		for _, id in beamHits(live, elapsed, drawn) do
			onHit(id)
		end
		if elapsed >= live.beam.duration then
			table.remove(liveBeams, index)
		end
	end
	for _, flight in flights do
		if not flight.ended then
			running = true
			targets = targets or getTargets()
			local projectile = flight.projectile
			local wall = wallDistance(projectile.position, ProjectileRules.nextDelta(projectile, dt))
			-- Órbita: gira em torno do meu personagem como eu o vejo agora.
			local center: Vector3? = nil
			if projectile.orbit then
				local character = Players.LocalPlayer.Character
				local root = character and character:FindFirstChild("HumanoidRootPart")
				center = if root and root:IsA("BasePart") then root.Position else flight.origin
			end
			local hits, finished =
				ProjectileRules.step(projectile, dt, targets :: { EffectGeometry.Target }, wall, center)
			for _, id in hits do
				onHit(id)
			end
			if finished then
				endFlight(flight, projectile.position)
			end
		end
	end
	if not running then
		prune(os.clock())
		if connection then
			connection:Disconnect()
			connection = nil
		end
	end
end

-- vfxModules: os módulos de VFX por técnica; hit(id): acerto previsto (flash); targets(): os
-- monstros como desenhados agora.
function OwnCastPredictor.init(
	vfxModules: { [string]: any },
	hit: (number) -> (),
	targets: () -> { EffectGeometry.Target }
)
	vfx = vfxModules
	onHit = hit
	getTargets = targets
end

function OwnCastPredictor.begin(): number
	local now = os.clock()
	prune(now)
	return PredictionRules.begin(book, now, PredictionConfig)
end

local function startStepping()
	if not connection then
		connection = RunService.RenderStepped:Connect(step)
	end
end

local function playProjectiles(
	castId: number,
	resolved: SupportResolver.Resolved,
	origin: Vector3,
	direction: Vector3,
	myId: number?
)
	local def = resolved.def
	local plan = EffectGeometry.projectilePlan(def, resolved.stack, direction)
	local list = byCast[castId] or {}
	byCast[castId] = list
	for _, shot in plan.directions do
		nextLocalId -= 1
		local projectile =
			ProjectileRules.new(origin, shot, plan.speed, def.range, plan.radius, plan.pierce, plan.orbit)
		local flight: Flight = {
			localId = nextLocalId,
			castId = castId,
			techniqueId = def.id,
			origin = origin,
			direction = projectile.direction,
			projectile = projectile,
			ended = false,
			adopted = false,
		}
		flights[flight.localId] = flight
		table.insert(list, flight)
		local orbit = projectile.orbit
		local payload: Remotes.ProjectileFiredPayload = {
			id = flight.localId,
			techniqueId = def.id,
			origin = origin,
			velocity = projectile.direction * plan.speed,
			range = def.range,
			orbitRadius = orbit and orbit.radius,
			orbitSpeed = orbit and orbit.angularSpeed,
			orbitDuration = orbit and orbit.duration,
			casterId = myId,
			castId = castId,
			damageType = resolved.damageType,
		}
		callVfx(def.id, "projectileFired", payload)
	end
	startStepping()
end

local function playBeams(
	castId: number,
	resolved: SupportResolver.Resolved,
	origin: Vector3,
	direction: Vector3,
	myId: number?
)
	local def = resolved.def
	local effect = def.effect
	local shape = EffectGeometry.beamShape(def, resolved.stack)
	local sweep = (effect.sweepDegrees or 0) * shape.spiral
	local alreadyHit: { [number]: boolean } = {}
	for firing = 0, shape.repeats do
		local delay = firing * (effect.repeatDelay or shape.duration)
		for _, beamDirection in BeamRules.directions(direction, shape.count, effect.spread or 0) do
			local function fire()
				if cancelled[castId] then
					return
				end
				local length = def.range
				if sweep == 0 then
					refreshWallFilter()
					length = wallDistance(origin, beamDirection * def.range) or def.range
				end
				local payload: Remotes.BeamFiredPayload = {
					casterId = myId or 0,
					techniqueId = def.id,
					origin = origin,
					direction = beamDirection,
					length = length,
					width = shape.width,
					widthEnd = shape.widthEnd,
					duration = shape.duration,
					sweepDegrees = sweep,
					castId = castId,
					damageType = resolved.damageType,
				}
				callVfx(def.id, "beamFired", payload)
				if firing == 0 then
					local live: LiveBeam = {
						castId = castId,
						beam = {
							origin = origin,
							direction = beamDirection,
							length = def.range,
							width = shape.width,
							widthEnd = shape.widthEnd,
							duration = shape.duration,
							sweepDegrees = sweep,
						},
						startedAt = os.clock(),
						alreadyHit = alreadyHit,
					}
					-- O instante do disparo já piscou (TechniqueController.previewHits): aqui só marca.
					refreshWallFilter()
					beamHits(live, 0, getTargets())
					table.insert(liveBeams, live)
					startStepping()
				end
			end
			if delay > 0 then
				task.delay(delay, fire)
			else
				fire()
			end
		end
	end
end

-- Desenha o lançamento `castId` saindo de `origin` (meu personagem como eu o vejo).
function OwnCastPredictor.play(
	castId: number,
	resolved: SupportResolver.Resolved,
	origin: Vector3,
	direction: Vector3,
	myId: number?
)
	local def = resolved.def
	local cast: Remotes.TechniqueCastPayload = {
		casterId = myId or 0,
		techniqueId = def.id,
		origin = origin,
		direction = direction,
		areaScale = math.max(0, TechniqueRules.effectStat(resolved.stack, resolved.tags, "AreaOfEffect", 1)),
		castId = castId,
		damageType = resolved.damageType,
	}
	callVfx(def.id, "cast", cast)
	local kind = def.effect.kind
	if kind == "Projectile" then
		playProjectiles(castId, resolved, origin, direction, myId)
	elseif kind == "Beam" then
		playBeams(castId, resolved, origin, direction, myId)
	end
end

-- O evento do servidor repete um lançamento que eu já desenhei?
function OwnCastPredictor.isOwnEcho(castId: number?, casterId: number?, myId: number?): boolean
	return PredictionRules.isOwnEcho(book, castId, casterId, myId, os.clock())
end

-- Projétil do servidor: adota o previsto correspondente (true = já está desenhado, não desenhe).
function OwnCastPredictor.adoptProjectile(payload: Remotes.ProjectileFiredPayload, myId: number?): boolean
	local castId = payload.castId
	if not castId or not OwnCastPredictor.isOwnEcho(castId, payload.casterId, myId) then
		return false
	end
	local list = byCast[castId]
	if not list then
		return false
	end
	local candidates: { Vector3 } = {}
	local open: { Flight } = {}
	for _, flight in list do
		if not flight.adopted then
			table.insert(candidates, flight.direction)
			table.insert(open, flight)
		end
	end
	local index = PredictionRules.matchDirection(candidates, payload.velocity, PredictionConfig)
	if not index then
		return false
	end
	local flight = open[index]
	flight.adopted = true
	if PredictionRules.canAdopt(flight.origin, payload.origin, PredictionConfig) then
		aliases[payload.id] = flight
		return true
	end
	-- O servidor lançou de outro lugar (não aceitou minha origem): vale o dele.
	endFlight(flight, flight.projectile.position)
	return false
end

-- Fim de um projétil do servidor que adotou um previsto (true = tratado aqui).
function OwnCastPredictor.projectileEnded(payload: Remotes.ProjectileEndedPayload): boolean
	local flight = aliases[payload.id]
	if not flight then
		return false
	end
	aliases[payload.id] = nil
	endFlight(flight, payload.position)
	return true
end

-- O servidor recusou o lançamento: encerra os projéteis previstos e os disparos que faltam.
function OwnCastPredictor.cancel(castId: number)
	PredictionRules.settle(book, castId, os.clock())
	cancelled[castId] = true
	task.delay(PredictionConfig.ttl, function()
		cancelled[castId] = nil
	end)
	local list: { Flight } = byCast[castId] or {}
	for _, flight in list do
		endFlight(flight, flight.projectile.position)
	end
end

return OwnCastPredictor
