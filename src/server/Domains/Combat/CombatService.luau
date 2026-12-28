--!strict
-- Dono de quem luta (jogadores e monstros) e de todo dano (CLAUDE.md §9.1).
-- Todo golpe passa por `dealHit`: DamageCalculator (fórmula única) → CombatRules → réplica.
-- Golpes em jogadores passam antes por MovementService.resolveIncomingHit (esquiva perfeita).
-- Golpes de área de monstro em jogador entram por `judgeHit`: o golpe acontece no instante T do
-- servidor e é julgado contra a posição que o jogador tinha em T no relógio dos monstros que ele
-- via (pose do cliente, StrikeJudgeRules); sem pose a tempo, usa a posição do servidor.
-- Defesas do alvo (Armor/resistências) vêm do stack dele via DefenseRules; regeneração e roubo
-- de vida dos jogadores via SustainRules.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Trove = require(ReplicatedStorage.Packages.trove)
local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local NetModule = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local Signal = require(ReplicatedStorage.Shared.Core.Signal)
local Types = require(ReplicatedStorage.Shared.Core.Types)
local AilmentRules = require(ReplicatedStorage.Shared.Domains.Combat.AilmentRules)
local CombatRules = require(ReplicatedStorage.Shared.Domains.Combat.CombatRules)
local DamageCalculator = require(ReplicatedStorage.Shared.Domains.Combat.DamageCalculator)
local DefenseRules = require(ReplicatedStorage.Shared.Domains.Combat.DefenseRules)
local ImmuneConfig = require(ReplicatedStorage.Shared.Domains.Combat.Data.ImmuneConfig)
local ImmuneRules = require(ReplicatedStorage.Shared.Domains.Combat.ImmuneRules)
local ModifierStack = require(ReplicatedStorage.Shared.Domains.Combat.ModifierStack)
local PositionHistory = require(ReplicatedStorage.Shared.Domains.Combat.PositionHistory)
local RewindConfig = require(ReplicatedStorage.Shared.Domains.Combat.Data.RewindConfig)
local StrikeJudgeRules = require(ReplicatedStorage.Shared.Domains.Combat.StrikeJudgeRules)
local SustainRules = require(ReplicatedStorage.Shared.Domains.Combat.SustainRules)
local TeamIndex = require(ReplicatedStorage.Shared.Domains.Combat.TeamIndex)
local Classes = require(ReplicatedStorage.Shared.Domains.Progression.Data.Classes)
local ProgressionRules = require(ReplicatedStorage.Shared.Domains.Progression.ProgressionRules)
local StatAggregator = require(ReplicatedStorage.Shared.Domains.Progression.StatAggregator)
local XpRules = require(ReplicatedStorage.Shared.Domains.Progression.XpRules)

-- O pacote do Wally não reexporta o tipo; derivamos do construtor.
type TroveObject = typeof(Trove.new())

-- Um combatente é um personagem (Model com Humanoid) ou um combatente virtual (monstro só de
-- dados, desenhado pelos clientes). Posição sempre por `getPosition`/`getCFrame`; os campos de
-- Instance só existem nos personagens.
export type Combatant = {
	id: number,
	team: CombatRules.Team,
	model: Model?,
	root: BasePart?,
	humanoid: Humanoid?,
	getPosition: () -> Vector3,
	getCFrame: () -> CFrame,
	-- Posições recentes (só combatentes virtuais; quem registra é dono de preencher). Permite
	-- julgar o golpe de um jogador pelo instante que ele estava vendo (positionAt).
	history: PositionHistory.History?,
	health: number,
	maxHealth: number,
	stack: ModifierStack.ModifierStack,
	mitigation: number,
	hitRadius: number,
	player: Player?,
	alive: boolean,
	-- Quem acertou este combatente e quando (UserId → instante; XpRules decide quem ganha XP).
	contributors: XpRules.Contributors,
	-- Efeitos elementais ativos (Burn/Chill/Shock; AilmentRules). Quem os aplica e remove é o
	-- AilmentService; aqui só o Choque é lido, para o dano recebido.
	ailments: AilmentRules.State,
}

