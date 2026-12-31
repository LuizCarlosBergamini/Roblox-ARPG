--!strict
-- Posições das peças e marcadores de um mapa gerado.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local BuildRules = require(ReplicatedStorage.Shared.Domains.World.BuildRules)
local LayoutRules = require(ReplicatedStorage.Shared.Domains.World.LayoutRules)
local Themes = require(ReplicatedStorage.Shared.Domains.World.Data.Themes)

local DOJO = Themes.defs.Dojo

-- Entrada em (0,0), uma sala ao norte e o chefe ao norte dela.
local LINE: LayoutRules.Layout = {
	cells = {
		{ x = 0, z = 0, size = 1, kind = "Entrance" },
		{ x = 0, z = -1, size = 1, kind = "Path" },
		{ x = 0, z = -3, size = 2, kind = "Boss" },
	},
	links = {
		{ from = 1, to = 2, x = 0, z = 0, side = "N" },
		{ from = 2, to = 3, x = 0, z = -1, side = "N" },
	},
	mainPath = { 1, 2, 3 },
	bossIndex = 3,
	fallback = false,
}

return function(t: any)
	local expect = t.expect

	t.describe("build", function()
		t.test("one floor per grid square", function()
			local floors = 0
			for _, piece in BuildRules.build(LINE, 64).pieces do
				if piece.template == "Floor" then
					floors += 1
				end
			end
			expect.equal(floors, 6)
		end)

		t.test("the gate sits on the boss passage, with the entrance outside and the boss inside", function()
			local build = BuildRules.build(LINE, 64)
			expect.deepEqual(build.gate, { x = 0, z = -96, yaw = 0 })
			expect.deepEqual(build.arenaEntrance, { x = 0, z = -80 })
			expect.deepEqual(build.arena, { x = 32, z = -160, sizeX = 120, sizeZ = 120 })
			expect.truthy(build.bossSpawn.z < build.arena.z)
		end)

		t.test("checkpoints at the entrance and before the boss, without repeating a room", function()
			local build = BuildRules.build(LINE, 64)
			expect.equal(#build.checkpoints, 2)
			expect.truthy(build.checkpointCells[1])
			expect.truthy(build.checkpointCells[2])
		end)

		t.test("a doorway keeps only the two end modules and no wall stands in it", function()
			local build = BuildRules.build(LINE, 64)
			local onPassage = {}
			for _, piece in build.pieces do
				if piece.template ~= "Floor" and piece.z == -32 and piece.yaw == 0 then
					table.insert(onPassage, piece.x)
				end
			end
			table.sort(onPassage)
			expect.deepEqual(onPassage, { -24, 24 })
		end)

		t.test("no two walls share a spot, and every map has a gate inside its bounds", function()
			for seed = 1, 200 do
				local layout = LayoutRules.generate(Random.new(seed) :: any, DOJO.layout)
				local build = BuildRules.build(layout, DOJO.cellSize)
				local taken: { [string]: true } = {}
				for _, piece in build.pieces do
					local spot = `{piece.template == "Floor"},{piece.x},{piece.z},{piece.yaw}`
					expect.falsy(taken[spot])
					taken[spot] = true
				end
				expect.truthy(math.abs(build.gate.x - build.bounds.x) <= build.bounds.sizeX / 2)
				expect.truthy(math.abs(build.gate.z - build.bounds.z) <= build.bounds.sizeZ / 2)
			end
		end)
	end)
end
