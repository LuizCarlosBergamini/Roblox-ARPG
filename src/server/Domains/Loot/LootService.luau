--!strict
-- Loot no chão (autoridade; CLAUDE.md §9.1). Cada jogador que contribuiu para a morte de um
-- monstro (mesma regra do XP) recebe os PRÓPRIOS drops, visíveis só para ele:
--   • monstro morre → `LootDrops.build` com uma seed por jogador → itens com uid GUID e
--     shards de affix;
--   • o servidor guarda a entrada `{dropId, dono, item, posição, expiração}` e manda
--     `LootDropped` só ao dono; nada disso é salvo;
--   • `PickupLoot{dropId}`: dono, existência, distância e espaço são checados aqui; shard vai
--     para os materiais do realm (`InventoryService.addMaterials`), nunca ocupa célula;
--   • itens somem em GROUND_ITEM_LIFETIME s, ou quando o dono sai (sobrevivem à morte dele);
--   • `dropAt` é o `InventoryService.dropHandler` (descartar item = jogar no chão).
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local NetModule = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local ItemTypes = require(ReplicatedStorage.Shared.Domains.Items.ItemTypes)
local GroundLootRules = require(ReplicatedStorage.Shared.Domains.Loot.GroundLootRules)
local Materials = require(ReplicatedStorage.Shared.Domains.Items.Materials)
local LootDrops = require(ReplicatedStorage.Shared.Domains.Loot.LootDrops)
local LootScatter = require(ReplicatedStorage.Shared.Domains.Loot.LootScatter)
local XpRules = require(ReplicatedStorage.Shared.Domains.Progression.XpRules)
local RunScalingRules = require(ReplicatedStorage.Shared.Domains.World.RunScalingRules)

type CombatService = typeof(require(script.Parent.Parent.Combat.CombatService))
type InventoryService = typeof(require(script.Parent.Parent.Items.InventoryService))
type ProgressionService = typeof(require(script.Parent.Parent.Progression.ProgressionService))
-- Require só pelos tipos exportados (o módulo já foi carregado pelo Bootstrap).
local MonsterServiceModule = require(script.Parent.Parent.World.MonsterService)
type MonsterService = typeof(MonsterServiceModule)
type MonsterDeath = MonsterServiceModule.MonsterDeath
type Item = ItemTypes.ItemInstance

-- O que está no chão: um item OU um stack de shards (nunca os dois).
type Loot = { item: Item?, shard: Remotes.GroundShard? }

type Entry = {
	dropId: number,
	ownerUserId: number,
	item: Item?,
	shard: Remotes.GroundShard?,
	position: Vector3,
	expiresAt: number,
}

-- Quanto acima do ponto o raycast começa e quanto desce, para achar o chão sob um drop.
local GROUND_RAY_UP = 6
local GROUND_RAY_DOWN = 40
-- Intervalo (s) da varredura de expiração.
local SWEEP_INTERVAL = 1
-- Distância (studs) à frente do jogador onde um item descartado cai.
local DISCARD_OFFSET = 3

local LootService = {
	name = "LootService",
}

local net: NetModule.Net
local getModule: (name: string) -> any
local combat: CombatService
local monsters: MonsterService
local inventory: InventoryService
local progression: ProgressionService
local entries: { [number]: Entry } = {}
local nextDropId = 0
local seeds = Random.new()
local sweepCarry = 0

local function newUid(): string
	return HttpService:GenerateGUID(false)
end

