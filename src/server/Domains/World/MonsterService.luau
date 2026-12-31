--!strict
-- Monstros no servidor, só como dados (MonsterRecord): sem Model, sem Humanoid, sem física.
-- Cada cliente desenha os monstros perto dele (MonsterRenderer) a partir do MonsterReplicator.
--   • IA pura (MonsterAI) em fatias: cada monstro pensa uma vez a cada AI_TICK (MonsterScheduler).
--   • Movimento puro (MonsterSteering): seguir, separar de monstros e jogadores, deslizar na
--     parede; chão por raycast de tempos em tempos; caminho (MonsterNavigator) só sem visão.
--   • Sem jogador perto (ACTIVATION_RADIUS), o monstro dorme: não pensa nem anda.
-- Para o combate, cada monstro é um combatente virtual (CombatService.registerVirtual) com um
-- ModifierStack montado no spawn (MonsterScaling: nível + raridade + mods).
-- Golpes: Circle/Line acertam aqui (MonsterAttacks); Projectile/Nova viram projéteis do
-- ProjectileSim com o monstro como lançador. Tudo passa por CombatService.dealHit (esquiva
-- perfeita incluída). O golpe acontece num instante T do servidor (fim do aviso, `strikeAt`): o
-- aviso e os projéteis levam T para o cliente desenhá-los no relógio dos monstros, e o
-- CombatService julga o jogador pela posição que ele tinha em T (CLAUDE.md §15).
-- A IA enxerga cada jogador pela pose mais nova que ele mandou (MovementService.aimPosition), não
-- pela réplica do personagem no servidor, que está ~ida e volta + interpolação atrás: perseguir,
-- mirar e separar usam onde o jogador está agora, não onde estava.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local NetModule = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local Signal = require(ReplicatedStorage.Shared.Core.Signal)
local Types = require(ReplicatedStorage.Shared.Core.Types)
local HitShapes = require(ReplicatedStorage.Shared.Domains.Combat.HitShapes)
local PositionHistory = require(ReplicatedStorage.Shared.Domains.Combat.PositionHistory)
local RewindConfig = require(ReplicatedStorage.Shared.Domains.Combat.Data.RewindConfig)
local MonsterConfig = require(ReplicatedStorage.Shared.Domains.World.Data.MonsterConfig)
local Monsters = require(ReplicatedStorage.Shared.Domains.World.Data.Monsters)
local MonsterAI = require(ReplicatedStorage.Shared.Domains.World.MonsterAI)
local MonsterAttacks = require(ReplicatedStorage.Shared.Domains.World.MonsterAttacks)
local MonsterLocomotion = require(ReplicatedStorage.Shared.Domains.World.MonsterLocomotion)
local MonsterRoller = require(ReplicatedStorage.Shared.Domains.World.MonsterRoller)
local MonsterScaling = require(ReplicatedStorage.Shared.Domains.World.MonsterScaling)
local MonsterScheduler = require(ReplicatedStorage.Shared.Domains.World.MonsterScheduler)
local MonsterSnapshot = require(ReplicatedStorage.Shared.Domains.World.MonsterSnapshot)
local MonsterSteering = require(ReplicatedStorage.Shared.Domains.World.MonsterSteering)
local PathFollow = require(ReplicatedStorage.Shared.Domains.World.PathFollow)
local SpeedRules = require(ReplicatedStorage.Shared.Domains.Movement.SpeedRules)
local SupportResolver = require(ReplicatedStorage.Shared.Domains.Techniques.SupportResolver)
local SpatialHash = require(ReplicatedStorage.Shared.Domains.World.SpatialHash)
local CombatQuery = require(script.Parent.Parent.Combat.CombatQuery)
local CombatServiceModule = require(script.Parent.Parent.Combat.CombatService)
local ProjectileSim = require(script.Parent.Parent.Combat.ProjectileSim)
local MonsterNavigator = require(script.Parent.MonsterNavigator)
local MonsterRecord = require(script.Parent.MonsterRecord)
local MonsterReplicator = require(script.Parent.MonsterReplicator)

