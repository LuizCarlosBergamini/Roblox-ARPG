--!strict
-- Regra pura do projétil: anda, acerta alvos no caminho (o mais perto primeiro),
-- nunca acerta o mesmo alvo duas vezes, perfura `pierce` alvos e para no alcance ou na parede.
-- Com órbita (suporte Espiral), o projétil não viaja: gira em torno de um centro móvel (o
-- lançador) com raio fixo, a `angularSpeed` rad/s, e some depois de `duration` s. A posição é
--   centro + raio × direção inicial girada `angularSpeed × t` em torno de Y.
-- O centro vem de quem chama a cada passo (o servidor lê o personagem; o cliente, o modelo).
-- A órbita ignora paredes: o centro é o próprio lançador. Servidor (acerto) e cliente (VFX)
-- usam as mesmas `positionAt` e `orbitPosition`.
local HitShapes = require(script.Parent.HitShapes)

export type Orbit = { radius: number, angularSpeed: number, duration: number }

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
	orbit: Orbit?,
	elapsed: number, -- só órbita: tempo de vida (s)
	center: Vector3, -- só órbita: centro do último passo
}

export type Target = {
	id: number,
	position: Vector3,
	radius: number,
}

local EPSILON = 1e-6
-- Na órbita, o arco de um passo é dividido em cordas de no máximo 1/8 de volta.
local ORBIT_SEGMENTS_PER_TURN = 8

local ProjectileRules = {}

-- Posição em linha reta depois de percorrer `traveled`.
function ProjectileRules.positionAt(origin: Vector3, direction: Vector3, traveled: number): Vector3
	return origin + direction * traveled
end

-- Posição na órbita `elapsed` s depois do início, em torno de `center`. `direction` é a direção
-- inicial (a lâmina nasce `radius` à frente do centro, na mira).
function ProjectileRules.orbitPosition(center: Vector3, direction: Vector3, orbit: Orbit, elapsed: number): Vector3
	local flat = Vector3.new(direction.X, 0, direction.Z)
	local unit = if flat.Magnitude > EPSILON then flat.Unit else Vector3.xAxis
	local turned = CFrame.fromAxisAngle(Vector3.yAxis, orbit.angularSpeed * elapsed):VectorToWorldSpace(unit)
	return Vector3.new(center.X, center.Y, center.Z) + turned * orbit.radius
end

function ProjectileRules.new(
	origin: Vector3,
	direction: Vector3,
	speed: number,
	range: number,
	radius: number,
	pierce: number,
	orbit: Orbit?
): Projectile
	local validOrbit = if orbit
			and orbit.radius > 0
			and orbit.duration > 0
			and orbit.angularSpeed ~= 0
		then orbit
		else nil
	local unit = direction.Unit
	return {
		origin = origin,
		position = if validOrbit then ProjectileRules.orbitPosition(origin, unit, validOrbit, 0) else origin,
		direction = unit,
		speed = speed,
		traveled = 0,
		range = range,
		radius = radius,
		pierceLeft = math.max(0, math.floor(pierce)),
		hitIds = {},
		orbit = validOrbit,
		elapsed = 0,
		center = origin,
	}
end

-- Deslocamento do próximo passo em linha reta (para o raycast de parede). A órbita ignora
-- paredes: devolve zero.
function ProjectileRules.nextDelta(projectile: Projectile, dt: number): Vector3
	if projectile.orbit then
		return Vector3.zero
	end
	local distance = math.min(projectile.speed * math.max(0, dt), projectile.range - projectile.traveled)
	local nextPosition =
		ProjectileRules.positionAt(projectile.origin, projectile.direction, projectile.traveled + distance)
	return nextPosition - projectile.position
end

-- Primeiro contato (fração 0..1 do passo) do trecho reto [from, from+distance] com o alvo.
local function straightContact(projectile: Projectile, from: number, distance: number, target: Target): number?
	local a = ProjectileRules.positionAt(projectile.origin, projectile.direction, from)
	local b = ProjectileRules.positionAt(projectile.origin, projectile.direction, from + distance)
	return HitShapes.segmentHitsSphere(a, b, target.position, projectile.radius + target.radius)
