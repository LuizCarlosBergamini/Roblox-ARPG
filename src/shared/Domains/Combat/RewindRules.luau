--!strict
-- Regras do rewind: quanto o servidor aceita voltar no tempo a pedido do cliente. O instante que
-- o cliente diz que estava vendo (`renderTime`, no relógio do servidor) é sempre limitado: o
-- servidor continua a autoridade (CLAUDE.md §9.1) e um cliente adulterado só ganha, no máximo,
-- `maxRewind` de recuo — a latência + o buffer que um jogador honesto teria.
local RewindRules = {}

-- Instante do servidor em que o golpe deve ser julgado.
--   • nil, NaN ou no futuro → `serverNow` (sem recuo);
--   • mais velho que `serverNow - maxRewind` → `serverNow - maxRewind`.
function RewindRules.clampTime(claimed: number?, serverNow: number, maxRewind: number): number
	if claimed == nil or claimed ~= claimed or claimed == math.huge or claimed == -math.huge then
		return serverNow
	end
	if claimed >= serverNow then
		return serverNow
	end
	return math.max(claimed, serverNow - maxRewind)
end

-- Quanto o julgamento está atrás do relógio do servidor (s, nunca negativo).
function RewindRules.lag(rewindTime: number, serverNow: number): number
	return math.max(0, serverNow - rewindTime)
end

return RewindRules
