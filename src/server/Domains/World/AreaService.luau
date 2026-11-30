--!strict
-- Áreas de combate (Data/Areas + Workspace.<AreaId> feito no Studio, §16):
--   • cria os pacotes nos marcadores (Packs/<Part com PackId e Radius>) e o chefe no BossSpawn;
--   • pacotes mortos ficam mortos; a área inteira reinicia `resetDelay` s depois da vitória;
--   • luta do chefe (AreaRules): começa quando o chefe pega um alvo com alguém na arena; o portão
--     é de mão única (o cliente o deixa sólido só para os participantes; aqui, participante fora
--     da arena volta para dentro); sem participante vivo, o chefe reinicia (despawn + spawn novo,
--     o que zera vida e rotação);
--   • o jogador nasce e renasce na entrada (AreaEntrance, uma SpawnLocation) da área padrão.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local NetModule = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local AreaRules = require(ReplicatedStorage.Shared.Domains.World.AreaRules)
local Areas = require(ReplicatedStorage.Shared.Domains.World.Data.Areas)
local WorldTypes = require(ReplicatedStorage.Shared.Domains.World.WorldTypes)

type CombatService = typeof(require(script.Parent.Parent.Combat.CombatService))
type MovementService = typeof(require(script.Parent.Parent.Movement.MovementService))
type MonsterService = typeof(require(script.Parent.MonsterService))

local AreaService = {
	name = "AreaService",
	-- Filhos de Workspace.<AreaId> (StudioAssets.spec confere).
	PARTS = table.freeze({
		Entrance = "AreaEntrance", -- SpawnLocation
		Arena = "BossArena", -- Part invisível: a região da arena
		Gate = "BossGate", -- Part do portão (o cliente decide a colisão)
		BossSpawn = "BossSpawn",
		Packs = "Packs", -- pasta com um marcador (Part) por pacote
	}),
	-- Attributes de cada marcador de pacote: qual pacote (Data/Areas) e o raio da formação.
	PACK_SPEC = table.freeze({
		PackId = { default = "" },
		Radius = { default = 6, min = 0, max = 40 },
	} :: Attributes.Spec),
}

type Area = {
	def: WorldTypes.AreaDef,
	config: AreaRules.AreaConfig,
	folder: Instance,
	entrance: BasePart,
	arena: BasePart,
	bossSpawn: BasePart?,
	state: AreaRules.AreaState,
	monsters: { [number]: string }, -- monstros vivos dos pacotes: id → packId
	bossId: number?,
	bossDead: boolean,
}

local net: NetModule.Net
local getModule: (name: string) -> any
local combat: CombatService
local movement: MovementService
local monsterService: MonsterService
local areas: { Area } = {}
local carry = 0

