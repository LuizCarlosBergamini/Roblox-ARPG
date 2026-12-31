--!strict
-- Quem ganha XP de um monstro e quanto (Progression/XpRules). A curva de níveis fica em
-- Constants.XP_CURVE; o XP base de cada monstro em World/Data/Monsters (`xpReward`) e o
-- multiplicador da raridade em World/Data/MonsterRarity (`xpMultiplier`).
-- XP em grupo numa partida (XpRules.partyXp). `gap` = nível da zona − nível atual do jogador.
export type PartyXpConfig = {
	-- Até `maxGap` de diferença: o XP normal + `bonusPerExtra` por jogador extra (até `maxBonus`).
	maxGap: number,
	bonusPerExtra: number,
	maxBonus: number,
	-- Acima disso: fração de um abate solo no nível do próprio jogador, começando em `farShare`,
	-- menos `farStep` por nível além do primeiro, até `farFloor`.
	farShare: number,
	farStep: number,
	farFloor: number,
}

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
	party: PartyXpConfig,
}

local config: XpRewardsConfig = {
	monsterXpGrowth = 0.12,
	contributionWindow = 20,
	contributionRadius = 80,
	party = table.freeze({
		maxGap = 3,
		bonusPerExtra = 0.1,
		maxBonus = 0.3,
		farShare = 0.25,
		farStep = 0.05,
		farFloor = 0.05,
	}),
}

return table.freeze(config)
