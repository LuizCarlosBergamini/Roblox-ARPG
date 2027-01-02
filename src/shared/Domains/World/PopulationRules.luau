--!strict
-- Quem vive num mapa gerado: a AreaDef da partida (pacotes e chefe) e onde fica cada pacote.
-- Puro; o RNG é injetado.
--   • só pacotes e chefes liberados pelo nível da zona (`minLevel` dos monstros);
--   • sem pacote nas salas de checkpoint (entrada, meio, antes do chefe) nem na do chefe;
--   • nível: +0 na primeira metade do caminho principal, +1 depois dela e nos ramos, +2 no chefe;
--   • sala de baú: um pacote, com mais raros e ao menos um;
--   • nada renasce, e a área não reinicia depois da vitória.
local BuildRules = require(script.Parent.BuildRules)
local LayoutRules = require(script.Parent.LayoutRules)
local Monsters = require(script.Parent.Data.Monsters)
local RunScalingRules = require(script.Parent.RunScalingRules)
local Themes = require(script.Parent.Data.Themes)
local WorldTypes = require(script.Parent.WorldTypes)

local BOSS_LEVEL_OFFSET = 2
local SECOND_PACK_OFFSET = 14 -- os dois pacotes de uma sala ficam nesta distância do centro (em x e z)

export type Marker = { id: string, x: number, z: number, radius: number, chest: boolean }
export type Population = { area: WorldTypes.AreaDef, markers: { Marker } }
export type MonsterLevels = { [string]: { minLevel: number? } }

local PopulationRules = {
	AREA_ID = "Run", -- pasta no Workspace
}

local function unlocked(monsters: MonsterLevels, id: string, level: number): boolean
	local def = monsters[id]
	return def ~= nil and (def.minLevel or 1) <= level
end

-- Pacotes em que TODOS os monstros já podem aparecer neste nível.
function PopulationRules.eligiblePacks(
	theme: Themes.ThemeDef,
	level: number,
	monsters: MonsterLevels
): { { WorldTypes.PackMonster } }
	local result = {}
	for _, pack in theme.packs do
		local allowed = true
		for _, entry in pack do
			allowed = allowed and unlocked(monsters, entry.id, level)
		end
		if allowed then
			table.insert(result, pack)
		end
	end
	return result
end

function PopulationRules.eligibleBosses(theme: Themes.ThemeDef, level: number, monsters: MonsterLevels): { string }
	local result = {}
	for _, id in theme.bosses do
		if unlocked(monsters, id, level) then
			table.insert(result, id)
		end
	end
	return result
end

function PopulationRules.populate(
	rng: LayoutRules.Rng,
	layout: LayoutRules.Layout,
	theme: Themes.ThemeDef,
	level: number,
	monsters: MonsterLevels?
): Population
	local data = monsters or (Monsters :: any) :: MonsterLevels
	local recipes = PopulationRules.eligiblePacks(theme, level, data)
	local bosses = PopulationRules.eligibleBosses(theme, level, data)
	assert(#recipes > 0 and #bosses > 0, `PopulationRules: tema {theme.id} sem pacote ou chefe no nível {level}`)

	local build = BuildRules.build(layout, theme.cellSize)
	local packs: { [string]: WorldTypes.PackDef } = {}
	local markers: { Marker } = {}

	for index, cell in layout.cells do
		if cell.kind == "Boss" or build.checkpointCells[index] then
			continue
		end
		local chest = cell.kind == "Chest"
		local position = table.find(layout.mainPath, index)
		local deep = position == nil or position > #layout.mainPath / 2
		local count = if not chest and rng:NextNumber() < theme.secondPackChance then 2 else 1
		local center = BuildRules.center(cell, theme.cellSize)
		for pack = 1, count do
			local id = `P{#markers + 1}`
			local offset = if count == 1 then 0 elseif pack == 1 then -SECOND_PACK_OFFSET else SECOND_PACK_OFFSET
			packs[id] = {
				monsters = recipes[rng:NextInteger(1, #recipes)],
				rareChance = if chest
					then theme.chestRareChance
					else RunScalingRules.rareChance(theme.rareChance, level),
				minRare = if chest then 1 else nil,
				elementalChance = theme.elementalChance,
				levelOffset = if deep then 1 else 0,
				respawnDelay = math.huge,
				respawnClearRadius = 0,
			}
			table.insert(
				markers,
				{ id = id, x = center.x + offset, z = center.z + offset, radius = theme.packRadius, chest = chest }
			)
		end
	end

	return {
		markers = markers,
		area = {
			id = PopulationRules.AREA_ID,
			displayNameKey = `area.{PopulationRules.AREA_ID}.name`,
			level = level,
			packs = packs,
			boss = {
				monsterId = bosses[rng:NextInteger(1, #bosses)],
				levelOffset = BOSS_LEVEL_OFFSET,
				resetDelay = math.huge,
			},
			modifiers = {},
			rewards = {},
		},
	}
end

return PopulationRules
