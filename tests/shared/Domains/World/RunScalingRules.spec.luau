--!strict
-- Nível da zona, grupo, monstros raros e limite de loot de uma partida.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local RunScalingRules = require(ReplicatedStorage.Shared.Domains.World.RunScalingRules)
local RunScaling = require(ReplicatedStorage.Shared.Domains.World.Data.RunScaling)

return function(t: any)
	local expect = t.expect

	t.test("the zone level is the highest in the party, 1 without saves", function()
		expect.equal(RunScalingRules.zoneLevel({ 3, 12, 7 }), 12)
		expect.equal(RunScalingRules.zoneLevel({}), 1)
		expect.equal(RunScalingRules.zoneLevel({ 500 }), Constants.MAX_LEVEL)
	end)

	t.test("party health: nothing solo, +50% per extra player, up to 4", function()
		expect.deepEqual(RunScalingRules.partyModifiers(1), {})
		expect.deepEqual(RunScalingRules.partyModifiers(0), {})
		local four = RunScalingRules.partyModifiers(4)
		expect.deepEqual(four, { { stat = "MaxHealth", kind = "More", value = 1.5, source = "party" } })
		expect.deepEqual(RunScalingRules.partyModifiers(9), four)
	end)

	t.test("the map waits for every save, or gives up after the timeout", function()
		local timeout = RunScaling.rosterTimeout
		-- Sem roster (Studio): os presentes.
		expect.falsy(RunScalingRules.rosterReady(0, 0, 0, 999))
		expect.falsy(RunScalingRules.rosterReady(0, 2, 1, 0))
		expect.truthy(RunScalingRules.rosterReady(0, 2, 2, 0))
		-- Com roster: falta um membro até o tempo acabar.
		expect.falsy(RunScalingRules.rosterReady(3, 2, 2, timeout - 0.1))
		expect.truthy(RunScalingRules.rosterReady(3, 2, 2, timeout))
		expect.truthy(RunScalingRules.rosterReady(3, 3, 3, 0))
		expect.falsy(RunScalingRules.rosterReady(3, 0, 0, timeout))
		-- Sem nenhum save, o tempo não basta: o nível da zona seria 1.
		expect.falsy(RunScalingRules.rosterReady(0, 1, 0, timeout * 4))
	end)

	t.test("rare monsters grow with zone level up to the cap", function()
		expect.near(RunScalingRules.rareChance(0.2, 1), 0.2)
		expect.near(RunScalingRules.rareChance(0.2, 11), 0.22)
		expect.near(RunScalingRules.rareChance(0.2, 100), 0.35)
		-- Base acima do teto não é cortada.
		expect.near(RunScalingRules.rareChance(0.6, 100), 0.6)
	end)

	t.test("loot is capped at three levels above the player", function()
		expect.equal(RunScalingRules.lootLevel(40, 5), 8)
		expect.equal(RunScalingRules.lootLevel(8, 5), 8)
		expect.equal(RunScalingRules.lootLevel(2, 30), 2)
		expect.equal(RunScalingRules.lootLevel(0, 1), 1)
	end)
end
