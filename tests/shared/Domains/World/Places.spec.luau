--!strict
-- Invariantes dos places e dos ajustes de viagem.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Places = require(ReplicatedStorage.Shared.Domains.World.Data.Places)
local ptBR: { [string]: string } = require(ReplicatedStorage.Shared.Core.Strings["pt-BR"]) :: any

return function(t: any)
	local expect = t.expect

	t.test("every place has its own id and a localized name", function()
		local seen: { [number]: string } = {}
		for name, def in Places.defs do
			expect.truthy(def.placeId > 0 and def.placeId % 1 == 0)
			expect.equal(seen[def.placeId], nil)
			seen[def.placeId] = name
			expect.truthy(ptBR[def.displayNameKey])
		end
	end)

	t.test("the hub and the first act exist", function()
		expect.truthy(Places.defs.Hub)
		expect.truthy(Places.defs.Act1)
	end)

	t.test("travel settings are sane", function()
		local travel = Places.Travel
		expect.truthy(travel.maxAttempts >= 1)
		expect.truthy(travel.retryDelay > 0)
		expect.truthy(travel.floodDelay > travel.retryDelay)
		expect.truthy(travel.pendingTimeout > 0)
		expect.truthy(travel.failureCooldown >= 0)
		expect.truthy(travel.distanceSlack >= 0)
	end)
end
