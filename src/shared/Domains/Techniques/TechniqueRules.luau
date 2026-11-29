--!strict
-- Regras puras de uso de técnica: slot, recarga, energia e "ocupado" (rolando/carregando).
-- Usadas pelo servidor (autoridade) e pelo cliente (só para a UI prever a recarga).
local Types = require(script.Parent.Parent.Parent.Core.Types)
local Constants = require(script.Parent.Parent.Parent.Core.Constants)
local ModifierStack = require(script.Parent.Parent.Combat.ModifierStack)
local SupportResolver = require(script.Parent.SupportResolver)
local TechniqueTypes = require(script.Parent.TechniqueTypes)

-- slot → instante em que fica pronto
export type Cooldowns = { [number]: number }

-- "NoTarget" vem da checagem do efeito (ex.: Passo Relâmpago sem inimigo no alcance).
export type UseResult = "Ok" | "EmptySlot" | "UnknownTechnique" | "Busy" | "Cooldown" | "Energy" | "NoTarget"

local TechniqueRules = {}

function TechniqueRules.newCooldowns(): Cooldowns
	return {}
end

-- Ordem das checagens = ordem do motivo devolvido (o mais "estrutural" primeiro).
-- `supportDefs` (opcional): suportes encaixados mudam o custo (costMultiplier).
function TechniqueRules.canUse(
	loadout: TechniqueTypes.Loadout,
	cooldowns: Cooldowns,
	slot: number,
	energy: number,
	now: number,
	isBusy: boolean,
	defs: { [string]: TechniqueTypes.TechniqueDef },
	supportDefs: SupportResolver.SupportDefs?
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
	local multiplier = if supportDefs then SupportResolver.costMultiplier(instance, def, supportDefs) else 1
	if not TechniqueRules.canAfford(def, energy, multiplier) then
		return "Energy", def
	end
	return "Ok", def
end

-- Custo de energia da técnica. Fonte única para servidor (gasto), cliente (previsão) e UI
-- (número no botão). `costMultiplier` = produto dos suportes (SupportResolver.costMultiplier).
function TechniqueRules.energyCost(def: TechniqueTypes.TechniqueDef, costMultiplier: number?): number
	return math.max(0, def.energyCost * math.max(0, costMultiplier or 1))
end

-- Tem energia para usar? (o botão fica desabilitado enquanto for false)
function TechniqueRules.canAfford(def: TechniqueTypes.TechniqueDef, energy: number, costMultiplier: number?): boolean
	return energy >= TechniqueRules.energyCost(def, costMultiplier)
end

-- Recarga efetiva. Técnicas de golpe (tag "Attack") dividem a recarga pela velocidade de
-- ataque ("AttackSpeed" no stack, base 1): +100% de velocidade = metade da recarga.
-- A velocidade nunca cai abaixo de MIN_ATTACK_SPEED_MULTIPLIER (recarga não explode).
function TechniqueRules.effectiveCooldown(
	def: TechniqueTypes.TechniqueDef,
	stack: ModifierStack.ModifierStack,
	tags: { Types.Tag }
): number
	local base = math.max(0, def.cooldown)
	if not table.find(tags, "Attack") then
		return base
	end
	local speed = math.max(Constants.MIN_ATTACK_SPEED_MULTIPLIER, stack:evaluate({ "AttackSpeed" }, tags, 1))
	return base / speed
end

-- Texto do custo no botão: inteiro arredondado, nunca negativo.
function TechniqueRules.formatCost(cost: number): string
	return tostring(math.max(0, math.floor(cost + 0.5)))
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

-- Quanto da recarga ainda falta, de 1 (acabou de usar) a 0 (pronta), para a UI.
-- `duration` = a recarga EFETIVA registrada no uso (velocidade de ataque já aplicada): dividir
-- pela recarga base fazia a barra começar abaixo de cheia com velocidade de ataque.
function TechniqueRules.cooldownFraction(remaining: number, duration: number): number
	if duration <= 0 or remaining <= 0 then
		return 0
	end
	return math.clamp(remaining / duration, 0, 1)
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
