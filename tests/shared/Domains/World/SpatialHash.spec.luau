--!strict
-- Índice espacial em grade: consultas por raio corretas em qualquer célula.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SpatialHash = require(ReplicatedStorage.Shared.Domains.World.SpatialHash)

local function sorted(list: { number }): { number }
	table.sort(list)
	return list
end

return function(t: any)
	local expect = t.expect

	-- Só quem está dentro do raio (borda incluída), mesmo em células vizinhas.
	t.test("returns only keys within the radius, edge included, across cells", function()
		local hash = SpatialHash.new(10)
		SpatialHash.insert(hash, 1, Vector3.new(0, 0, 0))
		SpatialHash.insert(hash, 2, Vector3.new(9, 0, 0)) -- mesma célula
		SpatialHash.insert(hash, 3, Vector3.new(11, 0, 0)) -- célula vizinha, dentro
		SpatialHash.insert(hash, 4, Vector3.new(12.01, 0, 0)) -- fora
		SpatialHash.insert(hash, 5, Vector3.new(0, 0, -12)) -- borda exata
		expect.deepEqual(sorted(SpatialHash.query(hash, Vector3.zero, 12)), { 1, 2, 3, 5 })
	end)

	-- Coordenadas negativas caem nas células certas (floor, não truncamento).
	t.test("handles negative coordinates", function()
		local hash = SpatialHash.new(16)
		SpatialHash.insert(hash, 1, Vector3.new(-1, 0, -1))
		SpatialHash.insert(hash, 2, Vector3.new(-30, 0, 5))
		expect.deepEqual(sorted(SpatialHash.query(hash, Vector3.new(-2, 0, 0), 3)), { 1 })
		expect.deepEqual(sorted(SpatialHash.query(hash, Vector3.new(-20, 0, 0), 12)), { 2 })
	end)

	-- Altura não conta.
	t.test("ignores height", function()
		local hash = SpatialHash.new(8)
		SpatialHash.insert(hash, 1, Vector3.new(0, 500, 0))
		expect.deepEqual(SpatialHash.query(hash, Vector3.zero, 1), { 1 })
	end)

	-- clear esvazia; raio negativo e índice vazio não devolvem nada.
	t.test("clear empties it; negative radius and empty hash return nothing", function()
		local hash = SpatialHash.new(8)
		expect.equal(#SpatialHash.query(hash, Vector3.zero, 100), 0)
		SpatialHash.insert(hash, 1, Vector3.zero)
		expect.equal(#SpatialHash.query(hash, Vector3.zero, -1), 0)
		SpatialHash.clear(hash)
		expect.equal(#SpatialHash.query(hash, Vector3.zero, 100), 0)
	end)

	-- `out` recebe os resultados acrescentados (reuso de buffer sem alocar).
	t.test("appends into the given buffer", function()
		local hash = SpatialHash.new(8)
		SpatialHash.insert(hash, 7, Vector3.zero)
		local out = { 99 }
		local result = SpatialHash.query(hash, Vector3.zero, 1, out)
		expect.equal(result, out)
		expect.deepEqual(out, { 99, 7 })
	end)

	t.test("rejects a non-positive cell size", function()
		expect.throws(function()
			SpatialHash.new(0)
		end, "cellSize")
	end)
end
