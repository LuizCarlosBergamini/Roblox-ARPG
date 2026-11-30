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
	-- Considera que chegou em casa a esta distância.
	HOME_ARRIVE_RADIUS = 2,
	-- Para de andar a esta fração do alcance do ataque (fica dentro do alcance).
	ATTACK_STOP_FRACTION = 0.8,

	-- Separação: monstros (e jogadores, por causa do colisor local) não se sobrepõem.
	PLAYER_BODY_RADIUS = 1.5,
	SEPARATION_STRENGTH = 1,
	-- Célula do índice espacial (vizinhos para separação e interesse dos jogadores).
	SPATIAL_CELL = 16,

	-- Caminho (PathfindingService) só quando não há linha de visão até o alvo.
	PATH_RECOMPUTE_INTERVAL = 1,
	PATH_WAYPOINT_REACH = 2,
	PATH_MAX_CONCURRENT = 4,

	-- Rede: snapshots não-confiáveis a SNAPSHOT_INTERVAL para cada jogador, só dos monstros a
	-- até INTEREST_RADIUS. Parados são reenviados só a cada KEYFRAME_INTERVAL (um pacote perdido
	-- não deixa um monstro parado no lugar errado para sempre).
	SNAPSHOT_INTERVAL = 0.1,
	INTEREST_RADIUS = 200,
	KEYFRAME_INTERVAL = 1,
	-- Mudança mínima de posição (studs) que conta como "mexeu".
	POSITION_EPSILON = 0.05,
	-- Tamanho máximo de um pacote não-confiável (o limite do Roblox é ~1000 bytes).
	MAX_PACKET_BYTES = 900,

	-- Cliente: desenha o passado (INTERPOLATION_DELAY atrás do servidor) para sempre ter dois
	-- snapshots entre os quais interpolar. Guarda no máximo MAX_SAMPLES por monstro.
	INTERPOLATION_DELAY = 0.15,
	MAX_SAMPLES = 8,
})

return MonsterConfig
