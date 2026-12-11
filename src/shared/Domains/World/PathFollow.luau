--!strict
-- Seguir uma lista de pontos (caminho do PathfindingService) sem Humanoid. Regras puras.
local HitShapes = require(script.Parent.Parent.Combat.HitShapes)

local PathFollow = {}

-- Índice do ponto a perseguir: pula os já alcançados (a até `reach`, no plano).
-- Devolve #waypoints + 1 quando o caminho acabou.
function PathFollow.advance(waypoints: { Vector3 }, index: number, position: Vector3, reach: number): number
	local current = math.max(1, index)
	local flat = HitShapes.flat(position)
	while current <= #waypoints and (HitShapes.flat(waypoints[current]) - flat).Magnitude <= reach do
		current += 1
	end
	return current
end

-- Esta ação segue um caminho calculado? Perseguir sem visão (PathTo) sempre; voltar para casa só
-- se uma parede corta a linha reta (senão o monstro ficaria empurrando a parede para sempre).
function PathFollow.usesPath(actionKind: string, straightIsClear: boolean): boolean
	return actionKind == "PathTo" or (actionKind == "ReturnHome" and not straightIsClear)
end

-- Precisa recalcular? Nunca antes de `interval` desde a última tentativa (um caminho que falha
-- não vira uma enxurrada de pedidos). Depois disso: sem caminho, caminho acabado, ou o alvo
-- andou mais que `reach` desde o cálculo. Sem tentativa anterior, use computedAt = -math.huge.
function PathFollow.needsRepath(
	hasPath: boolean,
	finished: boolean,
	computedAt: number,
	now: number,
	interval: number,
	computedGoal: Vector3?,
	goal: Vector3,
	reach: number
): boolean
	if now - computedAt < interval then
		return false
	end
	if not hasPath or finished or computedGoal == nil then
		return true
	end
	return (HitShapes.flat(goal) - HitShapes.flat(computedGoal)).Magnitude > reach
end

return PathFollow
