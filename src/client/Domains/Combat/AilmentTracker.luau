--!strict
-- Efeitos elementais ativos no PRÓPRIO jogador, como o servidor avisou (AilmentApplied/AilmentEnded):
-- só para a HUD mostrar os ícones e o tempo que falta. Lógica pura, tempo injetado (§9.11). Quem decide
-- o dano, a lentidão e a duração real é o servidor; aqui o ícone some no fim anunciado ou, se o aviso
-- de fim se perder, quando o tempo previsto acaba.
export type Tracker = { [string]: number } -- efeito → instante em que acaba

local AilmentTracker = {}

function AilmentTracker.new(): Tracker
	return {}
end

-- Entrou (ou renovou): acaba daqui a `duration`. Duração inválida remove.
function AilmentTracker.apply(tracker: Tracker, kind: string, duration: number, now: number)
	if duration > 0 then
		tracker[kind] = now + duration
	else
		tracker[kind] = nil
	end
end

function AilmentTracker.ended(tracker: Tracker, kind: string)
	tracker[kind] = nil
end

-- Segundos que faltam (0 se não está ativo ou já passou).
function AilmentTracker.remaining(tracker: Tracker, kind: string, now: number): number
	local expiresAt = tracker[kind]
	if expiresAt == nil then
		return 0
	end
	return math.max(0, expiresAt - now)
end

function AilmentTracker.isActive(tracker: Tracker, kind: string, now: number): boolean
	return AilmentTracker.remaining(tracker, kind, now) > 0
end

function AilmentTracker.any(tracker: Tracker, now: number): boolean
	for kind in tracker do
		if AilmentTracker.isActive(tracker, kind, now) then
			return true
		end
	end
	return false
end

-- Texto do tempo no ícone: vazio sem tempo; uma casa até 10 s ("2.4"); inteiro depois ("12").
function AilmentTracker.remainingText(seconds: number): string
	if seconds <= 0 then
		return ""
	end
	if seconds >= 10 then
		return string.format("%d", math.ceil(seconds))
	end
	return string.format("%.1f", seconds)
end

function AilmentTracker.clear(tracker: Tracker)
	table.clear(tracker)
end

return AilmentTracker
