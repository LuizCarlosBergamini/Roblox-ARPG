--!strict
-- Regras do julgamento de golpes de monstro em jogadores pelo relógio de quem viu (CLAUDE.md §15).
-- O golpe acontece no instante T do servidor (`strikeAt`). O cliente desenha o monstro nesse
-- instante e manda a própria pose rotulada pelo mesmo relógio (`PlayerPose`); o servidor espera a
-- pose cobrir T e julga o golpe contra a posição que o jogador tinha em T. Sem pose a tempo
-- (cliente lento, adulterado ou sem monstros desenhados), cai na posição do servidor.
-- Tudo puro: o tempo é injetado, nunca os.clock() aqui (§9.11).
export type Verdict = "Wait" | "UseHistory" | "UseServer"

export type LandCheck = {
	attackerAlive: boolean,
	targetAlive: boolean,
	sameTarget: boolean, -- o alvo ainda é o mesmo personagem (não renasceu)
	inside: boolean, -- a posição julgada está dentro da área do golpe
}

local StrikeJudgeRules = {}

-- O que fazer agora com um golpe em T.
--   • `coverage` (pose mais nova conhecida) já passou de T → julga pelo histórico;
--   • senão, passou `timeout` desde que o golpe entrou na fila → posição do servidor;
--   • senão, espera.
function StrikeJudgeRules.decide(
	coverage: number?,
	strikeAt: number,
	queuedAt: number,
	now: number,
	timeout: number
): Verdict
	if coverage ~= nil and coverage >= strikeAt then
		return "UseHistory"
	end
	if now - queuedAt >= timeout then
		return "UseServer"
	end
	return "Wait"
end

-- Até que instante do servidor um projétil de monstro pode ser simulado agora. Cada entrada de
-- `coverages` é a pose mais nova de um jogador que ele ameaça (-math.huge = nenhuma): espera-se o
-- mais atrasado, mas nunca mais que `timeout` atrás do relógio e nunca no futuro.
function StrikeJudgeRules.simLimit(coverages: { number }, serverNow: number, timeout: number): number
	local limit = serverNow
	for _, coverage in coverages do
		if coverage < limit then
			limit = coverage
		end
	end
	return math.max(serverNow - timeout, limit)
end

-- O golpe acerta? Na dúvida, a favor do jogador: qualquer condição falsa = não acerta.
function StrikeJudgeRules.shouldLand(check: LandCheck): boolean
	return check.attackerAlive and check.targetAlive and check.sameTarget and check.inside
end

return StrikeJudgeRules
