--!strict
-- Regras do lado do cliente para pegar um item andando até ele (lógica pura; tempo injetado).
local PickupRules = {}

-- Chegou? Distância no plano XZ, borda inclusa.
function PickupRules.inRange(playerPosition: Vector3, itemPosition: Vector3, radius: number): boolean
	local delta = itemPosition - playerPosition
	return math.sqrt(delta.X * delta.X + delta.Z * delta.Z) <= radius
end

-- Direção unitária no plano XZ até o item (zero se já está em cima dele).
function PickupRules.direction(playerPosition: Vector3, itemPosition: Vector3): Vector3
	local delta = itemPosition - playerPosition
	local flat = Vector3.new(delta.X, 0, delta.Z)
	if flat.Magnitude < 1e-4 then
		return Vector3.zero
	end
	return flat.Unit
end

-- Qualquer comando de movimento do jogador (acima do limiar) cancela a caminhada.
function PickupRules.cancelledByInput(moveMagnitude: number, threshold: number): boolean
	return moveMagnitude > threshold
end

-- Desiste da caminhada depois de `timeout` segundos (borda inclusa).
function PickupRules.timedOut(startedAt: number, now: number, timeout: number): boolean
	return now - startedAt >= timeout
end

-- O rótulo só aparece perto (borda inclusa).
function PickupRules.labelVisible(playerPosition: Vector3, itemPosition: Vector3, labelRadius: number): boolean
	return (itemPosition - playerPosition).Magnitude <= labelRadius
end

return PickupRules
