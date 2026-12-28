--!strict
-- Loop de runtime dos projéteis no servidor (CLAUDE.md §9.8: Heartbeat com delta).
-- A regra (andar, acertar, perfurar, parar, órbita) está em shared ProjectileRules; aqui só
-- juntamos alvos, checamos paredes com raycast (CombatQuery) e aplicamos o dano.
-- Projéteis de jogador acertam monstros no mundo rebobinado (`rewindLag`). Projéteis de monstro
-- (`launchedAt`) são simulados no passado, no relógio dos monstros que o jogador via: a cada
-- fatia de tempo o jogador é testado na posição que ele tinha naquele instante (pose do cliente),
-- e a simulação espera as poses cobrirem o instante, até JUDGE_TIMEOUT (StrikeJudgeRules).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local NetModule = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local CombatRules = require(ReplicatedStorage.Shared.Domains.Combat.CombatRules)
local HitShapes = require(ReplicatedStorage.Shared.Domains.Combat.HitShapes)
local RewindConfig = require(ReplicatedStorage.Shared.Domains.Combat.Data.RewindConfig)
local StrikeJudgeRules = require(ReplicatedStorage.Shared.Domains.Combat.StrikeJudgeRules)
local ProjectileRules = require(ReplicatedStorage.Shared.Domains.Combat.ProjectileRules)
local CombatQuery = require(script.Parent.CombatQuery)
local CombatService = require(script.Parent.CombatService)

export type LaunchParams = {
	speed: number,
	range: number,
	radius: number,
	pierce: number,
	orbit: ProjectileRules.Orbit?, -- Espiral: gira em torno do lançador em vez de viajar
	-- Quanto o mundo julgado está atrás do relógio do servidor (s). Projéteis de jogador acertam
	-- os monstros onde ele os via a cada passo; nil = posição de agora.
	rewindLag: number?,
	-- Projéteis de monstro: instante do servidor em que saiu. O projétil voa e é julgado no relógio
	-- dos monstros a partir dele; nil = projétil de jogador (tempo real, com `rewindLag`).
	launchedAt: number?,
	castId: number?, -- id do lançamento do jogador (volta no ProjectileFired)
}

type Live = {
	id: number,
	caster: CombatService.Combatant,
	hit: CombatService.HitSpec,
	projectile: ProjectileRules.Projectile,
	rewindLag: number?,
	-- Só projéteis de monstro: até que instante do servidor já foram simulados.
	simTime: number?,
}

local ProjectileSim = {}

local live: { [number]: Live } = {}
local nextId = 0
local net: NetModule.Net
local connection: RBXScriptConnection?

-- Alvos por time do lançador, montados no máximo uma vez por frame (posições mudam a cada
-- frame) e refeitos se o conjunto mudar no meio do frame (alguém morreu: não absorve mais tiros).
local frameTargets: { [CombatRules.Team]: { ProjectileRules.Target } } = {}
local frameTargetsVersion = -1

local function targetsFor(team: CombatRules.Team): { ProjectileRules.Target }
	local version = CombatService.rosterVersion()
	if version ~= frameTargetsVersion then
		table.clear(frameTargets)
		frameTargetsVersion = version
	end
	local cached = frameTargets[team]
	if cached then
		return cached
	end
	local targets: { ProjectileRules.Target } = {}
	for _, combatant in CombatService.hostilesOf(team) do
		table.insert(targets, { id = combatant.id, position = combatant.getPosition(), radius = combatant.hitRadius })
	end
	frameTargets[team] = targets
	return targets
end

local function finish(id: number, entry: Live, endedAt: number?)
	live[id] = nil
	net.fireNear(entry.projectile.position, Remotes.events.ProjectileEnded, {
		id = id,
		position = entry.projectile.position,
		at = endedAt,
	})
end

