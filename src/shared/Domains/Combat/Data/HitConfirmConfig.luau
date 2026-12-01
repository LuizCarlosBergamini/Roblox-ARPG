--!strict
-- Confirmação de golpes em jogadores, a favor do jogador (CombatService.confirmHit).
-- O servidor vê o personagem atrasado (o cliente é dono da física; a posição leva a viagem de
-- subida + a suavização do Roblox para chegar). Então um golpe de monstro que pega um jogador
-- espera um pouco pela posição mais nova e só acerta se ele continuar dentro.
-- Espera = ida e volta medida (RTT) + REPLICATION_DELAY, presa entre MIN_GRACE e MAX_GRACE.
-- Tempos em segundos.
export type HitConfirmConfig = {
	-- Menor espera (mesmo com ping ~0, a suavização do Roblox ainda atrasa um pouco).
	MIN_GRACE: number,
	-- Maior espera: limita a vantagem de quem tem ping alto (ou atrasa o eco de propósito) e o
	-- atraso dos números de dano.
	MAX_GRACE: number,
	-- Atraso extra da réplica do personagem no servidor, além da ida e volta.
	REPLICATION_DELAY: number,
	-- De quanto em quanto tempo o servidor mede a ida e volta de cada jogador.
	PROBE_INTERVAL: number,
	-- Eco que demora mais que isso é descartado (pacote velho, não é uma medida útil).
	PROBE_TIMEOUT: number,
	-- Peso da medida nova na média (0..1]: maior = reage mais rápido, mais ruído.
	RTT_SMOOTHING: number,
}

local config: HitConfirmConfig = {
	MIN_GRACE = 0.05,
	MAX_GRACE = 0.4,
	REPLICATION_DELAY = 0.1,
	PROBE_INTERVAL = 1,
	PROBE_TIMEOUT = 2,
	RTT_SMOOTHING = 0.25,
}

return table.freeze(config)
