--!strict
-- Quem ganha XP quando um monstro morre e quanto (dados em Progression/Data/XpRewards).
-- Party (§3): cada jogador que contribuiu ganha o XP inteiro, por UserId.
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
