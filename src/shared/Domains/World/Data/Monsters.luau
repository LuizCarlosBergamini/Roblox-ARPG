--!strict
-- Monstros (dados). Valores provisórios. No servidor o monstro é só dados (MonsterService); o
-- visual é um template no Studio que cada cliente clona: ReplicatedStorage.Assets.Monsters.
-- <templateName> (§16).
-- Vida, dano e velocidade aqui são os do nível 1: o nível, a raridade e os mods entram como
-- Modifiers no ModifierStack do monstro (MonsterScaling.build), nunca por um caminho paralelo.
local Types = require(script.Parent.Parent.Parent.Parent.Core.Types)

-- Forma do golpe (o mesmo nome vai no aviso, Remotes.MonsterTelegraph):
--   • Circle: disco de raio `radius` no ponto mirado (no alvo, até `range`);
--   • Line: faixa de meia-largura `radius` e comprimento `length` a partir do monstro
--     (com `lunge`, o monstro avança junto: investida/bote);
--   • Projectile: um projétil (raio `radius`) que voa `length` na direção do alvo;
--   • Nova: `count` projéteis em anel, o primeiro na direção do alvo.
export type AttackShape = "Circle" | "Line" | "Projectile" | "Nova"

-- Como o monstro escolhe ataque e distância (MonsterAI):
--   • Melee/Lunge: persegue até o alcance do primeiro ataque;
--   • Ranged: mantém `preferredRange` (foge se o alvo chega perto e o ataque está em recarga);
--   • Boss: segue a rotação de `boss` (BossRules), mais rápida com pouca vida (fúria).
export type MonsterBehavior = "Melee" | "Ranged" | "Lunge" | "Boss"

export type MonsterAttack = {
	id: string, -- único dentro do monstro (rotação do chefe)
	shape: AttackShape,
	range: number, -- distância até o alvo para começar o ataque
	radius: number, -- Circle: raio; Line: meia-largura; Projectile/Nova: raio do projétil
	length: number?, -- Line: comprimento; Projectile/Nova: alcance do projétil
	speed: number?, -- Projectile/Nova: velocidade do projétil (studs/s)
	count: number?, -- Nova: quantos projéteis
	vfxId: string?, -- Projectile/Nova: template em Assets.VFX.<vfxId>.Projectile
	lunge: number?, -- Line: quanto o monstro avança no golpe (≤ length)
	dashSpeed: number?, -- Line com lunge: velocidade do avanço (studs/s)
	windup: number, -- tempo de aviso antes do golpe
	recovery: number, -- parado depois do golpe
	cooldown: number, -- entre o início de um uso deste ataque e o próximo
	baseDamage: number,
	damageType: Types.DamageType,
	tags: { Types.Tag },
}

-- Rotação e fúria do chefe (BossRules).
export type BossConfig = {
	enrageThreshold: number, -- fração de vida (borda incluída) a partir da qual entra em fúria
	enrageWindupMultiplier: number, -- avisos mais curtos em fúria (0 < x ≤ 1)
	rotation: { string }, -- ids de ataque, em ordem
	enragedRotation: { string }, -- idem, em fúria (ex.: um golpe a mais)
}

export type MonsterDef = {
	id: string,
	displayNameKey: string,
	templateName: string,
	behavior: MonsterBehavior,
	level: number, -- nível padrão do spawn (a área pode mudar)
	minLevel: number?, -- mapas gerados: só aparece com o nível da zona ≥ este (nil = 1)
	maxHealth: number,
	moveSpeed: number,
	aggroRange: number,
	mitigation: number,
	-- Raio do corpo: alvo dos golpes (hitRadius) e separação entre monstros.
	bodyRadius: number,
	-- Altura do centro acima do chão (pivot do template). nil = MonsterConfig.ROOT_HEIGHT.
	rootHeight: number?,
	-- Em ordem de prioridade: o primeiro pronto e no alcance é usado; o primeiro define até onde
	-- Melee/Lunge perseguem.
	attacks: { MonsterAttack },
	preferredRange: number?, -- Ranged: distância que tenta manter
	boss: BossConfig?, -- Boss: rotação e fúria
	xpReward: number, -- XP base no nível 1 (escala por nível: XpRewards.monsterXpGrowth; raridade: xpMultiplier)
}

