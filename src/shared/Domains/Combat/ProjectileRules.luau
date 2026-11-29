--!strict
-- Regra pura do projétil: anda, acerta alvos no caminho (o mais perto primeiro),
-- nunca acerta o mesmo alvo duas vezes, perfura `pierce` alvos e para no alcance ou na parede.
-- Com espiral (suporte Espiral), o projétil oscila de lado ao redor da linha da mira:
--   lateral(d) = amplitude × sin(2π d / wavelength), d = distância percorrida.
-- Servidor (acerto) e cliente (VFX) usam a mesma `positionAt`.
local HitShapes = require(script.Parent.HitShapes)

export type Spiral = { amplitude: number, wavelength: number }

export type Projectile = {
	origin: Vector3,
	position: Vector3,
	direction: Vector3, -- unitário
	speed: number,
	traveled: number,
	range: number,
	radius: number,
	pierceLeft: number,
	hitIds: { [number]: boolean },
	spiral: Spiral?,
}

export type Target = {
	id: number,
	position: Vector3,
	radius: number,
}

local EPSILON = 1e-6
-- Na espiral, o caminho de um passo é dividido em cordas de no máximo 1/8 de volta.
local SPIRAL_SEGMENTS_PER_TURN = 8

local ProjectileRules = {}

-- Desvio lateral (studs) da espiral depois de percorrer `traveled`.
function ProjectileRules.lateralOffset(traveled: number, spiral: Spiral?): number
	if not spiral or spiral.amplitude == 0 or spiral.wavelength <= 0 then
		return 0
	end
	return spiral.amplitude * math.sin(2 * math.pi * traveled / spiral.wavelength)
end

-- Posição na trajetória depois de percorrer `traveled` (linha reta + desvio da espiral).
function ProjectileRules.positionAt(origin: Vector3, direction: Vector3, traveled: number, spiral: Spiral?): Vector3
	local side = Vector3.new(-direction.Z, 0, direction.X)
	return origin + direction * traveled + side * ProjectileRules.lateralOffset(traveled, spiral)
end

function ProjectileRules.new(
	origin: Vector3,
	direction: Vector3,
	speed: number,
	range: number,
	radius: number,
	pierce: number,
	spiral: Spiral?
): Projectile
	return {
		origin = origin,
		position = origin,
		direction = direction.Unit,
		speed = speed,
		traveled = 0,
		range = range,
		radius = radius,
		pierceLeft = math.max(0, math.floor(pierce)),
		hitIds = {},
		spiral = if spiral and spiral.amplitude ~= 0 and spiral.wavelength > 0 then spiral else nil,
	}
end

-- Deslocamento do próximo passo (para o raycast de parede do servidor).
function ProjectileRules.nextDelta(projectile: Projectile, dt: number): Vector3
	local distance = math.min(projectile.speed * math.max(0, dt), projectile.range - projectile.traveled)
	local nextPosition = ProjectileRules.positionAt(
		projectile.origin,
		projectile.direction,
		projectile.traveled + distance,
		projectile.spiral
	)
	return nextPosition - projectile.position
end

-- Primeiro contato (fração 0..1 do passo) com o alvo ao longo do caminho [from, from+distance].
local function firstContact(projectile: Projectile, from: number, distance: number, target: Target): number?
	local spiral = projectile.spiral
	local segments = 1
	if spiral then
		segments = math.max(1, math.ceil(distance * SPIRAL_SEGMENTS_PER_TURN / spiral.wavelength))
	end
	local reach = projectile.radius + target.radius
	for index = 1, segments do
		local d0 = from + distance * (index - 1) / segments
		local d1 = from + distance * index / segments
		local a = ProjectileRules.positionAt(projectile.origin, projectile.direction, d0, spiral)
		local b = ProjectileRules.positionAt(projectile.origin, projectile.direction, d1, spiral)
		local t = HitShapes.segmentHitsSphere(a, b, target.position, reach)
		if t then
			return ((index - 1) + t) / segments
		end
	end
	return nil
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

	local candidates: { { id: number, t: number } } = {}
	for _, target in targets do
		if not projectile.hitIds[target.id] then
			local t = firstContact(projectile, projectile.traveled, distance, target)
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

	projectile.traveled += distance * endT
	projectile.position =
		ProjectileRules.positionAt(projectile.origin, projectile.direction, projectile.traveled, projectile.spiral)
	if blocked or projectile.traveled >= projectile.range - EPSILON then
		finished = true
	end
	return hits, finished
end

return ProjectileRules
