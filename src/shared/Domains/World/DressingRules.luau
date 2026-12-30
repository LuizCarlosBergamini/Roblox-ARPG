--!strict
-- O que vai em cada lado fechado de um mapa gerado (docs/plans/map-generation.md §3), decidido
-- depois de o piso estar girado, porque a câmera é fixa do lado +X/+Z:
--   • Tall (parede alta): lado norte (−Z) ou oeste (−X) sem nenhuma célula atrás;
--   • Low (mureta): lado sul ou leste (a divisa entre duas células sai uma vez só, pelo lado
--     sul/leste de quem a tem);
--   • Doorway (mureta só nas pontas): cada passagem, uma vez.
-- Puro. Um segmento por quadrado 1×1 de grade (o chefe, 2×2, tem dois por lado).
local LayoutRules = require(script.Parent.LayoutRules)

export type SegmentKind = "Tall" | "Low" | "Doorway"
export type Segment = { cell: number, x: number, z: number, side: LayoutRules.Side, kind: SegmentKind }

local FAR_SIDES: { [LayoutRules.Side]: boolean } = { N = true, W = true }

local DressingRules = {}

function DressingRules.segments(layout: LayoutRules.Layout): { Segment }
	local used = LayoutRules.occupancy(layout)
	local segments: { Segment } = {}
	for index, cell in layout.cells do
		local doors: { [string]: boolean } = {}
		for _, l in layout.links do
			if l.from == index then
				doors[`{l.x},{l.z},{l.side}`] = true
			elseif l.to == index then
				local step = LayoutRules.STEP[l.side]
				doors[`{l.x + step.x},{l.z + step.z},{LayoutRules.OPPOSITE[l.side]}`] = true
			end
		end
		for dx = 0, cell.size - 1 do
			for dz = 0, cell.size - 1 do
				local x, z = cell.x + dx, cell.z + dz
				for _, side: LayoutRules.Side in LayoutRules.SIDES do
					local step = LayoutRules.STEP[side]
					local behind = used[`{x + step.x},{z + step.z}`]
					-- Dentro do próprio bloco do chefe não há borda.
					if behind == index or doors[`{x},{z},{side}`] then
						continue
					end
					-- Divisa: quem a desenha é a vizinha, pelo lado sul/leste dela.
					if FAR_SIDES[side] and behind ~= nil then
						continue
					end
					local kind: SegmentKind = if FAR_SIDES[side] then "Tall" else "Low"
					table.insert(segments, { cell = index, x = x, z = z, side = side, kind = kind })
				end
			end
		end
	end
	for _, l in layout.links do
		table.insert(segments, { cell = l.from, x = l.x, z = l.z, side = l.side, kind = "Doorway" })
	end
	return segments
end

return DressingRules
