--!strict
-- Monstros no servidor, só como dados (MonsterRecord): sem Model, sem Humanoid, sem física.
-- Cada cliente desenha os monstros perto dele (MonsterRenderer) a partir do MonsterReplicator.
--   • IA pura (MonsterAI) em fatias: cada monstro pensa uma vez a cada AI_TICK (MonsterScheduler).
--   • Movimento puro (MonsterSteering): seguir, separar de monstros e jogadores, deslizar na
--     parede; chão por raycast de tempos em tempos; caminho (MonsterNavigator) só sem visão.
--   • Sem jogador perto (ACTIVATION_RADIUS), o monstro dorme: não pensa nem anda.
-- Para o combate, cada monstro é um combatente virtual (CombatService.registerVirtual).
-- Golpes de monstro em jogadores passam pela esquiva perfeita dentro de CombatService.dealHit.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local NetModule = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local Signal = require(ReplicatedStorage.Shared.Core.Signal)
local HitShapes = require(ReplicatedStorage.Shared.Domains.Combat.HitShapes)
local MonsterConfig = require(ReplicatedStorage.Shared.Domains.World.Data.MonsterConfig)
local Monsters = require(ReplicatedStorage.Shared.Domains.World.Data.Monsters)
local MonsterAI = require(ReplicatedStorage.Shared.Domains.World.MonsterAI)
local MonsterLocomotion = require(ReplicatedStorage.Shared.Domains.World.MonsterLocomotion)
local MonsterScheduler = require(ReplicatedStorage.Shared.Domains.World.MonsterScheduler)
local MonsterSnapshot = require(ReplicatedStorage.Shared.Domains.World.MonsterSnapshot)
local MonsterSteering = require(ReplicatedStorage.Shared.Domains.World.MonsterSteering)
local SpatialHash = require(ReplicatedStorage.Shared.Domains.World.SpatialHash)
local CombatQuery = require(script.Parent.Parent.Combat.CombatQuery)
local CombatServiceModule = require(script.Parent.Parent.Combat.CombatService)
local MonsterNavigator = require(script.Parent.MonsterNavigator)
local MonsterRecord = require(script.Parent.MonsterRecord)
local MonsterReplicator = require(script.Parent.MonsterReplicator)

type Record = MonsterRecord.MonsterRecord

-- Um tick muito atrasado (servidor travou) não vira um salto enorme.
local MAX_THINK_DT = 0.5
-- Folga na checagem de parede: o corpo para antes de encostar.
local WALL_MARGIN = 0.2

local MonsterService = {
	name = "MonsterService",
	-- (id) — o monstro morreu ou foi removido; o Spawner escuta para renascer.
	removed = Signal.new() :: Signal.Signal<number>,
}

local net: NetModule.Net
local getModule: (name: string) -> any
local combat: typeof(CombatServiceModule)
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
local neighborBuffer: { number } = {}
local bodyBuffer: { MonsterSteering.Body } = {}

local function nearestPlayer(position: Vector3, range: number): CombatServiceModule.Combatant?
	local best, bestDistance = nil, range
	for _, target in combat.hostilesOf("Monsters") do
		if target.player then
			local distance = (HitShapes.flat(target.getPosition()) - HitShapes.flat(position)).Magnitude
			if distance <= bestDistance then
				best, bestDistance = target, distance
			end
		end
	end
	return best
end

local function strike(record: Record, center: Vector3)
	local attack = record.def.attack
	local hit = { baseDamage = attack.baseDamage, damageType = attack.damageType, tags = attack.tags }
	for _, target in combat.hostilesOf("Monsters") do
		if HitShapes.inSphere(center, attack.radius, target.getPosition(), target.hitRadius) then
			combat.dealHit(record.combatant, target, hit)
		end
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

local function snapToGround(position: Vector3): Vector3
	local y = CombatQuery.groundY(position, MonsterConfig.GROUND_RISE, MonsterConfig.GROUND_DEPTH)
	if not y then
		return position -- sem chão embaixo: mantém a altura (não cai no vazio)
	end
	return Vector3.new(position.X, y + MonsterConfig.ROOT_HEIGHT, position.Z)
end

