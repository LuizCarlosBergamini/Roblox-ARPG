--!strict
-- Monstros (dados). Valores provisórios. No servidor o monstro é só dados (MonsterService); o
-- visual é um template no Studio que cada cliente clona: ReplicatedStorage.Assets.Monsters.
-- <templateName> (§16). Scaling por nível vem nos dias 7–8.
local Types = require(script.Parent.Parent.Parent.Parent.Core.Types)

export type MonsterAttack = {
	range: number, -- distância para começar o ataque
	radius: number, -- raio da área do golpe (o disco vermelho)
	windup: number, -- tempo de aviso antes do golpe
	recovery: number, -- parado depois do golpe
	cooldown: number, -- entre o início de um golpe e o próximo
	baseDamage: number,
	damageType: Types.DamageType,
	tags: { Types.Tag },
}

export type MonsterDef = {
	id: string,
	displayNameKey: string,
	templateName: string,
	level: number,
	maxHealth: number,
	moveSpeed: number,
	aggroRange: number,
	mitigation: number,
	-- Raio do corpo: alvo dos golpes (hitRadius) e separação entre monstros.
	bodyRadius: number,
	attack: MonsterAttack,
}

local Monsters: { [string]: MonsterDef } = {
	-- Corpo a corpo básico: anda até o jogador e golpeia uma área à frente.
	Grunt = {
		id = "Grunt",
		displayNameKey = "monster.Grunt.name",
		templateName = "Grunt",
		level = 1,
		maxHealth = 80,
		moveSpeed = 12,
		aggroRange = 40,
		mitigation = 0,
		bodyRadius = 2,
		attack = {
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
}

return table.freeze(Monsters)
