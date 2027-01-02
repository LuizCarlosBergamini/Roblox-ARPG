--!strict
-- Áreas de combate (Data/Areas + Workspace.<AreaId> feito no Studio, §16):
--   • cria os pacotes nos marcadores (Packs/<Part com PackId e Radius>) e o chefe no BossSpawn;
--   • pacotes mortos ficam mortos; a área do chefe reinicia `boss.resetDelay` s depois da vitória
--     e leva para a entrada dela só quem está nela (AreaBounds);
--   • área sem chefe nos dados: só entrada, pacotes e checkpoints (sem arena nem portão);
--   • luta do chefe (AreaRules): começa quando o chefe pega um alvo com alguém na arena; o portão
--     é de mão única (o cliente o deixa sólido só para os participantes; aqui, participante fora
--     da arena volta para dentro); sem participante vivo, o chefe reinicia (despawn + spawn novo,
--     o que zera vida e rotação);
--   • só quem está na luta ou dentro da arena fere o chefe e é alvo dele (AreaRules.canDamageBoss);
--   • portal da arena (BossPortal, opcional): só existe entre a vitória e o reinício da área;
--   • o jogador nasce na entrada (AreaEntrance) da área padrão, a única que é SpawnLocation;
--   • checkpoints (Checkpoints/<Part>): passar perto ativa para o jogador, e só um vale por vez; se
--     a área reinicia, quem tinha um dela passa a renascer na entrada dela;
--   • pontos de renascimento para o RespawnService: último checkpoint (ou a entrada) e, para quem
--     caiu na luta do chefe, ArenaEntrance (do lado de fora do portão).
-- Cada place (hub, atos) diz no Workspace se tem monstros (PlaceConfig, `HasMonsters`); sem eles
-- (ex.: hub) nenhuma área é montada.
-- Num place de mapa gerado (InstanceService) a única área é a da partida: pacotes não renascem e o
-- chefe fica selado (portão fechado, sem levar dano) até morrer a fração de pacotes do tema.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local NetModule = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local PlaceConfig = require(ReplicatedStorage.Shared.Core.PlaceConfig)
local AreaRules = require(ReplicatedStorage.Shared.Domains.World.AreaRules)
local RespawnRules = require(ReplicatedStorage.Shared.Domains.World.RespawnRules)
local RunScalingRules = require(ReplicatedStorage.Shared.Domains.World.RunScalingRules)
local Areas = require(ReplicatedStorage.Shared.Domains.World.Data.Areas)
local WorldTypes = require(ReplicatedStorage.Shared.Domains.World.WorldTypes)

local CombatServiceModule = require(script.Parent.Parent.Combat.CombatService)

type CombatService = typeof(CombatServiceModule)
type MovementService = typeof(require(script.Parent.Parent.Movement.MovementService))
type MonsterService = typeof(require(script.Parent.MonsterService))
type PotionService = typeof(require(script.Parent.Parent.Combat.PotionService))
type InstanceService = typeof(require(script.Parent.InstanceService))
type ProgressionService = typeof(require(script.Parent.Parent.Progression.ProgressionService))
type ChestService = typeof(require(script.Parent.ChestService))
type PartyService = typeof(require(script.Parent.Parent.Party.PartyService))

local AreaService = {
	name = "AreaService",
	-- Filhos de Workspace.<AreaId> (StudioAssets.spec confere).
	PARTS = table.freeze({
		Entrance = "AreaEntrance", -- Part (na área padrão, a SpawnLocation)
		Packs = "Packs", -- pasta com um marcador (Part) por pacote
		Checkpoints = "Checkpoints", -- pasta com um marcador (Part) por checkpoint (id = nome)
		-- Só em área com chefe:
		Bounds = "AreaBounds", -- Part invisível: a área inteira (quem o reinício leva à entrada)
		Arena = "BossArena", -- Part invisível: a região da arena
		Gate = "BossGate", -- Part do portão (o cliente decide a colisão)
		BossSpawn = "BossSpawn",
		ArenaEntrance = "ArenaEntrance", -- Part: renascer do lado de fora do portão
		BossPortal = "BossPortal", -- Model do portal de volta (opcional; TravelService)
	}),
	-- Attributes de cada marcador de pacote: qual pacote (Data/Areas) e o raio da formação.
	PACK_SPEC = table.freeze({
		PackId = { default = "" },
		Radius = { default = 6, min = 0, max = 40 },
	} :: Attributes.Spec),
}

