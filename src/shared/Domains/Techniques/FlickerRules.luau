--!strict
-- Regra pura do Passo Relâmpago (golpe "flicker"): escolhe o inimigo mais perto da MIRA
-- dentro do alcance do lançador e calcula onde reaparecer (atrás dele).
-- Com clones do Eco Fantasma, cada um pega um alvo diferente enquanto houver.
local HitShapes = require(script.Parent.Parent.Combat.HitShapes)

export type Target = { id: number, position: Vector3, radius: number }

local FlickerRules = {}

-- Até `count` alvos distintos, do mais perto de `aimPoint` ao mais longe, só entre os que
-- estão a até `range` de `from` (borda do alvo conta). Se houver menos alvos que `count`,
-- repete a lista desde o começo. Lista vazia = nenhum alvo no alcance.
function FlickerRules.pickTargets(
	aimPoint: Vector3,
	from: Vector3,
	candidates: { Target },
	range: number,
	count: number
): { Target }
	local inRange: { Target } = {}
	for _, target in candidates do
		if HitShapes.inSphere(from, range, target.position, target.radius) then
			table.insert(inRange, target)
		end
	end
	if #inRange == 0 then
		return {}
	end
	local aim = HitShapes.flat(aimPoint)
	table.sort(inRange, function(x, y)
		local dx = (HitShapes.flat(x.position) - aim).Magnitude
		local dy = (HitShapes.flat(y.position) - aim).Magnitude
		if dx == dy then
			return x.id < y.id
		end
		return dx < dy
	end)
	local picked: { Target } = {}
	for index = 1, math.max(0, math.floor(count)) do
		table.insert(picked, inRange[(index - 1) % #inRange + 1])
	end
	return picked
end

-- Ponto `offset` studs atrás do alvo, visto de `from` (mesma altura de `from`).
-- Se `from` coincide com o alvo, usa `fallbackDirection`.
function FlickerRules.behindPosition(
	from: Vector3,
	targetPosition: Vector3,
	offset: number,
	fallbackDirection: Vector3
): Vector3
	local delta = HitShapes.flat(targetPosition - from)
	local direction = if delta.Magnitude > 1e-4 then delta.Unit else HitShapes.flat(fallbackDirection).Unit
	local spot = HitShapes.flat(targetPosition) + direction * math.max(0, offset)
	return Vector3.new(spot.X, from.Y, spot.Z)
end

-- Ângulos (graus) em volta do alvo, em ordem de preferência: atrás, diagonais, lados, frente.
FlickerRules.LANDING_ANGLES = table.freeze({ 0, 45, -45, 90, -90, 135, -135, 180 })

-- Pontos candidatos para reaparecer, todos a `offset` studs do alvo, em ordem de preferência
-- (o 1º é `behindPosition`). O servidor fica com o primeiro livre: cair dentro de outro corpo
-- faz a física arremessar o personagem.
function FlickerRules.landingCandidates(
	from: Vector3,
	targetPosition: Vector3,
	offset: number,
	fallbackDirection: Vector3
): { Vector3 }
	local behind = FlickerRules.behindPosition(from, targetPosition, offset, fallbackDirection)
	local center = Vector3.new(targetPosition.X, from.Y, targetPosition.Z)
	local radial = behind - center
	local candidates: { Vector3 } = {}
	for _, degrees in FlickerRules.LANDING_ANGLES do
		local rotated = CFrame.Angles(0, math.rad(degrees), 0):VectorToWorldSpace(radial)
		table.insert(candidates, center + rotated)
	end
	return candidates
end

return FlickerRules
