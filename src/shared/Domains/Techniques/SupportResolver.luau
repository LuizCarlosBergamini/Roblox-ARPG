--!strict
-- Resolve uma técnica com seus suportes numa visão única para lançar (CLAUDE.md §3, §9.6).
-- Junta numa lista só os modificadores de QUALQUER fonte (jogador/itens/passivas via
-- `baseModifiers`, suportes encaixados e, no futuro, nós da mini-árvore) num ModifierStack
-- NOVO por lançamento — o stack do lançador nunca é alterado.
-- Usado pelo servidor (autoridade) e pelo cliente (custo no botão, painel de suportes).
local Types = require(script.Parent.Parent.Parent.Core.Types)
local Constants = require(script.Parent.Parent.Parent.Core.Constants)
local ModifierStack = require(script.Parent.Parent.Combat.ModifierStack)
local TagMatcher = require(script.Parent.Parent.Combat.TagMatcher)
local TechniqueTypes = require(script.Parent.TechniqueTypes)

export type SupportDefs = { [string]: TechniqueTypes.SupportDef }

export type Resolved = {
	def: TechniqueTypes.TechniqueDef,
	tags: { Types.Tag },
	damageType: Types.DamageType,
	castType: TechniqueTypes.CastType,
	echoMode: TechniqueTypes.EchoMode,
	stack: ModifierStack.ModifierStack, -- base + suportes ativos (novo a cada resolve)
	supportModifiers: { Types.Modifier }, -- só os dos suportes ativos (o Eco repassa aos clones)
	costMultiplier: number,
	activeSupports: { string }, -- encaixados e compatíveis, na ordem dos slots
	inactiveSupports: { string }, -- encaixados mas desconhecidos/incompatíveis (não fazem nada)
}

-- Conversão total exige que a soma de ConvertTo<Tipo> chegue a 100%.
local FULL_CONVERSION = 1

local SupportResolver = {}

-- O suporte afeta esta técnica? Regra única (servidor, resolver e UI).
function SupportResolver.isCompatible(support: TechniqueTypes.SupportDef, def: TechniqueTypes.TechniqueDef): boolean
	return TagMatcher.hasAny(def.tags, support.requiredTags, support.excludedTags)
end

-- Suportes encaixados e compatíveis, na ordem dos slots (ids repetidos contam uma vez).
function SupportResolver.activeSupports(
	instance: TechniqueTypes.TechniqueInstance,
	def: TechniqueTypes.TechniqueDef,
	supportDefs: SupportDefs
): ({ TechniqueTypes.SupportDef }, { string })
	local active: { TechniqueTypes.SupportDef } = {}
	local inactive: { string } = {}
	local seen: { [string]: boolean } = {}
	for _, supportId in instance.supportSlots do
		if typeof(supportId) == "string" and not seen[supportId] then
			seen[supportId] = true
			local support = supportDefs[supportId]
			if support and SupportResolver.isCompatible(support, def) then
				table.insert(active, support)
			else
				table.insert(inactive, supportId)
			end
		end
	end
	return active, inactive
end

-- Produto dos costMultiplier dos suportes ativos (1 sem suportes; nunca negativo).
function SupportResolver.costMultiplier(
	instance: TechniqueTypes.TechniqueInstance,
	def: TechniqueTypes.TechniqueDef,
	supportDefs: SupportDefs
): number
	local multiplier = 1
	for _, support in (SupportResolver.activeSupports(instance, def, supportDefs)) do
		multiplier *= math.max(0, support.costMultiplier)
	end
	return multiplier
end

-- Tipo de dano após conversão: o tipo com maior ConvertTo<Tipo> ≥ 100% vence (empate: ordem
-- de Constants.DAMAGE_TYPES); abaixo de 100% mantém o tipo base. Conversão parcial
-- (dividir o golpe em vários tipos) fica para quando houver fonte de conversão parcial.
function SupportResolver.convertedDamageType(
	stack: ModifierStack.ModifierStack,
	tags: { Types.Tag },
	base: Types.DamageType
): Types.DamageType
	local best: Types.DamageType = base
	local bestValue = FULL_CONVERSION - 1e-9
	for _, damageType in Constants.DAMAGE_TYPES do
		local value = stack:evaluate({ "ConvertTo" .. damageType }, tags, 0)
		if value > bestValue then
			best = damageType :: Types.DamageType
			bestValue = value
		end
	end
	return best
end

function SupportResolver.resolve(
	def: TechniqueTypes.TechniqueDef,
	instance: TechniqueTypes.TechniqueInstance,
	supportDefs: SupportDefs,
	baseModifiers: { Types.Modifier }?
): Resolved
	local active, inactive = SupportResolver.activeSupports(instance, def, supportDefs)

	local stack = ModifierStack.new(baseModifiers)
	local supportModifiers: { Types.Modifier } = {}
	local activeIds: { string } = {}
	local costMultiplier = 1
	local castType: TechniqueTypes.CastType = def.castType
	local echoMode: TechniqueTypes.EchoMode = "Mirror"
	for _, support in active do
		table.insert(activeIds, support.id)
		costMultiplier *= math.max(0, support.costMultiplier)
		for _, modifier in support.modifiers do
			table.insert(supportModifiers, modifier)
		end
		local overrides = support.overrides
		if overrides then
			castType = overrides.castType or castType
			echoMode = overrides.echoMode or echoMode
		end
	end
	stack:addAll(supportModifiers)

	return {
		def = def,
		tags = def.tags,
		damageType = SupportResolver.convertedDamageType(stack, def.tags, def.damageType),
		castType = castType,
		echoMode = echoMode,
		stack = stack,
		supportModifiers = supportModifiers,
		costMultiplier = costMultiplier,
		activeSupports = activeIds,
		inactiveSupports = inactive,
	}
end

return SupportResolver
