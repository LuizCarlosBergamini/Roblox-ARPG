--!strict
-- Monta o mapa gerado deste servidor (docs/plans/map-generation.md): sorteia a planta e os monstros
-- (LayoutRules, PopulationRules) e clona os templates do tema (ServerStorage.Assets.Map.<tema>,
-- feitos no Studio, §16) em Workspace.Run, com os mesmos filhos de uma área fixa. Quem cria os
-- monstros e cuida da luta continua sendo o AreaService.
-- Só monta num place com o Attribute `MapTheme` no Workspace (PlaceConfig.map).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local PlaceConfig = require(ReplicatedStorage.Shared.Core.PlaceConfig)
local BuildRules = require(ReplicatedStorage.Shared.Domains.World.BuildRules)
local LayoutRules = require(ReplicatedStorage.Shared.Domains.World.LayoutRules)
local PopulationRules = require(ReplicatedStorage.Shared.Domains.World.PopulationRules)
local RunScalingRules = require(ReplicatedStorage.Shared.Domains.World.RunScalingRules)
local Themes = require(ReplicatedStorage.Shared.Domains.World.Data.Themes)
local WorldTypes = require(ReplicatedStorage.Shared.Domains.World.WorldTypes)

local REGION_HEIGHT = 40 -- altura das regiões invisíveis (arena e área)
local SEED_MAX = 2147483646
local CHEST_OFFSET = Vector3.new(-18, 0, -18) -- do centro da sala: fora do caminho das portas

export type ChestSpec = { packId: string, model: PVInstance, level: number }
export type Run = {
	def: WorldTypes.AreaDef,
	gateFraction: number,
	level: number, -- nível da zona, travado no início
	partySize: number,
	chests: { ChestSpec },
}

local currentRun: Run? = nil

local InstanceService = {
	name = "InstanceService",
	-- Templates de cada tema (StudioAssets.spec confere). Pivô: piso no topo (centro); paredes,
	-- entrada, checkpoint e portão na base (centro); Marker é uma Part invisível sem colisão.
	TEMPLATES = table.freeze({
		"Floor",
		"WallTall",
		"WallLow",
		"Entrance",
		"Checkpoint",
		"Gate",
		"Marker",
		"Chest",
		"ReturnPortal",
	}),
}

local function templatesOf(theme: string): { [string]: PVInstance }?
	local folder: Instance? = ServerStorage
	for _, name in { "Assets", "Map", theme } do
		folder = folder and folder:FindFirstChild(name)
	end
	if not folder then
		warn(`[InstanceService] falta ServerStorage.Assets.Map.{theme}`)
		return nil
	end
	local templates: { [string]: PVInstance } = {}
	for _, name in InstanceService.TEMPLATES do
		local template = folder:FindFirstChild(name)
		if not (template and template:IsA("PVInstance")) then
			warn(`[InstanceService] falta o template {folder:GetFullName()}.{name}`)
			return nil
		end
		templates[name] = template
	end
	return templates
end

local function put(template: PVInstance, parent: Instance, name: string, cframe: CFrame): PVInstance
	local clone = template:Clone()
	clone.Name = name
	clone:PivotTo(cframe)
	clone.Parent = parent
	return clone
end

local function at(point: { x: number, z: number }, y: number?): CFrame
	return CFrame.new(point.x, y or 0, point.z)
end

local function folderIn(parent: Instance, name: string): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local function region(marker: PVInstance, parent: Instance, name: string, area: BuildRules.Area)
	local part = put(marker, parent, name, at(area, REGION_HEIGHT / 2)) :: BasePart
	part.Size = Vector3.new(area.sizeX, REGION_HEIGHT, area.sizeZ)
end

-- API pública: a partida deste servidor (nil fora de um mapa gerado ou antes de ele existir).
function InstanceService.current(): Run?
	return currentRun
end

-- Monta Workspace.Run para um grupo com estes níveis. nil = este place não pede mapa gerado (ou
-- falta asset: já avisado). No Studio, `MapLevel` > 0 troca o nível da zona (teste).
function InstanceService.build(memberLevels: { number }, members: number): Run?
	local config = PlaceConfig.map()
	if not config then
		return nil
	end
	local theme = Themes.defs[config.theme]
	if not theme then
		warn(`[InstanceService] tema desconhecido "{config.theme}"`)
		return nil
	end
	local templates = templatesOf(theme.id)
	if not templates then
		return nil
	end
	local seed = if config.seed > 0 then config.seed else Random.new():NextInteger(1, SEED_MAX)
	local rng = Random.new(seed) :: any
	local layout = LayoutRules.generate(rng, theme.layout)
	local build = BuildRules.build(layout, theme.cellSize)
	local forced = RunService:IsStudio() and config.level > 0
	local level = if forced then config.level else RunScalingRules.zoneLevel(memberLevels)
	local partySize = RunScalingRules.partySize(members)
	local population = PopulationRules.populate(rng, layout, theme, level)
	population.area.modifiers = RunScalingRules.partyModifiers(partySize)
	print(
		`[InstanceService] mapa {theme.id}, seed {seed}, nível {level}, grupo de {partySize}\n{LayoutRules.toText(
			layout
		)}`
	)

	local root = Instance.new("Folder")
	root.Name = population.area.id
	local geometry = folderIn(root, "Geometry")
	for _, piece in build.pieces do
		local cframe = at(piece) * CFrame.Angles(0, piece.yaw, 0)
		put(templates[piece.template], geometry, piece.template, cframe)
	end

	-- Os mesmos nomes de uma área fixa (AreaService.PARTS).
	local marker = templates.Marker
	put(templates.Entrance, root, "AreaEntrance", at(build.entrance))
	local checkpoints = folderIn(root, "Checkpoints")
	for _, checkpoint in build.checkpoints do
		put(templates.Checkpoint, checkpoints, checkpoint.id, at(checkpoint))
	end
	local packs = folderIn(root, "Packs")
	local chests: { ChestSpec } = {}
	for _, pack in population.markers do
		local clone = put(marker, packs, pack.id, at(pack))
		clone:SetAttribute("PackId", pack.id)
		clone:SetAttribute("Radius", pack.radius)
		if pack.chest then
			local model = put(templates.Chest, root, "Chest", at(pack) + CHEST_OFFSET)
			local chestLevel = level + population.area.packs[pack.id].levelOffset
			table.insert(chests, { packId = pack.id, model = model, level = chestLevel })
		end
	end
	put(templates.Gate, root, "BossGate", at(build.gate) * CFrame.Angles(0, build.gate.yaw, 0))
	put(marker, root, "BossSpawn", at(build.bossSpawn))
	-- O AreaService só o mostra entre a vitória e o reinício (que aqui não acontece).
	put(templates.ReturnPortal, root, "BossPortal", at(build.bossSpawn))
	put(marker, root, "ArenaEntrance", at(build.arenaEntrance))
	region(marker, root, "BossArena", build.arena)
	region(marker, root, "AreaBounds", build.bounds)
	root.Parent = workspace

	local run = {
		def = population.area,
		gateFraction = theme.gateFraction,
		level = level,
		partySize = partySize,
		chests = chests,
	}
	currentRun = run
	return run
end

function InstanceService:init(_ctx: Lifecycle.Context) end

function InstanceService:start() end

return InstanceService
