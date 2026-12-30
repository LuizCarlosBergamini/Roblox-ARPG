--!strict
-- Planta de um mapa gerado (docs/plans/map-generation.md §3): uma grade de células, um caminho
-- principal da entrada até o chefe (passeio aleatório sem se cruzar, voltando atrás em beco), salas
-- em ramos laterais (algumas com baú) e, às vezes, uma volta ligando duas vizinhas.
-- Puro e determinístico: o RNG é injetado e a mesma seed dá a mesma planta. Sem tipos do Roblox.
--
-- Grade: x cresce para o leste (+X do mundo), z para o sul (+Z). A câmera fica do lado +X/+Z.
-- Toda célula ocupa 1×1, menos a do chefe, que ocupa 2×2 (x, z = canto de menor x e z).

export type Side = "N" | "E" | "S" | "W"
export type CellKind = "Entrance" | "Path" | "Branch" | "Chest" | "Boss"

export type Cell = { x: number, z: number, size: number, kind: CellKind }

-- Passagem entre duas células. `x`, `z` é o quadrado 1×1 da célula `from` em que ela fica e `side`
-- o lado dele (no chefe, diz em qual metade do lado está a porta).
export type Link = { from: number, to: number, x: number, z: number, side: Side }

export type Layout = {
	cells: { Cell }, -- [1] é sempre a entrada
	links: { Link },
	mainPath: { number }, -- índices em `cells`, da entrada ao chefe
	bossIndex: number,
	fallback: boolean, -- nenhuma tentativa deu certo: planta reta de reserva
}

export type Config = {
	minPath: number, -- células do caminho principal, contando entrada e chefe
	maxPath: number,
	minBranches: number,
	maxBranches: number,
	maxBranchLength: number,
	minChests: number,
	maxChests: number,
	loopChance: number,
	loopMinPathFraction: number, -- a volta não pode encurtar o caminho abaixo desta fração
	attempts: number,
}

export type Rng = {
	NextInteger: (self: Rng, min: number, max: number) -> number,
	NextNumber: (self: Rng) -> number,
}

local SIDES: { Side } = { "N", "E", "S", "W" } -- sentido horário, visto de cima
local STEP: { [Side]: { x: number, z: number } } = {
	N = { x = 0, z = -1 },
	E = { x = 1, z = 0 },
	S = { x = 0, z = 1 },
	W = { x = -1, z = 0 },
}
local OPPOSITE: { [Side]: Side } = { N = "S", E = "W", S = "N", W = "E" }
local BOSS_SIZE = 2
local SEARCH_BUDGET = 500 -- passos do passeio por tentativa

local LayoutRules = {
	SIDES = table.freeze(SIDES),
	STEP = table.freeze(STEP),
	OPPOSITE = table.freeze(OPPOSITE),
	BOSS_SIZE = BOSS_SIZE,
}

local function key(x: number, z: number): string
	return `{x},{z}`
end

local function shuffle<T>(rng: Rng, list: { T }): { T }
	for index = #list, 2, -1 do
		local other = rng:NextInteger(1, index)
		list[index], list[other] = list[other], list[index]
	end
	return list
end

-- Quadrado 1×1 → índice da célula que o ocupa.
function LayoutRules.occupancy(layout: Layout): { [string]: number }
	local map: { [string]: number } = {}
	for index, cell in layout.cells do
		for dx = 0, cell.size - 1 do
			for dz = 0, cell.size - 1 do
				map[key(cell.x + dx, cell.z + dz)] = index
			end
		end
	end
	return map
end

local function addCell(
	layout: Layout,
	used: { [string]: number },
	x: number,
	z: number,
	size: number,
	kind: CellKind
): number
	table.insert(layout.cells, { x = x, z = z, size = size, kind = kind })
	local index = #layout.cells
	for dx = 0, size - 1 do
		for dz = 0, size - 1 do
			used[key(x + dx, z + dz)] = index
		end
	end
	return index
end

local function link(layout: Layout, from: number, to: number, x: number, z: number, side: Side)
	table.insert(layout.links, { from = from, to = to, x = x, z = z, side = side })
end

local function emptyLayout(): Layout
	return { cells = {}, links = {}, mainPath = {}, bossIndex = 0, fallback = false }
end

-- Canto do bloco 2×2 do chefe que encosta em `(x, z)` pelo lado `side`, na metade `half` (0 ou 1).
local function bossCorner(x: number, z: number, side: Side, half: number): (number, number)
	local nx, nz = x + STEP[side].x, z + STEP[side].z
	if side == "E" then
		return nx, nz - half
	elseif side == "W" then
		return nx - 1, nz - half
	elseif side == "S" then
		return nx - half, nz
	end
	return nx - half, nz - 1
