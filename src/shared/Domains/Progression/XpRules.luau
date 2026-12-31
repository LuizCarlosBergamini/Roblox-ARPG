--!strict
-- Quem ganha XP quando um monstro morre e quanto (dados em Progression/Data/XpRewards).
-- Party (§3): cada jogador que contribuiu ganha o XP inteiro, por UserId.
local LevelGap = require(script.Parent.Data.LevelGap)
local XpRewards = require(script.Parent.Data.XpRewards)

-- UserId → instante do último acerto do jogador no alvo (CombatService grava em dealHit).
export type Contributors = { [number]: number }

local XpRules = {}

-- XP de um monstro: `xpReward` (nível 1) × crescimento por nível × raridade, arredondado.
function XpRules.monsterXp(xpReward: number, level: number, rarityMultiplier: number, growth: number?): number
	local g = growth or XpRewards.monsterXpGrowth
	local steps = math.max(0, math.floor(level) - 1)
	local value = math.max(0, xpReward) * (1 + g) ^ steps * math.max(0, rarityMultiplier)
	return math.floor(value + 0.5)
end

-- Multiplicador de XP pela diferença de nível: 1 até `free` níveis acima do monstro, depois cai
-- `penaltyPerLevel` por nível até o piso. Monstro de nível igual ou maior que o jogador: 1.
function XpRules.levelGapMultiplier(playerLevel: number, monsterLevel: number, config: LevelGap.LevelGapConfig?): number
	local cfg = config or LevelGap
	local over = math.floor(playerLevel) - math.floor(monsterLevel) - cfg.free
	if over <= 0 then
		return 1
	end
	return math.max(cfg.floor, 1 - cfg.penaltyPerLevel * over)
end

-- XP que ESTE jogador recebe de um monstro que vale `amount` (XpRules.monsterXp), arredondado.
function XpRules.scaledXp(
	amount: number,
	playerLevel: number,
	monsterLevel: number,
	config: LevelGap.LevelGapConfig?
): number
	return math.floor(math.max(0, amount) * XpRules.levelGapMultiplier(playerLevel, monsterLevel, config) + 0.5)
end

export type PartyKill = {
	xpReward: number,
	rarityMultiplier: number,
	monsterLevel: number,
	playerLevel: number, -- o atual (subir de nível no meio da partida muda a diferença)
	zoneLevel: number,
	partySize: number,
}

-- XP de um abate numa partida. Sozinho: a regra de sempre. Em grupo, quem está muito abaixo da
-- zona ganha menos que sozinho (o nível do monstro é ignorado: ele anularia qualquer penalidade).
function XpRules.partyXp(kill: PartyKill, config: XpRewards.PartyXpConfig?): number
	local cfg = config or XpRewards.party
	local amount = XpRules.monsterXp(kill.xpReward, kill.monsterLevel, kill.rarityMultiplier)
	local solo = XpRules.scaledXp(amount, kill.playerLevel, kill.monsterLevel)
	if kill.partySize <= 1 then
		return solo
	end
	local gap = math.floor(kill.zoneLevel) - math.floor(kill.playerLevel)
	if gap <= cfg.maxGap then
		local bonus = math.min(cfg.maxBonus, cfg.bonusPerExtra * (kill.partySize - 1))
		return math.floor(solo * (1 + bonus) + 0.5)
	end
	local share = math.max(cfg.farFloor, cfg.farShare - cfg.farStep * (gap - cfg.maxGap - 1))
	local own = XpRules.monsterXp(kill.xpReward, kill.playerLevel, kill.rarityMultiplier)
	return math.max(1, math.floor(own * share + 0.5))
end

-- Registra um acerto do jogador no alvo.
function XpRules.recordHit(contributors: Contributors, userId: number, now: number)
	contributors[userId] = now
end

-- Quem recebe XP: acertou nos últimos `window` s (borda inclusa) e está a até `radius` studs
-- (borda inclusa) de onde o monstro morreu. `positions` só tem jogadores vivos.
-- Lista ordenada por UserId (determinística).
function XpRules.recipients(
	contributors: Contributors,
	positions: { [number]: Vector3 },
	deathPosition: Vector3,
	now: number,
	config: XpRewards.XpRewardsConfig?
): { number }
	local cfg = config or XpRewards
	local result: { number } = {}
	for userId, lastHit in contributors do
		local position = positions[userId]
		local recent = now - lastHit <= cfg.contributionWindow
		if position and recent and (position - deathPosition).Magnitude <= cfg.contributionRadius then
			table.insert(result, userId)
		end
	end
	table.sort(result)
	return result
end

return XpRules
