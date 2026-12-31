--!strict
-- Quantos drops e de que raridade um monstro dá a um jogador (RNG por seed).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Affixes = require(ReplicatedStorage.Shared.Domains.Items.Data.Affixes)
local ItemTypes = require(ReplicatedStorage.Shared.Domains.Items.ItemTypes)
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

	-- Rare: sempre 1–2.
	t.test("Rare monsters drop 1 or 2 items", function()
		for seed = 1, 200 do
			local count = #LootRoller.roll({ sourceKind = "Rare", itemLevel = 3 }, Random.new(seed))
			expect.truthy(count >= 1 and count <= 2)
		end
	end)

	-- Chefe: sempre 4, sem Rare garantido.
	t.test("the Boss always drops 4 items, with no guaranteed Rare", function()
		local without = 0
		for seed = 1, 300 do
			local drops = LootRoller.roll({ sourceKind = "Boss", itemLevel = 3 }, Random.new(seed))
			expect.equal(#drops, 4)
			without += if countRares(drops) == 0 then 1 else 0
		end
		expect.truthy(without > 250)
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

	-- Pesos 73,9/25/1,1: em muitas rolagens as três raridades aparecem, Normal a mais comum.
	t.test("rarity weights shape the distribution", function()
		local counts = { Normal = 0, Magic = 0, Rare = 0 }
		local rng = Random.new(7)
		for _ = 1, 2000 do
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

	t.describe("rarityWeights", function()
		local function weightsAt(level: number): { [string]: number }
			local result = {}
			for _, entry in LootRoller.rarityWeights(level) do
				result[entry.id] = entry.weight
			end
			return result
		end

		t.test("level 1 (or below) uses the base weights", function()
			for _, level in { -3, 0, 1 } do
				local w = weightsAt(level)
				expect.near(w.Normal, 73.9)
				expect.equal(w.Magic, 25)
				expect.near(w.Rare, 1.1)
			end
		end)

		-- O que o Rare ganha sai do Normal, e o teto segura.
		t.test("Rare grows with level at the expense of Normal, up to the cap", function()
			local w = weightsAt(11)
			expect.near(w.Rare, 2.35)
			expect.near(w.Normal, 72.65)
			expect.equal(w.Magic, 25)
			local capped = weightsAt(1000)
			expect.near(capped.Rare, 13.5)
			expect.near(capped.Normal, 61.5)
		end)

		t.test("tables without scaling keep their weights", function()
			local tables = config({})
			expect.equal(LootRoller.rarityWeights(50, tables), tables.rarityWeights)
		end)
	end)

	t.describe("rollShards", function()
		local function affix(id: string, weight: number): ItemTypes.AffixDef
			return {
				id = id,
				slotType = "Prefix",
				stat = "Damage",
				kind = "Flat",
				allowedSlots = { "Weapon" },
				weight = weight,
				displayKey = "x",
				tiers = { { min = 1, max = 2, levelReq = 1 } },
			}
		end

		local function shardTables(chance: number, minCount: number, maxCount: number): LootTables.LootTablesConfig
			return config({
				Normal = {
					dropChance = 0,
					minCount = 1,
					maxCount = 1,
					minRare = 0,
					shards = { chance = chance, minCount = minCount, maxCount = maxCount },
				},
			})
		end

		-- Chefe: sempre 3 a 5 shards de 1, de affixes conhecidos; nas seeds aparecem as 3 quantidades.
		t.test("the Boss always drops 3 to 5 single shards of known affixes", function()
			local seen: { [number]: boolean } = {}
			for seed = 1, 80 do
				local shards = LootRoller.rollShards("Boss", Random.new(seed))
				expect.truthy(#shards >= 3 and #shards <= 5)
				seen[#shards] = true
				for _, shard in shards do
					expect.equal(shard.amount, 1)
					expect.truthy(Affixes[shard.affixId] ~= nil)
				end
			end
			expect.truthy(seen[3] and seen[4] and seen[5])
		end)

		-- Normal: 0 ou 1 shard, a chance de 15% aparece perto disso em muitas seeds.
		t.test("Normal monsters drop 0 or 1 shard about 15% of the time", function()
			local hits = 0
			for seed = 1, 2000 do
				local count = #LootRoller.rollShards("Normal", Random.new(seed))
				expect.truthy(count <= 1)
				hits += count
			end
			expect.truthy(hits > 200 and hits < 400)
		end)

		-- Fonte desconhecida, sem `shards`, chance 0 ou sem affix de peso > 0: nada.
		t.test("unknown sources, no shard data, zero chance and an empty pool give nothing", function()
			expect.deepEqual(LootRoller.rollShards("Nope", Random.new(1)), {})
			local noShards = config({ Normal = { dropChance = 1, minCount = 1, maxCount = 1, minRare = 0 } })
			expect.deepEqual(LootRoller.rollShards("Normal", Random.new(1), noShards), {})
			for seed = 1, 30 do
				expect.deepEqual(LootRoller.rollShards("Normal", Random.new(seed), shardTables(0, 1, 1)), {})
			end
			local zeroWeight = { A = affix("A", 0) }
			expect.deepEqual(LootRoller.rollShards("Normal", Random.new(1), shardTables(1, 2, 2), zeroWeight), {})
			expect.deepEqual(LootRoller.rollShards("Normal", Random.new(1), shardTables(1, 2, 2), {}), {})
		end)

		-- O peso decide o affix: peso 0 nunca sai; 3:1 sai perto de 75%.
		t.test("affix weights shape which shard drops", function()
			local defs = { A = affix("A", 3), B = affix("B", 1), Z = affix("Z", 0) }
			local counts: { [string]: number } = { A = 0, B = 0, Z = 0 }
			for seed = 1, 400 do
				for _, shard in LootRoller.rollShards("Normal", Random.new(seed), shardTables(1, 1, 1), defs) do
					counts[shard.affixId] += 1
				end
			end
			expect.equal(counts.Z, 0)
			expect.truthy(counts.A > 250 and counts.A < 350)
		end)

		t.test("the same seed gives the same shards", function()
			expect.deepEqual(
				LootRoller.rollShards("Boss", Random.new(42)),
				LootRoller.rollShards("Boss", Random.new(42))
			)
		end)
	end)
end
