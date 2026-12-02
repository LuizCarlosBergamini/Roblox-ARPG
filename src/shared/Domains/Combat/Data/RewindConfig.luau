--!strict
-- Parâmetros do rewind (julgar os golpes do jogador pelo que ele via, CLAUDE.md §15).
-- Tempos em segundos. Balanceamento: fica aqui, não solto no código (§9, regra 3).
local RewindConfig = table.freeze({
	-- Recuo máximo aceito: a idade de um instante do cliente é ida e volta + buffer de desenho
	-- (SnapshotClock, ~0,15–0,3 s; até MonsterConfig.MAX_BUFFER com rede ruim). Medido no Studio
	-- (Fase 4, attributes RewindMs/PoseAgeMs) com 150 ms + 50 ms de jitter em cada sentido: mediana
	-- ~0,7 s e pico ~0,87 s. Com 0,75 o jitter já fazia poses honestas serem recusadas; 1 s cobre o
	-- pico com folga. Mais que isso só aumenta o quanto um cliente adulterado pode voltar no tempo.
	MAX_REWIND = 1.0,
	-- Amostras guardadas por monstro (uma por pensar da IA, MonsterConfig.AI_TICK). Tem que
	-- cobrir o dobro do recuo máximo (RewindConfig.spec garante).
	HISTORY_CAPACITY = 24,
	-- Cliente: um flash de acerto previsto cobre a confirmação do servidor por até este tempo (s).
	-- Maior que o pior RTT esperado (MAX_REWIND cobre ida + buffer).
	PREDICTED_FLASH_WINDOW = 1,
	-- Golpe de monstro em jogador: espera a pose do jogador cobrir o instante do golpe; passado
	-- este tempo (s) o servidor julga pela posição que tem (como antes do rewind). A pose do instante
	-- T chega ~ida e volta + buffer depois de T, a mesma idade que MAX_REWIND limita: pose mais velha
	-- que isso é recusada, então esperar mais que MAX_REWIND só atrasaria o dano (RewindConfig.spec).
	JUDGE_TIMEOUT = 1.0,
	-- Sobra (studs) ao escolher quem pode ser atingido por um golpe: a posição do jogador no
	-- servidor está atrasada, então o filtro grosso pela posição dele é folgado; quem decide é a pose.
	CANDIDATE_MARGIN = 40,
	-- Projétil de monstro só espera as poses dos jogadores dentro deste raio (studs).
	PROJECTILE_WATCH_RADIUS = 60,
	-- Passo máximo (s) ao julgar um projétil de monstro no passado (várias fatias por frame).
	PROJECTILE_MAX_STEP = 0.05,
	-- Folga (s) do servidor ao medir o intervalo entre dois pedidos do cliente (recarga do rolamento e
	-- das técnicas, fim do rolamento, carga mínima). O cliente mede no relógio dele; o servidor, pela
	-- chegada dos pacotes, que varia com a rede (jitter): sem folga, um pedido feito na hora certa era
	-- recusado se o anterior tivesse chegado atrasado. A recarga conta do fim da anterior (crédito),
	-- então a média nunca fica mais curta que a recarga (DodgeRules, TechniqueRules).
	-- Medido com 50 ms de jitter: rolamentos espaçados 0,75 s no cliente chegaram com 0,683–0,818 s
	-- entre si (sem folga, ~30% recusados).
	ARRIVAL_GRACE = 0.15,
})

return RewindConfig