type Record = MonsterRecord.MonsterRecord

-- Quem cria o monstro (AreaService) escolhe o nível e a chance de raro.
export type SpawnOptions = {
	level: number?, -- nil = MonsterDef.level
	rareChance: number?, -- nil = 0 (sempre Normal)
	-- Chance de um monstro raro ganhar um mod elemental (Flamejante/Congelante/Eletrizado); nil = 0.
	elementalChance: number?,
	-- Modificadores da área (ex.: vida pelo grupo).
	modifiers: { Types.Modifier }?,
}

-- Um monstro morreu em combate (não vale para despawn). XP e loot se ligam aqui.
export type MonsterDeath = {
	id: number,
	combatant: CombatServiceModule.Combatant, -- já fora do combate; `contributors` segue válido
	def: Monsters.MonsterDef,
	level: number,
	rarity: string,
	position: Vector3,
}

-- Um tick muito atrasado (servidor travou) não vira um salto enorme.
local MAX_THINK_DT = 0.5
-- Folga na checagem de parede: o corpo para antes de encostar.
local WALL_MARGIN = 0.2

local MonsterService = {
	name = "MonsterService",
	-- (id) — o monstro morreu ou foi removido (AreaService e MonsterStressTest escutam).
	removed = Signal.new() :: Signal.Signal<number>,
	-- (morte) — o monstro morreu em combate (ProgressionService dá XP).
	died = Signal.new() :: Signal.Signal<MonsterDeath>,
}

local net: NetModule.Net
local getModule: (name: string) -> any
local combat: typeof(CombatServiceModule)
-- Tipo só para o checador (typeof em tipo não executa o require).
type MovementService = typeof(require(script.Parent.Parent.Movement.MovementService))
local movement: MovementService
local records: { [number]: Record } = {}
-- Ordem fixa para as fatias da IA (remoção por troca com o último).
local order: { Record } = {}
local cursor = 0
local carry = 0
-- Índice espacial dos monstros, refeito todo frame (vizinhos e interesse dos jogadores).
local hash = SpatialHash.new(MonsterConfig.SPATIAL_CELL) :: SpatialHash.SpatialHash<number>
-- Jogadores vivos neste frame (posição e combatente), para sono, alvo e separação.
local playerBodies: { MonsterSteering.Body } = {}
local playerPositions: { Vector3 } = {}
-- Onde a IA enxerga cada jogador neste frame (MovementService.aimPosition).
local perceived: { [CombatServiceModule.Combatant]: Vector3 } = {}
local neighborBuffer: { number } = {}
local bodyBuffer: { MonsterSteering.Body } = {}
-- RNG só no servidor (CLAUDE.md §9.2): raridade e mods dos monstros novos.
local rng = Random.new()

-- Alvo do monstro: o jogador mais perto (como a IA o enxerga) entre os válidos (MonsterAI.canTarget),
-- onde ele está e quando acertou o monstro pela última vez. Quem não pode ferir o monstro (o chefe,
-- visto de fora da arena) também não é alvo.
local function chooseTarget(record: Record, now: number): (CombatServiceModule.Combatant?, Vector3?, number?)
	local best: CombatServiceModule.Combatant? = nil
	local bestPosition: Vector3? = nil
	local bestLastHitAt: number? = nil
	local bestDistance = math.huge
	local position = HitShapes.flat(record.position)
	local contributors = combat.contributorsOf(record.combatant)
	for _, target in combat.hostilesOf("Monsters") do
		local player = target.player
		if not player then
			continue
		end
		local targetPosition = perceived[target] or target.getPosition()
		local distance = (HitShapes.flat(targetPosition) - position).Magnitude
		local lastHitAt = contributors[player.UserId]
		if
			distance < bestDistance
			and MonsterAI.canTarget(distance, record.def.aggroRange, lastHitAt, now)
			and combat.canDamage(target, record.combatant)
		then
			best, bestPosition, bestLastHitAt, bestDistance = target, targetPosition, lastHitAt, distance
		end
	end
	return best, bestPosition, bestLastHitAt
