--!strict
-- Tempo do aviso do golpe de monstro no cliente. O servidor manda `windupStart` e `strikeAt` (relógio
-- do servidor); o cliente desenha o aviso no relógio dos monstros (MonsterRegistry.renderTime), o
-- mesmo do modelo do monstro, então o aviso acaba quando o monstro desenhado golpeia.
-- O pacote chega ~buffer ANTES de o relógio de desenho alcançar `windupStart`: o aviso espera.
-- Tudo puro: o relógio é injetado (CLAUDE.md §9.11).
export type Plan = {
	expired: boolean, -- o relógio já passou de strikeAt: não há mais o que desenhar
	delay: number, -- esperar tanto antes de começar a desenhar (s)
	progress: number, -- 0..1: quanto do aviso já devia ter passado ao desenhar
	remaining: number, -- quanto falta até strikeAt (s)
}

local TelegraphTiming = {}

function TelegraphTiming.plan(windupStart: number, strikeAt: number, renderTime: number?): Plan
	local duration = math.max(strikeAt - windupStart, 0)
	if renderTime == nil then
		-- Sem relógio de desenho ainda: desenha já, do começo.
		return { expired = false, delay = 0, progress = 0, remaining = duration }
	end
	if renderTime >= strikeAt then
		return { expired = true, delay = 0, progress = 1, remaining = 0 }
	end
	if renderTime <= windupStart then
		return { expired = false, delay = windupStart - renderTime, progress = 0, remaining = duration }
	end
	return {
		expired = false,
		delay = 0,
		progress = (renderTime - windupStart) / duration,
		remaining = strikeAt - renderTime,
	}
end

-- O golpe já aconteceu na tela (o relógio de desenho alcançou `strikeAt`)?
function TelegraphTiming.isDue(strikeAt: number, renderTime: number?): boolean
	return renderTime ~= nil and renderTime >= strikeAt
end

return TelegraphTiming
