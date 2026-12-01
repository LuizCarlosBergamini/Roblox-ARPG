--!strict
-- Espalhamento determinístico dos drops ao redor da morte do monstro.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LootScatter = require(ReplicatedStorage.Shared.Domains.Loot.LootScatter)

local CONFIG = { minRadius = 3, spacing = 2 }
local CENTER = Vector3.new(10, 5, -4)

return function(t: any)
	local expect = t.expect

	-- 1 drop cai no centro; 0 drops, lista vazia.
	t.test("a single drop lands on the center", function()
		expect.deepEqual(LootScatter.positions(CENTER, 1, CONFIG), { CENTER })
		expect.deepEqual(LootScatter.positions(CENTER, 0, CONFIG), {})
	end)

	-- Poucos drops: anel no raio mínimo, na altura do centro.
	t.test("few drops form a ring at the minimum radius", function()
		for _, position in LootScatter.positions(CENTER, 3, CONFIG) do
			expect.near((position - CENTER).Magnitude, 3)
			expect.near(position.Y, CENTER.Y)
		end
	end)

	-- Muitos drops: o raio cresce para manter o espaçamento (perímetro = n × spacing).
	t.test("many drops grow the ring to keep spacing", function()
		expect.near(LootScatter.radius(20, CONFIG), 20 * 2 / (2 * math.pi))
		expect.equal(LootScatter.radius(2, CONFIG), 3)
	end)

	-- Determinístico pelo índice e sem dois drops no mesmo lugar.
	t.test("positions are deterministic and distinct", function()
		local a = LootScatter.positions(CENTER, 5, CONFIG)
		expect.deepEqual(a, LootScatter.positions(CENTER, 5, CONFIG))
		for i = 1, #a do
			for j = i + 1, #a do
				expect.truthy((a[i] - a[j]).Magnitude > 0.5)
			end
		end
		expect.near(LootScatter.offset(1, 5, CONFIG).X, 3)
	end)
end
