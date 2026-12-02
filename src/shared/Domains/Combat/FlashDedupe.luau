--!strict
-- Evita o flash de acerto duplo: o cliente mostra o acerto na hora (previsão) e, ~1 RTT depois,
-- o servidor confirma com DamageDealt. Se um flash previsto cobre a confirmação, ela não pisca
-- de novo (o número de dano continua vindo do servidor). Tudo puro: o tempo é injetado.
export type State = { [number]: number } -- id do alvo → instante do flash previsto

local FlashDedupe = {}

function FlashDedupe.new(): State
	return {}
end

-- Registra que o alvo piscou agora por previsão.
function FlashDedupe.mark(state: State, targetId: number, now: number)
	state[targetId] = now
end

-- Chamado quando o servidor confirma um acerto: true se um flash previsto (há até `window`
-- segundos) já cobriu esta confirmação — e o consome, para um segundo acerto piscar de novo.
function FlashDedupe.consume(state: State, targetId: number, now: number, window: number): boolean
	local markedAt = state[targetId]
	if markedAt == nil then
		return false
	end
	state[targetId] = nil
	return now - markedAt <= window
end

-- Esquece marcas velhas (previsões que o servidor nunca confirmou: erro de previsão).
function FlashDedupe.prune(state: State, now: number, window: number)
	for id, markedAt in state do
		if now - markedAt > window then
			state[id] = nil
		end
	end
end

return FlashDedupe
