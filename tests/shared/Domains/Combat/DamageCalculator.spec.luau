--!strict
-- Regras da fórmula única de dano (CLAUDE.md §9):
-- dano = (base + adicionado) × (1 + Σ aumentado) × Π(1 + mais) × crítico × (1 − mitigação)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local ModifierStack = require(ReplicatedStorage.Shared.Domains.Combat.ModifierStack)
local DamageCalculator = require(ReplicatedStorage.Shared.Domains.Combat.DamageCalculator)

local function mod(stat: string, kind: any, value: number): any
	return { stat = stat, kind = kind, value = value, source = "test" }
end

-- Crítico garantido / impossível, sem depender do RNG.
local ALWAYS_CRIT = mod("CritChance", "Flat", 1)
local NEVER_CRIT = mod("CritChance", "Flat", -1)

local function hit(modifiers: { any }, overrides: { [string]: any }?): any
	local input = {
		baseDamage = 10,
		damageType = "Physical",
		tags = { "Melee" },
		attackerStack = ModifierStack.new(modifiers),
		mitigation = 0,
	}
	for key, value in (overrides or {}) :: { [string]: any } do
		(input :: any)[key] = value
	end
	return input
end

return function(t: any)
	local expect = t.expect
	local rng = Random.new(1)

	-- Exemplo completo: (10+5) × 2 × 1.8 × 1.5 × 0.75 = 60.75
	t.test("worked example matches the design formula", function()
		local result = DamageCalculator.compute(
			hit({
				mod("PhysicalDamage", "Flat", 5),
				mod("Damage", "Increased", 0.5),
				mod("PhysicalDamage", "Increased", 0.5),
				mod("Damage", "More", 0.2),
				mod("Damage", "More", 0.5),
				ALWAYS_CRIT,
			}, { mitigation = 0.25 }),
			rng
		)
		expect.truthy(result.isCrit)
		expect.near(result.amount, 60.75)
	end)

	-- Modificadores de outro tipo de dano não afetam o golpe.
	t.test("modifiers for another damage type do not apply", function()
		local result = DamageCalculator.compute(hit({ mod("FireDamage", "Increased", 1), NEVER_CRIT }), rng)
		expect.near(result.amount, 10)
	end)

	-- Modificadores do tipo do golpe e genéricos se aplicam.
	t.test("generic and matching-type modifiers apply", function()
		local result = DamageCalculator.compute(
			hit(
				{ mod("FireDamage", "Increased", 1), mod("Damage", "Increased", 1), NEVER_CRIT },
				{ damageType = "Fire" }
			),
			rng
		)
		expect.near(result.amount, 30)
	end)

	-- Chance 0 nunca crita; chance 100% sempre crita.
	t.test("crit chance 0 never crits and 100% always crits", function()
		local localRng = Random.new(7)
		for _ = 1, 50 do
			expect.falsy(DamageCalculator.compute(hit({ NEVER_CRIT }), localRng).isCrit)
			expect.truthy(DamageCalculator.compute(hit({ ALWAYS_CRIT }), localRng).isCrit)
		end
	end)

	-- Crítico usa o multiplicador base mais modificadores de CritMultiplier.
	t.test("crit uses the base multiplier plus CritMultiplier modifiers", function()
		local base = DamageCalculator.compute(hit({ ALWAYS_CRIT }), rng)
		expect.near(base.amount, 10 * Constants.BASE_CRIT_MULTIPLIER)
		local boosted = DamageCalculator.compute(hit({ ALWAYS_CRIT, mod("CritMultiplier", "Flat", 0.5) }), rng)
		expect.near(boosted.amount, 10 * (Constants.BASE_CRIT_MULTIPLIER + 0.5))
	end)

	-- Mesma seed = mesma sequência de resultados (determinismo).
	t.test("the same seed gives the same results", function()
		local input = hit({ mod("CritChance", "Flat", 0.45) })
		local rngA, rngB = Random.new(42), Random.new(42)
		for _ = 1, 30 do
			expect.equal(DamageCalculator.compute(input, rngA).isCrit, DamageCalculator.compute(input, rngB).isCrit)
		end
	end)

	-- Mitigação limitada a MITIGATION_CAP; negativa vira zero.
	t.test("mitigation is capped and never negative", function()
		local capped = DamageCalculator.compute(hit({ NEVER_CRIT }, { mitigation = 1 }), rng)
		expect.near(capped.amount, 10 * (1 - Constants.MITIGATION_CAP))
		local negative = DamageCalculator.compute(hit({ NEVER_CRIT }, { mitigation = -0.5 }), rng)
		expect.near(negative.amount, 10)
	end)

	-- Dano nunca é negativo, mesmo com "adicionado" negativo grande.
	t.test("damage is never negative", function()
		local result = DamageCalculator.compute(hit({ mod("PhysicalDamage", "Flat", -50), NEVER_CRIT }), rng)
		expect.equal(result.amount, 0)
	end)

	-- preview usa a mesma fórmula: não-crítico e crítico batem com compute.
	t.test("preview matches compute (one formula)", function()
		local preview =
			DamageCalculator.preview(hit({ mod("Damage", "Increased", 0.3), mod("CritChance", "Flat", 0.15) }))
		local nonCrit = DamageCalculator.compute(hit({ mod("Damage", "Increased", 0.3), NEVER_CRIT }), rng)
		expect.near(preview.nonCrit, nonCrit.amount)
		expect.near(preview.crit, nonCrit.amount * Constants.BASE_CRIT_MULTIPLIER)
		expect.near(preview.critChance, Constants.BASE_CRIT_CHANCE + 0.15)
	end)
end
