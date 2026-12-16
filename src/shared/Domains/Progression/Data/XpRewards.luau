--!strict
-- Quem ganha XP de um monstro e quanto (Progression/XpRules). A curva de níveis fica em
-- Constants.XP_CURVE; o XP base de cada monstro em World/Data/Monsters (`xpReward`) e o
-- multiplicador da raridade em World/Data/MonsterRarity (`xpMultiplier`).
export type XpRewardsConfig = {
	-- XP do monstro × (1 + monsterXpGrowth)^(nível − 1). Tem de ser MAIOR que o crescimento da vida
	-- (World/Data/MonsterLevels.healthGrowth), senão o XP por ponto de vida cai a cada área e voltar a
	-- uma área fácil compensa (XpProgression.spec).
	monsterXpGrowth: number,
	-- Ganha XP quem acertou o monstro nos últimos `contributionWindow` segundos...
	contributionWindow: number,
	-- ...e está vivo a até `contributionRadius` studs de onde ele morreu. Todos ganham o XP
	-- inteiro (party sem divisão; loot e XP por jogador, §3).
	contributionRadius: number,
}

local config: XpRewardsConfig = {
	monsterXpGrowth = 0.12,
	contributionWindow = 20,
	contributionRadius = 80,
}

return table.freeze(config)
