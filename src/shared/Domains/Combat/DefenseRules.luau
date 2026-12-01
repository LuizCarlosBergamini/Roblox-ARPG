--!strict
-- Regras puras de defesa do alvo (CLAUDE.md §9.6: tudo vem do mesmo ModifierStack).
--   • Physical: armadura ("Armor") → armadura / (armadura + ARMOR_K);
--   • elementos: "<Tipo>Resistance" (fração), limitada a RESISTANCE_CAP; negativa é permitida.
-- O resultado SOMA à mitigação base do combatente; o teto final (MITIGATION_CAP) e o piso 0
-- continuam sendo aplicados só pelo DamageCalculator (fórmula única).
local Types = require(script.Parent.Parent.Parent.Core.Types)
local Constants = require(script.Parent.Parent.Parent.Core.Constants)
local ModifierStack = require(script.Parent.ModifierStack)

local NO_TAGS: { Types.Tag } = table.freeze({})

local DefenseRules = {}

-- Armadura total do stack (Flat + Increased + More), nunca negativa.
function DefenseRules.armor(stack: ModifierStack.ModifierStack): number
	return math.max(0, stack:evaluate({ "Armor" }, NO_TAGS, 0))
end

-- Fração de dano Physical evitada por `armor` (0 sem armadura; tende a 1, nunca chega).
function DefenseRules.armorMitigation(armor: number): number
	if armor <= 0 then
		return 0
	end
	return armor / (armor + Constants.ARMOR_K)
end

-- Resistência elemental do stack para `damageType`, limitada a RESISTANCE_CAP (sem piso).
function DefenseRules.resistance(stack: ModifierStack.ModifierStack, damageType: Types.DamageType): number
	local value = stack:evaluate({ damageType .. "Resistance" }, NO_TAGS, 0)
	return math.min(value, Constants.RESISTANCE_CAP)
end

-- Redução vinda das defesas do stack contra `damageType` (sem a mitigação base).
function DefenseRules.reduction(stack: ModifierStack.ModifierStack, damageType: Types.DamageType): number
	if damageType == "Physical" then
		return DefenseRules.armorMitigation(DefenseRules.armor(stack))
	end
	return DefenseRules.resistance(stack, damageType)
end

-- Mitigação a passar ao DamageCalculator: base do combatente + defesas do stack. Pode passar de
-- MITIGATION_CAP ou ficar negativa; o DamageCalculator limita (por isso resistência negativa,
-- hoje, só desconta de outras mitigações: a fórmula única não aceita mitigação abaixo de 0).
function DefenseRules.mitigation(
	stack: ModifierStack.ModifierStack,
	damageType: Types.DamageType,
	baseMitigation: number
): number
	return baseMitigation + DefenseRules.reduction(stack, damageType)
end

return DefenseRules