end

-- Primeiro contato (fração 0..1 do passo) da órbita entre o tempo `from` e `from + dt`, com o
-- centro andando de `center0` a `center1`. O arco vira cordas de no máximo 1/8 de volta.
local function orbitContact(
	projectile: Projectile,
	orbit: Orbit,
	from: number,
	dt: number,
	center0: Vector3,
	center1: Vector3,
	target: Target
): number?
	local turns = math.abs(orbit.angularSpeed * dt) / (2 * math.pi)
	local segments = math.max(1, math.ceil(turns * ORBIT_SEGMENTS_PER_TURN))
	local reach = projectile.radius + target.radius
	for index = 1, segments do
		local f0 = (index - 1) / segments
		local f1 = index / segments
		local a = ProjectileRules.orbitPosition(center0:Lerp(center1, f0), projectile.direction, orbit, from + dt * f0)
		local b = ProjectileRules.orbitPosition(center0:Lerp(center1, f1), projectile.direction, orbit, from + dt * f1)
		local t = HitShapes.segmentHitsSphere(a, b, target.position, reach)
		if t then
			return ((index - 1) + t) / segments
		end
	end
	return nil
end

-- Ordena por contato e aplica a perfuração: devolve os ids acertados e o instante (fração do
-- passo) em que o projétil acabou por perfuração esgotada, se acabou.
local function resolveContacts(projectile: Projectile, candidates: { { id: number, t: number } }): ({ number }, number?)
	table.sort(candidates, function(x, y)
		return x.t < y.t
	end)
	local hits: { number } = {}
	for _, candidate in candidates do
		table.insert(hits, candidate.id)
		projectile.hitIds[candidate.id] = true
		if projectile.pierceLeft <= 0 then
			return hits, candidate.t
		end
		projectile.pierceLeft -= 1
	end
	return hits, nil
end

local function stepOrbit(
	projectile: Projectile,
	orbit: Orbit,
	dt: number,
	targets: { Target },
	center: Vector3
): ({ number }, boolean)
	local step = math.min(math.max(0, dt), orbit.duration - projectile.elapsed)
	local candidates: { { id: number, t: number } } = {}
	for _, target in targets do
		if not projectile.hitIds[target.id] then
			local t = orbitContact(projectile, orbit, projectile.elapsed, step, projectile.center, center, target)
			if t then
				table.insert(candidates, { id = target.id, t = t })
			end
		end
	end
	local hits, endT = resolveContacts(projectile, candidates)
	projectile.elapsed += step * (endT or 1)
	projectile.center = projectile.center:Lerp(center, endT or 1)
	projectile.position =
		ProjectileRules.orbitPosition(projectile.center, projectile.direction, orbit, projectile.elapsed)
	return hits, endT ~= nil or projectile.elapsed >= orbit.duration - EPSILON
end

-- Avança `dt`. `wallDistance` (opcional): distância, a partir da posição atual, até uma parede
-- no caminho deste passo (só projétil reto). `center`: onde está o lançador agora (só órbita;
-- sem ele a órbita fica onde estava). Devolve (ids acertados neste passo, em ordem; terminou?).
function ProjectileRules.step(
	projectile: Projectile,
	dt: number,
	targets: { Target },
	wallDistance: number?,
	center: Vector3?
): ({ number }, boolean)
	local orbit = projectile.orbit
	if orbit then
		return stepOrbit(projectile, orbit, dt, targets, center or projectile.center)
	end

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
			local t = straightContact(projectile, projectile.traveled, distance, target)
			if t then
				table.insert(candidates, { id = target.id, t = t })
			end
		end
	end
	local hits, endT = resolveContacts(projectile, candidates)

	projectile.traveled += distance * (endT or 1)
	projectile.position = ProjectileRules.positionAt(projectile.origin, projectile.direction, projectile.traveled)
	local finished = endT ~= nil or blocked or projectile.traveled >= projectile.range - EPSILON
	return hits, finished
end

return ProjectileRules