export type HitSpec = {
	baseDamage: number,
	damageType: Types.DamageType,
	tags: { Types.Tag },
	-- Stack do lançamento (SupportResolver: lançador + suportes + carga...). Sem ele, usa o
	-- stack do atacante — sem isso os suportes de dano seriam ignorados.
	stack: ModifierStack.ModifierStack?,
}

local PLAYER_HIT_RADIUS = Constants.PLAYER_HIT_RADIUS

-- Diz se uma posição está dentro da área do golpe (a mesma forma que o cliente desenhou).
export type InsideArea = (position: Vector3) -> boolean

-- Golpe em jogador esperando a pose dele cobrir o instante do golpe.
type PendingHit = {
	attacker: Combatant,
	target: Combatant,
	hit: HitSpec,
	strikeAt: number, -- instante do servidor em que o golpe aconteceu (T)
	queuedAt: number, -- os.clock() de quando entrou na fila (para o JUDGE_TIMEOUT)
	inside: InsideArea,
}

-- Diz se `attacker` pode ferir o combatente que tem esta regra (setDamageGate).
export type DamageGate = (attacker: Combatant) -> boolean

local CombatService = {
	name = "CombatService",
	-- (combatant, killer?) — Loot e XP se conectam aqui depois.
	died = Signal.new() :: Signal.Signal<Combatant, Combatant?>,
	-- (combatant) — um jogador entrou em combate (personagem novo).
	playerRegistered = Signal.new() :: Signal.Signal<Combatant>,
	-- (player) — os Modifiers do jogador mudaram (nível; itens/passivas depois). Quem deriva
	-- stats do stack do jogador (ex.: energia máxima no TechniqueService) recalcula.
	playerStatsChanged = Signal.new() :: Signal.Signal<Player, string>,
	-- (atacante, alvo, tipo de dano, dano causado) — um golpe causou dano e o alvo seguiu vivo. O
	-- AilmentService aplica os efeitos elementais aqui (sem dependência circular).
	hitLanded = Signal.new() :: Signal.Signal<Combatant, Combatant, Types.DamageType, number>,
}

local net: NetModule.Net
local getModule: (name: string) -> any
-- Tipo só para o checador (typeof em tipo não executa o require).
type MovementService = typeof(require(script.Parent.Parent.Movement.MovementService))
local movement: MovementService
local rng = Random.new()
local nextId = 0
local byId: { [number]: Combatant } = {}
local byModel: { [Model]: Combatant } = {}
local byPlayer: { [Player]: Combatant } = {}
-- Conexões de cada jogador (personagem entrando/saindo), limpas de uma vez quando ele sai.
local playerTroves: { [Player]: TroveObject } = {}
-- Stack de cada jogador, independente do personagem: sobrevive a morte/renascer e já existe
-- antes do primeiro personagem. Cada fonte (nível, item, passiva) entra por setPlayerModifiers.
local playerStacks: { [Player]: ModifierStack.ModifierStack } = {}
-- Janela do teto de roubo de vida de cada jogador (SustainRules.leech).
local leechStates: { [Player]: SustainRules.LeechState } = {}
-- Tempo acumulado desde a última regeneração de vida (aplicada a cada HEALTH_REGEN_INTERVAL).
local regenElapsed = 0
-- Vivos por time, com listas de hostis em cache (sem alocar por consulta).
local roster = TeamIndex.new() :: TeamIndex.TeamIndex<Combatant>
local pendingHits: { PendingHit } = {}
-- Regra extra de quem pode ferir cada combatente (id → regra); sem regra, só os times decidem.
local damageGates: { [number]: DamageGate } = {}
-- Último aviso "Imune" por atacante e alvo (ImmuneRules).
local lastImmuneAt: { [number]: { [number]: number } } = {}

-- Personagens espelham a vida no Humanoid e em Attributes; combatentes virtuais não têm
-- Instance (o MonsterReplicator lê `health` direto para os snapshots).
local function syncHealth(combatant: Combatant)
	local humanoid, model = combatant.humanoid, combatant.model
	if humanoid then
		humanoid.MaxHealth = combatant.maxHealth
		humanoid.Health = combatant.health
	end
	if model then
		model:SetAttribute("Health", combatant.health)
		model:SetAttribute("MaxHealth", combatant.maxHealth)
	end
