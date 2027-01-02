--!strict
-- FONTE ÚNICA da fórmula de dano (CLAUDE.md §9):
--   dano = (base + adicionado) × (1 + Σ aumentado) × Π(1 + mais) × crítico × (1 + Choque do alvo) × (1 − mitigação)
-- Stats de dano de um golpe: "Damage" (genérico) + "<Tipo>Damage" (ex.: "FireDamage").
-- Flat nesses stats = dano adicionado. RNG sempre injetado (CLAUDE.md §9.2).
local Types = require(script.Parent.Parent.Parent.Core.Types)
local Constants = require(script.Parent.Parent.Parent.Core.Constants)
local ModifierStack = require(script.Parent.ModifierStack)

export type HitInput = {
	baseDamage: number,
	damageType: Types.DamageType,
	tags: { Types.Tag },
	attackerStack: ModifierStack.ModifierStack,
	mitigation: number, -- 0..1, vinda do defensor; limitada a MITIGATION_CAP
	-- Dano a mais que o alvo recebe por estar em Choque (AilmentRules.shockMore); nil = 0. Entra aqui,
	-- e não como mitigação negativa, porque a mitigação nunca passa de 0 para baixo.
	targetDamageMore: number?,
}

export type DamageResult = {
	amount: number,
	isCrit: boolean,
	flat: number,
	increased: number,
	more: number,
	critChance: number,
	critMultiplier: number,
	mitigation: number,
}

export type DamagePreview = {
	nonCrit: number,
	crit: number,
	critChance: number,
}

local DamageCalculator = {}

local function damageStats(damageType: Types.DamageType): { Types.Stat }
	return { "Damage", damageType .. "Damage" }
end

local function resolveCrit(hit: HitInput): (number, number)
	local chance = hit.attackerStack:evaluate({ "CritChance" }, hit.tags, Constants.BASE_CRIT_CHANCE)
	local multiplier = hit.attackerStack:evaluate({ "CritMultiplier" }, hit.tags, Constants.BASE_CRIT_MULTIPLIER)
	-- Crítico nunca reduz o dano.
	return math.clamp(chance, 0, 1), math.max(1, multiplier)
end

-- Única implementação da fórmula; compute e preview passam por aqui.
local function calculate(hit: HitInput, isCrit: boolean): DamageResult
	local totals = hit.attackerStack:sum(damageStats(hit.damageType), hit.tags)
	local critChance, critMultiplier = resolveCrit(hit)
	local mitigation = math.clamp(hit.mitigation, 0, Constants.MITIGATION_CAP)

	local amount = ModifierStack.apply(hit.baseDamage, totals)
		* (if isCrit then critMultiplier else 1)
		* (1 + math.max(0, hit.targetDamageMore or 0))
		* (1 - mitigation * 0.5)

	return {
		amount = math.max(0, amount),
		isCrit = isCrit,
		flat = totals.flat,
		increased = totals.increased,
		more = totals.more,
		critChance = critChance,
		critMultiplier = critMultiplier,
		mitigation = mitigation,
	}
end

function DamageCalculator.compute(hit: HitInput, rng: Random): DamageResult
	local critChance = resolveCrit(hit)
	local isCrit = critChance > 0 and rng:NextNumber() < critChance
	return calculate(hit, isCrit)
end

-- Para tooltips: mesmos números do servidor, sem rolar crítico.
function DamageCalculator.preview(hit: HitInput): DamagePreview
	local nonCrit = calculate(hit, false)
	return {
		nonCrit = nonCrit.amount,
		crit = calculate(hit, true).amount,
		critChance = nonCrit.critChance,
	}
end

return DamageCalculator
