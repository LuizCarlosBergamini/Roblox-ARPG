--!strict
-- Índice espacial em grade no plano XZ: "quem está perto de X" sem comparar todos com todos.
-- Refeito a cada tick (clear + insert); consultas devolvem candidatos das células tocadas e
-- filtram pela distância real.
export type SpatialHash<K> = {
	cellSize: number,
	cells: { [number]: { K } },
	positions: { [K]: Vector3 },
}

local SpatialHash = {}

-- Chave única da célula (cx, cz). Cobre ±2^20 células por eixo, muito além de qualquer mapa.
local OFFSET = 2 ^ 20
local SPAN = 2 ^ 21

local function cellKey(cx: number, cz: number): number
	return (cx + OFFSET) * SPAN + (cz + OFFSET)
end

function SpatialHash.new<K>(cellSize: number): SpatialHash<K>
	assert(cellSize > 0, "[SpatialHash] cellSize precisa ser positivo")
	return { cellSize = cellSize, cells = {}, positions = {} }
end

function SpatialHash.clear<K>(hash: SpatialHash<K>)
	table.clear(hash.cells)
	table.clear(hash.positions)
end

function SpatialHash.insert<K>(hash: SpatialHash<K>, key: K, position: Vector3)
	local cx = math.floor(position.X / hash.cellSize)
	local cz = math.floor(position.Z / hash.cellSize)
	local index = cellKey(cx, cz)
	local cell = hash.cells[index]
	if not cell then
		cell = {}
		hash.cells[index] = cell
	end
	table.insert(cell, key)
	hash.positions[key] = position
end

-- Chaves a até `radius` (no plano, borda incluída) de `center`, acrescentadas em `out`.
function SpatialHash.query<K>(hash: SpatialHash<K>, center: Vector3, radius: number, out: { K }?): { K }
	local result = out or {}
	if radius < 0 then
		return result
	end
	local size = hash.cellSize
	local minX, maxX = math.floor((center.X - radius) / size), math.floor((center.X + radius) / size)
	local minZ, maxZ = math.floor((center.Z - radius) / size), math.floor((center.Z + radius) / size)
	local radiusSq = radius * radius
	for cx = minX, maxX do
		for cz = minZ, maxZ do
			local cell = hash.cells[cellKey(cx, cz)]
			if cell then
				for _, key in cell do
					local position = hash.positions[key]
					local dx, dz = position.X - center.X, position.Z - center.Z
					if dx * dx + dz * dz <= radiusSq then
						table.insert(result, key)
					end
				end
			end
		end
	end
	return result
end

return SpatialHash