end

export type CombatantInfo = {
	team: CombatRules.Team,
	maxHealth: number,
	mitigation: number,
	stack: ModifierStack.ModifierStack?,
	hitRadius: number?,
	player: Player?,
	history: PositionHistory.History?,
}

local function add(combatant: Combatant)
	byId[combatant.id] = combatant
	local model = combatant.model
	if model then
		byModel[model] = combatant
	end
	local player = combatant.player
	if player then
		byPlayer[player] = combatant
	end
	roster:add(combatant, combatant.team)
	syncHealth(combatant)
end

local function newCombatant(info: CombatantInfo, getPosition: () -> Vector3, getCFrame: () -> CFrame): Combatant
	nextId += 1
	return {
		id = nextId,
		team = info.team,
		model = nil,
		root = nil,
		humanoid = nil,
		getPosition = getPosition,
		getCFrame = getCFrame,
		history = info.history,
		health = info.maxHealth,
		maxHealth = info.maxHealth,
		stack = info.stack or ModifierStack.new(),
		mitigation = info.mitigation,
		hitRadius = info.hitRadius or PLAYER_HIT_RADIUS,
		player = info.player,
		alive = true,
		contributors = {},
		ailments = AilmentRules.newState(),
	}
end

function CombatService.register(model: Model, info: CombatantInfo): Combatant
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	assert(
		humanoid and root and root:IsA("BasePart"),
		`[CombatService] {model:GetFullName()} precisa de Humanoid e HumanoidRootPart`
	)
	local rootPart = root :: BasePart
	local combatant = newCombatant(info, function()
		return rootPart.Position
	end, function()
		return rootPart.CFrame
	end)
	combatant.model = model
	combatant.root = rootPart
	combatant.humanoid = humanoid
	model:SetAttribute("CombatantId", combatant.id)
	add(combatant)
	return combatant
end

-- Combatente sem Instance no servidor (monstro só de dados). Quem registra é dono da posição.
function CombatService.registerVirtual(
	info: CombatantInfo,
	getPosition: () -> Vector3,
	getCFrame: () -> CFrame
): Combatant
	local combatant = newCombatant(info, getPosition, getCFrame)
	add(combatant)
	return combatant
end

-- Posição de qualquer combatente (personagem ou virtual).
function CombatService.positionOf(combatant: Combatant): Vector3
	return combatant.getPosition()
end

-- Posição do combatente no instante `time` (relógio do servidor, já limitado por RewindRules):
-- onde ele estava quando o jogador o viu. Sem `time` ou sem histórico, é a posição de agora.
function CombatService.positionAt(combatant: Combatant, time: number?): Vector3
	local history = combatant.history
	if time and history then
		local sampled = PositionHistory.sampleAt(history, time)
		if sampled then
			return sampled
		end
	end
	return combatant.getPosition()
end

function CombatService.unregister(combatant: Combatant)
	combatant.alive = false
	roster:remove(combatant)
	byId[combatant.id] = nil
	damageGates[combatant.id] = nil
	lastImmuneAt[combatant.id] = nil
	for _, byTarget in lastImmuneAt do
		byTarget[combatant.id] = nil
	end
	local model = combatant.model
	if model and byModel[model] == combatant then
		byModel[model] = nil
	end
	local player = combatant.player
	if player and byPlayer[player] == combatant then
		byPlayer[player] = nil
	end
end

function CombatService.get(id: number): Combatant?
	return byId[id]
end

function CombatService.getByModel(model: Model): Combatant?
	return byModel[model]
end

function CombatService.getByPlayer(player: Player): Combatant?
	return byPlayer[player]
end

-- Regra extra de quem pode ferir o combatente `id` (ex.: o chefe, só quem está na arena). Some junto
-- com ele (unregister).
function CombatService.setDamageGate(id: number, gate: DamageGate)
	if byId[id] then
		damageGates[id] = gate
	end
end

