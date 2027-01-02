--!strict
-- Monstros de um mapa gerado: liberação por nível, níveis, salas de baú e salas sem pacote.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local BuildRules = require(ReplicatedStorage.Shared.Domains.World.BuildRules)
local LayoutRules = require(ReplicatedStorage.Shared.Domains.World.LayoutRules)
local PopulationRules = require(ReplicatedStorage.Shared.Domains.World.PopulationRules)
local Monsters = require(ReplicatedStorage.Shared.Domains.World.Data.Monsters)
local Themes = require(ReplicatedStorage.Shared.Domains.World.Data.Themes)

local DOJO = Themes.defs.Dojo
local LEVELS: PopulationRules.MonsterLevels = {
	Grunt = {},
	Spitter = { minLevel = 5 },
	Skitter = {},
	Colossus = {},
}

local function populate(seed: number, level: number, monsters: PopulationRules.MonsterLevels?)
	local rng = Random.new(seed) :: any
	local layout = LayoutRules.generate(rng, DOJO.layout)
	return layout, PopulationRules.populate(rng, layout, DOJO, level, monsters)
end

local function uses(area: any, id: string): boolean
	for _, pack in area.packs do
		for _, entry in pack.monsters do
			if entry.id == id then
				return true
			end
		end
	end
	return false
end

return function(t: any)
	local expect = t.expect

	t.describe("populate", function()
		t.test("a monster appears only from its minimum level", function()
			local seen = false
			for seed = 1, 50 do
				local _, low = populate(seed, 4, LEVELS)
				expect.falsy(uses(low.area, "Spitter"))
				local _, high = populate(seed, 5, LEVELS)
				seen = seen or uses(high.area, "Spitter")
			end
			expect.truthy(seen)
		end)

		t.test("errors when no boss is unlocked", function()
			expect.throws(function()
				populate(1, 1, { Grunt = {}, Skitter = {}, Colossus = { minLevel = 10 } })
			end, "chefe")
		end)

		t.test("every theme has a pack and a boss at level 1, using real monsters", function()
			for _, theme in Themes.defs do
				expect.truthy(#PopulationRules.eligiblePacks(theme, 1, Monsters :: any) > 0)
				expect.truthy(#PopulationRules.eligibleBosses(theme, 1, Monsters :: any) > 0)
				for _, pack in theme.packs do
					for _, entry in pack do
						expect.truthy(Monsters[entry.id])
						expect.truthy(Monsters[entry.id].behavior ~= "Boss")
					end
				end
				for _, id in theme.bosses do
					expect.equal(Monsters[id].behavior, "Boss")
				end
			end
		end)

		t.test("rules of rooms, levels and chests hold on many maps", function()
			for seed = 1, 200 do
				local layout, population = populate(seed, 10)
				local build = BuildRules.build(layout, DOJO.cellSize)
				local area = population.area
				expect.truthy(#population.markers >= 5)
				expect.equal(area.boss and area.boss.levelOffset, 2)
				local chestPacks = 0
				for _, marker in population.markers do
					local pack = area.packs[marker.id]
					expect.truthy(pack)
					expect.truthy(pack.levelOffset == 0 or pack.levelOffset == 1)
					expect.equal(pack.respawnDelay, math.huge)
					expect.equal(marker.chest, pack.minRare ~= nil)
					if pack.minRare then
						chestPacks += 1
						expect.equal(pack.rareChance, DOJO.chestRareChance)
					end
					for index in build.checkpointCells do
						local center = BuildRules.center(layout.cells[index], DOJO.cellSize)
						local dx, dz = marker.x - center.x, marker.z - center.z
						expect.truthy(math.max(math.abs(dx), math.abs(dz)) > DOJO.cellSize / 2)
					end
				end
				local chests = 0
				for _, cell in layout.cells do
					if cell.kind == "Chest" then
						chests += 1
					end
				end
				expect.equal(chestPacks, chests)
			end
		end)

		t.test("the same seed gives the same monsters", function()
			local _, first = populate(9, 3)
			local _, second = populate(9, 3)
			expect.deepEqual(first, second)
		end)
	end)
end