end

local function rootHeightOf(def: Monsters.MonsterDef): number
	return def.rootHeight or MonsterConfig.ROOT_HEIGHT
end

-- Golpe travado no aviso, no instante `strikeAt` do servidor. Circle/Line: dano na área (Line para
-- na parede) julgado contra a posição do jogador em `strikeAt` e, com `lunge`, o monstro avança
-- pela faixa. Projectile/Nova: projéteis com o monstro como lançador, que também voam no relógio
-- de `strikeAt`.
local function strike(record: Record, action: MonsterAI.Action, now: number, strikeAt: number)
	local index, origin, direction, point = action.attackIndex, action.origin, action.direction, action.position
	if not index or not origin or not direction or not point then
		return
	end
	local def = record.def
	local attack = def.attacks[index]
	-- Mods elementais (Flamejante...) convertem o golpe pelo mesmo caminho dos suportes (ConvertTo<Tipo>).
	local damageType: Types.DamageType =
		SupportResolver.convertedDamageType(record.combatant.stack, attack.tags, attack.damageType)
	local hit: CombatServiceModule.HitSpec =
		{ baseDamage = attack.baseDamage, damageType = damageType, tags = attack.tags }

	if attack.shape == "Projectile" or attack.shape == "Nova" then
		local params: ProjectileSim.LaunchParams = {
			speed = attack.speed or 0,
			range = attack.length or attack.range,
			radius = attack.radius,
			pierce = 0,
			launchedAt = strikeAt,
		}
		local directions: { Vector3 } = if attack.shape == "Nova"
			then MonsterAttacks.novaDirections(direction, attack.count or 1)
			else { direction }
		for _, shot in directions do
			ProjectileSim.launch(record.combatant, attack.vfxId or "", hit, origin, shot, params)
		end
		return
	end

	local reachEnd = point
	if attack.shape == "Line" then
		local offset = point - origin
		local wall = CombatQuery.wallDistance(origin, offset)
		if wall and offset.Magnitude > 1e-6 then
			reachEnd = origin + offset.Unit * wall
		end
	end
	-- Filtro grosso pela posição do servidor (atrasada), com folga; quem decide é a posição que o
	-- jogador tinha em `strikeAt` (CombatService.judgeHit).
	for _, target in combat.hostilesOf("Monsters") do
		local radius = target.hitRadius
		local margin = if target.player then RewindConfig.CANDIDATE_MARGIN else 0
		if MonsterAttacks.hits(attack, point, origin, reachEnd, target.getPosition(), radius, margin) then
			combat.judgeHit(record.combatant, target, hit, strikeAt, function(position: Vector3): boolean
				return MonsterAttacks.hits(attack, point, origin, reachEnd, position, radius)
			end)
		end
	end

	local lunge = attack.lunge
	if lunge and lunge > 0 then
		local distance = lunge
		local wall = CombatQuery.bodyWallHit(record.position, direction * (lunge + def.bodyRadius))
		if wall then
			distance = math.max(0, wall - def.bodyRadius - WALL_MARGIN)
		end
		record.dash = MonsterAttacks.newDash(record.position, direction, distance, attack.dashSpeed, now)
	end
end

-- Vizinhos para a separação: outros monstros perto + jogadores (o colisor local do cliente
-- empurraria o personagem se o monstro entrasse nele).
local function neighborsOf(record: Record): { MonsterSteering.Body }
	table.clear(neighborBuffer)
	table.clear(bodyBuffer)
	local radius = record.def.bodyRadius
	SpatialHash.query(hash, record.position, radius * 2 + MonsterConfig.SPATIAL_CELL / 2, neighborBuffer)
	for _, id in neighborBuffer do
		local other = records[id]
		if other and other ~= record then
			table.insert(bodyBuffer, { position = other.position, radius = other.def.bodyRadius })
		end
	end
	for _, body in playerBodies do
		table.insert(bodyBuffer, body)
	end
	return bodyBuffer
end

