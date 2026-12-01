--!strict
-- Invariantes das tabelas de loot (§9.11).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LootTables = require(ReplicatedStorage.Shared.Domains.Loot.Data.LootTables)
local Rarities = require(ReplicatedStorage.Shared.Domains.Items.Data.Rarities)

return function(t: any)
	local expect = t.expect

	-- As 3 fontes do MVP existem com os valores decididos (Q14).
	t.test("MVP sources have the decided drop counts", function()
		local normal, rare, boss = LootTables.sources.Normal, LootTables.sources.Rare, LootTables.sources.Boss
		expect.near(normal.dropChance, 0.4)
		expect.equal(normal.maxCount, 1)
		expect.equal(rare.minCount, 2)
		expect.equal(rare.maxCount, 3)
		expect.equal(boss.minCount, 5)
		expect.equal(boss.minRare, 1)
	end)

	-- Chance em 0–1; contagens inteiras ≥ 0 com min ≤ max; garantia de Rare cabe na contagem.
	t.test("sources are in valid ranges", function()
		for id, source in LootTables.sources do
			local ok, err = pcall(function()
				expect.truthy(source.dropChance >= 0 and source.dropChance <= 1)
				expect.truthy(source.minCount >= 0)
				expect.truthy(source.minCount <= source.maxCount)
				expect.equal(source.minCount, math.floor(source.minCount))
				expect.equal(source.maxCount, math.floor(source.maxCount))
				expect.truthy(source.minRare >= 0 and source.minRare <= source.minCount)
			end)
			if not ok then
				error(`{id}: {err}`)
			end
		end
	end)

	-- Pesos > 0 e só raridades conhecidas, sem repetir (55/35/10).
	t.test("rarity weights are positive and known", function()
		local seen = {}
		for _, entry in LootTables.rarityWeights do
			expect.truthy(entry.weight > 0)
			expect.truthy(Rarities[entry.id])
			expect.falsy(seen[entry.id])
			seen[entry.id] = true
		end
		expect.truthy(seen.Rare)
	end)

	-- Só `Item` dropa por enquanto; espalhamento com valores positivos.
	t.test("entry kinds and scatter are valid", function()
		expect.deepEqual(LootTables.entryKinds, { "Item" })
		expect.truthy(LootTables.scatter.minRadius > 0)
		expect.truthy(LootTables.scatter.spacing > 0)
	end)
end
