--!strict
-- Onde vai cada peça e cada marcador de um mapa gerado, em studs no plano XZ (o chão é y = 0).
-- Puro: o InstanceService só clona os templates nestes lugares. Sem tipos do Roblox.
local DressingRules = require(script.Parent.DressingRules)
local LayoutRules = require(script.Parent.LayoutRules)

export type Point = { x: number, z: number }
-- `yaw` em radianos (CFrame.Angles(0, yaw, 0)). 0: parede ao longo de X, frente para +Z.
export type Piece = { template: string, x: number, z: number, yaw: number }
export type Area = { x: number, z: number, sizeX: number, sizeZ: number }

export type Build = {
	pieces: { Piece },
	entrance: Point,
	checkpoints: { { id: string, x: number, z: number } },
	checkpointCells: { [number]: true }, -- salas sem pacote (descanso)
	gate: { x: number, z: number, yaw: number },
	arenaEntrance: Point, -- do lado de fora do portão
	bossSpawn: Point,
	arena: Area,
	bounds: Area,
}

local BuildRules = {
	WALL_MODULE = 16, -- largura de um módulo de parede
	WALL_INSET = 0.8, -- metade da espessura: parede de fora não passa da borda do chão
	DOORWAY = 32, -- vão de uma passagem
	ARENA_MARGIN = 4, -- a região da arena começa esta distância para dentro do bloco do chefe
	GATE_DISTANCE = 16, -- ArenaEntrance: antes do portão
	BOSS_DEPTH = 20, -- chefe: além do centro, para longe da porta
}

-- Centro de uma célula (a do chefe, 2×2, no meio do bloco).
function BuildRules.center(cell: LayoutRules.Cell, cellSize: number): Point
	local half = (cell.size - 1) / 2
	return { x = (cell.x + half) * cellSize, z = (cell.z + half) * cellSize }
end

local function sideYaw(side: LayoutRules.Side): number
	return if side == "N" or side == "S" then 0 else math.pi / 2
end

-- Salas com checkpoint: a entrada, o meio do caminho principal e a última antes do chefe.
local function checkpointCells(layout: LayoutRules.Layout): { number }
	local path = layout.mainPath
	local cells = { path[1] }
	for _, index in { path[math.ceil((#path - 1) / 2)], path[#path - 1] } do
		if not table.find(cells, index) then
			table.insert(cells, index)
		end
	end
	return cells
end

local function walls(layout: LayoutRules.Layout, cellSize: number): { Piece }
	local used = LayoutRules.occupancy(layout)
	local pieces: { Piece } = {}
	local modules = math.floor(cellSize / BuildRules.WALL_MODULE)
	for _, segment in DressingRules.segments(layout) do
		local step = LayoutRules.STEP[segment.side]
		local shared = used[`{segment.x + step.x},{segment.z + step.z}`] ~= nil
		local out = cellSize / 2 - (if shared then 0 else BuildRules.WALL_INSET)
		for module = 1, modules do
			local along = (module - 0.5) * BuildRules.WALL_MODULE - cellSize / 2
			if segment.kind == "Doorway" and math.abs(along) < BuildRules.DOORWAY / 2 then
				continue
			end
			table.insert(pieces, {
				template = if segment.kind == "Tall" then "WallTall" else "WallLow",
				x = segment.x * cellSize + step.x * out + math.abs(step.z) * along,
				z = segment.z * cellSize + step.z * out + math.abs(step.x) * along,
				yaw = sideYaw(segment.side),
			})
		end
	end
	return pieces
end

function BuildRules.build(layout: LayoutRules.Layout, cellSize: number): Build
	local pieces: { Piece } = {}
	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	for _, cell in layout.cells do
		for dx = 0, cell.size - 1 do
			for dz = 0, cell.size - 1 do
				local x, z = (cell.x + dx) * cellSize, (cell.z + dz) * cellSize
				table.insert(pieces, { template = "Floor", x = x, z = z, yaw = 0 })
				minX, maxX = math.min(minX, x - cellSize / 2), math.max(maxX, x + cellSize / 2)
				minZ, maxZ = math.min(minZ, z - cellSize / 2), math.max(maxZ, z + cellSize / 2)
			end
		end
	end
	for _, piece in walls(layout, cellSize) do
		table.insert(pieces, piece)
	end

	local door: LayoutRules.Link? = nil
	for _, l in layout.links do
		if l.to == layout.bossIndex then
			door = l
		end
	end
	assert(door, "BuildRules: o chefe não tem passagem")
	local step = LayoutRules.STEP[door.side]
	local gate = {
		x = (door.x + step.x / 2) * cellSize,
		z = (door.z + step.z / 2) * cellSize,
		yaw = sideYaw(door.side),
	}
	local boss = layout.cells[layout.bossIndex]
	local bossCenter = BuildRules.center(boss, cellSize)
	local arenaSize = boss.size * cellSize - BuildRules.ARENA_MARGIN * 2

	local checkpoints = {}
	local rest: { [number]: true } = {}
	for number, index in checkpointCells(layout) do
		local center = BuildRules.center(layout.cells[index], cellSize)
		rest[index] = true
		table.insert(checkpoints, { id = `C{number}`, x = center.x, z = center.z })
	end

	return {
		pieces = pieces,
		entrance = BuildRules.center(layout.cells[1], cellSize),
		checkpoints = checkpoints,
		checkpointCells = rest,
		gate = gate,
		arenaEntrance = {
			x = gate.x - step.x * BuildRules.GATE_DISTANCE,
			z = gate.z - step.z * BuildRules.GATE_DISTANCE,
		},
		bossSpawn = {
			x = bossCenter.x + step.x * BuildRules.BOSS_DEPTH,
			z = bossCenter.z + step.z * BuildRules.BOSS_DEPTH,
		},
		arena = { x = bossCenter.x, z = bossCenter.z, sizeX = arenaSize, sizeZ = arenaSize },
		bounds = { x = (minX + maxX) / 2, z = (minZ + maxZ) / 2, sizeX = maxX - minX, sizeZ = maxZ - minZ },
	}
end

return BuildRules
