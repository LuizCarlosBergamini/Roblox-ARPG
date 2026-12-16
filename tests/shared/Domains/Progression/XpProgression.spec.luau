--!strict
-- Progressão de XP pelas áreas do ato (dados reais): voltar a uma área mais fácil nunca pode render
-- mais XP por ponto de vida do que seguir em frente (Fase 4).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local LevelGap = require(ReplicatedStorage.Shared.Domains.Progression.Data.LevelGap)
local XpRewards = require(ReplicatedStorage.Shared.Domains.Progression.Data.XpRewards)
local XpRules = require(ReplicatedStorage.Shared.Domains.Progression.XpRules)
local Areas = require(ReplicatedStorage.Shared.Domains.World.Data.Areas)
local MonsterLevels = require(ReplicatedStorage.Shared.Domains.World.Data.MonsterLevels)
local MonsterScaling = require(ReplicatedStorage.Shared.Domains.World.MonsterScaling)
local Monsters = require(ReplicatedStorage.Shared.Domains.World.Data.Monsters)

local ACT = { "Area1", "Area2", "Area3" }
-- Monstro de referência: existe nas três áreas, raridade normal, sem desvio de nível do pacote.
local REFERENCE = "Grunt"

-- XP que um jogador de nível `playerLevel` ganha por ponto de vida do monstro de referência de `areaId`.
-- Sem arredondar: no piso da penalidade o jogo paga 1 XP por monstro e o arredondamento empataria
-- valores de verdade diferentes.
local function xpPerHealth(areaId: string, playerLevel: number): number
	local area = Areas.defs[areaId]
	local def = Monsters[REFERENCE]
	local monsterLevel = area.level
	local xp = def.xpReward
		* (1 + XpRewards.monsterXpGrowth) ^ (monsterLevel - 1)
		* XpRules.levelGapMultiplier(playerLevel, monsterLevel)
	return xp / (def.maxHealth * MonsterScaling.healthMultiplier(monsterLevel))
end

return function(t: any)
	local expect = t.expect

	t.test("XP grows faster per level than monster health", function()
		expect.truthy(XpRewards.monsterXpGrowth > MonsterLevels.healthGrowth)
	end)

	t.test("the level gap data is sane", function()
		expect.truthy(LevelGap.free >= 0)
		expect.truthy(LevelGap.penaltyPerLevel > 0 and LevelGap.penaltyPerLevel <= 1)
		expect.truthy(LevelGap.floor > 0 and LevelGap.floor < 1)
	end)

	-- Regra principal: do nível pretendido de uma área em diante, a próxima rende mais XP por ponto
	-- de vida. Cobre o jogador subindo muito além (a penalidade bate mais forte na área velha).
	t.test("each next area gives more XP per health than the current one, at and above its intended level", function()
		for index = 1, #ACT - 1 do
			local current, nextArea = ACT[index], ACT[index + 1]
			local from = Areas.defs[current].level
			for playerLevel = from, math.min(Constants.MAX_LEVEL, from + 20) do
				local now, later = xpPerHealth(current, playerLevel), xpPerHealth(nextArea, playerLevel)
				if not (later > now) then
					error(`{nextArea} não rende mais que {current} para o nível {playerLevel}: {later} vs {now}`)
				end
			end
		end
	end)

	-- O XP por ponto de vida de uma área nunca AUMENTA conforme o jogador sobe de nível.
	t.test("outleveling an area never makes it pay more", function()
		for _, areaId in ACT do
			local previous = math.huge
			for playerLevel = Areas.defs[areaId].level, Constants.MAX_LEVEL do
				local value = xpPerHealth(areaId, playerLevel)
				expect.truthy(value <= previous + 1e-12)
				previous = value
			end
		end
	end)
end
