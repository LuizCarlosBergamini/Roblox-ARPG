--!strict
-- Parâmetros do rewind (julgar os golpes do jogador pelo que ele via, CLAUDE.md §15).
-- Tempos em segundos. Balanceamento: fica aqui, não solto no código (§9, regra 3).
local RewindConfig = table.freeze({
	-- Recuo máximo aceito: a idade de um instante do cliente é RTT + buffer de desenho
	-- (SnapshotClock: de MIN_BUFFER a MAX_BUFFER = 0,5 s). Medido no Studio com 150 ms de RTT: ~0,72 s,
	-- porque o buffer fica no teto. Provisório: a Fase 4 mede e reduz (buffer e este valor).
	MAX_REWIND = 1.0,
	-- Amostras guardadas por monstro (uma por pensar da IA, MonsterConfig.AI_TICK). Tem que
	-- cobrir o dobro do recuo máximo (RewindConfig.spec garante).
	HISTORY_CAPACITY = 24,
	-- Cliente: um flash de acerto previsto cobre a confirmação do servidor por até este tempo (s).
	-- Maior que o pior RTT esperado (MAX_REWIND cobre ida + buffer).
	PREDICTED_FLASH_WINDOW = 1,
	-- Golpe de monstro em jogador: espera a pose do jogador cobrir o instante do golpe; passado
	-- este tempo (s) o servidor julga pela posição que tem (como antes do rewind). Cobre ida e volta
	-- + buffer de desenho (a pose do instante T só chega ~RTT + buffer depois de T).
	JUDGE_TIMEOUT = 1.0,
	-- Sobra (studs) ao escolher quem pode ser atingido por um golpe: a posição do jogador no
	-- servidor está atrasada, então o filtro grosso pela posição dele é folgado; quem decide é a pose.
	CANDIDATE_MARGIN = 40,
	-- Projétil de monstro só espera as poses dos jogadores dentro deste raio (studs).
	PROJECTILE_WATCH_RADIUS = 60,
	-- Passo máximo (s) ao julgar um projétil de monstro no passado (várias fatias por frame).
	PROJECTILE_MAX_STEP = 0.05,
})

return RewindConfig