end

local function blockFree(used: { [string]: number }, x: number, z: number): boolean
	for dx = 0, BOSS_SIZE - 1 do
		for dz = 0, BOSS_SIZE - 1 do
			if used[key(x + dx, z + dz)] then
				return false
			end
		end
	end
	return true
end

-- Passeio aleatório com volta atrás. `length` conta a entrada e o chefe.
local function mainPath(rng: Rng, length: number): (Layout?, { [string]: number })
	local points = { { x = 0, z = 0 } }
	local taken: { [string]: number } = { [key(0, 0)] = 1 }
	local budget = SEARCH_BUDGET
	local boss: { x: number, z: number, side: Side }? = nil

	local function walk(): boolean
		budget -= 1
		if budget < 0 then
			return false
		end
		local last = points[#points]
		if #points == length - 1 then
			local options: { { side: Side, half: number } } = {}
			for _, side: Side in SIDES do
				for half = 0, BOSS_SIZE - 1 do
					table.insert(options, { side = side :: Side, half = half })
				end
			end
			for _, option in shuffle(rng, options) do
				local x, z = bossCorner(last.x, last.z, option.side, option.half)
				if blockFree(taken, x, z) then
					boss = { x = x, z = z, side = option.side :: Side }
					return true
				end
			end
			return false
		end
		-- Índices em vez de passar SIDES pelo `shuffle` genérico: o checador alargaria Side para string.
		for _, pick in shuffle(rng, { 1, 2, 3, 4 }) do
			local side: Side = SIDES[pick]
			local x, z = last.x + STEP[side].x, last.z + STEP[side].z
			if not taken[key(x, z)] then
				taken[key(x, z)] = 1
				table.insert(points, { x = x, z = z })
				if walk() then
					return true
				end
				table.remove(points)
				taken[key(x, z)] = nil
			end
		end
		return false
	end

	local used: { [string]: number } = {}
	if not walk() or not boss then
		return nil, used
	end
	local layout = emptyLayout()
	for index, point in points do
		addCell(layout, used, point.x, point.z, 1, if index == 1 then "Entrance" else "Path")
		table.insert(layout.mainPath, index)
	end
	local bossIndex = addCell(layout, used, boss.x, boss.z, BOSS_SIZE, "Boss")
	table.insert(layout.mainPath, bossIndex)
	layout.bossIndex = bossIndex
	for index = 1, #points do
		local from = points[index]
		local side = boss.side
		if index < #points then
			local to = points[index + 1]
			for _, candidate: Side in SIDES do
				if from.x + STEP[candidate].x == to.x and from.z + STEP[candidate].z == to.z then
					side = candidate
				end
			end
		end
		link(layout, index, layout.mainPath[index + 1], from.x, from.z, side :: Side)
	end
	return layout, used
end

local function freeSides(used: { [string]: number }, cell: Cell): { Side }
	local sides: { Side } = {}
	for _, side: Side in SIDES do
		if not used[key(cell.x + STEP[side].x, cell.z + STEP[side].z)] then
			table.insert(sides, side)
		end
	end
	return sides
end

-- Um ramo de 1..`maxLength` salas saindo do meio do caminho principal. false = não coube.
local function addBranch(
	rng: Rng,
	layout: Layout,
	used: { [string]: number },
	maxLength: number,
	chest: boolean
): boolean
	local roots = {}
	for position = 2, #layout.mainPath - 1 do
		local index = layout.mainPath[position]
		if #freeSides(used, layout.cells[index]) > 0 then
			table.insert(roots, index)
		end
	end
	if #roots == 0 then
		return false
	end
	local current = roots[rng:NextInteger(1, #roots)]
	for _ = 1, rng:NextInteger(1, maxLength) do
		local cell = layout.cells[current]
		local sides = freeSides(used, cell)
		if #sides == 0 then
			break
		end
		local side: Side = sides[rng:NextInteger(1, #sides)]
		local nextIndex = addCell(layout, used, cell.x + STEP[side].x, cell.z + STEP[side].z, 1, "Branch")
		link(layout, current, nextIndex, cell.x, cell.z, side)
		current = nextIndex
	end
	if chest then
		layout.cells[current].kind = "Chest"
	end
	return true
end

-- Passagens (em células) da entrada até cada célula.
function LayoutRules.distances(layout: Layout): { [number]: number }
	local neighbors: { [number]: { number } } = {}
	for _, l in layout.links do
		neighbors[l.from] = neighbors[l.from] or {}
		neighbors[l.to] = neighbors[l.to] or {}
		table.insert(neighbors[l.from], l.to)
		table.insert(neighbors[l.to], l.from)
	end
	local distance: { [number]: number } = { [1] = 0 }
	local queue = { 1 }
	local head = 1
	while head <= #queue do
		local index = queue[head]
		head += 1
		local adjacent: { number } = neighbors[index] or {}
		for _, other in adjacent do
			if distance[other] == nil then
				distance[other] = distance[index] + 1
				table.insert(queue, other)
			end
		end
	end
	return distance
end

local function linked(layout: Layout, a: number, b: number): boolean
	for _, l in layout.links do
		if (l.from == a and l.to == b) or (l.from == b and l.to == a) then
			return true
		end
	end
	return false
end

-- Menor número de passagens até o chefe que uma volta pode deixar.
local function shortestAllowed(layout: Layout, config: Config): number
	return math.ceil((#layout.mainPath - 1) * config.loopMinPathFraction)
end

-- Liga duas vizinhas ainda não ligadas. Entrada, chefe e sala de baú ficam de fora (o baú continua
-- sendo um desvio), e a volta não pode encurtar demais o caminho até o chefe.
local function addLoop(rng: Rng, layout: Layout, used: { [string]: number }, config: Config)
	local candidates: { Link } = {}
	for index, cell in layout.cells do
		if cell.kind ~= "Path" and cell.kind ~= "Branch" then
			continue
		end
		for _, side: Side in { "E" :: Side, "S" :: Side } do
			local other = used[key(cell.x + STEP[side].x, cell.z + STEP[side].z)]
			if not other or linked(layout, index, other) then
				continue
			end
			local kind = layout.cells[other].kind
			if kind == "Path" or kind == "Branch" then
				table.insert(candidates, { from = index, to = other, x = cell.x, z = cell.z, side = side })
			end
		end
	end
	for _, candidate in shuffle(rng, candidates) do
		table.insert(layout.links, candidate)
		if LayoutRules.distances(layout)[layout.bossIndex] >= shortestAllowed(layout, config) then
			return
		end
		table.remove(layout.links)
	end
end

local function attempt(rng: Rng, config: Config): Layout?
	local layout, used = mainPath(rng, rng:NextInteger(config.minPath, config.maxPath))
	if not layout then
		return nil
	end
	local branches = rng:NextInteger(config.minBranches, config.maxBranches)
	local chests = math.min(rng:NextInteger(config.minChests, config.maxChests), branches)
	for branch = 1, branches do
		if not addBranch(rng, layout, used, config.maxBranchLength, branch <= chests) then
			return nil
		end
	end
	if rng:NextNumber() < config.loopChance then
		addLoop(rng, layout, used, config)
	end
	return layout
end

-- Planta de reserva, sem sorteio: caminho reto para o norte e ramos alternando oeste e leste.
function LayoutRules.straight(config: Config): Layout
	local layout = emptyLayout()
	layout.fallback = true
	local used: { [string]: number } = {}
	for position = 1, config.minPath - 1 do
		local index = addCell(layout, used, 0, 1 - position, 1, if position == 1 then "Entrance" else "Path")
		table.insert(layout.mainPath, index)
		if position > 1 then
			link(layout, index - 1, index, 0, 2 - position, "N")
		end
	end
	local last = #layout.mainPath
	local lastZ = layout.cells[last].z
	layout.bossIndex = addCell(layout, used, 0, lastZ - BOSS_SIZE, BOSS_SIZE, "Boss")
	table.insert(layout.mainPath, layout.bossIndex)
	link(layout, last, layout.bossIndex, 0, lastZ, "N")
	for branch = 1, config.minBranches do
		local root = layout.mainPath[branch + 1]
		local side: Side = if branch % 2 == 1 then "W" else "E"
		local cell = layout.cells[root]
		local index = addCell(
			layout,
			used,
			cell.x + STEP[side].x,
			cell.z,
			1,
			if branch <= config.minChests then "Chest" else "Branch"
		)
		link(layout, root, index, cell.x, cell.z, side)
	end
	return layout
end

local function assertConfig(config: Config)
	assert(config.minPath >= 3 and config.maxPath >= config.minPath, "LayoutRules: minPath/maxPath")
	assert(config.minBranches >= 0 and config.maxBranches >= config.minBranches, "LayoutRules: branches")
	assert(config.minChests >= 0 and config.maxChests >= config.minChests, "LayoutRules: chests")
	assert(config.minChests <= config.minBranches, "LayoutRules: cada baú precisa de um ramo")
	assert(config.minBranches <= config.minPath - 2, "LayoutRules: ramos demais para o caminho mais curto")
	assert(config.maxBranchLength >= 1 and config.attempts >= 0, "LayoutRules: maxBranchLength/attempts")
end

function LayoutRules.generate(rng: Rng, config: Config): Layout
	assertConfig(config)
	for _ = 1, config.attempts do
		local layout = attempt(rng, config)
		if layout then
			return layout
		end
	end
	return LayoutRules.straight(config)
end

-- Lados com passagem da célula `index`.
function LayoutRules.doors(layout: Layout, index: number): { [Side]: boolean }
	local doors: { [Side]: boolean } = {}
	for _, l in layout.links do
		if l.from == index then
			doors[l.side] = true
		elseif l.to == index then
			doors[OPPOSITE[l.side]] = true
		end
	end
	return doors
end

-- Regras que toda planta tem de cumprir. Lista vazia = válida.
function LayoutRules.problems(layout: Layout, config: Config): { string }
	local problems = {}
	local used: { [string]: number } = {}
	for index, cell in layout.cells do
		for dx = 0, cell.size - 1 do
			for dz = 0, cell.size - 1 do
				local k = key(cell.x + dx, cell.z + dz)
				if used[k] then
					table.insert(problems, `células {used[k]} e {index} sobrepostas`)
				end
				used[k] = index
			end
		end
	end
	for _, l in layout.links do
		local nx, nz = l.x + STEP[l.side].x, l.z + STEP[l.side].z
		if used[key(l.x, l.z)] ~= l.from or used[key(nx, nz)] ~= l.to then
			table.insert(problems, `passagem {l.from}→{l.to} não liga quadrados vizinhos`)
		end
	end
	local distance = LayoutRules.distances(layout)
	for index in layout.cells do
		if distance[index] == nil then
			table.insert(problems, `célula {index} inalcançável`)
		end
	end
	local length = #layout.mainPath
	if length < config.minPath or length > config.maxPath then
		table.insert(problems, `caminho principal com {length} células`)
	end
	local toBoss = distance[layout.bossIndex]
	if toBoss and toBoss < shortestAllowed(layout, config) then
		table.insert(problems, "a volta encurtou demais o caminho")
	end
	local entrances, bosses, chests = 0, 0, 0
	for index, cell in layout.cells do
		if cell.kind == "Entrance" then
			entrances += 1
		elseif cell.kind == "Boss" then
			bosses += 1
		elseif cell.kind == "Chest" then
			chests += 1
		end
		if cell.kind == "Boss" then
			local count = 0
			for _, l in layout.links do
				if l.from == index or l.to == index then
					count += 1
				end
			end
			if count ~= 1 then
				table.insert(problems, `o chefe tem {count} passagens`)
			end
		end
	end
	if entrances ~= 1 or bosses ~= 1 then
		table.insert(problems, `{entrances} entradas e {bosses} chefes`)
	end
	if chests < config.minChests or chests > config.maxChests then
		table.insert(problems, `{chests} salas de baú`)
	end
	return problems
end

-- Desenho em texto, norte em cima: E entrada, o caminho, + ramo, $ baú, B chefe.
function LayoutRules.toText(layout: Layout): string
	local glyph: { [CellKind]: string } = { Entrance = "E", Path = "o", Branch = "+", Chest = "$", Boss = "B" }
	local used = LayoutRules.occupancy(layout)
	local minX, maxX, minZ, maxZ = 0, 0, 0, 0
	for _, cell in layout.cells do
		minX, maxX = math.min(minX, cell.x), math.max(maxX, cell.x + cell.size - 1)
		minZ, maxZ = math.min(minZ, cell.z), math.max(maxZ, cell.z + cell.size - 1)
	end
	local open: { [string]: boolean } = {}
	for _, l in layout.links do
		open[`{l.x},{l.z},{l.side}`] = true
		open[`{l.x + STEP[l.side].x},{l.z + STEP[l.side].z},{OPPOSITE[l.side]}`] = true
	end
	local lines = {}
	for z = minZ, maxZ do
		local row, below = "", ""
		for x = minX, maxX do
			local index = used[key(x, z)]
			local block = index and layout.cells[index].size > 1
			row ..= if index then `[{glyph[layout.cells[index].kind]}]` else "   "
			local east = open[`{x},{z},E`] or (block and used[key(x + 1, z)] == index)
			row ..= if east then "──" else "  "
			local south = open[`{x},{z},S`] or (block and used[key(x, z + 1)] == index)
			below ..= if south then " │   " else "     "
		end
		table.insert(lines, (string.gsub(row, "%s+$", "")))
		if z < maxZ then
			table.insert(lines, (string.gsub(below, "%s+$", "")))
		end
	end
	return table.concat(lines, "\n")
end

return LayoutRules
