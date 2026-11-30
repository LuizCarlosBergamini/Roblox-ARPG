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
end