local function snapToGround(position: Vector3, rootHeight: number): Vector3
	local y = CombatQuery.groundY(position, MonsterConfig.GROUND_RISE, MonsterConfig.GROUND_DEPTH)
	if not y then
		return position -- sem chão embaixo: mantém a altura (não cai no vazio)
	end
	return Vector3.new(position.X, y + rootHeight, position.Z)
end

-- Aplica um passo: seguir `goal` (se houver) + separação, sem atravessar paredes.
local function move(record: Record, goal: Vector3?, stopDistance: number, dt: number, now: number)
	local def = record.def
	local dash = record.dash
	if dash then
		-- Bote/investida: segue a faixa avisada (a parede já foi descontada no strike).
		local position, finished = MonsterAttacks.dashPosition(dash, now)
		record.position = position
		if finished then
			record.dash = nil
			record.lastGroundCheck = now
			record.position = snapToGround(record.position, rootHeightOf(def))
		end
		record.anim = MonsterSnapshot.animFor(record.ai.phase, 0, MonsterLocomotion.MIN_WALK_SPEED)
		return
	end
	local moveSpeed = SpeedRules.walkSpeed(record.stats.moveSpeed, record.speedMultipliers)
	local delta = if goal
		then MonsterSteering.seek(record.position, goal, moveSpeed, dt, stopDistance)
		else Vector3.zero
	local facing = delta
	if record.ai.phase ~= "Windup" then
		local push =
			MonsterSteering.separation({ position = record.position, radius = def.bodyRadius }, neighborsOf(record))
		delta += push * MonsterConfig.SEPARATION_STRENGTH
	end
	delta = MonsterSteering.clampLength(delta, moveSpeed * dt * 1.5)

	if delta.Magnitude > 1e-3 then
		local probe = delta.Unit * (delta.Magnitude + def.bodyRadius)
		local distance, normal = CombatQuery.bodyWallHit(record.position, probe)
		if distance and normal then
			delta = MonsterSteering.slide(delta, normal)
			if delta.Magnitude > 1e-3 then
				local slid = CombatQuery.bodyWallHit(record.position, delta.Unit * (delta.Magnitude + def.bodyRadius))
				if slid then
					delta = delta.Unit * math.max(0, slid - def.bodyRadius - WALL_MARGIN)
				end
			end
		end
		record.position += delta
	end

	if now - record.lastGroundCheck >= MonsterConfig.GROUND_CHECK_INTERVAL then
		record.lastGroundCheck = now
		record.position = snapToGround(record.position, rootHeightOf(def))
	end
	if record.ai.phase ~= "Windup" then
		record.yaw = MonsterSteering.yawOf(facing, record.yaw)
	end
	local flatSpeed = if dt > 0 then HitShapes.flat(delta).Magnitude / dt else 0
	record.anim = MonsterSnapshot.animFor(record.ai.phase, flatSpeed, MonsterLocomotion.MIN_WALK_SPEED)
end

