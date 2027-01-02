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
		expect.near(normal.dropChance, 0.25)
		expect.equal(normal.maxCount, 1)
		expect.equal(rare.minCount, 1)
		expect.equal(rare.maxCount, 2)
		expect.equal(boss.minCount, 4)
		expect.equal(boss.minRare, 0)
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

	-- Pesos > 0 e só raridades conhecidas, sem repetir (73,9/25/1,1 no nível 1).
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

	-- Item bom é raro: Rare começa baixo, cresce com o nível e nunca passa do teto.
	t.test("Rare is scarce and grows slowly", function()
		local scaling = LootTables.rareScaling :: LootTables.RareScaling
		expect.near(scaling.perLevel, 0.125)
		expect.near(scaling.cap, 13.5)
	end)

	-- Baú: itens a mais, nunca um Rare garantido (senão quebra a meta por partida).
	t.test("chests give extra items with no guaranteed Rare", function()
		local chest = LootTables.sources.Chest
		expect.equal(chest.minCount, 2)
		expect.equal(chest.maxCount, 2)
		expect.equal(chest.minRare, 0)
	end)

	-- Shards: normal ~15% de 1, raro sempre 1–2, chefe 3–5 (plano dos dias 11–12).
	t.test("MVP sources have the decided shard drops", function()
		local normal = LootTables.sources.Normal.shards :: LootTables.ShardDropDef
		local rare = LootTables.sources.Rare.shards :: LootTables.ShardDropDef
		local boss = LootTables.sources.Boss.shards :: LootTables.ShardDropDef
		expect.near(normal.chance, 0.15)
		expect.equal(normal.maxCount, 1)
		expect.equal(rare.chance, 1)
		expect.equal(boss.minCount, 3)
		expect.equal(boss.maxCount, 5)
	end)

	-- Chance em 0–1 e contagens inteiras ≥ 1 com min ≤ max.
	t.test("shard drops are in valid ranges", function()
		for id, source in LootTables.sources do
			local shards = source.shards
			if shards then
				local ok, err = pcall(function()
					expect.truthy(shards.chance >= 0 and shards.chance <= 1)
					expect.truthy(shards.minCount >= 1 and shards.minCount <= shards.maxCount)
					expect.equal(shards.minCount, math.floor(shards.minCount))
					expect.equal(shards.maxCount, math.floor(shards.maxCount))
				end)
				if not ok then
					error(`{id}: {err}`)
				end
			end
		end
	end)

	-- Itens e shards dropam; espalhamento com valores positivos.
	t.test("entry kinds and scatter are valid", function()
		expect.deepEqual(LootTables.entryKinds, { "Item", "Shard" })
		expect.truthy(LootTables.scatter.minRadius > 0)
		expect.truthy(LootTables.scatter.spacing > 0)
	end)
end
