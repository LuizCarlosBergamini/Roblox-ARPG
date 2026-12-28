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
-- "SafeZone" = o place não permite técnicas (hub; PlaceConfig.allowsTechniques).
export type UseResult =
	"Ok"
	| "SafeZone"
	| "EmptySlot"
	| "UnknownTechnique"
	| "Busy"
	| "Cooldown"
	| "Energy"
	| "NoTarget"

local TechniqueRules = {}

function TechniqueRules.newCooldowns(): Cooldowns
	return {}
end

-- Ordem das checagens = ordem do motivo devolvido (o mais "estrutural" primeiro).
-- `supportDefs` (opcional): suportes encaixados mudam o custo (costMultiplier).
-- `grace` (opcional, só no servidor, RewindConfig.ARRIVAL_GRACE): a recarga é medida pela chegada
-- dos pedidos, que varia com a rede; o pedido feito na hora certa pode chegar até `grace` antes.
-- `safeZone` (opcional): zona segura recusa tudo, antes de qualquer outra checagem.
function TechniqueRules.canUse(
	loadout: TechniqueTypes.Loadout,
	cooldowns: Cooldowns,
	slot: number,
	energy: number,
	now: number,
	isBusy: boolean,
	defs: { [string]: TechniqueTypes.TechniqueDef },
	supportDefs: SupportResolver.SupportDefs?,
	grace: number?,
	safeZone: boolean?
): (UseResult, TechniqueTypes.TechniqueDef?)
	if safeZone then
		return "SafeZone", nil
	end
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
	if TechniqueRules.cooldownRemaining(cooldowns, slot, now) > math.max(0, grace or 0) then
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

-- Registra o uso em `now`. Uso aceito antes do fim da recarga (folga de chegada do servidor): a
-- próxima conta do fim da anterior, então a folga absorve jitter sem encurtar a recarga média.
function TechniqueRules.commitUse(cooldowns: Cooldowns, slot: number, now: number, cooldown: number)
	cooldowns[slot] = math.max(now, cooldowns[slot] or now) + math.max(0, cooldown)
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

-- Slot da barra onde a técnica está (nil se não está).
function TechniqueRules.slotOf(loadout: TechniqueTypes.Loadout, techniqueId: string): number?
	for slot = 1, TechniqueTypes.BAR_SIZE do
		local instance = loadout[slot]
		if instance and instance.techniqueId == techniqueId then
			return slot
		end
	end
	return nil
end

-- Técnica recém-desbloqueada entra sozinha no primeiro slot vazio da barra, com
-- `supportSlotCount` slots de suporte vazios. Devolve o slot, ou nil se ela já está na barra
-- ou se a barra está cheia (a técnica continua possuída, só fora da barra).
function TechniqueRules.autoFill(
	loadout: TechniqueTypes.Loadout,
	techniqueId: string,
	supportSlotCount: number
): number?
	if TechniqueRules.slotOf(loadout, techniqueId) then
		return nil
	end
	for slot = 1, TechniqueTypes.BAR_SIZE do
		if loadout[slot] == nil then
			loadout[slot] = TechniqueTypes.newInstance(techniqueId, supportSlotCount)
			return slot
		end
	end
	return nil
end

-- Tira a técnica da barra (os suportes encaixados nela saem junto, mas continuam possuídos).
-- Devolve o slot esvaziado, ou nil se ela não estava na barra.
function TechniqueRules.removeTechnique(loadout: TechniqueTypes.Loadout, techniqueId: string): number?
	local slot = TechniqueRules.slotOf(loadout, techniqueId)
	if slot then
		loadout[slot] = nil
	end
	return slot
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

-- Raio de um golpe em área (studs), com AreaOfEffect. Quem julga o dano manda ESTE número ao cliente,
-- para o anel desenhado ter o mesmo tamanho da área que acerta.
function TechniqueRules.areaRadius(stack: ModifierStack.ModifierStack, tags: { Types.Tag }, base: number): number
	return math.max(0, TechniqueRules.effectStat(stack, tags, "AreaOfEffect", base))
end

return TechniqueRules