-- Põe a posição no chão (o monstro só existe como dados no servidor; a altura é a do corpo).
local function groundAt(position: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local excluded: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(excluded, player.Character)
		end
	end
	params.FilterDescendantsInstances = excluded
	local origin = position + Vector3.new(0, GROUND_RAY_UP, 0)
	local result = workspace:Raycast(origin, Vector3.new(0, -GROUND_RAY_DOWN, 0), params)
	return if result then result.Position else position
end

local function addEntries(player: Player, loots: { Loot }, positions: { Vector3 })
	local drops: { Remotes.GroundDrop } = {}
	local expiresAt = os.clock() + Constants.GROUND_ITEM_LIFETIME
	for index, loot in loots do
		nextDropId += 1
		local position = groundAt(positions[index])
		entries[nextDropId] = {
			dropId = nextDropId,
			ownerUserId = player.UserId,
			item = loot.item,
			shard = loot.shard,
			position = position,
			expiresAt = expiresAt,
		}
		table.insert(drops, { dropId = nextDropId, item = loot.item, shard = loot.shard, position = position })
	end
	if #drops > 0 then
		net.fireClient(player, Remotes.events.LootDropped, { drops = drops })
	end
end

local function removeEntries(ids: { number })
	local byOwner: { [number]: { number } } = {}
	for _, id in ids do
		local entry = entries[id]
		if entry then
			entries[id] = nil
			byOwner[entry.ownerUserId] = byOwner[entry.ownerUserId] or {}
			table.insert(byOwner[entry.ownerUserId], id)
		end
	end
	for userId, dropIds in byOwner do
		local player = Players:GetPlayerByUserId(userId)
		if player then
			net.fireClient(player, Remotes.events.LootRemoved, { dropIds = dropIds })
		end
	end
end

-- API pública (ChestService e a morte de monstros): os drops de `sourceKind` para este jogador, ao
-- redor de `position`. Quem está muito abaixo do nível rola itens menores (RunScalingRules).
function LootService.reward(player: Player, sourceKind: string, sourceLevel: number, position: Vector3)
	local level = RunScalingRules.lootLevel(sourceLevel, progression.levelOf(player) or 1)
	-- Seed própria por chamada: sorteios independentes e reproduzíveis a partir dela.
	local items, shards = LootDrops.build(sourceKind, level, seeds:NextInteger(1, 2 ^ 30), newUid)
	local loots: { Loot } = {}
	for _, item in items do
		table.insert(loots, { item = item })
	end
	for _, shard in shards do
		table.insert(loots, { shard = { affixId = shard.affixId, amount = shard.amount } })
	end
	addEntries(player, loots, LootScatter.positions(position, #loots))
end

local function onMonsterDied(death: MonsterDeath)
	local positions: { [number]: Vector3 } = {}
	for _, player in Players:GetPlayers() do
		local combatant = combat.getByPlayer(player)
		if combatant and combatant.alive then
			positions[player.UserId] = combatant.getPosition()
		end
	end
	local contributors = combat.contributorsOf(death.combatant)
	local kind = LootDrops.sourceKind(death.def.boss ~= nil, death.rarity)
	for _, userId in XpRules.recipients(contributors, positions, death.position, os.clock()) do
		local player = Players:GetPlayerByUserId(userId)
		if player then
			LootService.reward(player, kind, death.level, death.position)
		end
	end
end

local function onPickup(player: Player, payload: Remotes.PickupLootPayload)
	local entry = entries[payload.dropId]
	local function reject(code: string)
		net.fireClient(player, Remotes.events.PickupRejected, { dropId = payload.dropId, code = code })
	end
	if not entry or not GroundLootRules.isOwner(entry.ownerUserId, player.UserId) then
		reject("Unknown")
		return
	end
	if GroundLootRules.expired(entry.expiresAt, os.clock()) then
		removeEntries({ entry.dropId })
		reject("Unknown")
		return
	end
	local combatant = combat.getByPlayer(player)
	if not combatant or not combatant.alive then
		return
	end
	local inRange = GroundLootRules.inRange(
		combatant.getPosition(),
		entry.position,
		Constants.PICKUP_RADIUS,
		Constants.PICKUP_TOLERANCE
	)
	if not inRange then
		reject("TooFar")
		return
	end
	local shard = entry.shard
	if shard then
		-- Sem dados carregados ainda: o shard fica no chão (o cliente tenta de novo).
		if not inventory.addMaterials(player, { [Materials.shardKey(shard.affixId)] = shard.amount }) then
			reject("NotReady")
			return
		end
	elseif not entry.item or not inventory.addItem(player, entry.item) then
		reject("InventoryFull")
		return
	end
	removeEntries({ entry.dropId })
end

-- InventoryService.dropHandler: o item descartado vira um drop do próprio jogador.
local function dropAt(player: Player, item: Item): boolean
	local combatant = combat.getByPlayer(player)
	if not combatant then
		return false
	end
	local root = if player.Character then player.Character:FindFirstChild("HumanoidRootPart") else nil
	local forward = Vector3.zero
	if root and root:IsA("BasePart") then
		local look = root.CFrame.LookVector
		forward = Vector3.new(look.X, 0, look.Z) * DISCARD_OFFSET
	end
	addEntries(player, { { item = item } }, { combatant.getPosition() + forward })
	return true
end

local function sweep(dt: number)
	sweepCarry += dt
	if sweepCarry < SWEEP_INTERVAL then
		return
	end
	sweepCarry = 0
	local expiries: { [number]: number } = {}
	for id, entry in entries do
		expiries[id] = entry.expiresAt
	end
	removeEntries(GroundLootRules.expiredIds(expiries, os.clock()))
end

function LootService:init(ctx: Lifecycle.Context)
	net = ctx.net
	getModule = ctx.get
	net.onServer(Remotes.events.PickupLoot, onPickup)
end

function LootService:start()
	combat = getModule("CombatService")
	monsters = getModule("MonsterService")
	inventory = getModule("InventoryService")
	progression = getModule("ProgressionService")

	monsters.died:connect(onMonsterDied)
	inventory.dropHandler = dropAt
	RunService.Heartbeat:Connect(sweep)
	Players.PlayerRemoving:Connect(function(player)
		-- O dono saiu: só limpar (o cliente dele já não existe).
		for id, entry in entries do
			if entry.ownerUserId == player.UserId then
				entries[id] = nil
			end
		end
	end)
end

return LootService
