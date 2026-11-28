--!strict
-- Ajuste de movimento e rolamento (CLAUDE.md §9.3: números de balanceamento só em dados).
-- Tempos em segundos, distâncias em studs.

export type DodgeConfig = {
	duration: number, -- quanto tempo o rolamento dura
	distance: number, -- quanto ele percorre
	cooldown: number, -- tempo mínimo entre o início de dois rolamentos
	perfectWindow: number, -- janela de esquiva perfeita, contada do início do rolamento
	latencyGrace: number, -- folga extra no servidor, que fica sabendo do rolamento ~meio ping depois
}

export type MovementConfig = {
	WALK_SPEED: number,
	Dodge: DodgeConfig,
}

local config: MovementConfig = {
	WALK_SPEED = 16,
	Dodge = table.freeze({
		duration = 0.4,
		distance = 14,
		cooldown = 0.75,
		perfectWindow = 0.2,
		latencyGrace = 0.1,
	}),
}

return table.freeze(config)
