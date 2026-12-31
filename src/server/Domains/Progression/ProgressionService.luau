--!strict
-- XP, níveis e desbloqueios por pontos (autoridade; CLAUDE.md §2.2 e §9.1).
--   • monstro morre (MonsterService.died) → quem contribuiu e está perto ganha o XP inteiro
--     (XpRules), por UserId; subir de nível troca os Modifiers "level" do jogador no stack do
--     CombatService (vida/energia máximas acompanham);
--   • `Unlock`/`Refund`/`RefundAll` → UnlockRules sobre uma cópia do kit do TechniqueService,
--     que aplica e grava. Pontos são derivados do nível e do que é possuído (nunca guardados).
-- Nível/XP vivem aqui em runtime e vão para o save pelo PlayerDataService.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local NetModule = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local SaveSchema = require(ReplicatedStorage.Shared.Domains.Player.SaveSchema)
local Classes = require(ReplicatedStorage.Shared.Domains.Progression.Data.Classes)
local PlayerModifiers = require(ReplicatedStorage.Shared.Domains.Progression.PlayerModifiers)
local UnlockRules = require(ReplicatedStorage.Shared.Domains.Progression.UnlockRules)
local XpCurve = require(ReplicatedStorage.Shared.Domains.Progression.XpCurve)
local XpRules = require(ReplicatedStorage.Shared.Domains.Progression.XpRules)
local Supports = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Supports)
local Techniques = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Techniques)
local MonsterRarity = require(ReplicatedStorage.Shared.Domains.World.Data.MonsterRarity)

type CombatService = typeof(require(script.Parent.Parent.Combat.CombatService))
type PlayerDataService = typeof(require(script.Parent.Parent.Player.PlayerDataService))
type TechniqueService = typeof(require(script.Parent.Parent.Techniques.TechniqueService))
-- Require só pelos tipos exportados (o módulo já foi carregado pelo Bootstrap).
local MonsterServiceModule = require(script.Parent.Parent.World.MonsterService)
type MonsterService = typeof(MonsterServiceModule)
type MonsterDeath = MonsterServiceModule.MonsterDeath

type PlayerState = {
	classDef: Classes.ClassDef,
	level: number,
	xp: number,
}

local UNLOCK_DEFS: UnlockRules.Defs = {
	techniques = Techniques :: any,
	supports = Supports :: any,
}

type InstanceService = typeof(require(script.Parent.Parent.World.InstanceService))

local ProgressionService = {
	name = "ProgressionService",
}

local net: NetModule.Net
local getModule: (name: string) -> any
local combat: CombatService
local playerData: PlayerDataService
local techniques: TechniqueService
local monsters: MonsterService
local instances: InstanceService
local states: { [Player]: PlayerState } = {}

local function sendProgress(player: Player, state: PlayerState, xpGained: number)
	local kit = techniques.getKit(player)
	local points = if kit then UnlockRules.availablePoints(state.level, kit, state.classDef, UNLOCK_DEFS) else 0
	net.fireClient(player, Remotes.events.Progress, {
		level = state.level,
		xp = state.xp,
		xpToNext = XpCurve.xpToNext(state.level),
		points = points,
		xpGained = xpGained,
	})
end

-- Modifiers do nível no stack do jogador (vida/energia máximas recalculam por lá).
local function applyLevel(player: Player, state: PlayerState)
	combat.setPlayerModifiers(
		player,
		PlayerModifiers.LEVEL_SOURCE,
		PlayerModifiers.fromLevel(state.classDef, state.level)
	)
end

local function onDataLoaded(player: Player, character: SaveSchema.CharacterData)
	if states[player] or player.Parent ~= Players then
		return
	end
	local state: PlayerState = {
		classDef = Classes.defs[character.classId] or Classes.defs[Classes.DEFAULT_CLASS],
		level = character.level,
		xp = character.xp,
	}
	-- Save de antes da curva atual (ou XP sobrando): resolve os níveis pendentes.
	state.level, state.xp = XpCurve.addXp(state.level, state.xp, 0)
	states[player] = state
	playerData.setProgress(player, state.level, state.xp)
	applyLevel(player, state)
	sendProgress(player, state, 0)
