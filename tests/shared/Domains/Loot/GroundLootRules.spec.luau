--!strict
-- Loot no chão: expiração, dono e alcance do pegar.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GroundLootRules = require(ReplicatedStorage.Shared.Domains.Loot.GroundLootRules)

return function(t: any)
	local expect = t.expect

	t.test("an item expires exactly at expiresAt, not before", function()
		expect.falsy(GroundLootRules.expired(100, 99.999))
		expect.truthy(GroundLootRules.expired(100, 100))
		expect.truthy(GroundLootRules.expired(100, 500))
	end)

	t.test("only the owner passes the owner check", function()
		expect.truthy(GroundLootRules.isOwner(7, 7))
		expect.falsy(GroundLootRules.isOwner(7, 8))
	end)

	t.test("range ignores height and includes the edge (radius + tolerance)", function()
		local drop = Vector3.new(0, 0, 0)
		expect.truthy(GroundLootRules.inRange(Vector3.new(10, 50, 0), drop, 6, 4))
		expect.falsy(GroundLootRules.inRange(Vector3.new(10.01, 0, 0), drop, 6, 4))
		expect.truthy(GroundLootRules.inRange(drop, drop, 0, 0))
	end)

	t.test("a negative tolerance counts as zero", function()
		expect.truthy(GroundLootRules.inRange(Vector3.new(6, 0, 0), Vector3.zero, 6, -3))
		expect.falsy(GroundLootRules.inRange(Vector3.new(6.5, 0, 0), Vector3.zero, 6, -3))
	end)

	t.test("expiredIds lists only expired entries, sorted; empty map gives empty list", function()
		local entries = {
			[3] = 10,
			[1] = 5,
			[2] = 20,
		}
		expect.deepEqual(GroundLootRules.expiredIds(entries, 10), { 1, 3 })
		expect.deepEqual(GroundLootRules.expiredIds(entries, 4), {})
		expect.deepEqual(GroundLootRules.expiredIds({}, 1000), {})
	end)
end
