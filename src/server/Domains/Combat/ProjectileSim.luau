--!strict
-- Loop de runtime dos projéteis no servidor (CLAUDE.md §9.8: Heartbeat com delta).
-- A regra (andar, acertar, perfurar, parar) está em shared ProjectileRules; aqui só
-- juntamos alvos, checamos paredes com raycast e aplicamos o dano.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local NetModule = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local CombatRules = require(ReplicatedStorage.Shared.Domains.Combat.CombatRules)
local ProjectileRules = require(ReplicatedStorage.Shared.Domains.Combat.ProjectileRules)
local CombatService = require(script.Parent.CombatService)

type Live = {
	id: number,
	caster: CombatService.Combatant,
	hit: CombatService.HitSpec,
	projectile: ProjectileRules.Projectile,
}

local ProjectileSim = {}

local live: { [number]: Live } = {}
local nextId = 0
local net: NetModule.Net
local connection: RBXScriptConnection?

-- Um RaycastParams reaproveitado: ignora todos os combatentes vivos (paredes param projéteis,
-- personagens não). O filtro só é refeito quando alguém entra, sai ou morre.
local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Exclude
local wallParamsVersion = -1

-- Alvos por time do lançador, montados no máximo uma vez por frame (posições mudam a cada
-- frame) e refeitos se o conjunto mudar no meio do frame (alguém morreu: não absorve mais tiros).
local frameTargets: { [CombatRules.Team]: { ProjectileRules.Target } } = {}
local frameTargetsVersion = -1

local function refreshWallFilter()
	local version = CombatService.rosterVersion()
	if version == wallParamsVersion then
		return
	end
	wallParamsVersion = version
	local models: { Instance } = {}
	for _, combatant in CombatService.alive() do
		table.insert(models, combatant.model)
	end
	wallParams.FilterDescendantsInstances = models
end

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
		table.insert(targets, { id = combatant.id, position = combatant.root.Position, radius = combatant.hitRadius })
	end
	frameTargets[team] = targets
	return targets
end

local function wallDistance(from: Vector3, delta: Vector3): number?
	if delta.Magnitude <= 0 then
		return nil
	end
	refreshWallFilter()
	local result = workspace:Raycast(from, delta, wallParams)
	return result and (result.Position - from).Magnitude
end

local function step(dt: number)
	if next(live) == nil then
		return
	end
	table.clear(frameTargets)
	for id, entry in live do
		local projectile = entry.projectile
		local targets = targetsFor(entry.caster.team)
		local delta = projectile.direction * math.min(projectile.speed * dt, projectile.range - projectile.traveled)
		local wall = wallDistance(projectile.position, delta)

		local hits, finished = ProjectileRules.step(projectile, dt, targets, wall)
		for _, targetId in hits do
			local target = CombatService.get(targetId)
			if target then
				CombatService.dealHit(entry.caster, target, entry.hit)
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
	speed: number,
	range: number,
	radius: number,
	pierce: number
): number
	nextId += 1
	local projectile = ProjectileRules.new(origin, direction, speed, range, radius, pierce)
	live[nextId] = { id = nextId, caster = caster, hit = hit, projectile = projectile }
	net.fireNear(origin, Remotes.events.ProjectileFired, {
		id = nextId,
		techniqueId = techniqueId,
		origin = origin,
		velocity = projectile.direction * speed,
		range = range,
	})
	return nextId
end

return ProjectileSim
