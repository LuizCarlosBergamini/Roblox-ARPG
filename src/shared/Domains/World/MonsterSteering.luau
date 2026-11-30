--!strict
-- Movimento puro de monstro, sem Humanoid: o servidor calcula o próximo passo de cada monstro.
-- Tudo no plano XZ (a altura vem do chão, à parte). Devolve deslocamentos; quem chama aplica.
local HitShapes = require(script.Parent.Parent.Combat.HitShapes)

export type Body = { position: Vector3, radius: number }

local MonsterSteering = {}

-- Passo em direção a `goal` com velocidade `speed`, parando a `stopDistance` dele (sem passar).
function MonsterSteering.seek(from: Vector3, goal: Vector3, speed: number, dt: number, stopDistance: number): Vector3
	local offset = HitShapes.flat(goal) - HitShapes.flat(from)
	local distance = offset.Magnitude
	local remaining = distance - math.max(0, stopDistance)
	if remaining <= 0 or speed <= 0 or dt <= 0 then
		return Vector3.zero
	end
	return offset.Unit * math.min(speed * dt, remaining)
end

-- Empurrão para desfazer sobreposições com os vizinhos: soma, para cada vizinho sobreposto, um
-- vetor para longe dele do tamanho da sobreposição. Vizinho exatamente no mesmo ponto empurra
-- numa direção fixa (desempate determinístico) para os dois não ficarem presos juntos.
function MonsterSteering.separation(self: Body, neighbors: { Body }): Vector3
	local push = Vector3.zero
	local selfFlat = HitShapes.flat(self.position)
	for _, other in neighbors do
		local away = selfFlat - HitShapes.flat(other.position)
		local distance = away.Magnitude
		local overlap = self.radius + other.radius - distance
		if overlap > 0 then
			local direction = if distance > 1e-6 then away / distance else Vector3.xAxis
			push += direction * overlap
		end
	end
	return push
end

-- Desliza ao longo de uma parede: remove a parte do deslocamento que entra na parede.
function MonsterSteering.slide(delta: Vector3, wallNormal: Vector3): Vector3
	local normal = HitShapes.flat(wallNormal)
	if normal.Magnitude < 1e-6 then
		return HitShapes.flat(delta)
	end
	normal = normal.Unit
	local flat = HitShapes.flat(delta)
	local into = flat:Dot(normal)
	if into >= 0 then
		return flat -- já se afastando da parede
	end
	return flat - normal * into
end

-- Limita o tamanho do deslocamento (separação forte não vira teleporte).
function MonsterSteering.clampLength(delta: Vector3, maxLength: number): Vector3
	local length = delta.Magnitude
	if length <= maxLength or length < 1e-9 then
		return delta
	end
	return delta * (math.max(0, maxLength) / length)
end

-- Ângulo de rotação (Y) para olhar na direção dada, no mesmo sentido de CFrame.lookAt.
-- Direção nula mantém `current`.
function MonsterSteering.yawOf(direction: Vector3, current: number): number
	local flat = HitShapes.flat(direction)
	if flat.Magnitude < 1e-6 then
		return current
	end
	return math.atan2(-flat.X, -flat.Z)
end

return MonsterSteering
