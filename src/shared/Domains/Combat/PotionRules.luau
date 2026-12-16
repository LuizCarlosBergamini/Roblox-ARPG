--!strict
-- Regras da poção de vida (lógica pura; o PotionService aplica e a UI só mostra):
--   • `charges` é um número com fração: 2.5 = 2 cargas prontas e metade da próxima (as mortes
--     enchem aos poucos, PotionConfig.refill*); usar gasta 1 inteira;
--   • usar cura `healFraction` da vida máxima ao longo de `healDuration` s, em ritmo constante;
--   • não dá para usar de novo enquanto a anterior cura (senão três toques curariam 120%);
--   • usar com a vida cheia, sem carga ou morto é recusado e NÃO gasta nada;
--   • checkpoint e renascer enchem tudo (`refillFull`). Cargas não são salvas (entra-se com tudo).
-- Tempo (`now`) sempre injetado (§9.11).
local PotionConfig = require(script.Parent.Data.PotionConfig)

export type State = {
	charges: number,
	healPerSecond: number, -- ritmo da cura em andamento
	healUntil: number, -- instante em que a cura acaba (0 = nenhuma)
	lastTick: number, -- até onde a cura já foi entregue
}

export type UseResult = "Ok" | "Dead" | "NoCharge" | "Busy" | "FullHealth"

-- Erro de ponto flutuante: 12 mortes de 1/12 têm de fechar 1 carga.
local EPSILON = 1e-6

local PotionRules = {}

function PotionRules.newState(config: PotionConfig.PotionConfig?): State
	local cfg = config or PotionConfig
	return { charges = cfg.maxCharges, healPerSecond = 0, healUntil = 0, lastTick = 0 }
end

-- Cargas inteiras prontas (o número da tela).
function PotionRules.wholeCharges(charges: number): number
	return math.floor(charges + EPSILON)
end

-- Quanto da PRÓXIMA carga já foi enchido (0..1), para a barrinha. Cheio de cargas: 0.
function PotionRules.partialFraction(charges: number, config: PotionConfig.PotionConfig?): number
	local cfg = config or PotionConfig
	if charges >= cfg.maxCharges - EPSILON then
		return 0
	end
	local fraction = charges - math.floor(charges + EPSILON)
	return math.clamp(fraction, 0, 1)
end

function PotionRules.isHealing(state: State, now: number): boolean
	return now < state.healUntil
end

function PotionRules.canUse(state: State, now: number, health: number, maxHealth: number, alive: boolean): UseResult
	if not alive then
		return "Dead"
	end
	if PotionRules.isHealing(state, now) then
		return "Busy"
	end
	if PotionRules.wholeCharges(state.charges) < 1 then
		return "NoCharge"
	end
	if health >= maxHealth then
		return "FullHealth"
	end
	return "Ok"
end

-- Gasta uma carga e começa a curar. Só chamar depois de `canUse` = "Ok".
function PotionRules.use(state: State, now: number, maxHealth: number, config: PotionConfig.PotionConfig?)
	local cfg = config or PotionConfig
	state.charges = math.max(0, state.charges - 1)
	local duration = math.max(1e-6, cfg.healDuration)
	state.healPerSecond = math.max(0, maxHealth) * cfg.healFraction / duration
	state.healUntil = now + duration
	state.lastTick = now
end

-- Cura entregue entre o último passo e `now` (limitada ao fim da cura). Chamada a cada frame/tick
-- do servidor: a soma de todos os passos é exatamente healFraction × vida máxima.
function PotionRules.step(state: State, now: number): number
	if state.healUntil <= 0 or now <= state.lastTick then
		return 0
	end
	local upTo = math.min(now, state.healUntil)
	local amount = math.max(0, upTo - state.lastTick) * state.healPerSecond
	state.lastTick = upTo
	if now >= state.healUntil then
		state.healUntil = 0
		state.healPerSecond = 0
	end
	return amount
end

-- A cura em andamento para (morreu).
function PotionRules.cancelHealing(state: State)
	state.healUntil = 0
	state.healPerSecond = 0
end

-- Devolve `amount` de carga (fração), até o máximo.
function PotionRules.refill(state: State, amount: number, config: PotionConfig.PotionConfig?)
	local cfg = config or PotionConfig
	if amount > 0 then
		state.charges = math.min(cfg.maxCharges, state.charges + amount)
	end
end

function PotionRules.refillFull(state: State, config: PotionConfig.PotionConfig?)
	local cfg = config or PotionConfig
	state.charges = cfg.maxCharges
end

-- Quanto de carga uma morte devolve.
function PotionRules.killRefill(isRare: boolean, isBoss: boolean, config: PotionConfig.PotionConfig?): number
	local cfg = config or PotionConfig
	if isBoss then
		return cfg.refillBoss
	end
	return if isRare then cfg.refillRare else cfg.refillNormal
end

return PotionRules
