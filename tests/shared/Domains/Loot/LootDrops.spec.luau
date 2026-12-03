--!strict
-- Do monstro morto aos itens de cada jogador (seed por jogador, uid injetado).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LootDrops = require(ReplicatedStorage.Shared.Domains.Loot.LootDrops)

local function counter(): () -> string
	local n = 0
	return function()
		n += 1
		return `uid{n}`
	end
end

return function(t: any)
	local expect = t.expect

	t.test("sourceKind: boss wins, then non-Normal rarity, then Normal", function()
		expect.equal(LootDrops.sourceKind(true, "Normal"), "Boss")
		expect.equal(LootDrops.sourceKind(true, "Rare"), "Boss")
		expect.equal(LootDrops.sourceKind(false, "Rare"), "Rare")
		expect.equal(LootDrops.sourceKind(false, "Normal"), "Normal")
	end)

	t.test("the boss always gives 5 items with at least one Rare", function()
		for seed = 1, 30 do
			local items = LootDrops.build("Boss", 10, seed, counter())
			expect.equal(#items, 5)
			local rares = 0
			for _, item in items do
				if item.rarity == "Rare" then
					rares += 1
				end
			end
			expect.truthy(rares >= 1)
		end
	end)

	t.test("the same seed gives the same items; uids come from the injected function", function()
		local a = LootDrops.build("Boss", 10, 99, counter())
		local b = LootDrops.build("Boss", 10, 99, counter())
		expect.deepEqual(a, b)
		expect.equal(a[1].uid, "uid1")
		expect.equal(a[5].uid, "uid5")
	end)

	t.test("different seeds give independent rolls", function()
		local a = LootDrops.build("Boss", 10, 1, counter())
		local b = LootDrops.build("Boss", 10, 2, counter())
		local same = true
		for i = 1, 5 do
			if a[i].seed ~= b[i].seed then
				same = false
			end
		end
		expect.falsy(same)
	end)

	t.test("items carry the monster level and unknown sources give nothing", function()
		for _, item in LootDrops.build("Rare", 7, 5, counter()) do
			expect.equal(item.itemLevel, 7)
		end
		expect.equal(#LootDrops.build("Nope", 7, 5, counter()), 0)
	end)

	-- Shards saem junto, depois dos itens: o chefe dá 3–5; mesma seed, mesmos shards.
	t.test("shards come with the items and follow the seed", function()
		for seed = 1, 20 do
			local _, shards = LootDrops.build("Boss", 10, seed, counter())
			expect.truthy(#shards >= 3 and #shards <= 5)
		end
		local _, a = LootDrops.build("Boss", 10, 7, counter())
		local _, b = LootDrops.build("Boss", 10, 7, counter())
		expect.deepEqual(a, b)
		local _, none = LootDrops.build("Nope", 10, 7, counter())
		expect.equal(#none, 0)
	end)
end
