--!strict
-- Temas de mapa gerado (docs/plans/map-generation.md): tamanho e forma da planta, pacotes, chefes.
-- Valores iniciais. Um pacote ou chefe só aparece com o nível da zona ≥ `minLevel` dos monstros.
local LayoutRules = require(script.Parent.Parent.LayoutRules)
local WorldTypes = require(script.Parent.Parent.WorldTypes)

export type ThemeDef = {
	id: string,
	cellSize: number, -- lado de uma célula da grade (studs)
	layout: LayoutRules.Config,
	-- Pacotes possíveis (sorteio uniforme entre os liberados pelo nível).
	packs: { { WorldTypes.PackMonster } },
	bosses: { string },
	secondPackChance: number, -- chance de uma sala ter um segundo pacote
	packRadius: number, -- raio da formação (studs)
	rareChance: number,
	chestRareChance: number, -- salas de baú: mais raros, e ao menos um
	elementalChance: number,
	gateFraction: number, -- fração dos pacotes mortos que abre o portão do chefe
}

local defs: { [string]: ThemeDef } = {
	Dojo = {
		id = "Dojo",
		cellSize = 64,
		layout = table.freeze({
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
		}),
		packs = {
			{ { id = "Grunt", count = 3 } },
			{ { id = "Grunt", count = 2 }, { id = "Spitter", count = 2 } },
			{ { id = "Skitter", count = 5 } },
			{ { id = "Grunt", count = 2 }, { id = "Skitter", count = 2 } },
			{ { id = "Grunt", count = 1 }, { id = "Spitter", count = 3 } },
		},
		bosses = { "Colossus" },
		secondPackChance = 0.8,
		packRadius = 6,
		rareChance = 0.2,
		chestRareChance = 0.6,
		elementalChance = 0.2,
		gateFraction = 0.6,
	},
}

for _, def in defs do
	table.freeze(def)
end

return table.freeze({
	defs = table.freeze(defs),
})
