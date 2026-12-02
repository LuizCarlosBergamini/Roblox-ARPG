--!strict
-- Previsão do próprio lançamento no cliente (PredictionRules): o cliente desenha a técnica na hora
-- e reconhece, pelo `castId`, os eventos do servidor que repetem o que ele já desenhou.
export type PredictionConfig = {
	-- s: quanto tempo um lançamento previsto espera os eventos do servidor. Cobre a ida e volta e
	-- os disparos atrasados da Carga Dupla; depois disso um evento atrasado é desenhado normalmente.
	ttl: number,
	-- Maior castId (o contador volta a 1 depois dele); o schema do Remotes usa o mesmo limite.
	maxCastId: number,
	-- rad: maior diferença de direção entre um projétil previsto e o do servidor para serem o mesmo.
	matchAngle: number,
	-- studs: se a origem do servidor ficou mais longe que isso da prevista (o servidor não aceitou
	-- a origem do cliente), o projétil previsto some e o do servidor é desenhado.
	adoptOffset: number,
}

local config: PredictionConfig = {
	ttl = 3,
	maxCastId = 1000000,
	matchAngle = math.rad(3),
	adoptOffset = 1.5,
}

return table.freeze(config)
