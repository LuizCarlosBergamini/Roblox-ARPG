--!strict
-- Espalha N drops ao redor de onde o monstro morreu (lógica pura, determinística pelo índice):
-- 1 drop cai no centro; 2+ formam um anel. O raio cresce com N para manter `spacing` studs
-- entre vizinhos, nunca abaixo de `minRadius`. A altura fica a do centro (o servidor ajusta ao
-- chão na fase D).
local LootTables = require(script.Parent.Data.LootTables)

export type ScatterConfig = { minRadius: number, spacing: number }

local LootScatter = {}

function LootScatter.radius(count: number, config: ScatterConfig?): number
	local cfg = config or LootTables.scatter
	if count <= 1 then
		return 0
	end
	return math.max(cfg.minRadius, count * cfg.spacing / (2 * math.pi))
end

-- Deslocamento do drop `index` (1..count) em relação ao centro.
function LootScatter.offset(index: number, count: number, config: ScatterConfig?): Vector3
	local radius = LootScatter.radius(count, config)
	if radius == 0 then
		return Vector3.zero
	end
	local angle = (index - 1) / count * 2 * math.pi
	return Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
end

function LootScatter.positions(center: Vector3, count: number, config: ScatterConfig?): { Vector3 }
	local result: { Vector3 } = {}
	for index = 1, count do
		table.insert(result, center + LootScatter.offset(index, count, config))
	end
	return result
end

return LootScatter