local function spawnPacks(area: Area)
	local packs = area.folder:FindFirstChild(AreaService.PARTS.Packs)
	if not packs then
		return
	end
	local def = area.def
	for _, marker in packs:GetChildren() do
		if not marker:IsA("BasePart") then
			continue
		end
		local values = Attributes.read(marker, AreaService.PACK_SPEC)
		local packId: string = values.PackId
		local pack = def.packs[packId]
		if not pack then
			warn(`[AreaService] {marker:GetFullName()}: pacote desconhecido "{packId}" em {def.id}`)
			continue
		end
		local roster = AreaRules.packRoster(pack.monsters)
		local positions = AreaRules.formation(marker.Position, #roster, values.Radius)
		for index, monsterId in roster do
			local cframe = CFrame.new(positions[index]) * marker.CFrame.Rotation
			local id = monsterService.spawn(monsterId, cframe, {
				level = def.level + pack.levelOffset,
				rareChance = pack.rareChance,
			})
			if id then
				area.monsters[id] = packId
			end
		end
	end
end

local function spawnBoss(area: Area)
	local boss, point = area.def.boss, area.bossSpawn
	area.bossDead = false
	if not boss or not point then
		return
	end
	area.bossId = monsterService.spawn(boss.monsterId, point.CFrame, {
		level = area.def.level + boss.levelOffset,
		rareChance = 0,
	})
end

local function despawnBoss(area: Area)
	local id = area.bossId
	area.bossId = nil
	if id then
		monsterService.despawn(id)
	end
end

local function clearMonsters(area: Area)
	-- Copia antes: despawn dispara `removed`, que mexe em area.monsters.
	local ids = {}
	for id in area.monsters do
		table.insert(ids, id)
	end
	for _, id in ids do
		monsterService.despawn(id)
	end
	table.clear(area.monsters)
	despawnBoss(area)
end

local function payloadOf(area: Area): Remotes.BossFightPayload
	return {
		areaId = area.def.id,
		phase = area.state.phase,
		participants = AreaRules.participantList(area.state),
	}
end

local function rootOf(player: Player): (Model?, BasePart?, Humanoid?)
	local character = player.Character
	if not character then
		return nil, nil, nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	return character, if root and root:IsA("BasePart") then root else nil, humanoid
end

-- Move o personagem para `position` (centro do HumanoidRootPart) mantendo a rotação.
local function teleport(player: Player, position: Vector3)
	local character, root = rootOf(player)
	if not character or not root then
		return
	end
	local from = root.Position
	character:PivotTo(CFrame.new(position) * root.CFrame.Rotation)
	movement.teleported(player, from)
end

-- Todos para a entrada, espalhados em volta dela (reinício da área).
local function sendToEntrance(area: Area)
	local players = Players:GetPlayers()
	local entrance = area.entrance
	local top = entrance.Position + Vector3.new(0, entrance.Size.Y / 2, 0)
	local spots = AreaRules.formation(top, #players, Areas.ENTRANCE_SPREAD)
	for index, player in players do
		local _, root, humanoid = rootOf(player)
		if root and humanoid then
			teleport(player, spots[index] + Vector3.new(0, humanoid.HipHeight + root.Size.Y / 2, 0))
		end
	end
end

local function insidePlayers(area: Area): ({ number }, { [number]: Player })
	local inside = {}
	local byUserId = {}
	for _, player in Players:GetPlayers() do
		byUserId[player.UserId] = player
		local combatant = combat.getByPlayer(player)
		if
			combatant
			and combatant.alive
			and AreaRules.isInsideRegion(area.arena.CFrame, area.arena.Size, combatant.getPosition())
		then
			table.insert(inside, player.UserId)
		end
	end
	return inside, byUserId
end

local function stepArea(area: Area, now: number)
	local inside, byUserId = insidePlayers(area)
	local bossId = area.bossId
	local event = AreaRules.step(area.state, {
		bossEngaged = bossId ~= nil and monsterService.isEngaged(bossId),
		bossDead = area.bossDead,
		inside = inside,
	}, area.config, now)

	if event == "BossReset" then
		despawnBoss(area)
		spawnBoss(area)
	elseif event == "AreaReset" then
		clearMonsters(area)
		spawnPacks(area)
		spawnBoss(area)
		sendToEntrance(area)
	end
	if event then
		net.fireAllClients(Remotes.events.BossFight, payloadOf(area))
	end

	-- Portão de mão única: participante que saiu (ex.: teleporte) volta para dentro.
	for _, userId in AreaRules.escapees(area.state, inside) do
		local player = byUserId[userId]
		local combatant = player and combat.getByPlayer(player)
		if player and combatant and combatant.alive then
			local target = AreaRules.clampInside(
				area.arena.CFrame,
				area.arena.Size,
				combatant.getPosition(),
				Areas.ARENA_RETURN_MARGIN
			)
			teleport(player, target)
		end
	end
end

local function onHeartbeat(dt: number)
	carry += dt
	if carry < Areas.TICK then
		return
	end
	carry = 0
	local now = os.clock()
	for _, area in areas do
		stepArea(area, now)
	end
end

local function partOf(folder: Instance, name: string): BasePart?
	local part = folder:FindFirstChild(name)
	if part and part:IsA("BasePart") then
		return part
	end
	return nil
end

local function setupArea(def: WorldTypes.AreaDef): Area?
	local folder = workspace:FindFirstChild(def.id)
	if not folder then
		return nil -- área sem greybox neste place
	end
	local entrance = partOf(folder, AreaService.PARTS.Entrance)
	local arena = partOf(folder, AreaService.PARTS.Arena)
	if not entrance or not arena then
		warn(`[AreaService] {folder:GetFullName()}: falta {AreaService.PARTS.Entrance} ou {AreaService.PARTS.Arena}`)
		return nil
	end
	local area: Area = {
		def = def,
		config = { resetDelay = def.resetDelay },
		folder = folder,
		entrance = entrance,
		arena = arena,
		bossSpawn = partOf(folder, AreaService.PARTS.BossSpawn),
		state = AreaRules.newState(os.clock()),
		monsters = {},
		bossId = nil,
		bossDead = false,
	}
	spawnPacks(area)
	spawnBoss(area)
	return area
end

local function defaultEntrance(): SpawnLocation?
	for _, area in areas do
		if area.def.id == Areas.DEFAULT_AREA and area.entrance:IsA("SpawnLocation") then
			return area.entrance
		end
	end
	return nil
end

local function leaveAll(userId: number)
	for _, area in areas do
		AreaRules.leave(area.state, userId)
	end
end

local function onPlayerAdded(player: Player)
	local entrance = defaultEntrance()
	if entrance then
		player.RespawnLocation = entrance
	end
	-- Morte fora do combate (reset do personagem, queda) também tira da luta; senão ele
	-- renasceria na entrada como participante e seria puxado de volta para a arena.
	-- A conexão morre com o Player.
	player.CharacterRemoving:Connect(function()
		leaveAll(player.UserId)
	end)
	for _, area in areas do
		net.fireClient(player, Remotes.events.BossFight, payloadOf(area))
	end
end

function AreaService:init(ctx: Lifecycle.Context)
	net = ctx.net
	getModule = ctx.get
end

function AreaService:start()
	combat = getModule("CombatService")
	movement = getModule("MovementService")
	monsterService = getModule("MonsterService")

	monsterService.removed:connect(function(id: number)
		for _, area in areas do
			area.monsters[id] = nil
		end
	end)
	combat.died:connect(function(combatant)
		local player = combatant.player
		if player then
			leaveAll(player.UserId)
			return
		end
		for _, area in areas do
			if area.bossId == combatant.id then
				area.bossId = nil
				area.bossDead = true
			end
		end
	end)

	local ids = {}
	for id in Areas.defs do
		table.insert(ids, id)
	end
	table.sort(ids)
	for _, id in ids do
		local area = setupArea(Areas.defs[id])
		if area then
			table.insert(areas, area)
		end
	end

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player: Player)
		leaveAll(player.UserId)
	end)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	RunService.Heartbeat:Connect(onHeartbeat)
end

return AreaService
