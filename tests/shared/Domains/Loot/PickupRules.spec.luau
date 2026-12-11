--!strict
-- Caminhada automática até o item (regras do cliente).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local PickupRules = require(ReplicatedStorage.Shared.Domains.Loot.PickupRules)

return function(t: any)
	local expect = t.expect

	t.test("inRange uses the flat distance and includes the edge", function()
		expect.truthy(PickupRules.inRange(Vector3.new(6, 30, 0), Vector3.zero, 6))
		expect.falsy(PickupRules.inRange(Vector3.new(6.01, 0, 0), Vector3.zero, 6))
	end)

	t.test("direction is a flat unit vector, zero on top of the item", function()
		local dir = PickupRules.direction(Vector3.new(0, 5, 0), Vector3.new(3, 0, 4))
		expect.near(dir.Magnitude, 1, 1e-6)
		expect.near(dir.X, 0.6, 1e-6)
		expect.near(dir.Y, 0, 1e-6)
		expect.equal(PickupRules.direction(Vector3.new(1, 0, 1), Vector3.new(1, 9, 1)), Vector3.zero)
	end)

	t.test("input above the threshold cancels the walk; at the threshold it does not", function()
		expect.truthy(PickupRules.cancelledByInput(0.11, 0.1))
		expect.falsy(PickupRules.cancelledByInput(0.1, 0.1))
		expect.falsy(PickupRules.cancelledByInput(0, 0.1))
	end)

	t.test("the walk times out exactly at the timeout", function()
		expect.falsy(PickupRules.timedOut(10, 24.99, 15))
		expect.truthy(PickupRules.timedOut(10, 25, 15))
	end)

	t.test("label visibility includes the edge", function()
		expect.truthy(PickupRules.labelVisible(Vector3.zero, Vector3.new(60, 0, 0), 60))
		expect.falsy(PickupRules.labelVisible(Vector3.zero, Vector3.new(60.1, 0, 0), 60))
	end)

	t.describe("autoCollectIds", function()
		local positions = {
			[3] = Vector3.new(6, 0, 0), -- na borda
			[1] = Vector3.new(1, 9, 0),
			[2] = Vector3.new(6.01, 0, 0), -- fora
			[7] = Vector3.new(0, 0, -2),
		}

		t.test("returns the ids in range in ascending order", function()
			expect.deepEqual(PickupRules.autoCollectIds(Vector3.zero, positions, 6, {}, 0, 1, 10), { 1, 3, 7 })
		end)

		t.test("respects the limit, zero and negative included", function()
			expect.deepEqual(PickupRules.autoCollectIds(Vector3.zero, positions, 6, {}, 0, 1, 2), { 1, 3 })
			expect.deepEqual(PickupRules.autoCollectIds(Vector3.zero, positions, 6, {}, 0, 1, 0), {})
			expect.deepEqual(PickupRules.autoCollectIds(Vector3.zero, positions, 6, {}, 0, 1, -1), {})
		end)

		t.test("a pending request waits exactly retryAfter before asking again", function()
			local requestedAt = { [1] = 10 }
			expect.deepEqual(
				PickupRules.autoCollectIds(Vector3.zero, positions, 6, requestedAt, 10.99, 1, 10),
				{ 3, 7 }
			)
			expect.deepEqual(
				PickupRules.autoCollectIds(Vector3.zero, positions, 6, requestedAt, 11, 1, 10),
				{ 1, 3, 7 }
			)
		end)

		t.test("nothing on the ground gives nothing", function()
			expect.deepEqual(PickupRules.autoCollectIds(Vector3.zero, {}, 6, {}, 0, 1, 10), {})
		end)

		-- A coleta automática sozinha nunca estoura o rate limit do PickupLoot (e sobra para o clique).
		t.test("the auto pickup rate stays below the PickupLoot rate limit", function()
			local limit = Remotes.defs.PickupLoot.rateLimit :: Remotes.RateLimit
			local perSecond = 1 / Constants.AUTO_PICKUP_INTERVAL
			expect.truthy(perSecond < limit.count / limit.window)
			expect.truthy(Constants.AUTO_PICKUP_RETRY > Constants.AUTO_PICKUP_INTERVAL)
		end)
	end)
end