end

-- API pública: dá XP ao jogador (monstros hoje; missões/chefes depois).
function ProgressionService.grantXp(player: Player, amount: number)
	local state = states[player]
	if not state or amount <= 0 then
		return
	end
	local level, xp, gained = XpCurve.addXp(state.level, state.xp, amount)
	state.level, state.xp = level, xp
	playerData.setProgress(player, level, xp)
	if gained > 0 then
		applyLevel(player, state)
	end
	sendProgress(player, state, amount)
end

-- API pública: nível atual do jogador (nil antes do save carregar).
function ProgressionService.levelOf(player: Player): number?
	local state = states[player]
	return state and state.level
end

local function onMonsterDied(death: MonsterDeath)
	local rarity = MonsterRarity.defs[death.rarity]
	local rarityMultiplier = if rarity then rarity.xpMultiplier else 1
	-- Num mapa gerado o XP olha o grupo e o nível da zona; fora dele é como sozinho.
	local run = instances.current()
	-- Só jogadores vivos contam como "perto".
	local positions: { [number]: Vector3 } = {}
	for _, player in Players:GetPlayers() do
		local combatant = combat.getByPlayer(player)
		if combatant and combatant.alive then
			positions[player.UserId] = combatant.getPosition()
		end
	end
	local contributors = combat.contributorsOf(death.combatant)
	for _, userId in XpRules.recipients(contributors, positions, death.position, os.clock()) do
		local player = Players:GetPlayerByUserId(userId)
		local level = player and ProgressionService.levelOf(player)
		if player and level then
			-- Monstro bem abaixo do nível de quem matou rende muito menos (XpRules.levelGapMultiplier).
			local amount = XpRules.partyXp({
				xpReward = death.def.xpReward,
				rarityMultiplier = rarityMultiplier,
				monsterLevel = death.level,
				playerLevel = level,
				zoneLevel = if run then run.level else death.level,
				partySize = if run then run.partySize else 1,
			})
			ProgressionService.grantXp(player, amount)
		end
	end
end

local function reject(player: Player, reason: string)
	net.fireClient(player, Remotes.events.UnlockRejected, { reason = reason })
end

local function onUnlock(player: Player, payload: Remotes.UnlockPayload)
	local state = states[player]
	local kit = techniques.getKit(player)
	if not state or not kit then
		return
	end
	local result = UnlockRules.unlock(kit, state.level, state.classDef, UNLOCK_DEFS, payload.kind, payload.id)
	if result ~= "Ok" then
		reject(player, result)
		return
	end
	techniques.setKit(player, kit)
	sendProgress(player, state, 0)
end

local function onRefund(player: Player, payload: Remotes.RefundPayload)
	local state = states[player]
	local kit = techniques.getKit(player)
	if not state or not kit then
		return
	end
	local result = UnlockRules.refund(kit, state.classDef, payload.kind, payload.id)
	if result ~= "Ok" then
		reject(player, result)
		return
	end
	techniques.setKit(player, kit)
	sendProgress(player, state, 0)
end

local function onRefundAll(player: Player, _payload: Remotes.RefundAllPayload)
	local state = states[player]
	local kit = techniques.getKit(player)
	if not state or not kit then
		return
	end
	UnlockRules.refundAll(kit, state.classDef)
	techniques.setKit(player, kit)
	sendProgress(player, state, 0)
end

function ProgressionService:init(ctx: Lifecycle.Context)
	net = ctx.net
	getModule = ctx.get
	net.onServer(Remotes.events.Unlock, onUnlock)
	net.onServer(Remotes.events.Refund, onRefund)
	net.onServer(Remotes.events.RefundAll, onRefundAll)
end

function ProgressionService:start()
	combat = getModule("CombatService")
	playerData = getModule("PlayerDataService")
	techniques = getModule("TechniqueService")
	monsters = getModule("MonsterService")
	instances = getModule("InstanceService")

	playerData.loaded:connect(onDataLoaded)
	for _, player in Players:GetPlayers() do
		local character = playerData.getCharacter(player)
		if character then
			onDataLoaded(player, character)
		end
	end
	monsters.died:connect(onMonsterDied)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
end

return ProgressionService
