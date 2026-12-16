--!strict
-- Sorteio de raridade e mods (RNG injetado).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MonsterMods = require(ReplicatedStorage.Shared.Domains.World.Data.MonsterMods)
local MonsterRarity = require(ReplicatedStorage.Shared.Domains.World.Data.MonsterRarity)
local MonsterRoller = require(ReplicatedStorage.Shared.Domains.World.MonsterRoller)

local NORMAL_DEF: any = { behavior = "Melee" }
local BOSS_DEF: any = { behavior = "Boss" }

return function(t: any)
	local expect = t.expect

	-- Mesma seed, mesmo resultado.
	t.test("is deterministic for a seed", function()
		for seed = 1, 20 do
			local a = MonsterRoller.roll(Random.new(seed), NORMAL_DEF, 0.5)
			local b = MonsterRoller.roll(Random.new(seed), NORMAL_DEF, 0.5)
			expect.deepEqual(a, b)
		end
	end)

	-- Chance 0 = sempre Normal sem mods; chance 1 = sempre Raro.
	t.test("chance 0 is always Normal and chance 1 always Rare", function()
		for seed = 1, 50 do
			local normal = MonsterRoller.roll(Random.new(seed), NORMAL_DEF, 0)
			expect.equal(normal.rarity, MonsterRarity.NORMAL)
			expect.equal(#normal.mods, 0)
			expect.equal(MonsterRoller.roll(Random.new(seed), NORMAL_DEF, 1).rarity, MonsterRarity.RARE)
		end
	end)

	-- Raro tem exatamente modCount mods, distintos e existentes.
	t.test("Rare gets exactly modCount distinct, existing mods", function()
		local count = MonsterRarity.defs[MonsterRarity.RARE].modCount
		for seed = 1, 100 do
			local roll = MonsterRoller.roll(Random.new(seed), NORMAL_DEF, 1)
			expect.equal(#roll.mods, count)
			local seen: { [string]: boolean } = {}
			for _, id in roll.mods do
				expect.truthy(MonsterMods[id])
				expect.falsy(seen[id])
				seen[id] = true
			end
		end
	end)

	-- Chefe nunca é raro.
	t.test("a boss is never rare", function()
		for seed = 1, 50 do
			expect.equal(MonsterRoller.roll(Random.new(seed), BOSS_DEF, 1).rarity, MonsterRarity.NORMAL)
		end
	end)

	-- Pedir mais mods do que existem devolve todos, sem repetir; zero ou negativo, nenhum.
	t.test("rollMods caps at the pool size and handles zero or negative", function()
		local all = MonsterRoller.rollMods(Random.new(1), 99)
		expect.equal(#all, #MonsterRoller.MOD_IDS)
		expect.equal(#MonsterRoller.rollMods(Random.new(1), 0), 0)
		expect.equal(#MonsterRoller.rollMods(Random.new(1), -3), 0)
	end)

	-- Chance de 20% dá perto de 20% de raros (sanidade da comparação com NextNumber).
	t.test("the rare rate follows the chance", function()
		local rng = Random.new(42)
		local rares = 0
		for _ = 1, 2000 do
			if MonsterRoller.roll(rng, NORMAL_DEF, 0.2).rarity == MonsterRarity.RARE then
				rares += 1
			end
		end
		expect.truthy(rares > 300 and rares < 500)
	end)

	t.describe("elemental mods", function()
		-- Os mods elementais saem do pool comum: sem chance elemental, nunca aparecem.
		t.test("without an elemental chance, no elemental mod is ever rolled", function()
			for seed = 1, 200 do
				for _, id in MonsterRoller.rollMods(Random.new(seed), 4) do
					expect.falsy(table.find(MonsterRoller.ELEMENTAL_IDS, id))
				end
			end
		end)

		t.test("with chance 1 every roll has exactly one elemental mod", function()
			for seed = 1, 100 do
				local mods = MonsterRoller.rollMods(Random.new(seed), 2, 1)
				local elemental = 0
				for _, id in mods do
					if table.find(MonsterRoller.ELEMENTAL_IDS, id) then
						elemental += 1
					end
				end
				expect.equal(elemental, 1)
				expect.equal(#mods, 2)
			end
		end)

		-- No máximo um, mesmo pedindo todas as vagas.
		t.test("never more than one elemental mod, and no repeats", function()
			for seed = 1, 100 do
				local mods = MonsterRoller.rollMods(Random.new(seed), 99, 1)
				local seen: { [string]: boolean } = {}
				local elemental = 0
				for _, id in mods do
					expect.falsy(seen[id])
					seen[id] = true
					if table.find(MonsterRoller.ELEMENTAL_IDS, id) then
						elemental += 1
					end
				end
				expect.equal(elemental, 1)
			end
		end)

		t.test("the chance is respected on average and 0 never rolls one", function()
			local hits = 0
			for seed = 1, 1000 do
				for _, id in MonsterRoller.rollMods(Random.new(seed), 2, 0.5) do
					if table.find(MonsterRoller.ELEMENTAL_IDS, id) then
						hits += 1
					end
				end
				for _, id in MonsterRoller.rollMods(Random.new(seed), 2, 0) do
					expect.falsy(table.find(MonsterRoller.ELEMENTAL_IDS, id))
				end
			end
			expect.truthy(hits > 400 and hits < 600)
		end)

		t.test("zero slots roll nothing even with chance 1; every elemental can come up", function()
			expect.equal(#MonsterRoller.rollMods(Random.new(1), 0, 1), 0)
			local seen: { [string]: boolean } = {}
			for seed = 1, 200 do
				for _, id in MonsterRoller.rollMods(Random.new(seed), 1, 1) do
					seen[id] = true
				end
			end
			for _, id in MonsterRoller.ELEMENTAL_IDS do
				expect.truthy(seen[id])
			end
		end)

		t.test("a rare monster takes the elemental chance of its area; a normal one never has a mod", function()
			local roll = MonsterRoller.roll(Random.new(3), NORMAL_DEF, 1, 1)
			expect.equal(roll.rarity, MonsterRarity.RARE)
			local elemental = 0
			for _, id in roll.mods do
				if table.find(MonsterRoller.ELEMENTAL_IDS, id) then
					elemental += 1
				end
			end
			expect.equal(elemental, 1)
			expect.equal(#MonsterRoller.roll(Random.new(3), NORMAL_DEF, 0, 1).mods, 0)
		end)
	end)
end
