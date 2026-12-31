--!strict
-- Força dos monstros por nível, raridade e mods: tudo pelo ModifierStack (MonsterScaling).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local DamageCalculator = require(ReplicatedStorage.Shared.Domains.Combat.DamageCalculator)
local MonsterLevels = require(ReplicatedStorage.Shared.Domains.World.Data.MonsterLevels)
local MonsterScaling = require(ReplicatedStorage.Shared.Domains.World.MonsterScaling)

-- Def fixa do teste: independe do balanceamento em Data/.
local DEF: any = { maxHealth = 100, moveSpeed = 10, mitigation = 0.1 }

local function hit(stack: any): number
	return DamageCalculator.preview({
		baseDamage = 10,
		damageType = "Physical",
		tags = {},
		attackerStack = stack,
		mitigation = 0,
	}).nonCrit
end

return function(t: any)
	local expect = t.expect

	t.describe("level curve", function()
		-- Nível 1 é a base (×1); nível 100 segue a fórmula (1 + growth)^99.
		t.test("level 1 is the base and level 100 follows the formula", function()
			expect.near(MonsterScaling.healthMultiplier(1), 1)
			expect.near(MonsterScaling.damageMultiplier(1), 1)
			expect.near(MonsterScaling.healthMultiplier(100), (1 + MonsterLevels.healthGrowth) ^ 99, 1e-6)
			expect.near(MonsterScaling.damageMultiplier(100), (1 + MonsterLevels.damageGrowth) ^ 99, 1e-6)
		end)

		-- Estritamente crescente de 1 a MAX_LEVEL.
		t.test("is strictly increasing up to the max level", function()
			for level = 2, Constants.MAX_LEVEL do
				expect.truthy(MonsterScaling.healthMultiplier(level) > MonsterScaling.healthMultiplier(level - 1))
				expect.truthy(MonsterScaling.damageMultiplier(level) > MonsterScaling.damageMultiplier(level - 1))
			end
		end)

		-- Fora da faixa é preso a [1, MAX_LEVEL] (zero, negativo, acima do máximo, fração).
		t.test("clamps levels outside the range", function()
			expect.near(MonsterScaling.healthMultiplier(0), 1)
			expect.near(MonsterScaling.healthMultiplier(-5), 1)
			expect.near(MonsterScaling.healthMultiplier(150), MonsterScaling.healthMultiplier(Constants.MAX_LEVEL))
			expect.near(MonsterScaling.healthMultiplier(2.9), MonsterScaling.healthMultiplier(2))
		end)

		-- O nível entra como "More" de fonte "level" (o mesmo sistema de modificadores).
		t.test("level modifiers are More with source level", function()
			for _, modifier in MonsterScaling.levelModifiers(10) do
				expect.equal(modifier.kind, "More")
				expect.equal(modifier.source, "level")
			end
		end)
	end)

	t.describe("build", function()
		-- Nível 1 Normal sem mods: stats iguais aos dados.
		t.test("a level 1 Normal monster keeps its data stats", function()
			local stack, stats = MonsterScaling.build(DEF, 1, "Normal", {})
			expect.near(stats.maxHealth, 100)
			expect.near(stats.moveSpeed, 10)
			expect.near(stats.mitigation, 0.1)
			expect.near(stats.attackSpeed, 1)
			expect.near(hit(stack), 10)
		end)

		-- Nível multiplica vida e dano (o dano pelo stack, lido pelo DamageCalculator).
		t.test("level scales health and damage through the stack", function()
			local stack, stats = MonsterScaling.build(DEF, 20, "Normal", {})
			expect.near(stats.maxHealth, 100 * MonsterScaling.healthMultiplier(20), 1e-6)
			expect.near(hit(stack), 10 * MonsterScaling.damageMultiplier(20), 1e-6)
		end)

		-- Raro = ×3 de vida, multiplicando com o nível.
		t.test("Rare triples health on top of level", function()
			local _, stats = MonsterScaling.build(DEF, 5, "Rare", {})
			expect.near(stats.maxHealth, 300 * MonsterScaling.healthMultiplier(5), 1e-6)
		end)

		-- Cada mod age no stat dele.
		t.test("each mod changes its own stat", function()
			local _, hasted = MonsterScaling.build(DEF, 1, "Rare", { "Hasted" })
			expect.truthy(hasted.moveSpeed > 10)
			expect.truthy(hasted.attackSpeed > 1)
			local _, armored = MonsterScaling.build(DEF, 1, "Rare", { "Armored" })
			expect.truthy(armored.mitigation > 0.1)
			local brutalStack = MonsterScaling.build(DEF, 1, "Rare", { "Brutal" })
			expect.truthy(hit(brutalStack) > 10)
			local _, vital = MonsterScaling.build(DEF, 1, "Rare", { "Vital" })
			expect.truthy(vital.maxHealth > 300)
		end)

		-- Mitigação nunca passa do teto, mesmo empilhando.
		t.test("mitigation never exceeds the cap", function()
			local tough: any = { maxHealth = 1, moveSpeed = 1, mitigation = 0.85 }
			local _, stats = MonsterScaling.build(tough, 1, "Rare", { "Armored" })
			expect.near(stats.mitigation, Constants.MITIGATION_CAP)
		end)

		-- Raridade ou mod desconhecido é ignorado (não quebra o spawn).
		t.test("unknown rarity or mods are ignored", function()
			local _, stats = MonsterScaling.build(DEF, 1, "Mythic", { "Nope" })
			expect.near(stats.maxHealth, 100)
		end)
	end)

	t.test("extra modifiers (party) join the same stack", function()
		local def = require(ReplicatedStorage.Shared.Domains.World.Data.Monsters).Grunt
		local _, alone = MonsterScaling.build(def, 5, "Rare", {})
		local party = { { stat = "MaxHealth", kind = "More" :: any, value = 1.5, source = "party" } }
		local _, four = MonsterScaling.build(def, 5, "Rare", {}, party)
		expect.near(four.maxHealth, alone.maxHealth * 2.5, 1e-6)
	end)
end
