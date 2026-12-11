--!strict
-- Lista de coletas: agrupa a mesma chave, renova o tempo, corta no máximo, expira na borda.
local StarterPlayer = game:GetService("StarterPlayer")
local PickupFeed = require(StarterPlayer.StarterPlayerScripts.Client.Domains.Loot.PickupFeed)

local function keys(feed: PickupFeed.Feed): { string }
	local result: { string } = {}
	for _, line in feed.lines do
		table.insert(result, `{line.key}x{line.amount}`)
	end
	return result
end

return function(t: any)
	local expect = t.expect

	t.test("the same key sums into one line and moves to the bottom", function()
		local feed = PickupFeed.new()
		PickupFeed.push(feed, "Armor", 1, 0, 3, 5)
		PickupFeed.push(feed, "Crit", 1, 0, 3, 5)
		PickupFeed.push(feed, "Armor", 2, 1, 3, 5)
		expect.deepEqual(keys(feed), { "Critx1", "Armorx3" })
		expect.equal(feed.lines[2].expiresAt, 4)
	end)

	t.test("never shows more than max lines; the oldest go first", function()
		local feed = PickupFeed.new()
		for index = 1, 8 do
			PickupFeed.push(feed, `K{index}`, 1, 0, 3, 3)
		end
		expect.deepEqual(keys(feed), { "K6x1", "K7x1", "K8x1" })
	end)

	t.test("a max below one still keeps the newest line", function()
		local feed = PickupFeed.new()
		PickupFeed.push(feed, "A", 1, 0, 3, 0)
		PickupFeed.push(feed, "B", 1, 0, 3, 0)
		expect.deepEqual(keys(feed), { "Bx1" })
	end)

	t.test("lines expire exactly at expiresAt, and an expired key starts over", function()
		local feed = PickupFeed.new()
		PickupFeed.push(feed, "A", 2, 0, 3, 5)
		expect.falsy(PickupFeed.expire(feed, 2.99))
		expect.truthy(PickupFeed.expire(feed, 3))
		expect.equal(#feed.lines, 0)
		PickupFeed.push(feed, "A", 1, 5, 3, 5)
		expect.deepEqual(keys(feed), { "Ax1" })
	end)
end
