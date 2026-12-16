--!strict
-- Parâmetros do runtime de monstros (simulação no servidor + desenho nos clientes).
-- Monstros são só dados no servidor (MonsterService); cada cliente desenha modelos do pool e
-- interpola os snapshots (MonsterRenderer). Distâncias em studs, tempos em segundos.
local MonsterConfig = table.freeze({
	-- IA: cada monstro pensa uma vez a cada AI_TICK, espalhados em fatias entre os frames
	-- (MonsterScheduler) para não pesar tudo num frame só.
	AI_TICK = 0.1,

	-- Altura do centro do monstro acima do chão (mesma referência do HumanoidRootPart dos
	-- personagens). O pivot do template fica nesse ponto.
	ROOT_HEIGHT = 3,
	-- Busca do chão: de GROUND_RISE acima até GROUND_DEPTH abaixo, a cada GROUND_CHECK_INTERVAL.
	GROUND_RISE = 3,
	GROUND_DEPTH = 30,
	GROUND_CHECK_INTERVAL = 0.5,

	-- Sem jogador a até esta distância o monstro dorme (não pensa nem anda).
	ACTIVATION_RADIUS = 120,
	-- Longe demais do ponto de origem: desiste do alvo e volta para casa.
	LEASH_RADIUS = 70,
	-- Quem acertou o monstro há até isto (s) é um alvo válido a qualquer distância: as técnicas alcançam
	-- mais longe que o `aggroRange`, e ele não pode ficar parado apanhando. A coleira continua valendo.
	AGGRO_MEMORY = 5,
	-- Sem alvo há este tempo (s), o monstro fora de casa volta andando (sem curar). Se aparecer um
	-- alvo no caminho, volta a perseguir. A coleira (acima) segue valendo para quem foi longe demais.
	RETURN_HOME_DELAY = 4,
	-- Considera que chegou em casa a esta distância.
	HOME_ARRIVE_RADIUS = 2,
	-- Para de andar a esta fração do alcance do ataque (fica dentro do alcance).
	ATTACK_STOP_FRACTION = 0.8,

	-- Separação: monstros (e jogadores, por causa do colisor local) não se sobrepõem.
	PLAYER_BODY_RADIUS = 1.5,
	SEPARATION_STRENGTH = 1,
	-- Cliente: sobreposição (studs) com o personagem a partir da qual um colisor sólido desliga até ele
	-- sair (MonsterCollision). Funda, a física arremessa o personagem. Mas precisa passar do que o canto
	-- de um colisor comum (3 × 3) avança quando o monstro gira parado (~0,62): com 0,4 dava para andar
	-- através deles.
	COLLIDER_RELEASE = 0.9,
	-- Célula do índice espacial (vizinhos para separação e interesse dos jogadores).
	SPATIAL_CELL = 16,

	-- Caminho (PathfindingService) só quando não há linha de visão até o alvo.
	PATH_RECOMPUTE_INTERVAL = 1,
	PATH_WAYPOINT_REACH = 2,
	PATH_MAX_CONCURRENT = 4,

	-- Rede: snapshots não-confiáveis a SNAPSHOT_INTERVAL para cada jogador, só dos monstros a
	-- até INTEREST_RADIUS. Parados são reenviados só a cada KEYFRAME_INTERVAL (um pacote perdido
	-- não deixa um monstro parado no lugar errado para sempre). Sem nada para mandar, vai uma
	-- batida só com o tempo (MonsterSnapshot.heartbeat) para o relógio do cliente.
	-- 0,05 (Fase 4): o buffer de desenho cai ~0,05 s. Cada monstro andando ainda muda de posição só
	-- uma vez por AI_TICK, então as entradas por segundo não mudam; só dobram os cabeçalhos e as
	-- batidas. Medido (150 ms + 50 ms de jitter, arena inicial): 10 → 20 pacotes/s e 511 → 643 B/s
	-- por jogador; buffer ~0,27 → ~0,22 s.
	SNAPSHOT_INTERVAL = 0.05,
	INTEREST_RADIUS = 200,
	KEYFRAME_INTERVAL = 1,
	-- Mudança mínima de posição (studs) que conta como "mexeu".
	POSITION_EPSILON = 0.05,
	-- Tamanho máximo de um pacote não-confiável (o limite do Roblox é ~1000 bytes).
	MAX_PACKET_BYTES = 900,

	-- Cliente: desenha o passado para sempre ter dois snapshots entre os quais interpolar. O
	-- atraso não é fixo: SnapshotClock mede a chegada dos pacotes (latência + jitter) e ajusta o
	-- buffer entre MIN_BUFFER e MAX_BUFFER (s). JITTER_SMOOTHING é o alfa das médias móveis;
	-- GAP_WINDOW quantos buracos entre pacotes lembrar; CLOCK_SLEW quanto a reprodução pode
	-- acelerar/frear (±10%) para mudar o buffer sem pular; erro maior que CLOCK_SNAP (s) pula.
	-- CLOCK_WARMUP: s depois do primeiro pacote em que o relógio segue o alvo direto (os atrasos de
	-- quando o cliente ainda carregava saem da janela de GAP_WINDOW antes disso; MonsterConfig.spec).
	MIN_BUFFER = 0.1,
	MAX_BUFFER = 0.5,
	JITTER_SMOOTHING = 0.1,
	GAP_WINDOW = 40, -- 2 s de atrasos a SNAPSHOT_INTERVAL
	CLOCK_SLEW = 0.1,
	CLOCK_SNAP = 0.5,
	CLOCK_WARMUP = 3,
	-- Silêncio (s) entre dois snapshots de um monstro que indica que ele estava parado (o servidor
	-- não reenvia quem não mexeu): o cliente o segura no lugar até o novo passo, sem "deslizar".
	HOLD_GAP = 0.25,
	-- Guarda no máximo MAX_SAMPLES por monstro (cobre MAX_BUFFER mesmo a SNAPSHOT_INTERVAL).
	MAX_SAMPLES = 12,
})

return MonsterConfig
