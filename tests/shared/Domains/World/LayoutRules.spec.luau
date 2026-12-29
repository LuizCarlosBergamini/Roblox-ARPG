--!strict
-- Planta dos mapas gerados: determinismo, regras em muitas seeds, planta de reserva e passagens.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LayoutRules = require(ReplicatedStorage.Shared.Domains.World.LayoutRules)

-- Config fixa do teste: independe do balanceamento em Data/.
local CONFIG: LayoutRules.Config = {
	minPath = 6,
	maxPath = 8,
	minBranches = 2,
	maxBranches = 3,
	maxBranchLength = 2,
	minChests = 1,
	maxChests = 2,
	loopChance = 0.5,
	loopMinPathFraction = 0.6,
	attempts = 20,
}

local function generate(seed: number, config: LayoutRules.Config?): LayoutRules.Layout
	return LayoutRules.generate(Random.new(seed) :: any, config or CONFIG)
end

local function with(changes: { [string]: number }): LayoutRules.Config
	local config = table.clone(CONFIG) :: any
	for name, value in changes do
		config[name] = value
	end
	return config
end

return function(t: any)
	local expect = t.expect

	t.describe("generate", function()
		t.test("the same seed gives the same map", function()
			expect.deepEqual(generate(42), generate(42))
		end)

		t.test("different seeds give different maps", function()
			local drawings: { [string]: true } = {}
			local distinct = 0
			for seed = 1, 20 do
				local drawing = LayoutRules.toText(generate(seed))
				if not drawings[drawing] then
					drawings[drawing] = true
					distinct += 1
				end
			end
			expect.truthy(distinct >= 15)
		end)

		t.test("500 seeds keep every rule without the fallback", function()
			for seed = 1, 500 do
				local layout = generate(seed)
				expect.equal(table.concat(LayoutRules.problems(layout, CONFIG), "; "), "")
				expect.falsy(layout.fallback)
			end
		end)

		t.test("with a loop chance of 1 some maps get a loop, never beyond the limit", function()
			local loops = 0
			local config = with({ loopChance = 1 })
			for seed = 1, 200 do
				local layout = generate(seed, config)
				expect.equal(#LayoutRules.problems(layout, config), 0)
				if #layout.links >= #layout.cells then
					loops += 1
				end
			end
			expect.truthy(loops > 0)
		end)

		t.test("with a loop chance of 0 the map is a tree", function()
			local config = with({ loopChance = 0 })
			for seed = 1, 100 do
				local layout = generate(seed, config)
				expect.equal(#layout.links, #layout.cells - 1)
			end
		end)

		t.test("falls back to the straight map when no attempt works", function()
			local config = with({ attempts = 0 })
			local layout = generate(1, config)
			expect.truthy(layout.fallback)
			expect.equal(table.concat(LayoutRules.problems(layout, config), "; "), "")
		end)

		t.test("refuses a config with more chests than branches", function()
			expect.throws(function()
				generate(1, with({ minChests = 3, maxChests = 3 }))
			end, "baú")
		end)
	end)

	t.describe("problems", function()
		t.test("reports overlapping and unreachable cells", function()
			local layout = generate(3)
			table.insert(layout.cells, { x = 0, z = 0, size = 1, kind = "Branch" })
			local text = table.concat(LayoutRules.problems(layout, CONFIG), "; ")
			expect.truthy(string.find(text, "sobrepostas", 1, true))
			expect.truthy(string.find(text, "inalcançável", 1, true))
		end)
	end)

	t.describe("doors", function()
		t.test("every cell of a generated map has at least one open side", function()
			for seed = 1, 100 do
				local layout = generate(seed)
				for index in layout.cells do
					expect.truthy(next(LayoutRules.doors(layout, index)))
				end
			end
		end)

		t.test("a passage opens opposite sides on its two cells", function()
			local layout = generate(7)
			for _, passage in layout.links do
				expect.truthy(LayoutRules.doors(layout, passage.from)[passage.side])
				expect.truthy(LayoutRules.doors(layout, passage.to)[LayoutRules.OPPOSITE[passage.side]])
			end
		end)
	end)
end
