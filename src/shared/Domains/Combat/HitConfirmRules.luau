--!strict
-- Regras puras da confirmação de golpes em jogadores, a favor do jogador.
--   • Medida da ida e volta (RTT): o servidor manda uma sonda, o cliente devolve na hora.
--   • Espera de cada jogador: RTT + atraso de réplica, presa entre o mínimo e o máximo.
--   • Fila: quais golpes pendentes já venceram.
--   • Acerta? Só se o atacante e o alvo seguem vivos (o mesmo personagem) e o jogador estava
--     dentro tanto na hora do golpe quanto na posição mais nova.
-- Tempo sempre injetado (`now`), nunca os.clock() aqui (CLAUDE.md §9.11).
local HitConfirmConfig = require(script.Parent.Data.HitConfirmConfig)

type Config = HitConfirmConfig.HitConfirmConfig

-- Sondas de um jogador: ids enviados e quando; média da ida e volta.
export type LatencyState = {
	nextId: number,
	sent: { [number]: number }, -- id → instante do envio
	lastProbe: number?,
	rtt: number?, -- nil até a primeira medida válida
}

-- Golpe esperando a confirmação.
export type Pending<T> = { dueAt: number, value: T }

export type LandCheck = {
	attackerAlive: boolean,
	targetAlive: boolean,
	sameTarget: boolean, -- o alvo ainda é o mesmo personagem (não renasceu)
	insideAtStrike: boolean,
	insideNow: boolean,
}

local HitConfirmRules = {}

function HitConfirmRules.newLatency(): LatencyState
	return { nextId = 0, sent = {}, lastProbe = nil, rtt = nil }
end

-- Hora de mandar outra sonda?
function HitConfirmRules.probeDue(state: LatencyState, now: number, cfg: Config): boolean
	local last = state.lastProbe
	return last == nil or now - last >= cfg.PROBE_INTERVAL
end

-- Registra uma sonda nova e devolve o id dela. Esquece as que passaram do prazo (eco perdido).
function HitConfirmRules.startProbe(state: LatencyState, now: number, cfg: Config): number
	for id, sentAt in state.sent do
		if now - sentAt > cfg.PROBE_TIMEOUT then
			state.sent[id] = nil
		end
	end
	state.nextId += 1
	state.sent[state.nextId] = now
	state.lastProbe = now
	return state.nextId
end

-- Junta uma medida à média. Medida inválida (NaN, negativa, além do prazo) é ignorada.
-- Devolve se usou a medida.
function HitConfirmRules.addSample(state: LatencyState, sample: number, cfg: Config): boolean
	if sample ~= sample or sample < 0 or sample > cfg.PROBE_TIMEOUT then
		return false
	end
	local current = state.rtt
	if current == nil then
		state.rtt = sample
	else
		local weight = math.clamp(cfg.RTT_SMOOTHING, 0, 1)
		state.rtt = current + (sample - current) * weight
	end
	return true
end

-- O eco de uma sonda chegou. Só conta uma vez por id e só ids que o servidor mandou (um eco
-- inventado ou repetido não mexe na média). Devolve a medida usada, ou nil.
function HitConfirmRules.onEcho(state: LatencyState, id: number, now: number, cfg: Config): number?
	local sentAt = state.sent[id]
	if sentAt == nil then
		return nil
	end
	state.sent[id] = nil
	local sample = now - sentAt
	if HitConfirmRules.addSample(state, sample, cfg) then
		return sample
	end
	return nil
end

-- Quanto esperar antes de confirmar um golpe neste jogador. Sem medida ainda: só o atraso de
-- réplica (o mínimo razoável), sempre dentro de [MIN_GRACE, MAX_GRACE].
function HitConfirmRules.graceFor(rtt: number?, cfg: Config): number
	local measured = if rtt and rtt == rtt and rtt > 0 then rtt else 0
	local grace = measured + math.max(0, cfg.REPLICATION_DELAY)
	return math.clamp(grace, cfg.MIN_GRACE, math.max(cfg.MIN_GRACE, cfg.MAX_GRACE))
end

-- Põe um golpe na fila.
function HitConfirmRules.enqueue<T>(queue: { Pending<T> }, value: T, dueAt: number)
	table.insert(queue, { dueAt = dueAt, value = value })
end

-- Tira da fila os golpes vencidos (dueAt ≤ now), em ordem de vencimento (empate: ordem de
-- chegada). Os outros ficam na fila, na mesma ordem.
function HitConfirmRules.takeDue<T>(queue: { Pending<T> }, now: number): { T }
	local due: { Pending<T> } = {}
	local keep: { Pending<T> } = {}
	for _, entry in queue do
		table.insert(if entry.dueAt <= now then due else keep, entry)
	end
	if #due == 0 then
		return {}
	end
	table.clear(queue)
	for _, entry in keep do
		table.insert(queue, entry)
	end
	-- table.sort não é estável: o índice original desempata.
	local order: { [Pending<T>]: number } = {}
	for index, entry in due do
		order[entry] = index
	end
	table.sort(due, function(a, b)
		if a.dueAt ~= b.dueAt then
			return a.dueAt < b.dueAt
		end
		return order[a] < order[b]
	end)
	local values: { T } = {}
	for _, entry in due do
		table.insert(values, entry.value)
	end
	return values
end

-- O golpe confirma? Na dúvida, a favor do jogador: qualquer condição falsa = não acerta.
function HitConfirmRules.shouldLand(check: LandCheck): boolean
	return check.attackerAlive and check.targetAlive and check.sameTarget and check.insideAtStrike and check.insideNow
end

return HitConfirmRules
