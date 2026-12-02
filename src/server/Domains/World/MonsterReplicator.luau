--!strict
-- Replicação dos monstros (que só existem como dados no servidor) para cada jogador:
--   • entrou no raio de interesse → MonsterSpawned (confiável, com o "cadastro" do monstro);
--   • saiu do raio → MonsterDespawned (confiável);
--   • morreu → MonsterDied só para quem o conhecia (confiável);
--   • posição/rotação/animação/vida → MonsterSnapshot binário (não-confiável, ~10 Hz), só do
--     que mudou, e de tempos em tempos tudo de novo (keyframe) para cobrir pacotes perdidos.
-- As decisões (diferença de interesse, o que reenviar, formato) são puras em MonsterSnapshot.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NetModule = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local MonsterConfig = require(ReplicatedStorage.Shared.Domains.World.Data.MonsterConfig)
local MonsterScheduler = require(ReplicatedStorage.Shared.Domains.World.MonsterScheduler)
local MonsterSnapshot = require(ReplicatedStorage.Shared.Domains.World.MonsterSnapshot)
local SpatialHash = require(ReplicatedStorage.Shared.Domains.World.SpatialHash)
local MonsterRecord = require(script.Parent.MonsterRecord)

type Sent = { entry: MonsterSnapshot.Entry, sentAt: number }
type Viewer = { known: { [number]: Sent } }

local MonsterReplicator = {}

local net: NetModule.Net
local viewers: { [Player]: Viewer } = {}
local accumulator = 0

local function entryOf(record: MonsterRecord.MonsterRecord): MonsterSnapshot.Entry
	local combatant = record.combatant
	return {
		id = record.id,
		position = record.position,
		yaw = record.yaw,
		anim = record.anim,
		hp = if combatant.maxHealth > 0 then combatant.health / combatant.maxHealth else 0,
		time = record.sampledAt,
	}
end

local function spawnInfo(record: MonsterRecord.MonsterRecord, entry: MonsterSnapshot.Entry): Remotes.MonsterSpawnInfo
	return {
		id = record.id,
		defId = record.def.id,
		level = record.level,
		rarity = record.rarity,
		mods = record.mods,
		position = entry.position,
		yaw = entry.yaw,
		hp = entry.hp,
		time = entry.time or workspace:GetServerTimeNow(),
	}
end

local function rootPosition(player: Player): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

local function updateViewer(
	player: Player,
	viewer: Viewer,
	center: Vector3,
	records: { [number]: MonsterRecord.MonsterRecord },
	hash: SpatialHash.SpatialHash<number>,
	now: number,
	serverTime: number
)
	local visible = SpatialHash.query(hash, center, MonsterConfig.INTEREST_RADIUS)
	local added, removed = MonsterSnapshot.diffInterest(viewer.known, visible)

	if #removed > 0 then
		for _, id in removed do
			viewer.known[id] = nil
		end
		net.fireClient(player, Remotes.events.MonsterDespawned, { ids = removed })
	end

	local addedSet: { [number]: boolean } = {}
	if #added > 0 then
		local infos: { Remotes.MonsterSpawnInfo } = {}
		for _, id in added do
			-- O índice é do começo do frame: quem morreu durante a IA já não está em `records`.
			local record = records[id]
			if record then
				local entry = entryOf(record)
				table.insert(infos, spawnInfo(record, entry))
				viewer.known[id] = { entry = entry, sentAt = now }
			end
			addedSet[id] = true
		end
		if #infos > 0 then
			net.fireClient(player, Remotes.events.MonsterSpawned, { monsters = infos })
		end
	end

	local entries: { MonsterSnapshot.Entry } = {}
	for _, id in visible do
		local record = records[id]
		if record and not addedSet[id] then
			local entry = entryOf(record)
			local sent = viewer.known[id]
			if
				MonsterSnapshot.shouldSend(
					sent and sent.entry,
					if sent then sent.sentAt else -math.huge,
					entry,
					now,
					MonsterConfig.KEYFRAME_INTERVAL,
					MonsterConfig.POSITION_EPSILON
				)
			then
				table.insert(entries, entry)
				viewer.known[id] = { entry = entry, sentAt = now }
			end
		end
	end
	if #entries > 0 then
		for _, packet in MonsterSnapshot.encodeAll(serverTime, entries, MonsterConfig.MAX_PACKET_BYTES) do
			net.fireClient(player, Remotes.events.MonsterSnapshot, packet)
		end
	else
		-- Ninguém mexeu: manda só o tempo, para o relógio do cliente seguir medindo a rede.
		net.fireClient(player, Remotes.events.MonsterSnapshot, MonsterSnapshot.heartbeat(serverTime))
	end
end

function MonsterReplicator.init(netModule: NetModule.Net)
	net = netModule
	Players.PlayerRemoving:Connect(function(player)
		viewers[player] = nil
	end)
end

-- Chamado todo frame pelo MonsterService (depois da IA), com o índice espacial dos monstros
-- já montado neste frame. Só envia a cada SNAPSHOT_INTERVAL.
function MonsterReplicator.step(
	dt: number,
	now: number,
	records: { [number]: MonsterRecord.MonsterRecord },
	hash: SpatialHash.SpatialHash<number>
)
	local fire
	fire, accumulator = MonsterScheduler.tick(accumulator, dt, MonsterConfig.SNAPSHOT_INTERVAL)
	if not fire then
		return
	end
	local serverTime = workspace:GetServerTimeNow()
	for _, player in Players:GetPlayers() do
		-- Sem personagem (renascendo): mantém o que o cliente já conhece até voltar.
		local center = rootPosition(player)
		if center then
			local viewer = viewers[player]
			if not viewer then
				viewer = { known = {} }
				viewers[player] = viewer
			end
			updateViewer(player, viewer, center, records, hash, now, serverTime)
		end
	end
end

-- O monstro morreu: avisa quem o conhecia (o cliente toca o sumiço) e esquece.
function MonsterReplicator.died(id: number)
	for player, viewer in viewers do
		if viewer.known[id] then
			viewer.known[id] = nil
			net.fireClient(player, Remotes.events.MonsterDied, { id = id })
		end
	end
end

-- O monstro foi removido sem morrer (reset de área): quem o conhecia recebe Despawned.
function MonsterReplicator.removed(id: number)
	for player, viewer in viewers do
		if viewer.known[id] then
			viewer.known[id] = nil
			net.fireClient(player, Remotes.events.MonsterDespawned, { ids = { id } })
		end
	end
end

return MonsterReplicator
