--!strict
-- Penalidade de XP por diferença de nível entre o jogador e o monstro (Progression/XpRules).
-- Voltar para uma área fácil nunca pode render mais do que seguir em frente (fase 4).
export type LevelGapConfig = {
	-- Até `free` níveis acima do monstro, XP inteiro.
	free: number,
	-- Cada nível além disso tira `penaltyPerLevel` do multiplicador (queda íngreme)...
	penaltyPerLevel: number,
	-- ...até o piso `floor` (nunca zero: o jogador ainda vê o XP subir).
	floor: number,
}

local config: LevelGapConfig = {
	free = 2,
	penaltyPerLevel = 0.3,
	floor = 0.05,
}

return table.freeze(config)
