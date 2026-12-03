--!strict
-- Lista de coletas à esquerda (lógica pura; tempo injetado). Coletas da mesma chave (ex.:
-- shard do mesmo affix) viram uma linha só com a soma, que renova o tempo e desce para o fim;
-- a lista nunca passa de `max` linhas (as mais velhas saem antes do tempo).
export type Line = {
	key: string,
	amount: number,
	expiresAt: number,
	order: number, -- maior = mais nova (vai embaixo)
}

export type Feed = {
	lines: { Line }, -- da mais velha para a mais nova
	nextOrder: number,
}

local PickupFeed = {}

function PickupFeed.new(): Feed
	return { lines = {}, nextOrder = 0 }
end

-- Tira as linhas vencidas (borda inclusa: em `expiresAt` já saiu). true = mudou algo.
function PickupFeed.expire(feed: Feed, now: number): boolean
	local changed = false
	for index = #feed.lines, 1, -1 do
		if now >= feed.lines[index].expiresAt then
			table.remove(feed.lines, index)
			changed = true
		end
	end
	return changed
end

-- Soma na linha da mesma chave (ou cria uma), renova o tempo, põe no fim e corta em `max`.
function PickupFeed.push(feed: Feed, key: string, amount: number, now: number, duration: number, max: number)
	PickupFeed.expire(feed, now)
	feed.nextOrder += 1
	local line: Line? = nil
	for index, existing in feed.lines do
		if existing.key == key then
			line = table.remove(feed.lines, index)
			break
		end
	end
	local entry: Line = line or { key = key, amount = 0, expiresAt = 0, order = 0 }
	entry.amount += amount
	entry.expiresAt = now + duration
	entry.order = feed.nextOrder
	table.insert(feed.lines, entry)
	while #feed.lines > math.max(1, math.floor(max)) do
		table.remove(feed.lines, 1)
	end
end

return PickupFeed
