--!strict
-- Baú: só depois do pacote morto, uma vez por jogador, de perto e vivo.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ChestRules = require(ReplicatedStorage.Shared.Domains.World.ChestRules)
local RunScaling = require(ReplicatedStorage.Shared.Domains.World.Data.RunScaling)

local function request(userId: number, distance: number?, alive: boolean?): ChestRules.Request
	return { userId = userId, distance = distance or 0, reach = 10, alive = alive ~= false }
end

return function(t: any)
	local expect = t.expect

	t.test("locked until its pack dies, then once per player", function()
		local state = ChestRules.new()
		expect.equal(ChestRules.open(state, request(1)), "Locked")
		state.unlocked = true
		expect.equal(ChestRules.open(state, request(1)), "Ok")
		expect.equal(ChestRules.open(state, request(1)), "AlreadyOpened")
		expect.equal(ChestRules.open(state, request(2)), "Ok")
	end)

	t.test("refuses the dead and the far, without using their turn", function()
		local state = ChestRules.new()
		state.unlocked = true
		expect.equal(ChestRules.open(state, request(1, 0, false)), "Dead")
		expect.equal(ChestRules.open(state, request(1, 10 + RunScaling.chestReachSlack + 0.1)), "TooFar")
		expect.equal(ChestRules.open(state, request(1, 0 / 0)), "TooFar")
		expect.equal(ChestRules.open(state, request(1, 10 + RunScaling.chestReachSlack)), "Ok")
	end)
end
