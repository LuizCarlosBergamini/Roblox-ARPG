--!strict
-- Estado de um monstro no servidor. O monstro não tem Instance no servidor: esta tabela é a
-- fonte da verdade (posição, rotação, IA) e o CombatService o vê como combatente virtual.
-- Separado do MonsterService para o MonsterReplicator e o MonsterNavigator usarem o tipo sem
-- dependência circular.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Monsters = require(ReplicatedStorage.Shared.Domains.World.Data.Monsters)
local MonsterAI = require(ReplicatedStorage.Shared.Domains.World.MonsterAI)
local MonsterSnapshot = require(ReplicatedStorage.Shared.Domains.World.MonsterSnapshot)
local CombatService = require(script.Parent.Parent.Combat.CombatService)

export type MonsterRecord = {
	id: number, -- id do combatente
	def: Monsters.MonsterDef,
	level: number,
	rarity: string,
	mods: { string },
	combatant: CombatService.Combatant,
	position: Vector3, -- centro (ROOT_HEIGHT acima do chão)
	yaw: number,
	home: Vector3,
	ai: MonsterAI.AIState,
	lastThink: number,
	lastGroundCheck: number,
	anim: MonsterSnapshot.AnimState,
}

return {}
