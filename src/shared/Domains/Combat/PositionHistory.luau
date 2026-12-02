--!strict
-- Histórico curto de posições (buffer circular) para o servidor "voltar no tempo": onde o
-- monstro estava no instante que o jogador estava vendo (lag compensation, CLAUDE.md §15).
-- Tudo puro: o tempo (`t`, em segundos de servidor) é injetado por quem chama.
--   • `push(t, position)`: grava uma amostra; instante repetido ou mais velho que o último é
--     ignorado (o histórico nunca anda para trás);
--   • `sampleAt(t)`: interpola entre as duas amostras que cercam `t`; antes da mais velha ou
--     depois da mais nova devolve a ponta (nunca extrapola); vazio devolve nil.
export type History = {
	capacity: number,
	times: { number },
	positions: { Vector3 },
	-- Índice (1..capacity) onde entra a próxima amostra; `count` = quantas há (até capacity).
	head: number,
	count: number,
}

local PositionHistory = {}

function PositionHistory.new(capacity: number): History
	assert(capacity >= 2, "[PositionHistory] precisa de capacidade >= 2 para interpolar")
	return { capacity = capacity, times = {}, positions = {}, head = 1, count = 0 }
end

-- i-ésima amostra em ordem cronológica (1 = mais velha, count = mais nova).
local function slot(history: History, i: number): number
	-- A mais nova está em `head - 1`; a mais velha, `count - 1` posições antes dela.
	return (history.head - history.count + i - 2) % history.capacity + 1
end

-- Esquece tudo (o relógio de quem alimenta voltou no tempo).
function PositionHistory.clear(history: History)
	table.clear(history.times)
	table.clear(history.positions)
	history.head = 1
	history.count = 0
end

function PositionHistory.size(history: History): number
	return history.count
end

function PositionHistory.push(history: History, t: number, position: Vector3)
	if history.count > 0 then
		local newest = history.times[slot(history, history.count)]
		if t <= newest then
			return
		end
	end
	history.times[history.head] = t
	history.positions[history.head] = position
	history.head = history.head % history.capacity + 1
	history.count = math.min(history.count + 1, history.capacity)
end

-- Tempo da amostra mais velha / mais nova (nil se vazio).
function PositionHistory.oldestTime(history: History): number?
	if history.count == 0 then
		return nil
	end
	return history.times[slot(history, 1)]
end

function PositionHistory.newestTime(history: History): number?
	if history.count == 0 then
		return nil
	end
	return history.times[slot(history, history.count)]
end

function PositionHistory.sampleAt(history: History, t: number): Vector3?
	local count = history.count
	if count == 0 then
		return nil
	end
	local oldest = slot(history, 1)
	if t <= history.times[oldest] then
		return history.positions[oldest]
	end
	local newest = slot(history, count)
	if t >= history.times[newest] then
		return history.positions[newest]
	end
	-- Procura de trás para frente: os instantes pedidos quase sempre são recentes.
	for i = count - 1, 1, -1 do
		local before = slot(history, i)
		local beforeTime = history.times[before]
		if t >= beforeTime then
			local after = slot(history, i + 1)
			local span = history.times[after] - beforeTime
			local alpha = if span > 0 then (t - beforeTime) / span else 1
			return history.positions[before]:Lerp(history.positions[after], alpha)
		end
	end
	return history.positions[oldest]
end

return PositionHistory
