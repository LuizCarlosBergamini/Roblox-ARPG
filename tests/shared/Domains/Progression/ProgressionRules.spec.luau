--!strict
-- Stats por nível (Modifiers "level") e recurso quando o máximo muda.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local DamageCalculator = require(ReplicatedStorage.Shared.Domains.Combat.DamageCalculator)
local ModifierStack = require(ReplicatedStorage.Shared.Domains.Combat.ModifierStack)
local ProgressionRules = require(ReplicatedStorage.Shared.Domains.Progression.ProgressionRules)

local CLASS = { perLevel = { MaxHealth = 10, MaxEnergy = 2, Zero = 0 } }

return function(t: any)
	local expect = t.expect

	t.describe("levelModifiers", function()
		-- Nível 1 não dá nada.
		t.test("level 1 gives no modifiers", function()
			expect.deepEqual(ProgressionRules.levelModifiers(CLASS, 1), {})
		end)

		-- Nível N: Flat de perLevel × (N−1), source "level", em ordem de stat; zeros saem.
		t.test("level N gives Flat perLevel × (N−1) sorted by stat", function()
			local modifiers = ProgressionRules.levelModifiers(CLASS, 5)
			expect.equal(#modifiers, 2)
			expect.equal(modifiers[1].stat, "MaxEnergy")
			expect.equal(modifiers[1].value, 8)
			expect.equal(modifiers[2].stat, "MaxHealth")
			expect.equal(modifiers[2].value, 40)
			for _, modifier in modifiers do
				expect.equal(modifier.kind, "Flat")
				expect.equal(modifier.source, ProgressionRules.LEVEL_SOURCE)
			end
		end)

		-- Passam pelo ModifierStack como qualquer fonte.
		t.test("they flow through the ModifierStack", function()
			local stack = ModifierStack.new(ProgressionRules.levelModifiers(CLASS, 3))
			expect.equal(stack:evaluate({ "MaxHealth" }, {}, 100), 120)
		end)

		-- Vida/energia: o nível muda só a BASE; "increased" e "more" multiplicam base + nível.
		t.test("level health is added to the base before increased and more", function()
			local stack = ModifierStack.new(ProgressionRules.levelModifiers(CLASS, 3)) -- +20
			stack:add({ stat = "MaxHealth", kind = "Increased", value = 0.5, source = "item:test" })
			stack:add({ stat = "MaxHealth", kind = "More", value = 1, source = "item:test" })
			expect.equal(stack:evaluate({ "MaxHealth" }, {}, 100), (100 + 20) * 1.5 * 2)
		end)

		-- Dano: o nível vira dano adicionado (base + adicionado), multiplicado por tudo depois,
		-- em qualquer tipo de dano, pela fórmula única (DamageCalculator).
		t.test("level damage is added to each hit's base before increased, more and crit", function()
			local growth = { perLevel = { Damage = 2 } }
			local stack = ModifierStack.new(ProgressionRules.levelModifiers(growth, 6)) -- +10
			stack:add({ stat = "Damage", kind = "Increased", value = 0.5, source = "item:test" })
			stack:add({ stat = "Damage", kind = "More", value = 1, source = "support:test" })
			local preview = DamageCalculator.preview({
				baseDamage = 12,
				damageType = "Fire",
				tags = { "Projectile" },
				attackerStack = stack,
				mitigation = 0,
			})
			expect.near(preview.nonCrit, (12 + 10) * 1.5 * 2)
			expect.near(preview.crit, (12 + 10) * 1.5 * 2 * Constants.BASE_CRIT_MULTIPLIER)
		end)

		-- Nível fora da faixa é limitado (0 → 1; acima do máximo → máximo).
		t.test("out-of-range levels are clamped", function()
			expect.deepEqual(ProgressionRules.levelModifiers(CLASS, 0), {})
			local top = ProgressionRules.levelModifiers(CLASS, Constants.MAX_LEVEL + 50)
			expect.equal(top[2].value, 10 * (Constants.MAX_LEVEL - 1))
		end)
	end)

	t.describe("rescale", function()
		-- Máximo cresceu: o ganho entra no atual.
		t.test("a bigger max adds the gain to the current value", function()
			expect.equal(ProgressionRules.rescale(50, 100, 120), 70)
			expect.equal(ProgressionRules.rescale(100, 100, 108), 108)
		end)

		-- Máximo caiu: só limita.
		t.test("a smaller max only clamps", function()
			expect.equal(ProgressionRules.rescale(50, 100, 80), 50)
			expect.equal(ProgressionRules.rescale(90, 100, 80), 80)
		end)

		-- Nunca negativo; máximo inválido vira 0.
		t.test("never negative", function()
			expect.equal(ProgressionRules.rescale(-5, 100, 100), 0)
			expect.equal(ProgressionRules.rescale(10, 100, -1), 0)
		end)
	end)

	t.describe("resourceAfter", function()
		-- Bug: desequipar e equipar um item de vida curava o ganho a cada troca (vida e energia).
		t.test("unequipping and equipping again never gains anything", function()
			local current = 40
			for _ = 1, 100 do
				current = ProgressionRules.resourceAfter("equipment", current, 150, 100)
				current = ProgressionRules.resourceAfter("equipment", current, 100, 150)
			end
			expect.near(current, 40)
		end)

		t.test("equipment keeps the fraction of the maximum", function()
			expect.near(ProgressionRules.resourceAfter("equipment", 50, 100, 150), 75)
			expect.near(ProgressionRules.resourceAfter("equipment", 75, 150, 100), 50)
			-- Cheio continua cheio.
			expect.equal(ProgressionRules.resourceAfter("equipment", 100, 100, 150), 150)
		end)

		-- Quem está com zero (morto) não volta; máximo inválido vira zero; nunca passa do máximo.
		t.test("never revives and never leaves 0..max", function()
			expect.equal(ProgressionRules.keepFraction(0, 100, 150), 0)
			expect.equal(ProgressionRules.keepFraction(-5, 100, 150), 0)
			expect.equal(ProgressionRules.keepFraction(10, 0, 150), 0)
			expect.equal(ProgressionRules.keepFraction(10, 100, 0), 0)
			expect.equal(ProgressionRules.keepFraction(10, 100, -1), 0)
			expect.equal(ProgressionRules.keepFraction(120, 100, 150), 150)
		end)

		-- Subir de nível continua dando o ganho inteiro.
		t.test("leveling up still adds the gain", function()
			local source = ProgressionRules.LEVEL_SOURCE
			expect.equal(ProgressionRules.resourceAfter(source, 50, 100, 120), 70)
			expect.equal(ProgressionRules.resourceAfter(source, 100, 100, 108), 108)
		end)
	end)
end
