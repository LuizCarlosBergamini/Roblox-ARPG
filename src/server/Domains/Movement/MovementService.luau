--!strict
-- Autoridade do rolamento (CLAUDE.md §9.1). O cliente pede `Dodge(direction, t)`;
-- o servidor aplica a recarga e guarda quando o rolamento começou (no relógio dos monstros que o
-- cliente desenhava, `t`), para que o combate pergunte se um golpe foi evitado (`resolveIncomingHit`).
-- Também guarda as poses do jogador (`PlayerPose`, ~20 Hz, no mesmo relógio): onde ele estava
-- enquanto via cada instante dos monstros. O combate julga os golpes de monstro contra elas
-- (`positionAt`, `poseCoverage`; StrikeJudgeRules). Cada pose é checada contra o personagem
-- no servidor (PoseRules) e o tempo dela é limitado (RewindConfig.MAX_REWIND).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Trove = require(ReplicatedStorage.Packages.trove)
local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local NetModule = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local Signal = require(ReplicatedStorage.Shared.Core.Signal)
local ModifierStack = require(ReplicatedStorage.Shared.Domains.Combat.ModifierStack)
local PositionHistory = require(ReplicatedStorage.Shared.Domains.Combat.PositionHistory)
local RewindConfig = require(ReplicatedStorage.Shared.Domains.Combat.Data.RewindConfig)
local RewindRules = require(ReplicatedStorage.Shared.Domains.Combat.RewindRules)
local MovementConfig = require(ReplicatedStorage.Shared.Domains.Movement.Data.MovementConfig)
local DodgeRules = require(ReplicatedStorage.Shared.Domains.Movement.DodgeRules)
local MovementCheck = require(ReplicatedStorage.Shared.Domains.Movement.MovementCheck)
local PoseRules = require(ReplicatedStorage.Shared.Domains.Movement.PoseRules)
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
	-- Distância atrasada pela rede que ainda pode chegar de uma vez (MovementCheck.bankCredit).
	moveCredit: number,
	-- Multiplicadores de velocidade por fonte (ex.: "charge") e a maior velocidade desde a
	-- última checagem (quem desacelerou no meio do intervalo não é tratado como speed hack).
	speedMultipliers: SpeedRules.Multipliers,
	speedPeak: number,
	-- Último teleporte feito pelo servidor (MovementCheck aceita a posição antiga por um tempo).
	teleport: MovementCheck.Teleport?,
	-- Poses do jogador por instante do relógio dos monstros (PlayerPose).
	poses: PositionHistory.History,
	-- os.clock() de quando a pose mais nova do histórico chegou (mira dos monstros, aimPosition);
	-- nil quando ela não serve mais para mirar (personagem novo, teleporte do servidor).
	newestPoseAt: number?,
	-- Quando (relógio dos monstros) cada rolamento recente começou, para a esquiva perfeita.
	dodgeStarts: { number },
	-- Maior velocidade recente do personagem no servidor (tolerância da pose).
	poseSpeed: PoseRules.SpeedPeak,
}

-- Amostras que cobrem o recuo máximo + a espera do julgamento, com folga de 2× (a 20 Hz).
local POSE_CAPACITY = math.ceil(
	2 * (RewindConfig.MAX_REWIND + RewindConfig.JUDGE_TIMEOUT) / MovementConfig.Pose.interval
) + 1

local MovementService = {
	name = "MovementService",
	-- (player) — um rolamento começou (técnicas carregando são canceladas).
	dodged = Signal.new() :: Signal.Signal<Player>,
}