-- Projétil de monstro: simula do último instante até onde as poses dos jogadores ameaçados já
-- cobrem (ou o JUDGE_TIMEOUT), em fatias; cada fatia testa o jogador onde ele estava então.
local function stepJudged(id: number, entry: Live, serverNow: number)
	local projectile = entry.projectile
	local simTime = entry.simTime
	if not simTime then
		return
	end
	local hostiles = CombatService.hostilesOf(entry.caster.team)
	local coverages: { number } = {}
	for _, combatant in hostiles do
		if
			combatant.player
			and (combatant.getPosition() - projectile.position).Magnitude <= RewindConfig.PROJECTILE_WATCH_RADIUS
		then
			table.insert(coverages, CombatService.poseCoverage(combatant) or -math.huge)
		end
	end
	local limit = StrikeJudgeRules.simLimit(coverages, serverNow, RewindConfig.JUDGE_TIMEOUT)
	while simTime < limit do
		local dt = math.min(limit - simTime, RewindConfig.PROJECTILE_MAX_STEP)
		local sliceEnd = simTime + dt
		local targets: { ProjectileRules.Target } = {}
		for _, combatant in hostiles do
			table.insert(targets, {
				id = combatant.id,
				position = CombatService.positionAtStrike(combatant, sliceEnd),
				radius = combatant.hitRadius,
			})
		end
		local wall = CombatQuery.wallDistance(projectile.position, ProjectileRules.nextDelta(projectile, dt))
		local hits, finished = ProjectileRules.step(projectile, dt, targets, wall)
		simTime = sliceEnd
		entry.simTime = simTime
		for _, targetId in hits do
			local target = CombatService.get(targetId)
			if target then
				-- A posição já foi julgada no instante certo: acerta direto (a esquiva perfeita
				-- compara o rolamento com este instante).
				CombatService.dealHit(entry.caster, target, entry.hit, sliceEnd)
			end
		end
		if finished then
			finish(id, entry, sliceEnd)
			return
		end
	end
end

local function stepRealtime(id: number, entry: Live, dt: number)
	local projectile = entry.projectile
	-- Com recuo os alvos dependem do lag deste projétil: não entram no cache por time.
	local lag = entry.rewindLag
	local targets: { ProjectileRules.Target } = if lag
		then CombatQuery.targets(entry.caster.team, workspace:GetServerTimeNow() - lag)
		else targetsFor(entry.caster.team)
	local wall = CombatQuery.wallDistance(projectile.position, ProjectileRules.nextDelta(projectile, dt))

	local from = projectile.position
	-- Órbita: gira em torno de onde o lançador está agora; morto, o anel se desfaz.
	local center: Vector3? = nil
	if projectile.orbit then
		if not entry.caster.alive then
			finish(id, entry, nil)
			return
		end
		center = entry.caster.getPosition()
	end
	local hits, finished = ProjectileRules.step(projectile, dt, targets, wall, center)
	local to = projectile.position
	for _, targetId in hits do
		local target = CombatService.get(targetId)
		if target then
			-- Projétil de jogador: acerta monstro na hora. (Alvo jogador só existe em projétil de
			-- monstro, que passa por stepJudged.)
			local reach = projectile.radius
			local targetRadius = target.hitRadius
			if target.player then
				CombatService.judgeHit(
					entry.caster,
					target,
					entry.hit,
					workspace:GetServerTimeNow(),
					function(position: Vector3): boolean
						return HitShapes.inSegment(from, to, reach, position, targetRadius)
					end
				)
			else
				CombatService.dealHit(entry.caster, target, entry.hit)
			end
		end
	end
	if finished then
		finish(id, entry, nil)
	end
end

local function step(dt: number)
	if next(live) == nil then
		return
	end
	table.clear(frameTargets)
	local serverNow = workspace:GetServerTimeNow()
	for id, entry in live do
		if entry.simTime then
			stepJudged(id, entry, serverNow)
		else
			stepRealtime(id, entry, dt)
		end
	end
end

function ProjectileSim.init(netModule: NetModule.Net)
	net = netModule
	if not connection then
		connection = RunService.Heartbeat:Connect(step)
	end
end

function ProjectileSim.launch(
	caster: CombatService.Combatant,
	techniqueId: string,
	hit: CombatService.HitSpec,
	origin: Vector3,
	direction: Vector3,
	params: LaunchParams
): number
	nextId += 1
	local projectile =
		ProjectileRules.new(origin, direction, params.speed, params.range, params.radius, params.pierce, params.orbit)
	live[nextId] = {
		id = nextId,
		caster = caster,
		hit = hit,
		projectile = projectile,
		rewindLag = params.rewindLag,
		simTime = params.launchedAt,
	}
	local orbit = projectile.orbit
	net.fireNear(origin, Remotes.events.ProjectileFired, {
		id = nextId,
		techniqueId = techniqueId,
		origin = origin,
		velocity = projectile.direction * params.speed,
		range = params.range,
		orbitRadius = orbit and orbit.radius,
		orbitSpeed = orbit and orbit.angularSpeed,
		orbitDuration = orbit and orbit.duration,
		launchedAt = params.launchedAt,
		radius = if params.launchedAt then params.radius else nil,
		casterId = caster.id,
		castId = params.castId,
		damageType = hit.damageType,
	})
	return nextId
end

return ProjectileSim