type Fight = {
	def: WorldTypes.AreaBoss,
	config: AreaRules.AreaConfig,
	bounds: BasePart,
	arena: BasePart,
	bossSpawn: BasePart,
	arenaEntrance: BasePart?,
	bossPortal: Instance?,
	state: AreaRules.AreaState,
	bossId: number?,
	bossDead: boolean,
	sealed: boolean, -- portão fechado até morrerem `required` pacotes
	required: number,
	cleared: number,
}

-- Um marcador de pacote no mapa e o estado dele (quantos vivos, quando foi limpo).
type PackRuntime = {
	marker: BasePart,
	packId: string,
	def: WorldTypes.PackDef,
	radius: number,
	state: AreaRules.PackState,
}

type Area = {
	def: WorldTypes.AreaDef,
	folder: Instance,
	entrance: BasePart,
	checkpoints: { RespawnRules.Checkpoint },
	checkpointParts: { [string]: BasePart },
	packs: { PackRuntime },
	monsters: { [number]: PackRuntime }, -- monstros vivos dos pacotes: id → pacote
	fight: Fight?, -- nil = área sem chefe
}

local net: NetModule.Net
local getModule: (name: string) -> any
local combat: CombatService
local movement: MovementService
local monsterService: MonsterService
local potions: PotionService
local instances: InstanceService
local progression: ProgressionService
local chestService: ChestService
local party: PartyService
local defaultAreaId = Areas.DEFAULT_AREA
local areas: { Area } = {}
-- As áreas já existem? Num mapa gerado, só depois de o grupo chegar.
local ready = false
local carry = 0
-- UserId → último checkpoint ativado (nil = entrada da área padrão; id "" = a área reiniciou: a
-- entrada dela).
local reached: { [number]: { area: Area, id: string } } = {}
-- UserId → luta de chefe em que o jogador estava quando morreu (até renascer).
local fallen: { [number]: Fight } = {}

-- Lê os marcadores de Workspace.<Area>.Packs (uma vez, no setup).
local function collectPacks(area: Area)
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
		table.insert(
			area.packs,
			{ marker = marker, packId = packId, def = pack, radius = values.Radius, state = AreaRules.newPack(0) }
		)
	end
end

