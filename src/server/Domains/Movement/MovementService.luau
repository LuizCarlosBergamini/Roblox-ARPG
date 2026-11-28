--!strict
-- Autoridade do rolamento (CLAUDE.md §9.1). O cliente pede `Dodge(direction)`;
-- o servidor aplica a recarga e guarda quando o rolamento começou, para que
-- o combate pergunte se um golpe foi evitado (`resolveIncomingHit`).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local NetModule = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local MovementConfig = require(ReplicatedStorage.Shared.Domains.Movement.Data.MovementConfig)
local DodgeRules = require(ReplicatedStorage.Shared.Domains.Movement.DodgeRules)

type PlayerState = {
	dodge: DodgeRules.DodgeState,
	lastDirection: Vector3?, -- guardada para validação de deslocamento no futuro
}

local MovementService = {
	name = "MovementService",
}

local states: { [Player]: PlayerState } = {}
local net: NetModule.Net

local function setupCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid.WalkSpeed = MovementConfig.WALK_SPEED
	-- ARPG não pula; JumpHeight replica e também esconde o botão de pulo no mobile.
	humanoid.UseJumpPower = false
	humanoid.JumpHeight = 0
end

local function onPlayerAdded(player: Player)
	states[player] = { dodge = DodgeRules.newState(), lastDirection = nil }
	player.CharacterAdded:Connect(setupCharacter)
	if player.Character then
		task.spawn(setupCharacter, player.Character)
	end
end

local function onDodge(player: Player, payload: Remotes.DodgePayload)
	local state = states[player]
	if not state then
		return
	end
	local now = os.clock()
	if not DodgeRules.canStart(state.dodge, now, MovementConfig.Dodge) then
		return
	end
	DodgeRules.start(state.dodge, now)
	state.lastDirection = DodgeRules.resolveDirection(payload.direction, Vector3.zero)
end

function MovementService:init(ctx: Lifecycle.Context)
	net = ctx.net
	net.onServer("Dodge", onDodge)
end

function MovementService:start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
end

-- API pública: o jogador está rolando agora? (técnicas ficam bloqueadas durante o rolamento)
function MovementService:isRolling(player: Player): boolean
	local state = states[player]
	return state ~= nil and DodgeRules.isRolling(state.dodge, os.clock(), MovementConfig.Dodge)
end

-- API pública para o combate: resolve um golpe que acabou de atingir `player`.
function MovementService:resolveIncomingHit(player: Player): DodgeRules.HitOutcome
	local state = states[player]
	if not state then
		return "Hit"
	end
	local cfg = MovementConfig.Dodge
	local outcome = DodgeRules.resolveHit(state.dodge, os.clock(), cfg, cfg.latencyGrace)
	if outcome == "PerfectDodge" then
		net.fireClient(player, "PerfectDodge", {} :: Remotes.PerfectDodgePayload)
	end
	return outcome
end

return MovementService
