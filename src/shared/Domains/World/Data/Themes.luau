--!strict
-- Temas de mapa gerado (docs/plans/map-generation.md). Na fase A só o tamanho e a forma da planta;
-- monstros, chefes e pacotes entram na fase B. Valores iniciais.
local LayoutRules = require(script.Parent.Parent.LayoutRules)

export type ThemeDef = {
	id: string,
	cellSize: number, -- lado de uma célula da grade (studs)
	layout: LayoutRules.Config,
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
	},
}

for _, def in defs do
	table.freeze(def)
end

return table.freeze({
	defs = table.freeze(defs),
})
