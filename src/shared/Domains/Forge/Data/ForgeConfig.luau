--!strict
-- Balanceamento da forja (dados; §9.3). Inspirado no Last Epoch: cada craft gasta 1 shard do
-- affix e um custo aleatório de potencial de forja que cresce com o tier que o affix atinge.
local ForgeTypes = require(script.Parent.Parent.ForgeTypes)

local ForgeConfig: ForgeTypes.ForgeConfig = {
	-- Potencial gasto por craft, sorteado (inteiro, bordas inclusas) pelo tier ALVO:
	-- adicionar = T1; subir de T3 para T4 = T4.
	costByTargetTier = table.freeze({
		table.freeze({ min = 1, max = 2 }),
		table.freeze({ min = 1, max = 3 }),
		table.freeze({ min = 2, max = 5 }),
		table.freeze({ min = 3, max = 7 }),
		table.freeze({ min = 4, max = 9 }),
	}),
	-- Pontos de nível de forja por tier do affix (T1..T7; T6-T7 só de drop). Quatro affixes T5 valem
	-- 56: só um personagem de nível 56 os mantém, então a forja não pula a progressão.
	tierPoints = table.freeze({ 0, 2, 5, 9, 14, 20, 27 }),
	-- Maior tier que a forja alcança (tiers 6–7 são só de drop, §10).
	maxForgeTier = 5,
	-- Shards do affix gastos por adicionar ou subir.
	shardsPerCraft = 1,
	-- Maior raridade que a forja cria ao adicionar affixes (Exalted/Unique vêm só de drop).
	maxForgeRarity = "Rare",
	-- Desmanchar dá de `salvageMinShards` até (nº de affixes do item) shards.
	salvageMinShards = 1,
}

return table.freeze(ForgeConfig)
