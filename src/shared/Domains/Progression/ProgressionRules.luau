--!strict
-- Stats que o nível dá ao jogador. Viram Modifiers (Flat, source LEVEL_SOURCE) que entram no
-- ModifierStack do jogador como qualquer outra fonte (§9.6: um único caminho de cálculo).
local Constants = require(script.Parent.Parent.Parent.Core.Constants)
local Types = require(script.Parent.Parent.Parent.Core.Types)

export type LevelGrowth = { perLevel: { [string]: number } }

local ProgressionRules = {
	LEVEL_SOURCE = "level",
}

-- Modifiers do nível: `perLevel[stat] × (nível − 1)` para cada stat, em ordem de nome.
-- Nível 1 não dá nada (lista vazia); nível fora de 1..MAX_LEVEL é limitado.
function ProgressionRules.levelModifiers(classDef: LevelGrowth, level: number): { Types.Modifier }
	local steps = math.clamp(math.floor(level), 1, Constants.MAX_LEVEL) - 1
	local stats: { string } = {}
	for stat in classDef.perLevel do
		table.insert(stats, stat)
	end
	table.sort(stats)
	local modifiers: { Types.Modifier } = {}
	if steps <= 0 then
		return modifiers
	end
	for _, stat in stats do
		local value = classDef.perLevel[stat] * steps
		if value ~= 0 then
			table.insert(modifiers, {
				stat = stat,
				kind = "Flat",
				value = value,
				source = ProgressionRules.LEVEL_SOURCE,
			})
		end
	end
	return modifiers
end

-- Recurso (vida/energia) quando o máximo muda: o que o máximo cresceu entra também no atual
-- (subir de nível cura o ganho); se o máximo cai, o atual só é limitado a ele. Nunca negativo.
function ProgressionRules.rescale(current: number, oldMax: number, newMax: number): number
	local gained = math.max(0, newMax - oldMax)
	return math.clamp(current + gained, 0, math.max(0, newMax))
end

-- Recurso quando o máximo muda sem ser por nível: continua na mesma fração do máximo. Tirar e pôr um
-- item volta ao valor de antes (com `rescale`, cada troca curava). Zero continua zero.
function ProgressionRules.keepFraction(current: number, oldMax: number, newMax: number): number
	if current <= 0 or oldMax <= 0 or newMax <= 0 then
		return 0
	end
	return math.min(1, current / oldMax) * newMax
end

-- Recurso depois que os Modifiers de `source` mudaram: só subir de nível dá o ganho de presente.
function ProgressionRules.resourceAfter(source: string, current: number, oldMax: number, newMax: number): number
	if source == ProgressionRules.LEVEL_SOURCE then
		return ProgressionRules.rescale(current, oldMax, newMax)
	end
	return ProgressionRules.keepFraction(current, oldMax, newMax)
end

return ProgressionRules
