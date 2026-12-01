--!strict
-- Autoridade do rolamento (CLAUDE.md §9.1). O cliente pede `Dodge(direction)`;
-- o servidor aplica a recarga e guarda quando o rolamento começou, para que
-- o combate pergunte se um golpe foi evitado (`resolveIncomingHit`).
-- Também mede a ida e volta de cada jogador (sonda LatencyProbe → eco LatencyEcho) para saber
-- quão atrasada é a posição do personagem no servidor (`positionLag`, usado pelo
-- CombatService.confirmHit). A espera atual fica no Attribute HitGrace do personagem.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Trove = require(ReplicatedStorage.Packages.trove)
local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local NetModule = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local Signal = require(ReplicatedStorage.Shared.Core.Signal)
local HitConfirmConfig = require(ReplicatedStorage.Shared.Domains.Combat.Data.HitConfirmConfig)
local HitConfirmRules = require(ReplicatedStorage.Shared.Domains.Combat.HitConfirmRules)
local ModifierStack = require(ReplicatedStorage.Shared.Domains.Combat.ModifierStack)
local MovementConfig = require(ReplicatedStorage.Shared.Domains.Movement.Data.MovementConfig)
local DodgeRules = require(ReplicatedStorage.Shared.Domains.Movement.DodgeRules)
local MovementCheck = require(ReplicatedStorage.Shared.Domains.Movement.MovementCheck)
local SpeedRules = require(ReplicatedStorage.Shared.Domains.Movement.SpeedRules)

-- O pacote do Wally não reexporta o tipo; derivamos do construtor.
type TroveObject = typeof(Trove.new())

type PlayerState = {
	dodge: DodgeRules.DodgeState,
	-- Tudo que é ligado para este jogador (personagens, eventos) é limpo de uma vez ao sair.
	trove: TroveObject,
	-- Última posição aceita pela checagem de deslocamento e quando foi medida.
	lastValid: CFrame?,
	lastCheck: number,
	-- Multiplicadores de velocidade por fonte (ex.: "charge") e a maior velocidade desde a
	-- última checagem (quem desacelerou no meio do intervalo não é tratado como speed hack).
	speedMultipliers: SpeedRules.Multipliers,
	speedPeak: number,
	-- Último teleporte feito pelo servidor (MovementCheck aceita a posição antiga por um tempo).
	teleport: MovementCheck.Teleport?,
	-- Sondas de latência e média da ida e volta (HitConfirmRules).
	latency: HitConfirmRules.LatencyState,
}

local MovementService = {
	name = "MovementService",
	-- (player) — um rolamento começou (técnicas carregando são canceladas).
	dodged = Signal.new() :: Signal.Signal<Player>,
}

local HIT_GRACE_ATTRIBUTE = "HitGrace"

local states: { [Player]: PlayerState } = {}
local net: NetModule.Net
local getModule: (name: string) -> any
-- Só o que este serviço usa do CombatService. Tipo escrito à mão: o CombatService já faz
-- `typeof(require(MovementService))`, e o checador não aceita o ciclo de volta.
type CombatPort = {
	playerStatsChanged: Signal.Signal<Player>,
	playerStack: (player: Player) -> ModifierStack.ModifierStack,
}
local combat: CombatPort

-- Fonte do multiplicador vindo do stat MoveSpeed (itens, passivas...).
local STATS_SOURCE = "stats"

local function getRoot(player: Player): (BasePart?, Humanoid?)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and root:IsA("BasePart") and humanoid then
		return root, humanoid
	end
	return nil, nil
end

-- Recomeça a checagem a partir de onde o personagem está (spawn, teleporte do servidor).
local function resetBaseline(player: Player)
	local state = states[player]
	local root = getRoot(player)
	if state and root then
		state.lastValid = root.CFrame
		state.lastCheck = os.clock()
	end
end

