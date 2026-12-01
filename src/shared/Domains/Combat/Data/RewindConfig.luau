--!strict
-- Parâmetros do rewind (julgar os golpes do jogador pelo que ele via, CLAUDE.md §15).
-- Tempos em segundos. Balanceamento: fica aqui, não solto no código (§9, regra 3).
local RewindConfig = table.freeze({
	-- Recuo máximo aceito. Precisa cobrir ida e volta + buffer de desenho do cliente:
	-- 200 ms de ping + 150 ms de buffer = 350 ms.
	MAX_REWIND = 0.5,
	-- Amostras guardadas por monstro (uma por pensar da IA, MonsterConfig.AI_TICK). Tem que
	-- cobrir o dobro do recuo máximo (RewindConfig.spec garante).
	HISTORY_CAPACITY = 20,
	-- Cliente: um flash de acerto previsto cobre a confirmação do servidor por até este tempo (s).
	-- Maior que o pior RTT esperado (MAX_REWIND cobre ida + buffer).
	PREDICTED_FLASH_WINDOW = 1,
})

return RewindConfig