-- Aplica um passo: seguir `goal` (se houver) + separação, sem atravessar paredes.
local function move(record: Record, goal: Vector3?, stopDistance: number, dt: number, now: number)
	local def = record.def
	local delta = if goal
		then MonsterSteering.seek(record.position, goal, def.moveSpeed, dt, stopDistance)
		else Vector3.zero
	local facing = delta
	if record.ai.phase ~= "Windup" then
		local push =
			MonsterSteering.separation({ position = record.position, radius = def.bodyRadius }, neighborsOf(record))
		delta += push * MonsterConfig.SEPARATION_STRENGTH
	end
	delta = MonsterSteering.clampLength(delta, def.moveSpeed * dt * 1.5)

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
		record.position = snapToGround(record.position)
	end
	if record.ai.phase ~= "Windup" then
		record.yaw = MonsterSteering.yawOf(facing, record.yaw)
	end
	local flatSpeed = if dt > 0 then HitShapes.flat(delta).Magnitude / dt else 0
	record.anim = MonsterSnapshot.animFor(record.ai.phase, flatSpeed, MonsterLocomotion.MIN_WALK_SPEED)
end

local function think(record: Record, now: number)
	local dt = math.min(now - record.lastThink, MAX_THINK_DT)
	record.lastThink = now
	if not MonsterScheduler.anyWithin(record.position, playerPositions, MonsterConfig.ACTIVATION_RADIUS) then
		record.anim = "Idle"
		return -- dormindo
	end

	local def = record.def
	local target = nearestPlayer(record.position, def.aggroRange)
	local targetPosition = target and target.getPosition()
	local hasLineOfSight = nil
	if targetPosition then
		hasLineOfSight = CombatQuery.bodyWallHit(record.position, targetPosition - record.position) == nil
		if hasLineOfSight then
			MonsterNavigator.forget(record.id)
		end
	end
	local action = MonsterAI.step(record.ai, {
		alive = record.combatant.alive,
		selfPosition = record.position,
		targetId = target and target.id,
		targetPosition = targetPosition,
		hasLineOfSight = hasLineOfSight,
		homePosition = record.home,
	}, def, now)

	local attackStop = def.attack.range * MonsterConfig.ATTACK_STOP_FRACTION
	local goal: Vector3? = nil
	local stop = 0
	if action.kind == "MoveTo" and action.position then
		goal, stop = action.position, attackStop
	elseif action.kind == "PathTo" and action.position then
		local point, final = MonsterNavigator.next(record.id, def.bodyRadius, record.position, action.position, now)
		goal, stop = point, if final then attackStop else 0
	elseif action.kind == "ReturnHome" and action.position then
		goal = action.position
	elseif action.kind == "BeginWindup" and action.position then
		record.yaw = MonsterSteering.yawOf(action.position - record.position, record.yaw)
		net.fireNear(action.position, Remotes.events.MonsterTelegraph, {
			monsterId = record.id,
			shape = "Circle",
			position = action.position,
			radius = def.attack.radius,
			duration = def.attack.windup,
		})
	elseif action.kind == "Strike" and action.position then
		strike(record, action.position)
	end
	move(record, goal, stop, dt, now)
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
	MonsterService.removed:fire(record.id)
end

local function collectPlayers()
	table.clear(playerBodies)
	table.clear(playerPositions)
	for _, player in Players:GetPlayers() do
		local combatant = combat.getByPlayer(player)
		if combatant and combatant.alive then
			local position = combatant.getPosition()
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
	collectPlayers()
	rebuildHash()
	local count
	count, carry = MonsterScheduler.slice(#order, dt, MonsterConfig.AI_TICK, carry)
	for _ = 1, count do
		if #order == 0 then
			break
		end
		cursor = cursor % #order + 1
		think(order[cursor], now)
	end
	MonsterReplicator.step(dt, now, records, hash)
end

-- Cria um monstro em `cframe` (o chão embaixo é encontrado por raycast). Devolve o id do
-- combatente, ou nil se o monstro não existir nos dados.
function MonsterService.spawn(monsterId: string, cframe: CFrame): number?
	local def = Monsters[monsterId]
	if not def then
		warn(`[MonsterService] monstro desconhecido: {monsterId}`)
		return nil
	end
	local now = os.clock()
	local position = snapToGround(cframe.Position)
	local look = cframe.LookVector
	local record: Record
	local combatant = combat.registerVirtual({
		team = "Monsters",
		maxHealth = def.maxHealth,
		mitigation = def.mitigation,
		hitRadius = def.bodyRadius,
	}, function()
		return record.position
	end, function()
		return CFrame.new(record.position) * CFrame.Angles(0, record.yaw, 0)
	end)
	record = {
		id = combatant.id,
		def = def,
		level = def.level,
		rarity = "Normal",
		mods = {},
		combatant = combatant,
		position = position,
		yaw = MonsterSteering.yawOf(look, 0),
		home = position,
		ai = MonsterAI.newState(now),
		lastThink = now,
		lastGroundCheck = now,
		anim = "Idle",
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
	combat.died:connect(function(combatant)
		if combatant.team == "Monsters" then
			onDied(combatant)
		end
	end)
	RunService.Heartbeat:Connect(step)
end

return MonsterService
