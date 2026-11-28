--!strict
-- Regra pura do projétil: anda, acerta alvos no caminho (o mais perto primeiro),
-- nunca acerta o mesmo alvo duas vezes, perfura `pierce` alvos e para no alcance ou na parede.
local HitShapes = require(script.Parent.HitShapes)

export type Projectile = {
	position: Vector3,
	direction: Vector3, -- unitário
	speed: number,
	traveled: number,
	range: number,
	radius: number,
	pierceLeft: number,
	hitIds: { [number]: boolean },
}

export type Target = {
	id: number,
	position: Vector3,
	radius: number,
}

local EPSILON = 1e-6

local ProjectileRules = {}

function ProjectileRules.new(
	origin: Vector3,
	direction: Vector3,
	speed: number,
	range: number,
	radius: number,
	pierce: number
): Projectile
	return {
		position = origin,
		direction = direction.Unit,
		speed = speed,
		traveled = 0,
		range = range,
		radius = radius,
		pierceLeft = math.max(0, math.floor(pierce)),
		hitIds = {},
	}
end

-- Avança `dt`. `wallDistance` (opcional): distância, a partir da posição atual, até uma parede
-- no caminho deste passo. Devolve (ids acertados neste passo, em ordem; terminou?).
function ProjectileRules.step(
	projectile: Projectile,
	dt: number,
	targets: { Target },
	wallDistance: number?
): ({ number }, boolean)
	local remaining = projectile.range - projectile.traveled
	local distance = math.min(projectile.speed * math.max(0, dt), remaining)
	local blocked = false
	if wallDistance and wallDistance < distance then
		distance = math.max(0, wallDistance)
		blocked = true
	end
	if projectile.speed <= 0 then
		return {}, true
	end

	local a = projectile.position
	local b = a + projectile.direction * distance

	local candidates: { { id: number, t: number } } = {}
	for _, target in targets do
		if not projectile.hitIds[target.id] then
			local t = HitShapes.segmentHitsSphere(a, b, target.position, projectile.radius + target.radius)
			if t then
				table.insert(candidates, { id = target.id, t = t })
			end
		end
	end
	table.sort(candidates, function(x, y)
		return x.t < y.t
	end)

	local hits: { number } = {}
	local finished = false
	local endT = 1
	for _, candidate in candidates do
		table.insert(hits, candidate.id)
		projectile.hitIds[candidate.id] = true
		if projectile.pierceLeft <= 0 then
			finished = true
			endT = candidate.t
			break
		end
		projectile.pierceLeft -= 1
	end

	projectile.position = a + projectile.direction * distance * endT
	projectile.traveled += distance * endT
	if blocked or projectile.traveled >= projectile.range - EPSILON then
		finished = true
	end
	return hits, finished
end

return ProjectileRules
