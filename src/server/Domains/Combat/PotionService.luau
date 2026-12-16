--!strict
-- Poção de vida (autoridade; CLAUDE.md §9.1). O cliente só manda `UsePotion`; aqui ficam as cargas,
-- a cura e o enchimento (PotionRules):
--   • UsePotion → confere cargas, vida e cura em andamento; gasta 1 carga e cura 40% da vida máxima
--     em 2 s (um passo por Heartbeat, pela CombatService.heal);
--   • morte de monstro enche um pouco para quem contribuiu e está perto (os mesmos de XpRules);
--   • checkpoint novo e renascer enchem tudo (API `refillFull`, chamada por AreaService/RespawnService);
--   • as cargas não são salvas: o jogador entra com tudo.
-- O estado do próprio jogador vai por `PotionState` (ao entrar, ao mudar, quando a cura acaba).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local NetModule = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local PotionConfig = require(ReplicatedStorage.Shared.Domains.Combat.Data.PotionConfig)
local PotionRules = require(ReplicatedStorage.Shared.Domains.Combat.PotionRules)
local XpRules = require(ReplicatedStorage.Shared.Domains.Progression.XpRules)

local MonsterServiceModule = require(script.Parent.Parent.World.MonsterService)

type CombatService = typeof(require(script.Parent.CombatService))
type MonsterService = typeof(MonsterServiceModule)
type MonsterDeath = MonsterServiceModule.MonsterDeath
type PlayerDataService = typeof(require(script.Parent.Parent.Player.PlayerDataService))

local PotionService = {
	name = "PotionService",
}

local net: NetModule.Net
local getModule: (name: string) -> any
local combat: CombatService
local states: { [Player]: PotionRules.State } = {}

local function stateOf(player: Player): PotionRules.State
	local state = states[player]
	if not state then
		state = PotionRules.newState()
		states[player] = state
	end
	return state
end

local function sendState(player: Player)
	local state = stateOf(player)
	net.fireClient(player, Remotes.events.PotionState, {
		charges = state.charges,
		maxCharges = PotionConfig.maxCharges,
		healing = PotionRules.isHealing(state, os.clock()),
	})
end

local function onUse(player: Player)
	local combatant = combat.getByPlayer(player)
	if not combatant then
		return
	end
	local state = stateOf(player)
	local now = os.clock()
	local result = PotionRules.canUse(state, now, combatant.health, combatant.maxHealth, combatant.alive)
	if result ~= "Ok" then
		-- O cliente pode ter previsto errado (cargas, cura em andamento): corrige o estado dele.
		sendState(player)
		return
	end
	PotionRules.use(state, now, combatant.maxHealth)
	sendState(player)
end

-- Um passo por quadro: entrega a cura devida e avisa o cliente quando ela acaba.
local function onHeartbeat()
	local now = os.clock()
	for player, state in states do
		if state.healUntil > 0 then
			local combatant = combat.getByPlayer(player)
			local amount = PotionRules.step(state, now)
			if combatant and amount > 0 then
				combat.heal(combatant, amount)
			end
			-- Acabou neste passo: o cliente apaga o brilho de "curando".
			if not PotionRules.isHealing(state, now) then
				sendState(player)
			end
		end
	end
end

local function onMonsterDied(death: MonsterDeath)
	local isBoss = death.def.behavior == "Boss"
	local isRare = death.rarity ~= "Normal"
	local refill = PotionRules.killRefill(isRare, isBoss)
	if refill <= 0 then
		return
	end
	-- Só jogadores vivos contam como "perto" (mesma regra do XP).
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
		if player then
			PotionRules.refill(stateOf(player), refill)
			sendState(player)
		end
	end
end

-- API pública (AreaService: checkpoint novo; RespawnService: renascer): enche todas as cargas.
function PotionService.refillFull(player: Player)
	PotionRules.refillFull(stateOf(player))
	sendState(player)
end

function PotionService:init(ctx: Lifecycle.Context)
	net = ctx.net
	getModule = ctx.get
	net.onServer(Remotes.events.UsePotion, onUse)
end

function PotionService:start()
	combat = getModule("CombatService")
	local monsters: MonsterService = getModule("MonsterService")
	local playerData: PlayerDataService = getModule("PlayerDataService")

	monsters.died:connect(onMonsterDied)
	-- Morrer interrompe a cura em andamento.
	combat.died:connect(function(combatant)
		local player = combatant.player
		if player then
			PotionRules.cancelHealing(stateOf(player))
			sendState(player)
		end
	end)
	-- O cliente só escuta depois de carregar: o estado inicial vai quando os dados do jogador chegam.
	playerData.loaded:connect(function(player: Player)
		stateOf(player)
		sendState(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
	RunService.Heartbeat:Connect(onHeartbeat)
end

return PotionService
