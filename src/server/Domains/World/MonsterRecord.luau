--!strict
-- Estado de um monstro no servidor. O monstro não tem Instance no servidor: esta tabela é a
-- fonte da verdade (posição, rotação, IA) e o CombatService o vê como combatente virtual.
-- Separado do MonsterService para o MonsterReplicator e o MonsterNavigator usarem o tipo sem
-- dependência circular.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Monsters = require(ReplicatedStorage.Shared.Domains.World.Data.Monsters)
local MonsterAI = require(ReplicatedStorage.Shared.Domains.World.MonsterAI)
local MonsterAttacks = require(ReplicatedStorage.Shared.Domains.World.MonsterAttacks)
local MonsterScaling = require(ReplicatedStorage.Shared.Domains.World.MonsterScaling)
local MonsterSnapshot = require(ReplicatedStorage.Shared.Domains.World.MonsterSnapshot)
local PositionHistory = require(ReplicatedStorage.Shared.Domains.Combat.PositionHistory)
local SpeedRules = require(ReplicatedStorage.Shared.Domains.Movement.SpeedRules)
local CombatService = require(script.Parent.Parent.Combat.CombatService)

export type MonsterRecord = {
	id: number, -- id do combatente
	def: Monsters.MonsterDef,
	level: number,
	rarity: string,
	mods: { string },
	-- Derivados do stack do combatente (nível + raridade + mods), calculados no spawn.
	stats: MonsterScaling.MonsterStats,
	combatant: CombatService.Combatant,
	-- Lentidões por fonte (Resfriamento...); a velocidade real é stats.moveSpeed × o produto.
	speedMultipliers: SpeedRules.Multipliers,
	position: Vector3, -- centro (rootHeight acima do chão)
	yaw: number,
	home: Vector3,
	ai: MonsterAI.AIState,
	lastThink: number,
	-- Tempo do SERVIDOR (workspace:GetServerTimeNow) do último pensar: o instante a que
	-- `position` corresponde. Vai em cada snapshot para o cliente interpolar pelo tempo real do
	-- passo (o monstro só anda quando pensa, não quando o snapshot é enviado).
	sampledAt: number,
	-- Posições recentes por `sampledAt` (a mesma do combatente): o servidor volta no tempo para
	-- julgar os golpes do jogador pelo que ele via (CombatService.positionAt).
	history: PositionHistory.History,
	lastGroundCheck: number,
	anim: MonsterSnapshot.AnimState,
	-- Instante do servidor em que o golpe em andamento acontece (fim do aviso); nil sem aviso.
	-- É o T que o CombatService julga contra a pose do jogador e o `strikeAt` do telegraph.
	strikeAt: number?,
	-- Avanço do bote/investida em andamento (ignora perseguição e separação).
	dash: MonsterAttacks.Dash?,
}

return {}
