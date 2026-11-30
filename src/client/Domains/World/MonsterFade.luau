--!strict
-- Sumiço do corpo de um monstro morto e a volta ao normal quando o modelo retorna ao pool.
-- Os tweens precisam ser cancelados ANTES de restaurar a transparência: o último quadro de um
-- tween pode rodar depois do task.delay que devolve o corpo ao pool (mesma duração) e deixar
-- o modelo reaproveitado invisível — só a barra de vida aparecia.
local TweenService = game:GetService("TweenService")

local MonsterFade = {}

-- Começa a sumir todas as partes de `original` (parte → transparência original).
function MonsterFade.out(original: { [BasePart]: number }, duration: number): { Tween }
	local tweens: { Tween } = {}
	local info = TweenInfo.new(duration)
	for part in original do
		local tween = TweenService:Create(part, info, { Transparency = 1 })
		tween:Play()
		table.insert(tweens, tween)
	end
	return tweens
end

-- Para os tweens (nenhum quadro atrasado escreve depois) e devolve a transparência original.
function MonsterFade.restore(tweens: { Tween }, original: { [BasePart]: number })
	for _, tween in tweens do
		tween:Cancel()
	end
	table.clear(tweens)
	for part, value in original do
		part.Transparency = value
	end
end

return MonsterFade