-- `attacker` pode ferir `target` agora? (times + regra extra do alvo)
function CombatService.canDamage(attacker: Combatant, target: Combatant): boolean
	if not CombatRules.canHit(attacker.team, target.team) then
		return false
	end
	local gate = damageGates[target.id]
	return gate == nil or gate(attacker)
end

-- Todos os vivos que `team` pode acertar. A lista é compartilhada e congelada: não altere;
-- ela continua válida (e igual) mesmo se alguém morrer durante a iteração.
function CombatService.hostilesOf(team: CombatRules.Team): { Combatant }
	return roster:hostilesOf(team)
end

-- Todos os vivos (mesmas regras da lista acima) e o contador de mudanças do conjunto, para
-- quem guarda algo derivado dele (ex.: o filtro de raycast dos projéteis).
function CombatService.alive(): { Combatant }
	return roster:all()
end

function CombatService.rosterVersion(): number
	return roster.version
end

-- Aplica `amount` de dano JÁ calculado: vida, réplica, número na tela e morte. Devolve se morreu.
-- `attacker` pode ser nil (a fonte já saiu do jogo): a morte segue valendo, sem killer.
-- `isHit`: foi um golpe, e não dano contínuo (só golpe leva `attackerId` na réplica).
local function applyDamage(
	attacker: Combatant?,
	target: Combatant,
	amount: number,
	isCrit: boolean,
	damageType: Types.DamageType,
	isHit: boolean
): boolean
	local newHealth, died = CombatRules.applyDamage(target.health, amount)
	target.health = newHealth
	if died then
		-- Antes do syncHealth: zerar a vida do Humanoid dispara Humanoid.Died, que não pode
		-- contar esta morte de novo (onCharacterAdded).
		target.alive = false
	end
	syncHealth(target)

	local position = target.getPosition()
	net.fireNear(position, Remotes.events.DamageDealt, {
		targetId = target.id,
		position = position,
		amount = amount,
		isCrit = isCrit,
		damageType = damageType,
		attackerId = if isHit and attacker then attacker.id else nil,
		targetMaxHealth = target.maxHealth,
	})

	if died then
		roster:remove(target)
		CombatService.died:fire(target, attacker)
	end
	return died
end

-- Roubo de vida: o jogador que causou o dano cura na hora (golpes dos clones do Eco Fantasma
-- usam o combatente do lançador, então também contam). Teto por janela em SustainRules.
local function applyLeech(player: Player, attacker: Combatant, hit: HitSpec, damage: number)
	if damage <= 0 or not attacker.alive or attacker.health >= attacker.maxHealth then
		return
	end
	local stack = hit.stack or attacker.stack
	local leechPct = stack:evaluate({ "LifeLeech" }, hit.tags, 0)
	if leechPct <= 0 then
		return
	end
	local state = leechStates[player] or SustainRules.newLeechState()
	local heal, newState = SustainRules.leech(state, damage, leechPct, attacker.maxHealth, os.clock())
	leechStates[player] = newState
	if heal > 0 then
		attacker.health = math.min(attacker.maxHealth, attacker.health + heal)
		syncHealth(attacker)
	end
end

-- Cura o combatente (poção). Devolve quanto curou de fato (0 se morto ou com a vida cheia).
function CombatService.heal(combatant: Combatant, amount: number): number
	if amount <= 0 or not combatant.alive then
		return 0
	end
	local healed = math.min(amount, combatant.maxHealth - combatant.health)
	if healed <= 0 then
		return 0
	end
	combatant.health += healed
	syncHealth(combatant)
	return healed
end

-- "Imune" para quem atirou: o golpe passou pelos times mas a regra do alvo o recusou. Visual, no
-- máximo um por par atacante/alvo a cada ImmuneConfig.NOTIFY_COOLDOWN.
local function announceImmune(attacker: Combatant, target: Combatant)
	if not attacker.player then
		return
	end
	local byTarget = lastImmuneAt[attacker.id] or {}
	lastImmuneAt[attacker.id] = byTarget
	local now = os.clock()
	if not ImmuneRules.shouldNotify(byTarget[target.id], now, ImmuneConfig.NOTIFY_COOLDOWN) then
		return
	end
	byTarget[target.id] = now
	local position = target.getPosition()
	net.fireNear(position, Remotes.events.HitImmune, { targetId = target.id, position = position })
