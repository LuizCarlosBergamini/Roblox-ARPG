--!strict
-- Defesas do alvo: armadura só contra Physical, resistências por elemento (teto de 75%,
-- negativas permitidas) e o teto final de mitigação aplicado pelo DamageCalculator.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local DamageCalculator = require(ReplicatedStorage.Shared.Domains.Combat.DamageCalculator)
local DefenseRules = require(ReplicatedStorage.Shared.Domains.Combat.DefenseRules)
local ModifierStack = require(ReplicatedStorage.Shared.Domains.Combat.ModifierStack)

local function mod(stat: string, kind: any, value: number): any
	return { stat = stat, kind = kind, value = value, source = "test" }
end

local function stackOf(modifiers: { any }): any
	return ModifierStack.new(modifiers)
end

-- Golpe sem crítico de 100 de dano base, com a mitigação dada.
local function damageWith(damageType: any, mitigation: number): number
	return DamageCalculator.preview({
		baseDamage = 100,
		damageType = damageType,
		tags = {},
		attackerStack = ModifierStack.new({ mod("CritChance", "Flat", -1) }),
		mitigation = mitigation,
	}).nonCrit
end

return function(t: any)
	local expect = t.expect

	t.test("zero armor gives no physical mitigation", function()
		expect.equal(DefenseRules.armorMitigation(0), 0)
		expect.equal(DefenseRules.armorMitigation(-50), 0)
		expect.equal(DefenseRules.mitigation(stackOf({}), "Physical", 0), 0)
	end)

	t.test("armor formula is armor / (armor + ARMOR_K)", function()
		local k = Constants.ARMOR_K
		expect.near(DefenseRules.armorMitigation(k), 0.5)
		expect.near(DefenseRules.armorMitigation(k / 4), 0.2)
	end)

	t.test("armor sums Flat and Increased from the stack and is never negative", function()
		local stack = stackOf({ mod("Armor", "Flat", 100), mod("Armor", "Increased", 0.5) })
		expect.near(DefenseRules.armor(stack), 150)
		expect.equal(DefenseRules.armor(stackOf({ mod("Armor", "Flat", -10) })), 0)
	end)

	t.test("armor applies only to Physical", function()
		local stack = stackOf({ mod("Armor", "Flat", Constants.ARMOR_K) })
		expect.near(DefenseRules.mitigation(stack, "Physical", 0), 0.5)
		for _, damageType in { "Fire", "Ice", "Lightning", "Shadow" } do
			expect.equal(DefenseRules.mitigation(stack, damageType :: any, 0), 0)
		end
	end)

	t.test("each resistance covers only its element", function()
		local stack = stackOf({ mod("FireResistance", "Flat", 0.3) })
		expect.near(DefenseRules.mitigation(stack, "Fire", 0), 0.3)
		expect.equal(DefenseRules.mitigation(stack, "Ice", 0), 0)
		expect.equal(DefenseRules.mitigation(stack, "Physical", 0), 0)
	end)

	t.test("resistance is capped at RESISTANCE_CAP", function()
		local stack = stackOf({ mod("ShadowResistance", "Flat", 0.6), mod("ShadowResistance", "Flat", 0.6) })
		expect.equal(Constants.RESISTANCE_CAP, 0.75)
		expect.near(DefenseRules.resistance(stack, "Shadow"), 0.75)
		expect.near(DefenseRules.mitigation(stack, "Shadow", 0), 0.75)
	end)

	t.test("exactly at the cap is kept", function()
		local stack = stackOf({ mod("IceResistance", "Flat", 0.75) })
		expect.near(DefenseRules.resistance(stack, "Ice"), 0.75)
	end)

	t.test("negative resistance is allowed and lowers the total mitigation", function()
		local stack = stackOf({ mod("LightningResistance", "Flat", -0.2) })
		expect.near(DefenseRules.resistance(stack, "Lightning"), -0.2)
		expect.near(DefenseRules.mitigation(stack, "Lightning", 0.3), 0.1)
	end)

	t.test("negative total mitigation is floored at 0 by DamageCalculator", function()
		local stack = stackOf({ mod("FireResistance", "Flat", -0.5) })
		local mitigation = DefenseRules.mitigation(stack, "Fire", 0)
		expect.near(mitigation, -0.5)
		expect.near(damageWith("Fire", mitigation), 100)
	end)

	t.test("defenses add to the base mitigation", function()
		local stack = stackOf({ mod("Armor", "Flat", Constants.ARMOR_K) })
		expect.near(DefenseRules.mitigation(stack, "Physical", 0.2), 0.7)
	end)

	t.test("base plus armor is still capped by MITIGATION_CAP in DamageCalculator", function()
		local stack = stackOf({ mod("Armor", "Flat", Constants.ARMOR_K * 100) })
		local mitigation = DefenseRules.mitigation(stack, "Physical", 0.5)
		expect.truthy(mitigation > Constants.MITIGATION_CAP)
		expect.near(damageWith("Physical", mitigation), 100 * (1 - Constants.MITIGATION_CAP))
	end)

	t.test("conditional defense modifiers do not apply (defense has no tag context)", function()
		local stack = stackOf({
			{ stat = "Armor", kind = "Flat", value = 100, conditionTags = { "Melee" }, source = "test" },
		})
		expect.equal(DefenseRules.armor(stack), 0)
	end)
end
