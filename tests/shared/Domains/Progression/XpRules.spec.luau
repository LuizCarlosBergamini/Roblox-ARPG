--!strict
-- Quem ganha XP de um monstro (janela de tempo e raio) e quanto (nível e raridade).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local XpRules = require(ReplicatedStorage.Shared.Domains.Progression.XpRules)
local XpRewards = require(ReplicatedStorage.Shared.Domains.Progression.Data.XpRewards)

local CONFIG = { monsterXpGrowth = 0.1, contributionWindow = 10, contributionRadius = 50 }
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
end
