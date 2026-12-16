--!strict
-- Regras puras dos efeitos elementais (Data/Ailments). O servidor guarda um `State` por combatente
-- (jogador ou monstro) e chama estas funções; nada aqui toca em Instances, rede ou relógio (`now`
-- sempre injetado, §9.11).
--   • só a instância MAIS FORTE de cada efeito conta: um golpe mais fraco não substitui, um igual ou
--     mais forte renova a duração;
--   • Burn: dano por segundo = 30% do dano do golpe / 3 s; sai em passos (BURN_TICK_INTERVAL) e a soma
--     de todos os passos é exatamente o total, sem crítico, esquiva, roubo de vida ou novos efeitos;
--   • Chill/Shock: a resistência ao elemento os enfraquece (Burn não, ver Data/Ailments).
local Ailments = require(script.Parent.Data.Ailments)

export type Active = {
	magnitude: number, -- Burn: dano por segundo; Chill: lentidão (fração); Shock: dano a mais (fração)
	expiresAt: number,
	lastTick: number, -- Burn: até onde o dano já foi entregue
	sourceId: number?, -- quem causou (crédito de XP/morte na queimadura)
}

-- kind → instância ativa
export type State = { [string]: Active? }

export type StepResult = {
	burn: number, -- dano da queimadura devido agora (0 se nenhum)
	burnSourceId: number?,
	ended: { string }, -- efeitos que acabaram neste passo
}

local AilmentRules = {}

function AilmentRules.newState(): State
	return {}
end

-- Qual efeito um golpe deste tipo de dano causa (nil = nenhum: Physical, Shadow).
function AilmentRules.kindFor(damageType: string, config: typeof(Ailments)?): string?
	local cfg = config or Ailments
	for _, kind in cfg.KINDS do
		if cfg.defs[kind].damageType == damageType then
			return kind
		end
	end
	return nil
end

-- Força do efeito que um golpe de `damage` (já com crítico, Choque e mitigação) causa num alvo com
-- `resistance` (fração) ao elemento. 0 = nada (dano zero).
function AilmentRules.magnitudeFromHit(
	kind: string,
	damage: number,
	resistance: number,
	config: typeof(Ailments)?
): number
	local cfg = config or Ailments
	local def = cfg.defs[kind]
	if not def or damage <= 0 then
		return 0
	end
	if kind == "Burn" then
		return damage * def.magnitude / math.max(1e-6, def.duration)
	end
	local weakened = if def.resistable then 1 - math.clamp(resistance, 0, 1) else 1
	return def.magnitude * weakened
end

-- Aplica o efeito. true = entrou (ou renovou); false = ignorado por haver um mais forte ativo.
function AilmentRules.apply(
	state: State,
	kind: string,
	magnitude: number,
	now: number,
	sourceId: number?,
	config: typeof(Ailments)?
): boolean
	local cfg = config or Ailments
	local def = cfg.defs[kind]
	if not def or magnitude <= 0 then
		return false
	end
	local current = state[kind]
	if current and now < current.expiresAt and magnitude < current.magnitude then
		return false
	end
	state[kind] = { magnitude = magnitude, expiresAt = now + def.duration, lastTick = now, sourceId = sourceId }
	return true
end

function AilmentRules.isActive(state: State, kind: string, now: number): boolean
	local instance = state[kind]
	return instance ~= nil and now < instance.expiresAt
end

-- Força do efeito agora (0 se inativo).
function AilmentRules.magnitude(state: State, kind: string, now: number): number
	local instance = state[kind]
	if instance and now < instance.expiresAt then
		return instance.magnitude
	end
	return 0
end

-- Dano a mais que o alvo recebe agora (Choque), para o DamageCalculator.
function AilmentRules.shockMore(state: State, now: number): number
	return AilmentRules.magnitude(state, "Shock", now)
end

-- Multiplicador de velocidade de andar agora (Resfriamento): 1 sem efeito; nunca abaixo de 0.
function AilmentRules.chillMultiplier(state: State, now: number): number
	return math.max(0, 1 - AilmentRules.magnitude(state, "Chill", now))
end

-- Um passo do tempo: entrega a queimadura devida e retira o que acabou. A queimadura sai a cada
-- BURN_TICK_INTERVAL e o resto no fim; a soma dos passos fecha o total exato.
function AilmentRules.step(state: State, now: number, config: typeof(Ailments)?): StepResult
	local cfg = config or Ailments
	local result: StepResult = { burn = 0, burnSourceId = nil, ended = {} }

	local burn = state.Burn
	if burn then
		local finished = now >= burn.expiresAt
		if finished or now - burn.lastTick >= cfg.BURN_TICK_INTERVAL then
			local upTo = math.min(now, burn.expiresAt)
			result.burn = math.max(0, upTo - burn.lastTick) * burn.magnitude
			result.burnSourceId = burn.sourceId
			burn.lastTick = upTo
		end
		if finished then
			state.Burn = nil
			table.insert(result.ended, "Burn")
		end
	end
	for _, kind in cfg.KINDS do
		local instance = state[kind]
		if kind ~= "Burn" and instance and now >= instance.expiresAt then
			state[kind] = nil
			table.insert(result.ended, kind)
		end
	end
	return result
end

-- Alguma coisa ativa? (o servidor só percorre quem tem.)
function AilmentRules.any(state: State): boolean
	return next(state) ~= nil
end

-- Remove tudo (morte). Devolve o que estava ativo, para o cliente apagar os ícones.
function AilmentRules.clear(state: State): { string }
	local cleared: { string } = {}
	for kind in state do
		table.insert(cleared, kind)
	end
	table.sort(cleared)
	table.clear(state)
	return cleared
end

return AilmentRules
