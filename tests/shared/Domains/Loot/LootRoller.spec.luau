--!strict
-- Quantos drops e de que raridade um monstro dá a um jogador (RNG por seed).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LootRoller = require(ReplicatedStorage.Shared.Domains.Loot.LootRoller)
local LootTables = require(ReplicatedStorage.Shared.Domains.Loot.Data.LootTables)

local function config(sources: any, weights: any?): LootTables.LootTablesConfig
	return {
		sources = sources,
		rarityWeights = weights or LootTables.rarityWeights,
		entryKinds = { "Item" },
		scatter = LootTables.scatter,
	}
end

local function countRares(drops: { LootRoller.Drop }): number
	local count = 0
	for _, drop in drops do
		if drop.rarity == "Rare" then
			count += 1
		end
	end
	return count
end

return function(t: any)
	local expect = t.expect

	-- Normal: 0 ou 1 drop; em muitas seeds aparecem os dois casos.
	t.test("Normal monsters drop 0 or 1 item", function()
		local zero, one = 0, 0
		for seed = 1, 300 do
			local drops = LootRoller.roll({ sourceKind = "Normal", itemLevel = 3 }, Random.new(seed))
			expect.truthy(#drops <= 1)
			if #drops == 0 then
				zero += 1
			else
				one += 1
			end
		end
		expect.truthy(zero > 0 and one > 0)
	end)

	-- Rare: sempre 2–3.
	t.test("Rare monsters drop 2 or 3 items", function()
		for seed = 1, 200 do
			local count = #LootRoller.roll({ sourceKind = "Rare", itemLevel = 3 }, Random.new(seed))
			expect.truthy(count >= 2 and count <= 3)
		end
	end)

	-- Chefe: sempre 5, com pelo menos 1 Rare em toda seed.
	t.test("the Boss always drops 5 items with at least one Rare", function()
		for seed = 1, 300 do
			local drops = LootRoller.roll({ sourceKind = "Boss", itemLevel = 3 }, Random.new(seed))
			expect.equal(#drops, 5)
			expect.truthy(countRares(drops) >= 1)
		end
	end)

	-- Garantia com pesos que nunca dão Rare: promove só o necessário, a partir do primeiro.
	t.test("the Rare guarantee promotes only what is needed", function()
		local tables = config(
			{ Boss = { dropChance = 1, minCount = 4, maxCount = 4, minRare = 2 } },
			{ { id = "Normal", weight = 1 } }
		)
		local drops = LootRoller.roll({ sourceKind = "Boss", itemLevel = 1 }, Random.new(1), tables)
		expect.deepEqual(
			{ drops[1].rarity, drops[2].rarity, drops[3].rarity, drops[4].rarity },
			{ "Rare", "Rare", "Normal", "Normal" }
		)
	end)

	-- Mesma seed, mesmo resultado; drops levam tipo Item e o nível do item (≥ 1, inteiro).
	t.test("the same seed gives the same drops with item level", function()
		local a = LootRoller.roll({ sourceKind = "Rare", itemLevel = 7 }, Random.new(99))
		local b = LootRoller.roll({ sourceKind = "Rare", itemLevel = 7 }, Random.new(99))
		expect.deepEqual(a, b)
		expect.equal(a[1].kind, "Item")
		expect.equal(a[1].itemLevel, 7)
		local low = LootRoller.roll({ sourceKind = "Boss", itemLevel = 0 }, Random.new(1))
		expect.equal(low[1].itemLevel, 1)
	end)

	-- Pesos 55/35/10: em muitas rolagens as três raridades aparecem, Normal a mais comum.
	t.test("rarity weights shape the distribution", function()
		local counts = { Normal = 0, Magic = 0, Rare = 0 }
		local rng = Random.new(7)
		for _ = 1, 400 do
			for _, drop in LootRoller.roll({ sourceKind = "Rare", itemLevel = 1 }, rng) do
				counts[drop.rarity] += 1
			end
		end
		expect.truthy(counts.Rare > 0)
		expect.truthy(counts.Normal > counts.Magic and counts.Magic > counts.Rare)
	end)

	-- Fonte desconhecida ou chance 0: nada.
	t.test("unknown sources and zero chance drop nothing", function()
		expect.deepEqual(LootRoller.roll({ sourceKind = "Nope", itemLevel = 1 }, Random.new(1)), {})
		local tables = config({ Normal = { dropChance = 0, minCount = 1, maxCount = 1, minRare = 0 } })
		for seed = 1, 50 do
			expect.deepEqual(LootRoller.roll({ sourceKind = "Normal", itemLevel = 1 }, Random.new(seed), tables), {})
		end
	end)
end
