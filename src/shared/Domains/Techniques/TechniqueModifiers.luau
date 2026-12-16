--!strict
-- Modificadores que o próprio lançamento acrescenta ao stack, fora dos suportes e do jogador:
-- carga do Canhão Celeste, clones do Eco Fantasma e explosão do Passo Relâmpago. Fonte única:
-- o servidor os põe no stack ao lançar e a prévia dos tooltips (TechniquePreview) usa os mesmos,
-- então o número mostrado é o número causado (CLAUDE.md §9.6).
local Types = require(script.Parent.Parent.Parent.Core.Types)
local ChargeRules = require(script.Parent.ChargeRules)
local TechniqueTypes = require(script.Parent.TechniqueTypes)

local TechniqueModifiers = {
	CHARGE_SOURCE = "charge",
	ECHO_SOURCE = "echo:clone",
	SPLASH_SOURCE = "flicker:splash",
}

-- Carga: o multiplicador (ChargeRules.multiplier) entra como "More" de dano.
function TechniqueModifiers.charge(multiplier: number): Types.Modifier
	return { stat = "Damage", kind = "More", value = multiplier - 1, source = TechniqueModifiers.CHARGE_SOURCE }
end

-- Dano reduzido dos clones do Eco (`damageMore` vem do efeito Summon da técnica).
function TechniqueModifiers.echoClone(damageMore: number): Types.Modifier
	return { stat = "Damage", kind = "More", value = damageMore, source = TechniqueModifiers.ECHO_SOURCE }
end

-- Tudo que os clones repetem: o dano reduzido deles + os modificadores dos suportes do Eco.
function TechniqueModifiers.echoCloneSet(damageMore: number, supportModifiers: { Types.Modifier }): { Types.Modifier }
	local modifiers: { Types.Modifier } = { TechniqueModifiers.echoClone(damageMore) }
	for _, modifier in supportModifiers do
		table.insert(modifiers, modifier)
	end
	return modifiers
end

-- Explosão ao redor do alvo do Passo Relâmpago (`splashDamageMore` vem do efeito da técnica).
function TechniqueModifiers.flickerSplash(splashDamageMore: number): Types.Modifier
	return { stat = "Damage", kind = "More", value = splashDamageMore, source = TechniqueModifiers.SPLASH_SOURCE }
end

-- Multiplicadores de carga extremos de uma técnica carregada (carga mínima e total).
function TechniqueModifiers.chargeRange(params: TechniqueTypes.ChargeParams): (number, number)
	return ChargeRules.multiplier(params.minTime, params), ChargeRules.multiplier(params.fullTime, params)
end

return TechniqueModifiers
