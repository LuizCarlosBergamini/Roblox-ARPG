--!strict
-- Previsão do próprio lançamento (cliente). Ao apertar, o cliente dá um `castId` ao lançamento,
-- desenha a técnica na hora e manda o id ao servidor. O servidor devolve o id nos eventos visuais
-- (TechniqueCast, ProjectileFired, BeamFired) e no TechniqueRejected. Regras:
--   • confirmado: evento com o meu casterId e um castId ainda pendente = eco do que já desenhei
--     (não desenha de novo);
--   • recusado: o servidor recusou → o lançamento sai do livro e o desenho previsto é desfeito;
--   • expirado: passou `ttl` → o id não é mais reconhecido (um evento muito atrasado é desenhado);
--   • de outro jogador, de um clone (castId nil) ou de id desconhecido: desenha normalmente.
-- Tudo puro: o tempo é injetado (CLAUDE.md §9.11).
local PredictionConfig = require(script.Parent.Data.PredictionConfig)

type Config = PredictionConfig.PredictionConfig

export type Book = {
	lastId: number,
	pending: { [number]: number }, -- castId → expira em
}

-- Energia já gasta na previsão por lançamentos que o servidor ainda não processou, em ordem de
-- lançamento.
export type EnergyLedger = { { castId: number, cost: number, expiresAt: number } }

local PredictionRules = {}

function PredictionRules.new(): Book
	return { lastId = 0, pending = {} }
end

-- Abre um lançamento previsto em `now` e devolve o id dele (1..maxCastId, volta a 1 no fim).
function PredictionRules.begin(book: Book, now: number, cfg: Config): number
	local id = book.lastId % cfg.maxCastId + 1
	book.lastId = id
	book.pending[id] = now + cfg.ttl
	return id
end

-- O lançamento `castId` ainda espera eventos do servidor?
function PredictionRules.isPending(book: Book, castId: number?, now: number): boolean
	if castId == nil then
		return false
	end
	local expiresAt = book.pending[castId]
	return expiresAt ~= nil and now < expiresAt
end

-- O evento é o eco de um lançamento que eu já desenhei? (meu, com id pendente)
function PredictionRules.isOwnEcho(book: Book, castId: number?, casterId: number?, myId: number?, now: number): boolean
	return myId ~= nil and casterId == myId and PredictionRules.isPending(book, castId, now)
end

-- Tira o lançamento do livro (recusado pelo servidor). Devolve se ele estava pendente.
function PredictionRules.settle(book: Book, castId: number?, now: number): boolean
	if castId == nil then
		return false
	end
	local was = PredictionRules.isPending(book, castId, now)
	book.pending[castId] = nil
	return was
end

-- Esquece os lançamentos expirados.
function PredictionRules.prune(book: Book, now: number)
	for id, expiresAt in book.pending do
		if now >= expiresAt then
			book.pending[id] = nil
		end
	end
end

-- Anota o custo previsto do lançamento `castId`.
function PredictionRules.spendEnergy(ledger: EnergyLedger, castId: number, cost: number, now: number, cfg: Config)
	table.insert(ledger, { castId = castId, cost = math.max(0, cost), expiresAt = now + cfg.ttl })
end

-- Energia a mostrar quando chega a do servidor: a dele menos o custo do que ainda está a caminho.
-- `lastCastId` = último lançamento que o servidor já tinha processado (aceito ou recusado) ao mandar:
-- ele e os anteriores saem do livro. Pela ordem, não pelo número (o id volta a 1). Pedido que nunca
-- foi processado (limite de chamadas) sai sozinho depois de `ttl`.
function PredictionRules.reconcileEnergy(
	ledger: EnergyLedger,
	serverEnergy: number,
	lastCastId: number?,
	now: number
): number
	local processed = 0
	for index, entry in ledger do
		if entry.castId == lastCastId then
			processed = index
		end
	end
	for index = #ledger, 1, -1 do
		if index <= processed or now >= ledger[index].expiresAt then
			table.remove(ledger, index)
		end
	end
	local energy = serverEnergy
	for _, entry in ledger do
		energy -= entry.cost
	end
	return math.max(0, energy)
end

-- Entre as direções dos projéteis previstos, a que corresponde ao projétil do servidor (a mais
-- próxima, até `matchAngle`). nil = nenhum (o servidor lançou um a mais: desenha o dele).
function PredictionRules.matchDirection(candidates: { Vector3 }, direction: Vector3, cfg: Config): number?
	if direction.Magnitude < 1e-6 then
		return nil
	end
	local unit = direction.Unit
	local best: number? = nil
	local bestAngle = cfg.matchAngle
	for index, candidate in candidates do
		if candidate.Magnitude > 1e-6 then
			local angle = math.acos(math.clamp(candidate.Unit:Dot(unit), -1, 1))
			if angle <= bestAngle then
				best = index
				bestAngle = angle
			end
		end
	end
	return best
end

-- O projétil previsto pode virar o do servidor? Só se o servidor o lançou do mesmo lugar (ele
-- aceitou a origem do cliente); senão o previsto some e o do servidor é desenhado.
function PredictionRules.canAdopt(predictedOrigin: Vector3, serverOrigin: Vector3, cfg: Config): boolean
	return (predictedOrigin - serverOrigin).Magnitude <= cfg.adoptOffset
end

-- Próximo id de carga (1..maxCastId, volta a 1 no fim). Vai no TechniqueChargeStart e no
-- TechniqueRelease; o servidor devolve no ChargeEnded e no TechniqueRejected.
function PredictionRules.nextChargeId(lastId: number, cfg: Config): number
	return lastId % cfg.maxCastId + 1
end

-- O fim/recusa recebido (`received`) é da carga que estou segurando agora (`current`)? Soltar e
-- apertar de novo em menos de uma ida e volta faz o fim (ou o "TooShort") da carga anterior chegar
-- depois de a nova começar: sem o id, ele encerrava a nova no cliente e o servidor ficava
-- carregando sozinho (técnicas "Busy" até rolar). Evento sem id (recusa de outro pedido) nunca
-- encerra a carga atual.
function PredictionRules.endsCurrentCharge(current: number?, received: number?): boolean
	return current ~= nil and received == current
end

return PredictionRules
