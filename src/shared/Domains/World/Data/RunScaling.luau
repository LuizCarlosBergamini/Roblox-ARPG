--!strict
-- O que muda numa partida de mapa gerado com o nível da zona e o tamanho do grupo
-- (docs/plans/map-generation.md §5; contas em World/RunScalingRules). Valores iniciais.
return table.freeze({
	maxParty = 4,
	-- Vida dos monstros: "More" deste tanto por jogador além do primeiro.
	partyHealthPerExtra = 0.5,
	-- Chance de monstro raro: a do tema + isto por nível de zona acima do 1, com teto.
	rareChancePerLevel = 0.002,
	rareChanceCap = 0.35,
	-- Loot de quem está muito abaixo da zona: nível do item no máximo nível do jogador + isto.
	lootLevelMargin = 3,
	-- Espera (s) pelos saves do grupo antes de montar o mapa.
	rosterTimeout = 15,
	-- Quanto o roster vive no MemoryStore (s): mais que uma partida.
	rosterTtl = 3600,
	-- Folga (studs) além do alcance do prompt do baú: o servidor está atrasado em relação ao cliente.
	chestReachSlack = 8,
})
