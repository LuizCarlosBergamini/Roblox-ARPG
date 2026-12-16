--!strict
-- Quando avisar "Imune" ao jogador. O servidor chama com o instante do último aviso para o mesmo
-- par (atacante, alvo); tempo injetado, sem relógio aqui dentro.
local ImmuneRules = {}

function ImmuneRules.shouldNotify(lastAt: number?, now: number, cooldown: number): boolean
	return lastAt == nil or now - lastAt >= cooldown
end

return ImmuneRules