-- `serverNow` (relógio do servidor) marca a que instante a posição deste pensar corresponde;
-- vai nos snapshots. Inclusive dormindo: parado também é uma posição "fresca".
local function think(record: Record, now: number, serverNow: number)
	local dt = math.min(now - record.lastThink, MAX_THINK_DT)
	record.lastThink = now
	record.sampledAt = serverNow
	if not MonsterScheduler.anyWithin(record.position, playerPositions, MonsterConfig.ACTIVATION_RADIUS) then
		record.anim = "Idle"
		-- Parado também é uma posição "fresca" (a mesma que vai nos snapshots).
		PositionHistory.push(record.history, serverNow, record.position)
		return -- dormindo
	end

	local def = record.def
	local target, targetPosition, targetLastHitAt = chooseTarget(record, now)
	local hasLineOfSight = nil
	if targetPosition then
		hasLineOfSight = CombatQuery.bodyWallHit(record.position, targetPosition - record.position) == nil
	end
	local combatant = record.combatant
	local action = MonsterAI.step(record.ai, {
		alive = combatant.alive,
		selfPosition = record.position,
		targetId = target and target.id,
		targetPosition = targetPosition,
		targetLastHitAt = targetLastHitAt,
		hasLineOfSight = hasLineOfSight,
		homePosition = record.home,
		healthFraction = if combatant.maxHealth > 0 then combatant.health / combatant.maxHealth else 0,
		attackSpeed = record.stats.attackSpeed,
	}, def, now)

	local goal: Vector3? = nil
	local stop = 0
	-- Linha reta livre até onde o monstro quer ir: a casa, se está voltando; senão o alvo.
	local straightIsClear = hasLineOfSight == true
	if action.kind == "ReturnHome" and action.position then
		straightIsClear = CombatQuery.bodyWallHit(record.position, action.position - record.position) == nil
	end
	if straightIsClear then
		MonsterNavigator.forget(record.id)
	end
	if action.kind == "MoveTo" and action.position then
		goal, stop = action.position, action.stop or 0
	elseif action.position and PathFollow.usesPath(action.kind, straightIsClear) then
		local point, final = MonsterNavigator.next(record.id, def.bodyRadius, record.position, action.position, now)
		goal, stop = point, if final then action.stop or 0 else 0
	elseif action.kind == "ReturnHome" and action.position then
		goal = action.position
	elseif action.kind == "BeginWindup" and action.position then
		local index, origin, direction = action.attackIndex, action.origin, action.direction
		if index and origin and direction then
			local attack = def.attacks[index]
			record.yaw = MonsterSteering.yawOf(direction, record.yaw)
			local duration = action.duration or attack.windup
			local telegraph = MonsterAttacks.telegraph(attack, action.position, origin, direction, duration)
			-- O golpe acontece no fim do aviso; o cliente desenha os dois no relógio dos monstros.
			record.strikeAt = serverNow + duration
			net.fireNear(origin, Remotes.events.MonsterTelegraph, {
				monsterId = record.id,
				shape = telegraph.shape,
				position = telegraph.position,
				direction = telegraph.direction,
				radius = telegraph.radius,
				length = telegraph.length,
				count = telegraph.count,
				duration = telegraph.duration,
				windupStart = serverNow,
				strikeAt = serverNow + duration,
			})
		end
	elseif action.kind == "Strike" then
		-- Sem aviso registrado (não deveria acontecer), o golpe vale agora.
		strike(record, action, now, record.strikeAt or serverNow)
		record.strikeAt = nil
	end
	move(record, goal, stop, dt, now)
	-- Depois do passo: `record.position` vale em `serverNow`, o mesmo instante dos snapshots.
	PositionHistory.push(record.history, serverNow, record.position)
end

local function removeRecord(record: Record)
	records[record.id] = nil
	local index = table.find(order, record)
	if index then
		local last = #order
		order[index] = order[last]
		order[last] = nil
		if cursor >= index then
			cursor = math.max(0, cursor - 1)
		end
	end
	MonsterNavigator.forget(record.id)
end

local function onDied(combatant: CombatServiceModule.Combatant)
	local record = records[combatant.id]
	if not record then
		return
	end
	removeRecord(record)
	combat.unregister(combatant)
	MonsterReplicator.died(record.id)
	MonsterService.died:fire({
		id = record.id,
		combatant = combatant,
		def = record.def,
		level = record.level,
		rarity = record.rarity,
		position = record.position,
	})
	MonsterService.removed:fire(record.id)
end

local function collectPlayers()
	table.clear(playerBodies)
	table.clear(playerPositions)
	table.clear(perceived)
	for _, player in Players:GetPlayers() do
		local combatant = combat.getByPlayer(player)
		if combatant and combatant.alive then
			local position = movement.aimPosition(player, combatant.getPosition())
			perceived[combatant] = position
			table.insert(playerPositions, position)
			table.insert(playerBodies, { position = position, radius = MonsterConfig.PLAYER_BODY_RADIUS })
		end
	end
end

local function rebuildHash()
	SpatialHash.clear(hash)
	for id, record in records do
		SpatialHash.insert(hash, id, record.position)
	end
end

