--!strict
-- Monta o ModifierStack de um monstro a partir de TODAS as fontes (nível, raridade, mods; no
-- futuro, modificadores de área) e lê dele os stats derivados. Nada é multiplicado por fora:
-- o nível vira "More" de fonte "level" (Data/MonsterLevels), a raridade e os mods trazem os
-- próprios Modifiers. O stack fica no combatente, então "Damage" chega ao DamageCalculator.
local Constants = require(script.Parent.Parent.Parent.Core.Constants)
local Types = require(script.Parent.Parent.Parent.Core.Types)
local ModifierStack = require(script.Parent.Parent.Combat.ModifierStack)
local MonsterLevels = require(script.Parent.Data.MonsterLevels)
local MonsterMods = require(script.Parent.Data.MonsterMods)
local MonsterRarity = require(script.Parent.Data.MonsterRarity)
local Monsters = require(script.Parent.Data.Monsters)

export type MonsterStats = {
	maxHealth: number,
	moveSpeed: number,
	mitigation: number,
	attackSpeed: number, -- multiplicador: recarga efetiva = cooldown / attackSpeed
}

local MonsterScaling = {}

local function clampLevel(level: number): number
	return math.clamp(math.floor(level), 1, Constants.MAX_LEVEL)
end

-- Multiplicador de vida/dano no nível (nível 1 = 1).
function MonsterScaling.healthMultiplier(level: number): number
	return (1 + MonsterLevels.healthGrowth) ^ (clampLevel(level) - 1)
end

function MonsterScaling.damageMultiplier(level: number): number
	return (1 + MonsterLevels.damageGrowth) ^ (clampLevel(level) - 1)
end

-- Modifiers do nível (fonte "level").
function MonsterScaling.levelModifiers(level: number): { Types.Modifier }
	return {
		{ stat = "MaxHealth", kind = "More", value = MonsterScaling.healthMultiplier(level) - 1, source = "level" },
		{ stat = "Damage", kind = "More", value = MonsterScaling.damageMultiplier(level) - 1, source = "level" },
	}
end

-- Stack completo e stats derivados. Raridade/mod desconhecidos são ignorados (o roller só
-- produz ids válidos; o spec de dados garante isso).
function MonsterScaling.build(
	def: Monsters.MonsterDef,
	level: number,
	rarity: string,
	mods: { string },
	extra: { Types.Modifier }? -- da área e do grupo (ex.: fonte "party")
): (ModifierStack.ModifierStack, MonsterStats)
	local stack = ModifierStack.new(MonsterScaling.levelModifiers(level))
	local rarityDef = MonsterRarity.defs[rarity]
	if rarityDef then
		stack:addAll(rarityDef.modifiers)
	end
	for _, modId in mods do
		local modDef = MonsterMods[modId]
		if modDef then
			stack:addAll(modDef.modifiers)
		end
	end
	if extra then
		stack:addAll(extra)
	end
	local stats: MonsterStats = {
		maxHealth = math.max(1, stack:evaluate({ "MaxHealth" }, {}, def.maxHealth)),
		moveSpeed = math.max(0, stack:evaluate({ "MoveSpeed" }, {}, def.moveSpeed)),
		mitigation = math.clamp(stack:evaluate({ "Mitigation" }, {}, def.mitigation), 0, Constants.MITIGATION_CAP),
		attackSpeed = math.max(Constants.MIN_ATTACK_SPEED_MULTIPLIER, stack:evaluate({ "AttackSpeed" }, {}, 1)),
	}
	return stack, stats
end

return MonsterScaling
