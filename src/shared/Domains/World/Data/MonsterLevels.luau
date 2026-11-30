--!strict
-- Curva de força dos monstros por nível (dados), até Constants.MAX_LEVEL.
-- Multiplicador no nível L = (1 + growth)^(L − 1): nível 1 = ×1. Entra como Modifier "More"
-- de fonte "level" no ModifierStack do monstro (MonsterScaling), nunca multiplicado por fora.
return table.freeze({
	-- Vida: ×1.06 por nível (nível 100 ≈ ×320).
	healthGrowth = 0.06,
	-- Dano: ×1.045 por nível (nível 100 ≈ ×78).
	damageGrowth = 0.045,
})
