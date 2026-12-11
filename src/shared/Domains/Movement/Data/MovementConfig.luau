--!strict
-- Ajuste de movimento e rolamento (CLAUDE.md §9.3: números de balanceamento só em dados).
-- Tempos em segundos, distâncias em studs.

export type DodgeConfig = {
	duration: number, -- quanto tempo o rolamento dura
	distance: number, -- quanto ele percorre
	cooldown: number, -- tempo mínimo entre o início de dois rolamentos
	perfectWindow: number, -- janela de esquiva perfeita, contada do início do rolamento
	latencyGrace: number, -- folga extra no servidor, que fica sabendo do rolamento ~meio ping depois
	-- Depois que o rolamento acaba, por quanto tempo o personagem ainda atravessa monstros
	-- (fôlego para sair do cerco). Só colisão: o dano volta ao normal no fim do rolamento.
	collisionGrace: number,
}

-- Rolamento contra obstáculos (MovementController): a cada passo da física o personagem olha à
-- frente e tira da velocidade a parte que entra no obstáculo (desliza ou para).
export type RollCollisionConfig = {
	margin: number, -- studs: distância do obstáculo em que o rolamento para
	-- Componente vertical da normal a partir da qual a superfície é chão ou rampa, não parede.
	walkableNormalY: number,
	-- studs/s²: teto da força do rolamento (× massa). Nunca infinita: se a previsão não vir algum
	-- obstáculo, empurrar com força sem limite derruba e arremessa o personagem.
	maxAcceleration: number,
}

-- Checagem do servidor contra speed hack/teleporte (o personagem é movido pelo cliente).
export type ValidationConfig = {
	interval: number, -- de quanto em quanto tempo o servidor compara posições
	speedTolerance: number, -- multiplicador sobre a velocidade de andar (jitter de rede)
	slack: number, -- studs extras por checagem (pacotes atrasados, empurrões da física)
	-- Segundos depois de um teleporte feito pelo servidor em que a posição antiga ainda é
	-- aceita: o cliente é dono da física e manda posições de antes do teleporte até recebê-lo.
	teleportGrace: number,
	-- Segundos de caminhada que um personagem parado no servidor acumula. Com a rede travada as
	-- posições chegam todas juntas; o crédito aceita esse salto sem aumentar a velocidade média.
	catchUp: number,
}

-- Pose do jogador (PlayerPose): de onde ele diz que estava, no relógio dos monstros.
export type PoseConfig = {
	interval: number, -- de quanto em quanto tempo o cliente manda a pose
	maxSpeed: number, -- studs/s: a pose pode se afastar do servidor por até maxSpeed × min(idade, atraso)
	-- s: atraso da réplica do personagem no servidor = ida e volta medida (Player:GetNetworkPing)
	-- + replicaDelay (interpolação da física do Roblox), até maxLag. Medido no Studio: ~0,46 s com
	-- 300 ms de ida e volta. Nunca inclui o buffer de desenho, que não afeta a posição.
	replicaDelay: number,
	maxLag: number,
	slack: number, -- studs extras (física, interpolação da réplica)
	resetGap: number, -- s: relógio do cliente que voltou mais que isso recomeça o histórico
	-- s: a IA dos monstros mira pela pose mais nova enquanto ela tiver chegado há no máximo isto
	-- (PoseRules.aimPosition); sem pose recente, mira pelo personagem no servidor.
	aimFreshness: number,
}

export type MovementConfig = {
	WALK_SPEED: number,
	Dodge: DodgeConfig,
	RollCollision: RollCollisionConfig,
	Validation: ValidationConfig,
	Pose: PoseConfig,
}

local config: MovementConfig = {
	WALK_SPEED = 16,
	Dodge = table.freeze({
		duration = 0.4,
		distance = 14,
		cooldown = 0.75,
		perfectWindow = 0.2,
		latencyGrace = 0.1,
		collisionGrace = 0.3, -- segundos (0.3 = 300 ms); 0 = colide de novo assim que o rolamento acaba
	}),
	RollCollision = table.freeze({
		margin = 0.3,
		walkableNormalY = 0.5, -- rampas de até 60°
		maxAcceleration = 1500, -- chega à velocidade do rolamento em ~2 frames
	}),
	Validation = table.freeze({
		interval = 0.5,
		speedTolerance = 1.4,
		slack = 3,
		teleportGrace = 0.75,
		catchUp = 1,
	}),
	Pose = table.freeze({
		interval = 0.05, -- 20 Hz
		maxSpeed = 40, -- acima do rolamento (distance / duration = 35)
		replicaDelay = 0.2,
		maxLag = 0.8, -- teto: ida e volta de até 600 ms
		slack = 3,
		resetGap = 1,
		aimFreshness = 0.25, -- 5 poses: aguenta algumas perdidas
	}),
}

return table.freeze(config)
