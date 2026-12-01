--!strict
-- Regras do loot no chão (lógica pura; tempo injetado): de quem é, se ainda existe, se o
-- jogador está perto o bastante para pegar. O LootService só guarda estado e chama isto.
local GroundLootRules = {}

-- Expira exatamente em `expiresAt` (borda inclusa: nesse instante já sumiu).
function GroundLootRules.expired(expiresAt: number, now: number): boolean
	return now >= expiresAt
end

function GroundLootRules.isOwner(ownerUserId: number, userId: number): boolean
	return ownerUserId == userId
end

-- Distância no plano XZ (a altura do chão e do personagem não conta). Borda inclusa.
function GroundLootRules.inRange(
	playerPosition: Vector3,
	dropPosition: Vector3,
	radius: number,
	tolerance: number
): boolean
	local delta = playerPosition - dropPosition
	local flat = math.sqrt(delta.X * delta.X + delta.Z * delta.Z)
	return flat <= radius + math.max(0, tolerance)
end

-- Ids a remover agora, em ordem crescente (determinístico).
function GroundLootRules.expiredIds(expiresAtById: { [number]: number }, now: number): { number }
	local ids: { number } = {}
	for id, expiresAt in expiresAtById do
		if GroundLootRules.expired(expiresAt, now) then
			table.insert(ids, id)
		end
	end
	table.sort(ids)
	return ids
end

return GroundLootRules