-- Cria os monstros de um pacote no marcador dele (spawn inicial, reinício da área e renascimento).
local function spawnPack(area: Area, pack: PackRuntime)
	local roster = AreaRules.packRoster(pack.def.monsters)
	local positions = AreaRules.formation(pack.marker.Position, #roster, pack.radius)
	local spawned = 0
	for index, monsterId in roster do
		local cframe = CFrame.new(positions[index]) * pack.marker.CFrame.Rotation
		local id = monsterService.spawn(monsterId, cframe, {
			level = area.def.level + pack.def.levelOffset,
			rareChance = if index <= (pack.def.minRare or 0) then 1 else pack.def.rareChance,
			elementalChance = pack.def.elementalChance,
			modifiers = area.def.modifiers,
		})
		if id then
			area.monsters[id] = pack
			spawned += 1
		end
	end
	AreaRules.packSpawned(pack.state, spawned)
end

local function spawnPacks(area: Area)
	for _, pack in area.packs do
		spawnPack(area, pack)
	end
end

-- Pacote inteiro morto há tempo e sem jogador perto: renasce (AreaRules.packReady).
local function respawnPacks(area: Area, positions: { [Player]: Vector3 }, now: number)
	local near: { Vector3 } = {}
	local listed = false
	for _, pack in area.packs do
		local def = pack.def
		if AreaRules.packReady(pack.state, now, def.respawnDelay, false) then
			-- A lista de posições só é montada quando algum pacote já venceu o relógio.
			if not listed then
				listed = true
				for _, position in positions do
					table.insert(near, position)
				end
			end
			if not AreaRules.anyoneNear(pack.marker.Position, near, def.respawnClearRadius) then
				spawnPack(area, pack)
			end
		end
	end
end

-- Julgado no impacto, pela posição mais nova do jogador (a mesma que a IA usa): quem acabou de entrar
-- na arena não é recusado pelo atraso da réplica.
local function canDamageBoss(fight: Fight, attacker: CombatServiceModule.Combatant): boolean
	if fight.sealed then
		return false
	end
	local player = attacker.player
	if not player then
		return true
	end
	return AreaRules.canDamageBoss(
		AreaRules.isParticipant(fight.state, player.UserId),
		fight.arena.CFrame,
		fight.arena.Size,
		movement.aimPosition(player, attacker.getPosition())
	)
end

local function spawnBoss(area: Area, fight: Fight)
	fight.bossDead = false
	local id = monsterService.spawn(fight.def.monsterId, fight.bossSpawn.CFrame, {
		level = area.def.level + fight.def.levelOffset,
		rareChance = 0,
		modifiers = area.def.modifiers,
	})
	fight.bossId = id
	if id then
		combat.setDamageGate(id, function(attacker: CombatServiceModule.Combatant): boolean
			return canDamageBoss(fight, attacker)
		end)
	end
end

local function despawnBoss(fight: Fight)
	local id = fight.bossId
	fight.bossId = nil
	if id then
		monsterService.despawn(id)
	end
end

local function clearPacks(area: Area)
	-- Copia antes: despawn dispara `removed`, que mexe em area.monsters.
	local ids = {}
	for id in area.monsters do
		table.insert(ids, id)
	end
	for _, id in ids do
		monsterService.despawn(id)
	end
	table.clear(area.monsters)
end

local function payloadOf(area: Area, fight: Fight): Remotes.BossFightPayload
	return {
		areaId = area.def.id,
		phase = fight.state.phase,
		participants = AreaRules.participantList(fight.state),
		bossMonsterId = fight.def.monsterId,
		sealed = fight.sealed,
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

-- Quem está na área vai para a entrada dela, espalhado em volta (reinício da área).
local function sendToEntrance(area: Area, bounds: BasePart)
	local players = {}
	for _, player in Players:GetPlayers() do
		local _, root = rootOf(player)
		if root and AreaRules.isInsideRegion(bounds.CFrame, bounds.Size, root.Position) then
			table.insert(players, player)
		end
	end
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

-- Põe o personagem de pé em cima de `part`.
local function standPlayerOn(player: Player, part: BasePart)
	local _, root, humanoid = rootOf(player)
	if root and humanoid then
		local top = part.Position + Vector3.new(0, part.Size.Y / 2, 0)
		teleport(player, top + Vector3.new(0, humanoid.HipHeight + root.Size.Y / 2, 0))
	end
end

local function setCheckpoint(player: Player, area: Area, id: string)
	local current = reached[player.UserId]
	if current and current.area == area and current.id == id then
		return
	end
	reached[player.UserId] = { area = area, id = id }
	net.fireClient(player, Remotes.events.CheckpointReached, { areaId = area.def.id, checkpointId = id })
	-- Checkpoint novo enche a poção (PotionService).
	potions.refillFull(player)
end

-- Reinício da área: checkpoints dela voltam a apagados para todos.
local function clearCheckpoints(area: Area)
	for userId, current in reached do
		if current.area == area then
			reached[userId] = { area = area, id = "" }
		end
	end
	net.fireAllClients(Remotes.events.CheckpointReached, { areaId = area.def.id, checkpointId = "" })
end

-- Jogadores vivos e onde estão (para checkpoints e arenas do mesmo tick).
local function livePositions(): { [Player]: Vector3 }
	local positions = {}
	for _, player in Players:GetPlayers() do
		local combatant = combat.getByPlayer(player)
		if combatant and combatant.alive then
			positions[player] = combatant.getPosition()
		end
	end
	return positions
end

local function touchCheckpoints(area: Area, positions: { [Player]: Vector3 })
	for player, position in positions do
		local checkpoint = RespawnRules.checkpointAt(position, area.checkpoints, Areas.CHECKPOINT_RADIUS)
		if checkpoint then
			setCheckpoint(player, area, checkpoint)
		end
	end
end

-- Fechado, o portal sai do mapa (fora do Workspace não há prompt nem visual para ninguém).
local function applyBossPortal(area: Area, fight: Fight)
	local portal = fight.bossPortal
	if portal then
		portal.Parent = if AreaRules.bossPortalOpen(fight.state.phase) then area.folder else nil
	end
end

local function stepFight(area: Area, fight: Fight, positions: { [Player]: Vector3 }, now: number)
	local inside = {}
	for player, position in positions do
		if AreaRules.isInsideRegion(fight.arena.CFrame, fight.arena.Size, position) then
			table.insert(inside, player.UserId)
		end
	end
	local bossId = fight.bossId
	local event = AreaRules.step(fight.state, {
		bossEngaged = not fight.sealed and bossId ~= nil and monsterService.isEngaged(bossId),
		bossDead = fight.bossDead,
		inside = inside,
	}, fight.config, now)

	if event == "BossReset" then
		despawnBoss(fight)
		spawnBoss(area, fight)
	elseif event == "AreaReset" then
		clearPacks(area)
		despawnBoss(fight)
		spawnPacks(area)
		spawnBoss(area, fight)
		clearCheckpoints(area)
		sendToEntrance(area, fight.bounds)
	end
	if event then
		applyBossPortal(area, fight)
		net.fireAllClients(Remotes.events.BossFight, payloadOf(area, fight))
	end

	-- Selado: o portão do cliente já barra; quem passar mesmo assim volta para fora.
	if fight.sealed and fight.arenaEntrance then
		for _, userId in inside do
			local player = Players:GetPlayerByUserId(userId)
			if player then
				standPlayerOn(player, fight.arenaEntrance)
			end
		end
	end

	-- Portão de mão única: participante que saiu (ex.: teleporte) volta para dentro.
	for _, userId in AreaRules.escapees(fight.state, inside) do
		local player = Players:GetPlayerByUserId(userId)
		local position = player and positions[player]
		if player and position then
			local arena = fight.arena
			teleport(player, AreaRules.clampInside(arena.CFrame, arena.Size, position, Areas.ARENA_RETURN_MARGIN))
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
	local positions = livePositions()
	for _, area in areas do
		touchCheckpoints(area, positions)
		respawnPacks(area, positions, now)
		if area.fight then
			stepFight(area, area.fight, positions, now)
		end
	end
end

local function partOf(folder: Instance, name: string): BasePart?
	local part = folder:FindFirstChild(name)
	if part and part:IsA("BasePart") then
		return part
	end
	return nil
end

local function setupFight(folder: Instance, boss: WorldTypes.AreaBoss): Fight?
	local parts = AreaService.PARTS
	local bounds, arena = partOf(folder, parts.Bounds), partOf(folder, parts.Arena)
	local bossSpawn = partOf(folder, parts.BossSpawn)
	if not bounds or not arena or not bossSpawn then
		warn(`[AreaService] {folder:GetFullName()}: falta {parts.Bounds}, {parts.Arena} ou {parts.BossSpawn}`)
		return nil
	end
	return {
		def = boss,
		config = { resetDelay = boss.resetDelay },
		bounds = bounds,
		arena = arena,
		bossSpawn = bossSpawn,
		arenaEntrance = partOf(folder, parts.ArenaEntrance),
		bossPortal = folder:FindFirstChild(parts.BossPortal),
		state = AreaRules.newState(os.clock()),
		bossId = nil,
		bossDead = false,
		sealed = false,
		required = 0,
		cleared = 0,
	}
end

-- Um pacote inteiro caiu: pode abrir o portão do chefe.
local function packCleared(area: Area, pack: PackRuntime)
	chestService.unlock(pack.packId)
	local fight = area.fight
	if not fight then
		return
	end
	fight.cleared += 1
	if fight.sealed and fight.cleared >= fight.required then
		fight.sealed = false
		net.fireAllClients(Remotes.events.BossFight, payloadOf(area, fight))
	end
end

-- `gateFraction` (mapa gerado): fração dos pacotes que precisa morrer para o portão do chefe abrir.
local function setupArea(def: WorldTypes.AreaDef, gateFraction: number?): Area?
	local folder = workspace:FindFirstChild(def.id)
	if not folder then
		return nil -- área sem greybox neste place
	end
	local entrance = partOf(folder, AreaService.PARTS.Entrance)
	if not entrance then
		warn(`[AreaService] {folder:GetFullName()}: falta {AreaService.PARTS.Entrance}`)
		return nil
	end
	local checkpoints: { RespawnRules.Checkpoint } = {}
	local checkpointParts: { [string]: BasePart } = {}
	local checkpointFolder = folder:FindFirstChild(AreaService.PARTS.Checkpoints)
	if checkpointFolder then
		for _, part in checkpointFolder:GetChildren() do
			if part:IsA("BasePart") then
				table.insert(checkpoints, { id = part.Name, position = part.Position })
				checkpointParts[part.Name] = part
			end
		end
	end
	local fight = if def.boss then setupFight(folder, def.boss) else nil
	local area: Area = {
		def = def,
		folder = folder,
		entrance = entrance,
		checkpoints = checkpoints,
		checkpointParts = checkpointParts,
		packs = {},
		monsters = {},
		fight = fight,
	}
	collectPacks(area)
	if fight and gateFraction then
		fight.required = AreaRules.packsRequired(#area.packs, gateFraction)
		fight.sealed = fight.required > 0
	end
	spawnPacks(area)
	if fight then
		applyBossPortal(area, fight)
		spawnBoss(area, fight)
	end
	return area
end

local function defaultArea(): Area?
	for _, area in areas do
		if area.def.id == defaultAreaId then
			return area
		end
	end
	return nil
end

local function defaultEntrance(): SpawnLocation?
	local area = defaultArea()
	return if area and area.entrance:IsA("SpawnLocation") then area.entrance else nil
end

-- O jogador morreu (ou o personagem sumiu): sai das lutas e lembra em qual luta caiu (a tela de
-- morte oferece a entrada da arena). Pode ser chamada mais de uma vez pela mesma morte.
local function playerFell(userId: number)
	for _, area in areas do
		local fight = area.fight
		if fight then
			if AreaRules.isParticipant(fight.state, userId) then
				fallen[userId] = fight
			end
			AreaRules.leave(fight.state, userId)
		end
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
		playerFell(player.UserId)
	end)
	for _, area in areas do
		if area.fight then
			net.fireClient(player, Remotes.events.BossFight, payloadOf(area, area.fight))
		end
	end
end

-- Topo da Part (onde os pés ficam), com a rotação dela.
local function standOn(part: BasePart): CFrame
	return part.CFrame.Rotation + part.Position + Vector3.new(0, part.Size.Y / 2, 0)
end

-- API pública (RespawnService): o jogador morreu. Devolve se ele estava na luta do chefe.
function AreaService.playerDied(player: Player): boolean
	playerFell(player.UserId)
	return fallen[player.UserId] ~= nil
end

-- API pública (RespawnService): onde ficam os pés de quem renasce em `option`. Checkpoint =
-- último ativado (a entrada da área dele, se ela reiniciou; sem nenhum, a da padrão); ArenaEntrance = fora do portão da luta em que
-- caiu (sem ela, o checkpoint). Consome a lembrança da luta. nil = área sem greybox.
function AreaService.respawnPoint(player: Player, option: RespawnRules.RespawnOption): CFrame?
	local userId = player.UserId
	local fight = fallen[userId]
	fallen[userId] = nil
	if option == "ArenaEntrance" and fight and fight.arenaEntrance then
		return standOn(fight.arenaEntrance)
	end
	local current = reached[userId]
	if current then
		return standOn(current.area.checkpointParts[current.id] or current.area.entrance)
	end
	local area = defaultArea()
	return if area then standOn(area.entrance) else nil
end

-- API pública (RespawnService): espera o mapa existir antes de criar o primeiro personagem.
function AreaService.waitUntilReady()
	while not ready do
		task.wait()
	end
end

local function setupFixedAreas()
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
end

-- Espera o grupo e os saves dele (o nível da zona é o maior) e monta o mapa gerado.
local function setupRun()
	local roster = party.load()
	local expected = if roster then #roster.userIds else 0
	local started: number? = nil
	while true do
		local present, levels = 0, {}
		for _, player in Players:GetPlayers() do
			present += 1
			local level = progression.levelOf(player)
			if level then
				table.insert(levels, level)
			end
		end
		if present > 0 then
			started = started or os.clock()
		end
		if started and RunScalingRules.rosterReady(expected, present, #levels, os.clock() - started) then
			local run = instances.build(levels, present)
			if run then
				defaultAreaId = run.def.id
				chestService.register(run.chests)
				local area = setupArea(run.def, run.gateFraction)
				if area then
					table.insert(areas, area)
				end
			end
			return
		end
		task.wait(0.1)
	end
end

local function open()
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	RunService.Heartbeat:Connect(onHeartbeat)
	ready = true
end

function AreaService:init(ctx: Lifecycle.Context)
	net = ctx.net
	getModule = ctx.get
end

function AreaService:start()
	combat = getModule("CombatService")
	movement = getModule("MovementService")
	monsterService = getModule("MonsterService")
	potions = getModule("PotionService")
	instances = getModule("InstanceService")
	progression = getModule("ProgressionService")
	chestService = getModule("ChestService")
	party = getModule("PartyService")

	monsterService.removed:connect(function(id: number)
		for _, area in areas do
			local pack = area.monsters[id]
			if pack then
				area.monsters[id] = nil
				local wasAlive = pack.state.alive
				AreaRules.packKilled(pack.state, os.clock())
				if wasAlive > 0 and pack.state.alive == 0 then
					packCleared(area, pack)
				end
			end
		end
	end)
	combat.died:connect(function(combatant)
		local player = combatant.player
		if player then
			playerFell(player.UserId)
			return
		end
		for _, area in areas do
			local fight = area.fight
			if fight and fight.bossId == combatant.id then
				fight.bossId = nil
				fight.bossDead = true
			end
		end
	end)

	PlaceConfig.report()
	Players.PlayerRemoving:Connect(function(player: Player)
		playerFell(player.UserId)
		fallen[player.UserId] = nil
		reached[player.UserId] = nil
	end)
	local hasMonsters = PlaceConfig.current().hasMonsters
	if hasMonsters and PlaceConfig.map() then
		-- Sem segurar os outros módulos: o mapa depende de saves que ainda estão carregando.
		task.spawn(function()
			setupRun()
			open()
		end)
		return
	end
	if hasMonsters then
		setupFixedAreas()
	end
	open()
end

return AreaService
