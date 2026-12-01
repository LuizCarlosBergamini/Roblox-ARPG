--!strict
-- Ficha de atributos do jogador (pura): o que a UI mostra, calculado pelo MESMO ModifierStack
-- e pelas mesmas regras do combate (DefenseRules, SpeedRules, limites do DamageCalculator).
-- O servidor calcula e replica (Remotes.events.CharacterStats); o cliente só desenha.
local Types = require(script.Parent.Parent.Parent.Core.Types)
local Constants = require(script.Parent.Parent.Parent.Core.Constants)
local ModifierStack = require(script.Parent.Parent.Combat.ModifierStack)
local DefenseRules = require(script.Parent.Parent.Combat.DefenseRules)
local SpeedRules = require(script.Parent.Parent.Movement.SpeedRules)

export type Sheet = {
	MaxHealth: number,
	MaxEnergy: number,
	EnergyRegen: number,
	HealthRegen: number,
	Armor: number,
	PhysicalMitigation: number, -- fração evitada de dano Physical pela armadura
	FireResistance: number,
	IceResistance: number,
	LightningResistance: number,
	ShadowResistance: number,
	MoveSpeed: number, -- multiplicador da velocidade de andar (1 = normal)
	CritChance: number,
	CritMultiplier: number,
	LifeLeech: number,
	AttackSpeed: number, -- multiplicador (1 = normal)
}

local NO_TAGS: { Types.Tag } = table.freeze({})

local StatAggregator = {}

-- `baseStats`: stats base da classe (Classes.baseStats); o que faltar começa em 0.
function StatAggregator.sheet(stack: ModifierStack.ModifierStack, baseStats: { [string]: number }): Sheet
	local function value(stat: string, base: number?): number
		return stack:evaluate({ stat }, NO_TAGS, base or baseStats[stat] or 0)
	end
	local armor = DefenseRules.armor(stack)
	return {
		MaxHealth = math.max(0, value("MaxHealth")),
		MaxEnergy = math.max(0, value("MaxEnergy")),
		EnergyRegen = math.max(0, value("EnergyRegen")),
		HealthRegen = math.max(0, value("HealthRegen")),
		Armor = armor,
		PhysicalMitigation = DefenseRules.armorMitigation(armor),
		FireResistance = DefenseRules.resistance(stack, "Fire"),
		IceResistance = DefenseRules.resistance(stack, "Ice"),
		LightningResistance = DefenseRules.resistance(stack, "Lightning"),
		ShadowResistance = DefenseRules.resistance(stack, "Shadow"),
		MoveSpeed = SpeedRules.statMultiplier(stack),
		-- Mesmos limites do DamageCalculator (sem tags: modificadores condicionais ficam de fora).
		CritChance = math.clamp(value("CritChance", Constants.BASE_CRIT_CHANCE), 0, 1),
		CritMultiplier = math.max(1, value("CritMultiplier", Constants.BASE_CRIT_MULTIPLIER)),
		LifeLeech = math.max(0, value("LifeLeech")),
		-- Mesmo piso do TechniqueRules (recarga de técnicas Attack).
		AttackSpeed = math.max(Constants.MIN_ATTACK_SPEED_MULTIPLIER, value("AttackSpeed", 1)),
	}
end

return StatAggregator
