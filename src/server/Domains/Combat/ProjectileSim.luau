--!strict
-- Loop de runtime dos projéteis no servidor (CLAUDE.md §9.8: Heartbeat com delta).
-- A regra (andar, acertar, perfurar, parar, espiral) está em shared ProjectileRules; aqui só
-- juntamos alvos, checamos paredes com raycast (CombatQuery) e aplicamos o dano.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local NetModule = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local CombatRules = require(ReplicatedStorage.Shared.Domains.Combat.CombatRules)
local HitShapes = require(ReplicatedStorage.Shared.Domains.Combat.HitShapes)
local ProjectileRules = require(ReplicatedStorage.Shared.Domains.Combat.ProjectileRules)
local CombatQuery = require(script.Parent.CombatQuery)
local CombatService = require(script.Parent.CombatService)

export type LaunchParams = {
	speed: number,
	range: number,
	radius: number,
	pierce: number,
	spiral: ProjectileRules.Spiral?,
	-- Quanto o mundo julgado está atrás do relógio do servidor (s). Projéteis de jogador acertam
	-- os monstros onde ele os via a cada passo; nil = posição de agora.
	rewindLag: number?,
}

type Live = {
	id: number,
	caster: CombatService.Combatant,
	hit: CombatService.HitSpec,
	projectile: ProjectileRules.Projectile,
	rewindLag: number?,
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

local function step(dt: number)
	if next(live) == nil then
		return
	end
	table.clear(frameTargets)
	for id, entry in live do
		local projectile = entry.projectile
		-- Com recuo os alvos dependem do lag deste projétil: não entram no cache por time.
		local lag = entry.rewindLag
		local targets: { ProjectileRules.Target } = if lag
			then CombatQuery.targets(entry.caster.team, workspace:GetServerTimeNow() - lag)
			else targetsFor(entry.caster.team)
		local wall = CombatQuery.wallDistance(projectile.position, ProjectileRules.nextDelta(projectile, dt))

		local from = projectile.position
		local hits, finished = ProjectileRules.step(projectile, dt, targets, wall)
		local to = projectile.position
		for _, targetId in hits do
			local target = CombatService.get(targetId)
			if target then
				-- Em jogador, confirma com a posição mais nova contra o trecho que o projétil
				-- percorreu neste passo (a favor dele); em monstro acerta na hora.
				local reach = projectile.radius
				local targetRadius = target.hitRadius
				CombatService.confirmHit(entry.caster, target, entry.hit, function(position: Vector3): boolean
					return HitShapes.inSegment(from, to, reach, position, targetRadius)
				end)
			end
		end
		if finished then
			live[id] = nil
			net.fireNear(
				projectile.position,
				Remotes.events.ProjectileEnded,
				{ id = id, position = projectile.position }
			)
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
		ProjectileRules.new(origin, direction, params.speed, params.range, params.radius, params.pierce, params.spiral)
	live[nextId] = { id = nextId, caster = caster, hit = hit, projectile = projectile, rewindLag = params.rewindLag }
	local spiral = projectile.spiral
	net.fireNear(origin, Remotes.events.ProjectileFired, {
		id = nextId,
		techniqueId = techniqueId,
		origin = origin,
		velocity = projectile.direction * params.speed,
		range = params.range,
		spiralAmplitude = spiral and spiral.amplitude,
		spiralWavelength = spiral and spiral.wavelength,
	})
	return nextId
end

return ProjectileSim