local function applyWalkSpeed(player: Player, state: PlayerState)
	local _, humanoid = getRoot(player)
	local speed = SpeedRules.walkSpeed(MovementConfig.WALK_SPEED, state.speedMultipliers)
	state.speedPeak = math.max(state.speedPeak, speed)
	if humanoid then
		humanoid.WalkSpeed = speed
	end
end

-- Diagnóstico: a espera atual de confirmação de golpe, visível no Studio (Properties do
-- personagem → Attributes → HitGrace).
local function publishGrace(player: Player, state: PlayerState)
	local character = player.Character
	if character then
		character:SetAttribute(HIT_GRACE_ATTRIBUTE, HitConfirmRules.graceFor(state.latency.rtt, HitConfirmConfig))
	end
end

local function setupCharacter(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	local state = states[player]
	local speed = MovementConfig.WALK_SPEED
	if state then
		-- Personagem novo começa sem lentidões/bônus temporários do anterior, mas o bônus dos
		-- stats (MoveSpeed do stack do jogador) continua valendo.
		table.clear(state.speedMultipliers)
		state.speedMultipliers[STATS_SOURCE] = SpeedRules.statMultiplier(combat.playerStack(player))
		speed = SpeedRules.walkSpeed(MovementConfig.WALK_SPEED, state.speedMultipliers)
		state.speedPeak = math.max(state.speedPeak, speed)
	end
	humanoid.WalkSpeed = speed
	-- ARPG não pula; JumpHeight replica e também esconde o botão de pulo no mobile.
	humanoid.UseJumpPower = false
	humanoid.JumpHeight = 0
	character:WaitForChild("HumanoidRootPart")
	resetBaseline(player)
	if state then
		publishGrace(player, state)
	end
end

local function onPlayerAdded(player: Player)
	local trove = Trove.new()
	states[player] = {
		dodge = DodgeRules.newState(),
		trove = trove,
		lastValid = nil,
		lastCheck = os.clock(),
		speedMultipliers = {},
		speedPeak = MovementConfig.WALK_SPEED,
		latency = HitConfirmRules.newLatency(),
	}
	trove:Connect(player.CharacterAdded, function(character: Model)
		setupCharacter(player, character)
	end)
	if player.Character then
		task.spawn(setupCharacter, player, player.Character)
	end
end

local function onPlayerRemoving(player: Player)
	local state = states[player]
	if state then
		state.trove:Destroy()
		states[player] = nil
	end
end

-- A direção do payload é só intenção (já validada pelo schema): quem move é a física do
-- cliente, e o deslocamento resultante passa pela checagem de movimento abaixo.
local function onDodge(player: Player, _payload: Remotes.DodgePayload)
	local state = states[player]
	if not state then
		return
	end
	local now = os.clock()
	if not DodgeRules.canStart(state.dodge, now, MovementConfig.Dodge) then
		return
	end
	DodgeRules.start(state.dodge, now)
	MovementService.dodged:fire(player)
end

local function sendProbes(now: number)
	for player, state in states do
		if HitConfirmRules.probeDue(state.latency, now, HitConfirmConfig) then
			local id = HitConfirmRules.startProbe(state.latency, now, HitConfirmConfig)
			net.fireClient(player, Remotes.events.LatencyProbe, { id = id })
		end
	end
end

local function onLatencyEcho(player: Player, payload: Remotes.LatencyEchoPayload)
	local state = states[player]
	if not state then
		return
	end
	if HitConfirmRules.onEcho(state.latency, payload.id, os.clock(), HitConfirmConfig) then
		publishGrace(player, state)
	end
end

-- Compara cada personagem com a última posição aceita; deslocamento impossível volta.
local function checkMovement(now: number)
	local cfg = MovementConfig.Validation
	for player, state in states do
		local root, humanoid = getRoot(player)
		local lastValid = state.lastValid
		if not root or not humanoid or humanoid.Health <= 0 or not lastValid then
			continue
		end
		local dt = now - state.lastCheck
		if dt < cfg.interval then
			continue
		end
		local rolled = MovementCheck.rolledDuring(state.dodge, state.lastCheck, now, MovementConfig.Dodge)
		local origins = MovementCheck.origins(lastValid.Position, state.teleport, now, cfg)
		if
			MovementCheck.isValidFromAny(
				origins,
				root.Position,
				dt,
				math.max(humanoid.WalkSpeed, state.speedPeak),
				rolled,
				cfg,
				MovementConfig.Dodge
			)
		then
			state.lastValid = root.CFrame
		else
			root.CFrame = lastValid
			root.AssemblyLinearVelocity = Vector3.zero
			if RunService:IsStudio() then
				warn(
					`[MovementService] deslocamento impossível de {player.Name}; voltando à última posição válida`
				)
			end
		end
		state.lastCheck = now
		state.speedPeak = humanoid.WalkSpeed
	end
end

function MovementService:init(ctx: Lifecycle.Context)
	net = ctx.net
	getModule = ctx.get -- usado só no start (não chamar outros módulos no init)
	net.onServer(Remotes.events.Dodge, onDodge)
	net.onServer(Remotes.events.LatencyEcho, onLatencyEcho)
end

function MovementService:start()
	combat = getModule("CombatService")
	-- MoveSpeed dos Modifiers do jogador (nível, itens...) vira o multiplicador "stats".
	combat.playerStatsChanged:connect(function(player: Player)
		MovementService.setSpeedMultiplier(player, STATS_SOURCE, SpeedRules.statMultiplier(combat.playerStack(player)))
	end)
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		checkMovement(now)
		sendProbes(now)
	end)