end

-- Aplica um golpe. Devolve o dano causado (0 se esquivado ou se o atacante não pode ferir o alvo,
-- canDamage: aí o golpe não existiu, sem XP, roubo de vida, número nem aggro; só o aviso "Imune"
-- quando a regra do alvo o recusa). `strikeAt` (relógio do
-- servidor): quando o golpe aconteceu na tela de quem foi atingido; a esquiva perfeita compara o
-- rolamento do jogador com ele. Sem `strikeAt`, vale agora.
function CombatService.dealHit(attacker: Combatant, target: Combatant, hit: HitSpec, strikeAt: number?): number
	if not target.alive or not CombatRules.canHit(attacker.team, target.team) then
		return 0
	end
	local gate = damageGates[target.id]
	if gate and not gate(attacker) then
		announceImmune(attacker, target)
		return 0
	end
	local player = target.player
	if player and movement.resolveIncomingHit(player, strikeAt or workspace:GetServerTimeNow()) == "PerfectDodge" then
		return 0
	end

	local result = DamageCalculator.compute({
		baseDamage = hit.baseDamage,
		damageType = hit.damageType,
		tags = hit.tags,
		attackerStack = hit.stack or attacker.stack,
		mitigation = DefenseRules.mitigation(target.stack, hit.damageType, target.mitigation),
		targetDamageMore = AilmentRules.shockMore(target.ailments, os.clock()),
	}, rng)

	local attackerPlayer = attacker.player
	if attackerPlayer then
		XpRules.recordHit(target.contributors, attackerPlayer.UserId, os.clock())
		applyLeech(attackerPlayer, attacker, hit, result.amount)
	end

	local died = applyDamage(attacker, target, result.amount, result.isCrit, hit.damageType, true)
	if not died then
		CombatService.hitLanded:fire(attacker, target, hit.damageType, result.amount)
	end
	return result.amount
end

-- Dano contínuo (queimadura) já calculado: sem crítico, esquiva, roubo de vida nem novos efeitos
-- elementais. Credita a quem causou (XP/loot) e a morte conta para ele, se ainda existir. Devolve o
-- dano aplicado (0 se o alvo já caiu).
function CombatService.dealDot(
	source: Combatant?,
	target: Combatant,
	amount: number,
	damageType: Types.DamageType
): number
	if amount <= 0 or not target.alive then
		return 0
	end
	local sourcePlayer = source and source.player
	if sourcePlayer then
		XpRules.recordHit(target.contributors, sourcePlayer.UserId, os.clock())
	end
	applyDamage(source, target, amount, false, damageType, false)
	return amount
end

-- Posição do alvo no instante `time` do relógio do servidor, para julgar um golpe: jogador pela
-- pose que o cliente mandou (nil se não cobre `time`); outros pelo histórico de posições.
function CombatService.positionAtStrike(target: Combatant, time: number): Vector3
	local player = target.player
	if player then
		return movement.positionAt(player, time) or target.getPosition()
	end
	return CombatService.positionAt(target, time)
end

-- Pose mais nova conhecida do jogador (instante do relógio dos monstros); nil se não há.
function CombatService.poseCoverage(target: Combatant): number?
	local player = target.player
	return if player then movement.poseCoverage(player) else nil
end

-- Golpe de área de `attacker` em `target` que aconteceu no instante `strikeAt`. Em alvo sem
-- jogador, a área é checada agora e acerta na hora. Em jogador, espera a pose dele cobrir
-- `strikeAt` (ou RewindConfig.JUDGE_TIMEOUT) e só acerta se `inside` valer na posição de então
-- (e atacante e alvo seguirem vivos): quem saiu da área na tela dele não leva o golpe.
function CombatService.judgeHit(
	attacker: Combatant,
	target: Combatant,
	hit: HitSpec,
	strikeAt: number,
	inside: InsideArea
)
	local player = target.player
	if not player then
		if inside(target.getPosition()) then
			CombatService.dealHit(attacker, target, hit, strikeAt)
		end
		return
	end
	if not target.alive then
		return
	end
	table.insert(pendingHits, {
		attacker = attacker,
		target = target,
		hit = hit,
		strikeAt = strikeAt,
		queuedAt = os.clock(),
		inside = inside,
	})
