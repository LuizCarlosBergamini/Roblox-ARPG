--!strict
-- Caminhada automática até o item (regras do cliente).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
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
end