local Monsters: { [string]: MonsterDef } = {
	-- Corpo a corpo básico: anda até o jogador e golpeia uma área à frente.
	Grunt = {
		id = "Grunt",
		displayNameKey = "monster.Grunt.name",
		templateName = "Grunt",
		behavior = "Melee",
		level = 1,
		maxHealth = 80,
		moveSpeed = 12,
		aggroRange = 40,
		mitigation = 0,
		bodyRadius = 2,
		attacks = {
			{
				id = "Smash",
				shape = "Circle",
				range = 5,
				radius = 5,
				windup = 0.9,
				recovery = 0.6,
				cooldown = 1.5,
				baseDamage = 15,
				damageType = "Physical",
				tags = { "Melee", "Area" },
			},
		},
		xpReward = 8,
	},

	-- À distância: mantém distância e cospe um projétil lento (dá para desviar andando ou rolando).
	Spitter = {
		id = "Spitter",
		displayNameKey = "monster.Spitter.name",
		templateName = "Spitter",
		behavior = "Ranged",
		level = 1,
		maxHealth = 55,
		moveSpeed = 10,
		aggroRange = 45,
		mitigation = 0,
		bodyRadius = 2,
		attacks = {
			{
				id = "Spit",
				shape = "Projectile",
				range = 34,
				radius = 1,
				length = 42,
				speed = 26,
				vfxId = "SpitterBolt",
				windup = 0.7,
				recovery = 0.4,
				cooldown = 2.2,
				baseDamage = 12,
				damageType = "Shadow",
				tags = { "Projectile" },
			},
		},
		preferredRange = 22,
		xpReward = 10,
	},

	-- Rápido e frágil: anda em grupo e dá um bote curto em linha.
	Skitter = {
		id = "Skitter",
		displayNameKey = "monster.Skitter.name",
		templateName = "Skitter",
		behavior = "Lunge",
		level = 1,
		maxHealth = 35,
		moveSpeed = 18,
		aggroRange = 42,
		mitigation = 0,
		bodyRadius = 1.5,
		rootHeight = 2.25,
		attacks = {
			{
				id = "Pounce",
				shape = "Line",
				range = 9,
				radius = 1.5,
				length = 11,
				lunge = 10,
				dashSpeed = 60,
				windup = 0.5,
				recovery = 0.5,
				cooldown = 1.6,
				baseDamage = 8,
				damageType = "Physical",
				tags = { "Melee" },
			},
		},
		xpReward = 6,
	},

	-- Chefe: pancada em área, investida em linha e anel de projéteis. Em fúria (≤ 50% de vida)
	-- os avisos encurtam e entra uma pancada a mais na rotação.
	Colossus = {
		id = "Colossus",
		displayNameKey = "monster.Colossus.name",
		templateName = "Colossus",
		behavior = "Boss",
		level = 3,
		maxHealth = 1500,
		moveSpeed = 11,
		aggroRange = 50,
		mitigation = 0.1,
		bodyRadius = 4,
		rootHeight = 6,
		attacks = {
			{
				id = "Slam",
				shape = "Circle",
				range = 10,
				radius = 9,
				windup = 1.3,
				recovery = 0.8,
				cooldown = 1.3,
				baseDamage = 35,
				damageType = "Physical",
				tags = { "Melee", "Area" },
			},
			{
				id = "Charge",
				shape = "Line",
				range = 34,
				radius = 3.5,
				length = 36,
				lunge = 32,
				dashSpeed = 80,
				windup = 1.2,
				recovery = 1,
				cooldown = 1.2,
				baseDamage = 30,
				damageType = "Physical",
				tags = { "Melee" },
			},
			{
				id = "Nova",
				shape = "Nova",
				range = 45,
				radius = 1.5,
				length = 50,
				speed = 22,
				count = 10,
				vfxId = "ColossusOrb",
				windup = 1.4,
				recovery = 0.8,
				cooldown = 1.4,
				baseDamage = 20,
				damageType = "Fire",
				tags = { "Projectile" },
			},
		},
		boss = {
			enrageThreshold = 0.5,
			enrageWindupMultiplier = 0.7,
			rotation = { "Slam", "Charge", "Nova" },
			enragedRotation = { "Slam", "Charge", "Slam", "Nova" },
		},
		xpReward = 170,
	},
}

return table.freeze(Monsters)