local states: { [Player]: PlayerState } = {}
local net: NetModule.Net
local getModule: (name: string) -> any
-- Só o que este serviço usa do CombatService. Tipo escrito à mão: o CombatService já faz
-- `typeof(require(MovementService))`, e o checador não aceita o ciclo de volta.
type CombatPort = {
	playerStatsChanged: Signal.Signal<Player, string>,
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
		state.moveCredit = 0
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
		-- Personagem novo: as poses do anterior (outro lugar) não servem para julgar golpes.
		PositionHistory.clear(state.poses)
		state.newestPoseAt = nil
	end
end

local function onPlayerAdded(player: Player)
	local trove = Trove.new()
	states[player] = {
		dodge = DodgeRules.newState(),
		trove = trove,
		lastValid = nil,
		lastCheck = os.clock(),
		moveCredit = 0,
		speedMultipliers = {},
		speedPeak = MovementConfig.WALK_SPEED,
		poses = PositionHistory.new(POSE_CAPACITY),
		newestPoseAt = nil,
		dodgeStarts = {},
		poseSpeed = PoseRules.newSpeedPeak(),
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

-- Diagnóstico no personagem (Studio → Properties → Attributes), para conferir no Network
-- Simulator por que um golpe acertou: idade dos instantes que o cliente manda, rolamentos
-- recusados, poses descartadas e a distância entre o rolamento e o golpe.
local function setDiagnostic(player: Player, name: string, value: any)
	local character = player.Character
	if character then
		character:SetAttribute(name, value)
	end
end

local function countDiagnostic(player: Player, name: string)
	local character = player.Character
	if character then
		local count = character:GetAttribute(name)
		character:SetAttribute(name, (if type(count) == "number" then count else 0) + 1)
	end
end

local function toMs(seconds: number): number
	return math.floor(seconds * 1000 + 0.5)
end

-- A direção do payload é só intenção (já validada pelo schema): quem move é a física do
-- cliente, e o deslocamento resultante passa pela checagem de movimento abaixo. `t` diz quando,
-- no relógio dos monstros que ele desenhava, o rolamento começou (limitado pelo recuo máximo).
local function onDodge(player: Player, payload: Remotes.DodgePayload)
	local state = states[player]
	if not state then
		return
	end
	local now = os.clock()
	-- A recarga é medida pela chegada dos pedidos: folga para o jitter da rede (sem encurtar a média).
	if not DodgeRules.canStart(state.dodge, now, MovementConfig.Dodge, RewindConfig.ARRIVAL_GRACE) then
		countDiagnostic(player, "DodgeRefused")
		return
	end
	DodgeRules.start(state.dodge, now, MovementConfig.Dodge)
	local serverNow = workspace:GetServerTimeNow()
	if payload.t then
		setDiagnostic(player, "DodgeAgeMs", toMs(serverNow - payload.t))
	end
	local startedAt = RewindRules.clampTime(payload.t, serverNow, RewindConfig.MAX_REWIND)
	DodgeRules.recordStart(state.dodgeStarts, startedAt, serverNow - DodgeRules.MEMORY)
	-- A réplica do personagem ainda não mostra o rolamento: as poses dele já andam nessa velocidade.
	local dodge = MovementConfig.Dodge
	PoseRules.trackSpeed(state.poseSpeed, dodge.distance / dodge.duration, now, MovementConfig.Pose)
	MovementService.dodged:fire(player)
end

-- Pose do jogador: "enquanto eu via os monstros no instante `t`, estava em `position`". Só entra
-- no histórico se o tempo está dentro do recuo aceito e a posição é plausível contra o
-- personagem no servidor; o resto é descartado (o golpe cai na posição do servidor por timeout).
local function onPlayerPose(player: Player, payload: Remotes.PlayerPosePayload)
	local state = states[player]
	local root = getRoot(player)
	if not state or not root then
		return
	end
	local cfg = MovementConfig.Pose
	local serverNow = workspace:GetServerTimeNow()
	setDiagnostic(player, "PoseAgeMs", toMs(serverNow - payload.t))
	local t = PoseRules.resolveTime(payload.t, serverNow, RewindConfig.MAX_REWIND)
	if t == nil then
		countDiagnostic(player, "PoseRejectedOld")
		return
	end
	local velocity = root.AssemblyLinearVelocity
	PoseRules.trackSpeed(state.poseSpeed, Vector3.new(velocity.X, 0, velocity.Z).Magnitude, os.clock(), cfg)
	local humanoid = root.Parent and root.Parent:FindFirstChildOfClass("Humanoid")
	local speed = PoseRules.allowedSpeed(state.poseSpeed.speed, if humanoid then humanoid.WalkSpeed else 0)
	local lag = PoseRules.lagBound(player:GetNetworkPing(), cfg)
	if not PoseRules.plausible(payload.position, root.Position, serverNow - t, speed, cfg, lag) then
		countDiagnostic(player, "PoseRejectedFar")
		-- Quanto passou da tolerância (studs).
		local over = (payload.position - root.Position).Magnitude - PoseRules.maxDrift(serverNow - t, speed, cfg, lag)
		setDiagnostic(player, "PoseFarBy", math.floor(over * 10 + 0.5) / 10)
		return
	end
	local newest = PositionHistory.newestTime(state.poses)
	if PoseRules.needsReset(newest, t, cfg) then
		PositionHistory.clear(state.poses)
	elseif PoseRules.tooSoon(newest, t, cfg) then
		return
	end
	PositionHistory.push(state.poses, t, payload.position)
	if PositionHistory.newestTime(state.poses) == t then
		state.newestPoseAt = os.clock()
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
		local speed = math.max(humanoid.WalkSpeed, state.speedPeak)
		if
			MovementCheck.isValidFromAny(
				origins,
				root.Position,
				dt,
				speed,
				rolled,
				cfg,
				MovementConfig.Dodge,
				state.moveCredit
			)
		then
			state.moveCredit =
				MovementCheck.bankCredit(state.moveCredit, lastValid.Position, root.Position, dt, speed, cfg)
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
	net.onServer(Remotes.events.PlayerPose, onPlayerPose)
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
		checkMovement(os.clock())
	end)
end

-- API pública: o servidor moveu o personagem de propósito (teleporte, empurrão, troca de área).
-- Chame depois de mover, para a checagem não desfazer o movimento. `from` = onde o personagem
-- estava antes: por um instante o cliente (dono da física) ainda manda posições de lá.
function MovementService.teleported(player: Player, from: Vector3?)
	local state = states[player]
	if state then
		if from then
			state.teleport = { from = from, at = os.clock() }
		end
		-- A pose mais nova é de antes do teleporte: os monstros miram no servidor até chegar outra.
		state.newestPoseAt = nil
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

-- API pública: o jogador está rolando agora? (técnicas ficam bloqueadas durante o rolamento) O fim
-- tem a folga de chegada: a técnica pedida logo depois do rolamento pode chegar um pouco antes.
function MovementService.isRolling(player: Player): boolean
	local state = states[player]
	return state ~= nil
		and DodgeRules.isRolling(state.dodge, os.clock(), MovementConfig.Dodge, RewindConfig.ARRIVAL_GRACE)
end

-- API pública para a IA dos monstros: onde mirar neste jogador. A pose mais nova que ele mandou, se
-- chegou há pouco (PoseRules.aimPosition); senão `serverPosition` (o personagem no servidor, que
-- está ~ida e volta + interpolação atrás de onde o jogador está).
function MovementService.aimPosition(player: Player, serverPosition: Vector3): Vector3
	local state = states[player]
	if not state then
		return serverPosition
	end
	local newest = PositionHistory.newestTime(state.poses)
	local position = if newest then PositionHistory.sampleAt(state.poses, newest) else nil
	return PoseRules.aimPosition(position, state.newestPoseAt, serverPosition, os.clock(), MovementConfig.Pose)
end

-- API pública para o combate: instante (relógio dos monstros) da pose mais nova do jogador, ou
-- nil se ainda não mandou nenhuma. O golpe em T só pode ser julgado quando isto passa de T.
function MovementService.poseCoverage(player: Player): number?
	local state = states[player]
	return if state then PositionHistory.newestTime(state.poses) else nil
end

-- API pública para o combate: onde o jogador estava no instante `time` (relógio dos monstros),
-- pelas poses que ele mandou; nil se não mandou nenhuma.
function MovementService.positionAt(player: Player, time: number): Vector3?
	local state = states[player]
	return if state then PositionHistory.sampleAt(state.poses, time) else nil
end

-- API pública: tolerância de posição deste jogador (velocidade em studs/s, atraso da réplica em s),
-- a mesma das poses. Quem confia numa posição mandada pelo cliente (origem de técnica) usa isto
-- com PoseRules.castOrigin.
function MovementService.positionTolerance(player: Player): (number, number)
	local cfg = MovementConfig.Pose
	local lag = PoseRules.lagBound(player:GetNetworkPing(), cfg)
	local state = states[player]
	local _, humanoid = getRoot(player)
	local walkSpeed = if humanoid then humanoid.WalkSpeed else 0
	return PoseRules.allowedSpeed(if state then state.poseSpeed.speed else 0, walkSpeed), lag
end

-- API pública para o combate: resolve um golpe que atingiu `player` no instante `strikeAt` (relógio
-- dos monstros): esquiva perfeita se algum rolamento dele começou até `perfectWindow` antes.
function MovementService.resolveIncomingHit(player: Player, strikeAt: number): DodgeRules.HitOutcome
	local state = states[player]
	if not state then
		return "Hit"
	end
	local outcome: DodgeRules.HitOutcome = DodgeRules.resolveStrike(state.dodgeStarts, strikeAt, MovementConfig.Dodge)
	-- Diagnóstico: quanto antes do golpe o rolamento mais próximo começou (perfeita: 0 até perfectWindow).
	local elapsed = DodgeRules.closestElapsed(state.dodgeStarts, strikeAt)
	setDiagnostic(player, "DodgeBeforeStrikeMs", if elapsed then toMs(elapsed) else nil)
	if outcome == "PerfectDodge" then
		net.fireClient(player, Remotes.events.PerfectDodge, {})
	end
	return outcome
end

return MovementService
