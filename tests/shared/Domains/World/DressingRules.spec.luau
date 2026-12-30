--!strict
-- Paredes do mapa gerado: alta só onde não esconde nada da câmera (+X/+Z).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DressingRules = require(ReplicatedStorage.Shared.Domains.World.DressingRules)
local LayoutRules = require(ReplicatedStorage.Shared.Domains.World.LayoutRules)
local Themes = require(ReplicatedStorage.Shared.Domains.World.Data.Themes)

local function kinds(layout: LayoutRules.Layout, cell: number): { [string]: string }
	local result: { [string]: string } = {}
	for _, segment in DressingRules.segments(layout) do
		if segment.cell == cell then
			result[`{segment.x},{segment.z},{segment.side}`] = segment.kind
		end
	end
	return result
end

return function(t: any)
	local expect = t.expect

	t.describe("segments", function()
		-- Duas salas em linha: a de baixo (entrada) abre para o norte.
		local two: LayoutRules.Layout = {
			cells = {
				{ x = 0, z = 0, size = 1, kind = "Entrance" },
				{ x = 0, z = -1, size = 1, kind = "Path" },
			},
			links = { { from = 1, to = 2, x = 0, z = 0, side = "N" } },
			mainPath = { 1, 2 },
			bossIndex = 2,
			fallback = false,
		}

		t.test("far sides are tall, camera sides are low, the passage is a doorway", function()
			expect.deepEqual(
				kinds(two, 1),
				{ ["0,0,W"] = "Tall", ["0,0,E"] = "Low", ["0,0,S"] = "Low", ["0,0,N"] = "Doorway" }
			)
			expect.deepEqual(kinds(two, 2), { ["0,-1,N"] = "Tall", ["0,-1,W"] = "Tall", ["0,-1,E"] = "Low" })
		end)

		t.test("a boundary between two rooms is built once, low, by the room before it", function()
			local side: LayoutRules.Layout = {
				cells = {
					{ x = 0, z = 0, size = 1, kind = "Entrance" },
					{ x = -1, z = 0, size = 1, kind = "Path" },
				},
				links = {},
				mainPath = { 1 },
				bossIndex = 2,
				fallback = false,
			}
			expect.equal(kinds(side, 1)["0,0,W"], nil)
			expect.equal(kinds(side, 2)["-1,0,E"], "Low")
		end)

		t.test("the 2×2 boss room has two segments per closed side and none inside", function()
			local boss: LayoutRules.Layout = {
				cells = { { x = 0, z = 0, size = 2, kind = "Boss" } },
				links = {},
				mainPath = { 1 },
				bossIndex = 1,
				fallback = false,
			}
			expect.equal(#DressingRules.segments(boss), 8)
		end)

		t.test("no tall wall ever hides a room in generated maps", function()
			for seed = 1, 300 do
				local layout = LayoutRules.generate(Random.new(seed) :: any, Themes.defs.Dojo.layout)
				local used = LayoutRules.occupancy(layout)
				for _, segment in DressingRules.segments(layout) do
					if segment.kind == "Tall" then
						expect.truthy(segment.side == "N" or segment.side == "W")
						local step = LayoutRules.STEP[segment.side]
						expect.equal(used[`{segment.x + step.x},{segment.z + step.z}`], nil)
					end
				end
			end
		end)
	end)

	t.describe("themes", function()
		t.test("every theme generates valid maps without the fallback", function()
			for id, theme in Themes.defs do
				expect.equal(theme.id, id)
				expect.truthy(theme.cellSize > 0)
				for seed = 1, 100 do
					local layout = LayoutRules.generate(Random.new(seed) :: any, theme.layout)
					expect.equal(#LayoutRules.problems(layout, theme.layout), 0)
					expect.falsy(layout.fallback)
				end
			end
		end)
	end)
end
