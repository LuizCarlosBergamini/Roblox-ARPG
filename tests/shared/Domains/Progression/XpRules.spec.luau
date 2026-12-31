--!strict
-- Quem ganha XP de um monstro (janela de tempo e raio) e quanto (nível e raridade).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local XpRules = require(ReplicatedStorage.Shared.Domains.Progression.XpRules)
local XpRewards = require(ReplicatedStorage.Shared.Domains.Progression.Data.XpRewards)
local Monsters = require(ReplicatedStorage.Shared.Domains.World.Data.Monsters)

local CONFIG = { monsterXpGrowth = 0.1, contributionWindow = 10, contributionRadius = 50, party = XpRewards.party }
local DEATH = Vector3.new(0, 0, 0)

return function(t: any)
	local expect = t.expect

	t.describe("monsterXp", function()
		-- Nível 1 e raridade ×1: o XP base.
		t.test("level 1 normal gives the base reward", function()
			expect.equal(XpRules.monsterXp(10, 1, 1, 0.1), 10)
		end)

		-- Nível e raridade multiplicam (arredondado).
		t.test("level growth and rarity multiply", function()
			expect.equal(XpRules.monsterXp(10, 3, 1, 0.1), 12) -- 10 × 1.21 = 12.1
			expect.equal(XpRules.monsterXp(10, 1, 5, 0.1), 50)
			expect.equal(XpRules.monsterXp(10, 3, 5, 0.1), 61) -- 60.5 → 61
		end)

		-- Valores inválidos não dão XP negativo; nível < 1 conta como 1.
		t.test("invalid values never give negative XP", function()
			expect.equal(XpRules.monsterXp(-10, 1, 1, 0.1), 0)
			expect.equal(XpRules.monsterXp(10, 1, -2, 0.1), 0)
			expect.equal(XpRules.monsterXp(10, 0, 1, 0.1), 10)
		end)

		-- Sem crescimento explícito usa o dos dados.
		t.test("defaults to the data growth", function()
			local expected = math.floor(10 * (1 + XpRewards.monsterXpGrowth) ^ 4 + 0.5)
			expect.equal(XpRules.monsterXp(10, 5, 1), expected)
		end)
	end)

	t.describe("recipients", function()
		-- Acertou agora e está perto: ganha.
		t.test("a recent nearby contributor receives XP", function()
			local contributors = {}
			XpRules.recordHit(contributors, 1, 100)
			local result = XpRules.recipients(contributors, { [1] = Vector3.new(10, 0, 0) }, DEATH, 100, CONFIG)
			expect.deepEqual(result, { 1 })
		end)

		-- Janela: exatamente no limite ainda conta; um pouco depois, não.
		t.test("the time window edge is inclusive", function()
			local contributors = { [1] = 100 }
			local positions = { [1] = DEATH }
			expect.deepEqual(XpRules.recipients(contributors, positions, DEATH, 110, CONFIG), { 1 })
			expect.deepEqual(XpRules.recipients(contributors, positions, DEATH, 110.01, CONFIG), {})
		end)

		-- Raio: exatamente no limite ainda conta; além, não.
		t.test("the radius edge is inclusive", function()
			local contributors = { [1] = 100 }
			expect.deepEqual(
				XpRules.recipients(contributors, { [1] = Vector3.new(50, 0, 0) }, DEATH, 100, CONFIG),
				{ 1 }
			)
			expect.deepEqual(
				XpRules.recipients(contributors, { [1] = Vector3.new(50.01, 0, 0) }, DEATH, 100, CONFIG),
				{}
			)
		end)

		-- Quem não acertou não ganha, mesmo perto; quem acertou mas não está vivo (sem posição) também não.
		t.test("non-contributors and dead contributors receive nothing", function()
			local contributors = { [1] = 100 }
			local positions = { [2] = DEATH }
			expect.deepEqual(XpRules.recipients(contributors, positions, DEATH, 100, CONFIG), {})
		end)

		-- Vários jogadores: todos os que contam, em ordem de UserId.
		t.test("several players are all credited, sorted by UserId", function()
			local contributors = { [30] = 99, [10] = 100, [20] = 50 } -- 20 saiu da janela
			local positions = { [10] = DEATH, [20] = DEATH, [30] = Vector3.new(0, 0, 20) }
			expect.deepEqual(XpRules.recipients(contributors, positions, DEATH, 100, CONFIG), { 10, 30 })
		end)

		-- Acertar de novo renova a janela.
		t.test("hitting again refreshes the window", function()
			local contributors = {}
			XpRules.recordHit(contributors, 1, 0)
			XpRules.recordHit(contributors, 1, 95)
			expect.deepEqual(XpRules.recipients(contributors, { [1] = DEATH }, DEATH, 104, CONFIG), { 1 })
		end)
	end)

	-- Dados de XP em faixas válidas.
	t.test("XpRewards data is valid", function()
		expect.truthy(XpRewards.monsterXpGrowth >= 0)
		expect.truthy(XpRewards.contributionWindow > 0)
		expect.truthy(XpRewards.contributionRadius > 0)
	end)

	t.describe("level gap", function()
		local GAP = { free = 2, penaltyPerLevel = 0.3, floor = 0.05 }

		-- Até 2 níveis acima do monstro (e qualquer nível abaixo) o XP é inteiro.
		t.test("full XP up to the free levels above the monster", function()
			expect.equal(XpRules.levelGapMultiplier(1, 5, GAP), 1)
			expect.equal(XpRules.levelGapMultiplier(5, 5, GAP), 1)
			expect.equal(XpRules.levelGapMultiplier(7, 5, GAP), 1) -- exatamente `free` acima
		end)

		-- Além disso a queda é íngreme, nível a nível.
		t.test("each level beyond the free ones takes the penalty", function()
			expect.near(XpRules.levelGapMultiplier(8, 5, GAP), 0.7)
			expect.near(XpRules.levelGapMultiplier(9, 5, GAP), 0.4)
			expect.near(XpRules.levelGapMultiplier(10, 5, GAP), 0.1)
		end)

		-- Piso: nunca zero e nunca negativo, por maior que seja a diferença.
		t.test("the multiplier never drops below the floor", function()
			expect.near(XpRules.levelGapMultiplier(11, 5, GAP), 0.05)
			expect.near(XpRules.levelGapMultiplier(100, 1, GAP), 0.05)
		end)

		-- Níveis fracionados contam pela parte inteira (como o resto do jogo).
		t.test("levels are whole numbers", function()
			expect.near(XpRules.levelGapMultiplier(8.9, 5.9, GAP), 0.7)
		end)

		t.test("scaledXp applies the multiplier and rounds", function()
			expect.equal(XpRules.scaledXp(100, 5, 5, GAP), 100)
			expect.equal(XpRules.scaledXp(100, 8, 5, GAP), 70)
			expect.equal(XpRules.scaledXp(15, 9, 5, GAP), 6) -- 15 × 0.4
			expect.equal(XpRules.scaledXp(0, 9, 5, GAP), 0)
			expect.equal(XpRules.scaledXp(-5, 1, 5, GAP), 0)
		end)

		t.test("without a config it uses the data", function()
			local LevelGap = require(ReplicatedStorage.Shared.Domains.Progression.Data.LevelGap)
			expect.equal(XpRules.levelGapMultiplier(1 + LevelGap.free, 1), 1)
			expect.truthy(XpRules.levelGapMultiplier(2 + LevelGap.free, 1) < 1)
		end)
	end)

	t.describe("partyXp", function()
		local function kill(playerLevel: number, zoneLevel: number, partySize: number, monsterLevel: number?): number
			return XpRules.partyXp({
				xpReward = 100,
				rarityMultiplier = 1,
				monsterLevel = monsterLevel or zoneLevel,
				playerLevel = playerLevel,
				zoneLevel = zoneLevel,
				partySize = partySize,
			})
		end

		t.test("solo is unchanged", function()
			for _, level in { 1, 10, 30 } do
				local amount = XpRules.monsterXp(100, 10, 1)
				expect.equal(kill(level, 10, 1), XpRules.scaledXp(amount, level, 10))
			end
		end)

		t.test("a close party pays a bonus per extra player, capped", function()
			expect.equal(kill(10, 10, 2), math.floor(XpRules.monsterXp(100, 10, 1) * 1.1 + 0.5))
			expect.equal(kill(10, 10, 4), math.floor(XpRules.monsterXp(100, 10, 1) * 1.3 + 0.5))
			expect.equal(kill(10, 10, 9), kill(10, 10, 4))
		end)

		t.test("gap 3 still pays the monster, gap 4 pays a share of your own level", function()
			expect.equal(kill(7, 10, 2), math.floor(XpRules.monsterXp(100, 10, 1) * 1.1 + 0.5))
			expect.equal(kill(6, 10, 2), math.floor(XpRules.monsterXp(100, 6, 1) * 0.25 + 0.5))
			expect.equal(kill(5, 10, 2), math.floor(XpRules.monsterXp(100, 5, 1) * 0.2 + 0.5))
			-- Piso, e o nível do monstro não muda nada.
			expect.equal(kill(1, 50, 2), 5)
			expect.equal(kill(6, 10, 2, 12), kill(6, 10, 2))
			expect.equal(
				XpRules.partyXp({
					xpReward = 0,
					rarityMultiplier = 1,
					monsterLevel = 10,
					playerLevel = 1,
					zoneLevel = 10,
					partySize = 2,
				}),
				1
			)
		end)

		-- Levar um amigo fraco não compensa; jogar junto perto do nível compensa.
		t.test("on real monsters, a close party beats solo and a far one does not", function()
			for _, def in Monsters do
				for level = 1, 100 do
					local solo = XpRules.monsterXp(def.xpReward, level, 1)
					for gap = 0, 8 do
						for offset = 0, 2 do
							local zone = level + gap
							local party = XpRules.partyXp({
								xpReward = def.xpReward,
								rarityMultiplier = 1,
								monsterLevel = zone + offset,
								playerLevel = level,
								zoneLevel = zone,
								partySize = 2,
							})
							if gap <= 3 then
								expect.truthy(party > solo)
							else
								expect.truthy(party < solo)
							end
						end
					end
				end
			end
		end)
	end)
end
