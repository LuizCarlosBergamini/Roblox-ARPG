--!strict
-- Invariantes dos dados do rewind.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RewindConfig = require(ReplicatedStorage.Shared.Domains.Combat.Data.RewindConfig)
local MonsterConfig = require(ReplicatedStorage.Shared.Domains.World.Data.MonsterConfig)

return function(t: any)
	local expect = t.expect

	t.test("the rewind cap is positive and covers a 200 ms ping plus the render buffer", function()
		expect.truthy(RewindConfig.MAX_REWIND > 0)
		expect.truthy(RewindConfig.MAX_REWIND >= 0.2 + MonsterConfig.MIN_BUFFER)
	end)

	t.test("the monster history spans at least twice the maximum rewind", function()
		local span = (RewindConfig.HISTORY_CAPACITY - 1) * MonsterConfig.AI_TICK
		expect.truthy(span >= 2 * RewindConfig.MAX_REWIND)
	end)
end
