--!strict
-- Loop de runtime dos projéteis no servidor (CLAUDE.md §9.8: Heartbeat com delta).
-- A regra (andar, acertar, perfurar, parar) está em shared ProjectileRules; aqui só
-- juntamos alvos, checamos paredes com raycast e aplicamos o dano.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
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
local net: any
local connection: RBXScriptConnection?

local function wallDistance(from: Vector3, delta: Vector3, ignore: { Instance }): number?
	if delta.Magnitude <= 0 then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local result = workspace:Raycast(from, delta, params)
	return result and (result.Position - from).Magnitude
end

local function step(dt: number)
	for id, entry in live do
		local projectile = entry.projectile
		local hostiles = CombatService.hostilesOf(entry.caster.team)
		local targets: { ProjectileRules.Target } = {}
		local ignore: { Instance } = { entry.caster.model }
		for _, combatant in hostiles do
			table.insert(targets, { id = combatant.id, position = combatant.root.Position, radius = combatant.hitRadius })
			table.insert(ignore, combatant.model)
		end
		local delta = projectile.direction * math.min(projectile.speed * dt, projectile.range - projectile.traveled)
		local wall = wallDistance(projectile.position, delta, ignore)

		local hits, finished = ProjectileRules.step(projectile, dt, targets, wall)
		for _, targetId in hits do
			local target = CombatService.get(targetId)
			if target then
				CombatService.dealHit(entry.caster, target, entry.hit)
			end
		end
		if finished then
			live[id] = nil
			net.fireAllClients("ProjectileEnded", { id = id, position = projectile.position } :: Remotes.ProjectileEndedPayload)
		end
	end
end

function ProjectileSim.init(netModule: any)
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
	net.fireAllClients("ProjectileFired", {
		id = nextId,
		techniqueId = techniqueId,
		origin = origin,
		velocity = projectile.direction * speed,
		range = range,
	} :: Remotes.ProjectileFiredPayload)
	return nextId
end

return ProjectileSim