end

local function resolvePendingHits()
	if #pendingHits == 0 then
		return
	end
	local now = os.clock()
	-- Em ordem de chegada; o que ainda espera volta para a fila (dealHit pode enfileirar outros).
	local queue = pendingHits
	pendingHits = {}
	for _, pending in queue do
		local target = pending.target
		local player = target.player
		local sameTarget = player ~= nil and byPlayer[player] == target
		local verdict: StrikeJudgeRules.Verdict = "UseServer"
		if target.alive and pending.attacker.alive and sameTarget then
			verdict = StrikeJudgeRules.decide(
				CombatService.poseCoverage(target),
				pending.strikeAt,
				pending.queuedAt,
				now,
				RewindConfig.JUDGE_TIMEOUT
			)
			if verdict == "Wait" then
				table.insert(pendingHits, pending)
				continue
			end
		end
		local position = if verdict == "UseHistory"
			then CombatService.positionAtStrike(target, pending.strikeAt)
			else target.getPosition()
		-- Diagnóstico (Studio → Properties do personagem → Attributes): quanto o último golpe
		-- esperou pela pose e de onde veio a posição (History = pose; Server = timeout/sem pose).
		local model = target.model
		if model then
			model:SetAttribute("JudgeWaitMs", math.floor((now - pending.queuedAt) * 1000))
			model:SetAttribute("JudgeSource", if verdict == "UseHistory" then "History" else "Server")
		end
		local landed = StrikeJudgeRules.shouldLand({
			attackerAlive = pending.attacker.alive,
			targetAlive = target.alive,
			sameTarget = sameTarget,
			inside = pending.inside(position),
		})
		if landed then
			CombatService.dealHit(pending.attacker, target, pending.hit, pending.strikeAt)
		end
	end
end

-- Quem acertou o combatente recentemente (UserId → instante do último acerto).
function CombatService.contributorsOf(combatant: Combatant): XpRules.Contributors
	return combatant.contributors
end

-- Stack de Modifiers do jogador (o mesmo objeto que o personagem usa em combate).
function CombatService.playerStack(player: Player): ModifierStack.ModifierStack
	local stack = playerStacks[player]
	if not stack then
		stack = ModifierStack.new()
		playerStacks[player] = stack
	end
	return stack
end

local function baseStatsOf(_player: Player): { [string]: number }
	-- Uma classe no MVP; com mais classes, a classe vem do save (PlayerDataService).
	return Classes.defs[Classes.DEFAULT_CLASS].baseStats
end

-- Vida máxima do jogador pelo stack (base da classe + nível + itens...).
local function playerMaxHealth(player: Player): number
	return CombatService.playerStack(player):evaluate({ "MaxHealth" }, {}, baseStatsOf(player).MaxHealth)
end

-- Ficha de atributos do jogador (mesmas regras do combate), para a UI.
function CombatService.statSheet(player: Player): StatAggregator.Sheet
	return StatAggregator.sheet(CombatService.playerStack(player), baseStatsOf(player))
end

local function sendStats(player: Player)
	if player.Parent ~= Players then
		return
	end
	net.fireClient(player, Remotes.events.CharacterStats, CombatService.statSheet(player))
end

-- Regenera a vida dos jogadores vivos (HealthRegen do stack, base da classe ou 0).
local function regenPlayers(dt: number)
	for player, combatant in byPlayer do
		if not combatant.alive or combatant.health >= combatant.maxHealth then
			continue
		end
		local base = baseStatsOf(player).HealthRegen or 0
		local regenPerSec = combatant.stack:evaluate({ "HealthRegen" }, {}, base)
		local newHealth = SustainRules.regen(combatant.health, combatant.maxHealth, regenPerSec, dt)
		if newHealth ~= combatant.health then
			combatant.health = newHealth
			syncHealth(combatant)
		end
	end