local function step(dt: number)
	local now = os.clock()
	local serverNow = workspace:GetServerTimeNow()
	collectPlayers()
	rebuildHash()
	local count
	count, carry = MonsterScheduler.slice(#order, dt, MonsterConfig.AI_TICK, carry)
	for _ = 1, count do
		if #order == 0 then
			break
		end
		cursor = cursor % #order + 1
		think(order[cursor], now, serverNow)
	end
	MonsterReplicator.step(dt, now, records, hash)
end

-- Cria um monstro em `cframe` (o chão embaixo é encontrado por raycast). Nível e chance de raro
-- vêm de `options` (a raridade é sorteada aqui, no servidor). Devolve o id do combatente, ou
-- nil se o monstro não existir nos dados.
function MonsterService.spawn(monsterId: string, cframe: CFrame, options: SpawnOptions?): number?
	local def = Monsters[monsterId]
	if not def then
		warn(`[MonsterService] monstro desconhecido: {monsterId}`)
		return nil
	end
	local level = (options and options.level) or def.level
	local roll =
		MonsterRoller.roll(rng, def, (options and options.rareChance) or 0, (options and options.elementalChance) or 0)
	local stack, stats = MonsterScaling.build(def, level, roll.rarity, roll.mods, options and options.modifiers)
	local now = os.clock()
	local position = snapToGround(cframe.Position, rootHeightOf(def))
	local look = cframe.LookVector
	local spawnedAt = workspace:GetServerTimeNow()
	local history = PositionHistory.new(RewindConfig.HISTORY_CAPACITY)
	PositionHistory.push(history, spawnedAt, position)
	local record: Record
	local combatant = combat.registerVirtual({
		team = "Monsters",
		maxHealth = stats.maxHealth,
		mitigation = stats.mitigation,
		stack = stack,
		hitRadius = def.bodyRadius,
		history = history,
	}, function()
		return record.position
	end, function()
		return CFrame.new(record.position) * CFrame.Angles(0, record.yaw, 0)
	end)
	record = {
		id = combatant.id,
		def = def,
		level = level,
		rarity = roll.rarity,
		mods = roll.mods,
		stats = stats,
		combatant = combatant,
		speedMultipliers = {},
		position = position,
		yaw = MonsterSteering.yawOf(look, 0),
		home = position,
		ai = MonsterAI.newState(now),
		lastThink = now,
		sampledAt = spawnedAt,
		history = history,
		lastGroundCheck = now,
		anim = "Idle",
		strikeAt = nil,
		dash = nil,
	}
	records[record.id] = record
	table.insert(order, record)
	return record.id
end

-- Remove um monstro vivo sem matar (ex.: reset de área). Não dá XP nem loot.
function MonsterService.despawn(id: number)
	local record = records[id]
	if not record then
		return
	end
	removeRecord(record)
	combat.unregister(record.combatant)
	MonsterReplicator.removed(id)
	MonsterService.removed:fire(id)
end

-- O monstro está vivo e a IA dele tem um alvo (ex.: o chefe foi atraído e a luta começa).
-- API pública (AilmentService): lentidão do monstro por fonte. `value` multiplica a velocidade de
-- andar (0.8 = 20% mais lento); nil remove a fonte.
function MonsterService.setSpeedMultiplier(id: number, source: string, value: number?)
	local record = records[id]
	if not record then
		return
	end
	if value then
		record.speedMultipliers[source] = value
	else
		record.speedMultipliers[source] = nil
	end
end

function MonsterService.isEngaged(id: number): boolean
	local record = records[id]
	return record ~= nil and record.ai.targetId ~= nil
end

function MonsterService.count(): number
	return #order
end

function MonsterService:init(ctx: Lifecycle.Context)
	net = ctx.net
	getModule = ctx.get
	MonsterReplicator.init(net)
end

function MonsterService:start()
	combat = getModule("CombatService")
	movement = getModule("MovementService")
	combat.died:connect(function(combatant)
		if combatant.team == "Monsters" then
			onDied(combatant)
		end
	end)
	RunService.Heartbeat:Connect(step)
end

return MonsterService