end

-- API pública: o servidor moveu o personagem de propósito (teleporte, empurrão, troca de área).
-- Chame depois de mover, para a checagem não desfazer o movimento. `from` = onde o personagem
-- estava antes: por um instante o cliente (dono da física) ainda manda posições de lá.
function MovementService.teleported(player: Player, from: Vector3?)
	local state = states[player]
	if state and from then
		state.teleport = { from = from, at = os.clock() }
	end
	resetBaseline(player)
end

-- API pública: multiplica a velocidade de andar por `value` enquanto a fonte estiver ativa
-- (ex.: "charge" = 0.5 ao carregar o Canhão). `nil` remove a fonte. Quem decide a velocidade
-- é sempre este serviço, para a checagem de deslocamento continuar coerente.
function MovementService.setSpeedMultiplier(player: Player, source: string, value: number?)
	local state = states[player]
	if not state then
		return
	end
	if value then
		state.speedMultipliers[source] = value
	else
		state.speedMultipliers[source] = nil
	end
	applyWalkSpeed(player, state)
end

-- API pública: o jogador está rolando agora? (técnicas ficam bloqueadas durante o rolamento)
function MovementService.isRolling(player: Player): boolean
	local state = states[player]
	return state ~= nil and DodgeRules.isRolling(state.dodge, os.clock(), MovementConfig.Dodge)
end

-- API pública para o combate: quanto esperar antes de confirmar um golpe em `player` (a posição
-- dele no servidor está atrasada ~ida e volta + suavização da réplica). Sempre dentro de
-- [MIN_GRACE, MAX_GRACE] do HitConfirmConfig.
function MovementService.positionLag(player: Player): number
	local state = states[player]
	return HitConfirmRules.graceFor(state and state.latency.rtt, HitConfirmConfig)
end

-- API pública para o combate: resolve um golpe que acabou de atingir `player`.
function MovementService.resolveIncomingHit(player: Player): DodgeRules.HitOutcome
	local state = states[player]
	if not state then
		return "Hit"
	end
	local cfg = MovementConfig.Dodge
	local outcome: DodgeRules.HitOutcome = DodgeRules.resolveHit(state.dodge, os.clock(), cfg, cfg.latencyGrace)
	if outcome == "PerfectDodge" then
		net.fireClient(player, Remotes.events.PerfectDodge, {})
	end
	return outcome
end

return MovementService