end

local function onHeartbeat(dt: number)
	regenElapsed += dt
	if regenElapsed < Constants.HEALTH_REGEN_INTERVAL then
		return
	end
	local elapsed = regenElapsed
	regenElapsed = 0
	regenPlayers(elapsed)
end

-- Troca os Modifiers de uma fonte do jogador (ex.: "level"). A vida máxima do personagem atual
-- acompanha (subir de nível cura o ganho; equipamento mantém a fração, ProgressionRules.resourceAfter)
-- e quem escuta playerStatsChanged recalcula.
function CombatService.setPlayerModifiers(player: Player, source: string, modifiers: { Types.Modifier })
	local stack = CombatService.playerStack(player)
	stack:removeBySource(source)
	for _, modifier in modifiers do
		assert(modifier.source == source, `[CombatService] modifier de {modifier.source} enviado como {source}`)
	end
	stack:addAll(modifiers)
	local combatant = byPlayer[player]
	if combatant and combatant.alive then
		local newMax = playerMaxHealth(player)
		combatant.health = ProgressionRules.resourceAfter(source, combatant.health, combatant.maxHealth, newMax)
		combatant.maxHealth = newMax
		syncHealth(combatant)
	end
	CombatService.playerStatsChanged:fire(player, source)
	sendStats(player)
end

local function onCharacterAdded(player: Player, character: Model)
	local old = byPlayer[player]
	if old then
		CombatService.unregister(old)
	end
	character:WaitForChild("HumanoidRootPart")
	character:WaitForChild("Humanoid")
	-- Stack do jogador (nível hoje; itens/passivas entram pela mesma setPlayerModifiers).
	local stack = CombatService.playerStack(player)
	local maxHealth = playerMaxHealth(player)
	local combatant = CombatService.register(character, {
		team = "Players",
		maxHealth = maxHealth,
		mitigation = 0,
		stack = stack,
		player = player,
	})
	CombatService.playerRegistered:fire(combatant)
	sendStats(player)
	-- Morte fora do combate (queda, reset, vida zerada por outro sistema): deixa de ser alvo na
	-- hora. Sem isso o corpo seguiria "vivo" até o personagem sumir, e sem renascer automático
	-- (RespawnService) isso é para sempre: monstros mirariam o corpo e a luta do chefe voltaria.
	-- A conexão morre com o Humanoid.
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.Died:Connect(function()
			if combatant.alive and byPlayer[player] == combatant then
				combatant.alive = false
				combatant.health = 0
				roster:remove(combatant)
				CombatService.died:fire(combatant, nil)
			end
		end)
	end
end

-- O personagem saiu (morreu e vai renascer, ou o jogador saiu): deixa de ser alvo.
local function onCharacterRemoving(player: Player, character: Model)
	local combatant = byPlayer[player]
	if combatant and combatant.model == character then
		CombatService.unregister(combatant)
	end
end

local function onPlayerAdded(player: Player)
	local trove = Trove.new()
	playerTroves[player] = trove
	trove:Connect(player.CharacterAdded, function(character: Model)
		onCharacterAdded(player, character)
	end)
	trove:Connect(player.CharacterRemoving, function(character: Model)
		onCharacterRemoving(player, character)
	end)
	if player.Character then
		task.spawn(onCharacterAdded, player, player.Character)
	end
end

local function onPlayerRemoving(player: Player)
	local combatant = byPlayer[player]
	if combatant then
		CombatService.unregister(combatant)
	end
	local trove = playerTroves[player]
	if trove then
		trove:Destroy()
		playerTroves[player] = nil
	end
	playerStacks[player] = nil
	leechStates[player] = nil
end

function CombatService:init(ctx: Lifecycle.Context)
	net = ctx.net
	getModule = ctx.get -- usado só no start (não chamar outros módulos no init)
end

function CombatService:start()
	movement = getModule("MovementService")
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	RunService.Heartbeat:Connect(resolvePendingHits)
	RunService.Heartbeat:Connect(onHeartbeat)
end

return CombatService
