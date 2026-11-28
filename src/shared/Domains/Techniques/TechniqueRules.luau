--!strict
-- Regras puras de uso de técnica: slot, recarga, energia e "ocupado" (rolando).
-- Usadas pelo servidor (autoridade) e pelo cliente (só para a UI prever a recarga).
local Types = require(script.Parent.Parent.Parent.Core.Types)
local ModifierStack = require(script.Parent.Parent.Combat.ModifierStack)
local TechniqueTypes = require(script.Parent.TechniqueTypes)

-- slot → instante em que fica pronto
export type Cooldowns = { [number]: number }

export type UseResult = "Ok" | "EmptySlot" | "UnknownTechnique" | "Busy" | "Cooldown" | "Energy"

local TechniqueRules = {}

function TechniqueRules.newCooldowns(): Cooldowns
	return {}
end

-- Ordem das checagens = ordem do motivo devolvido (o mais "estrutural" primeiro).
function TechniqueRules.canUse(
	loadout: TechniqueTypes.Loadout,
	cooldowns: Cooldowns,
	slot: number,
	energy: number,
	now: number,
	isBusy: boolean,
	defs: { [string]: TechniqueTypes.TechniqueDef }
): (UseResult, TechniqueTypes.TechniqueDef?)
	local instance = loadout[slot]
	if not instance then
		return "EmptySlot", nil
	end
	local def = defs[instance.techniqueId]
	if not def then
		return "UnknownTechnique", nil
	end
	if isBusy then
		return "Busy", def
	end
	if TechniqueRules.cooldownRemaining(cooldowns, slot, now) > 0 then
		return "Cooldown", def
	end
	if energy < def.energyCost then
		return "Energy", def
	end
	return "Ok", def
end

function TechniqueRules.commitUse(cooldowns: Cooldowns, slot: number, now: number, cooldown: number)
	cooldowns[slot] = now + math.max(0, cooldown)
end

function TechniqueRules.cooldownRemaining(cooldowns: Cooldowns, slot: number, now: number): number
	local readyAt = cooldowns[slot]
	if readyAt == nil then
		return 0
	end
	return math.max(0, readyAt - now)
end

-- Valor de efeito (ProjectileCount, Pierce, AreaOfEffect...) passando pelo ModifierStack,
-- para que suportes, nós e itens mudem efeitos só adicionando Modifiers (§9.6).
function TechniqueRules.effectStat(
	stack: ModifierStack.ModifierStack,
	tags: { Types.Tag },
	stat: Types.Stat,
	base: number
): number
	return stack:evaluate({ stat }, tags, base)
end

return TechniqueRules
