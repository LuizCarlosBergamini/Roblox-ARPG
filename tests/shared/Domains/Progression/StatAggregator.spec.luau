--!strict
-- Ficha de atributos: mesmos números que o combate usa (base da classe + stack).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local ModifierStack = require(ReplicatedStorage.Shared.Domains.Combat.ModifierStack)
local StatAggregator = require(ReplicatedStorage.Shared.Domains.Progression.StatAggregator)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)

local function mod(stat: string, kind: any, value: number): any
	return { stat = stat, kind = kind, value = value, source = "test" }
end

local BASE = { MaxHealth = 100, MaxEnergy = 100, EnergyRegen = 12 }

local EXPECTED_FIELDS = {
	"MaxHealth",
	"MaxEnergy",
	"EnergyRegen",
	"HealthRegen",
	"Armor",
	"PhysicalMitigation",
	"FireResistance",
	"IceResistance",
	"LightningResistance",
	"ShadowResistance",
	"MoveSpeed",
	"CritChance",
	"CritMultiplier",
	"LifeLeech",
	"AttackSpeed",
}

return function(t: any)
	local expect = t.expect

	t.test("empty stack gives the class base stats and the global defaults", function()
		local sheet = StatAggregator.sheet(ModifierStack.new(), BASE)
		expect.equal(sheet.MaxHealth, 100)
		expect.equal(sheet.MaxEnergy, 100)
		expect.equal(sheet.EnergyRegen, 12)
		expect.equal(sheet.HealthRegen, 0)
		expect.equal(sheet.Armor, 0)
		expect.equal(sheet.PhysicalMitigation, 0)
		expect.equal(sheet.FireResistance, 0)
		expect.equal(sheet.MoveSpeed, 1)
		expect.equal(sheet.CritChance, Constants.BASE_CRIT_CHANCE)
		expect.equal(sheet.CritMultiplier, Constants.BASE_CRIT_MULTIPLIER)
		expect.equal(sheet.LifeLeech, 0)
		expect.equal(sheet.AttackSpeed, 1)
	end)

	t.test("sheet has exactly the fields of the CharacterStats payload, all numbers", function()
		local sheet = StatAggregator.sheet(ModifierStack.new(), BASE) :: any
		local count = 0
		for key, value in sheet do
			count += 1
			expect.truthy(table.find(EXPECTED_FIELDS, key))
			expect.equal(type(value), "number")
		end
		expect.equal(count, #EXPECTED_FIELDS)
		expect.truthy(Remotes.defs.CharacterStats)
		expect.equal(Remotes.defs.CharacterStats.direction, "ToClient")
		expect.equal(Remotes.defs.CharacterStats.reliable, true)
	end)

	t.test("modifiers go through the same stack math", function()
		local sheet = StatAggregator.sheet(
			ModifierStack.new({
				mod("MaxHealth", "Flat", 20),
				mod("MaxHealth", "Increased", 0.5),
				mod("HealthRegen", "Flat", 3),
				mod("LifeLeech", "Flat", 0.02),
				mod("AttackSpeed", "Increased", 0.25),
				mod("CritChance", "Flat", 0.05),
				mod("CritMultiplier", "Flat", 0.5),
			}),
			BASE
		)
		expect.near(sheet.MaxHealth, 180)
		expect.near(sheet.HealthRegen, 3)
		expect.near(sheet.LifeLeech, 0.02)
		expect.near(sheet.AttackSpeed, 1.25)
		expect.near(sheet.CritChance, 0.1)
		expect.near(sheet.CritMultiplier, 2)
	end)

	t.test("armor and its physical mitigation come from DefenseRules", function()
		local sheet = StatAggregator.sheet(ModifierStack.new({ mod("Armor", "Flat", Constants.ARMOR_K) }), BASE)
		expect.near(sheet.Armor, Constants.ARMOR_K)
		expect.near(sheet.PhysicalMitigation, 0.5)
	end)

	t.test("resistances are capped and may be negative", function()
		local sheet = StatAggregator.sheet(
			ModifierStack.new({ mod("FireResistance", "Flat", 0.9), mod("IceResistance", "Flat", -0.1) }),
			BASE
		)
		expect.near(sheet.FireResistance, Constants.RESISTANCE_CAP)
		expect.near(sheet.IceResistance, -0.1)
	end)

	t.test("move speed is the capped walk multiplier", function()
		local sheet = StatAggregator.sheet(ModifierStack.new({ mod("MoveSpeed", "Increased", 0.2) }), BASE)
		expect.near(sheet.MoveSpeed, 1.2)
		local capped = StatAggregator.sheet(ModifierStack.new({ mod("MoveSpeed", "Increased", 5) }), BASE)
		expect.near(capped.MoveSpeed, Constants.MOVE_SPEED_CAP)
	end)

	t.test("crit chance is clamped to 0..1, crit multiplier and attack speed have floors", function()
		local sheet = StatAggregator.sheet(
			ModifierStack.new({
				mod("CritChance", "Flat", 2),
				mod("CritMultiplier", "Flat", -5),
				mod("AttackSpeed", "More", -1),
				mod("LifeLeech", "Flat", -0.5),
				mod("MaxHealth", "Flat", -500),
			}),
			BASE
		)
		expect.equal(sheet.CritChance, 1)
		expect.equal(sheet.CritMultiplier, 1)
		expect.equal(sheet.AttackSpeed, Constants.MIN_ATTACK_SPEED_MULTIPLIER)
		expect.equal(sheet.LifeLeech, 0)
		expect.equal(sheet.MaxHealth, 0)
	end)

	t.test("missing base stats start at 0", function()
		local sheet = StatAggregator.sheet(ModifierStack.new({ mod("MaxEnergy", "Flat", 10) }), {})
		expect.equal(sheet.MaxHealth, 0)
		expect.equal(sheet.MaxEnergy, 10)
	end)
end
