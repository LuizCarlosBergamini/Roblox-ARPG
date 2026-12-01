--!strict
-- Inventário e equipamento do jogador (autoridade; CLAUDE.md §9.1).
--   • cliente envia intenções (`EquipItem`, `UnequipItem`, `MoveItem`, `DropItem`); cada uma
--     passa por `InventoryRules` (validação atômica) e só então vira estado;
--   • o equipamento vira Modifiers de UMA fonte ("equipment") no stack do CombatService, então
--     trocar de item é uma troca atômica (uma reescala de vida, um `playerStatsChanged`);
--   • todo estado vai para o save (PlayerDataService.setItems) e o dono recebe o snapshot
--     completo (`Inventory`) ou a recusa (`InventoryRejected`).
-- Outros domínios (Loot, Forge) usam só a API pública: addItem, hasSpace, removeItem.
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local NetModule = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local InventoryRules = require(ReplicatedStorage.Shared.Domains.Items.InventoryRules)
local ItemFactory = require(ReplicatedStorage.Shared.Domains.Items.ItemFactory)
local ItemTypes = require(ReplicatedStorage.Shared.Domains.Items.ItemTypes)
local SaveSchema = require(ReplicatedStorage.Shared.Domains.Player.SaveSchema)

type CombatService = typeof(require(script.Parent.Parent.Combat.CombatService))
type PlayerDataService = typeof(require(script.Parent.Parent.Player.PlayerDataService))
type ProgressionService = typeof(require(script.Parent.Parent.Progression.ProgressionService))
type Item = ItemTypes.ItemInstance

-- Fonte única dos modificadores de equipamento no stack do jogador.
local EQUIPMENT_SOURCE = "equipment"
local DROP_UNAVAILABLE = "DropUnavailable"
local GRANT_ATTRIBUTE = "GrantTestItems"

local InventoryService = {
	name = "InventoryService",
	SPEC = table.freeze({
		[GRANT_ATTRIBUTE] = { default = 0, min = 0, max = 100 },
	} :: Attributes.Spec),
	-- Quem sabe jogar um item no chão (LootService, fase D) se registra aqui. Devolve se o item
	-- foi aceito; sem handler, `DropItem` é recusado e o item fica com o jogador.
	dropHandler = nil :: ((player: Player, item: Item) -> boolean)?,
}

local net: NetModule.Net
local getModule: (name: string) -> any
local combat: CombatService
local playerData: PlayerDataService
local progression: ProgressionService
local states: { [Player]: InventoryRules.State } = {}

local function applyEquipment(player: Player, state: InventoryRules.State)
	combat.setPlayerModifiers(
		player,
		EQUIPMENT_SOURCE,
		ItemFactory.equipmentModifiers(state.equipment, EQUIPMENT_SOURCE)
	)
end

local function send(player: Player, state: InventoryRules.State)
	net.fireClient(player, Remotes.events.Inventory, {
		inventory = state.inventory,
		equipment = state.equipment,
	})
end

-- Grava e replica. `equipmentChanged` religa os Modifiers (mover item não mexe nos stats).
local function commit(player: Player, state: InventoryRules.State, equipmentChanged: boolean)
	if equipmentChanged then
		applyEquipment(player, state)
	end
	playerData.setItems(player, state.inventory, state.equipment)
	send(player, state)
end

local function reject(player: Player, code: string)
	net.fireClient(player, Remotes.events.InventoryRejected, { code = code })
end

local function onDataLoaded(player: Player, character: SaveSchema.CharacterData)
	if states[player] or player.Parent ~= Players then
		return
	end
	local state: InventoryRules.State = {
		inventory = table.clone(character.inventory),
		equipment = table.clone(character.equipment),
	}
	states[player] = state
	applyEquipment(player, state)
	send(player, state)
end

local function onEquip(player: Player, payload: Remotes.EquipItemPayload)
	local state = states[player]
	local level = progression.levelOf(player)
	if not state or not level then
		return
	end
	local ok, code = InventoryRules.equip(state, payload.uid, level)
	if not ok then
		reject(player, code :: string)
		return
	end
	commit(player, state, true)
end

local function onUnequip(player: Player, payload: Remotes.UnequipItemPayload)
	local state = states[player]
	if not state then
		return
	end
	local ok, code = InventoryRules.unequip(state, payload.slot, payload.cell)
	if not ok then
		reject(player, code :: string)
		return
	end
	commit(player, state, true)
end

local function onMove(player: Player, payload: Remotes.MoveItemPayload)
	local state = states[player]
	if not state then
		return
	end
	local ok, code = InventoryRules.move(state, payload.uid, payload.cell)
	if not ok then
		reject(player, code :: string)
		return
	end
	commit(player, state, false)
end

local function onDrop(player: Player, payload: Remotes.DropItemPayload)
	local state = states[player]
	if not state then
		return
	end
	local item, _cell, slot = InventoryRules.find(state, payload.uid)
	if not item then
		reject(player, "UnknownItem")
		return
	end
	local handler = InventoryService.dropHandler
	if not handler or not handler(player, item) then
		reject(player, DROP_UNAVAILABLE)
		return
	end
	InventoryRules.remove(state, payload.uid)
	commit(player, state, slot ~= nil)
end

-- API pública: põe o item na primeira célula livre. false = cheio, uid repetido ou jogador sem
-- save carregado (o chamador mantém o item).
function InventoryService.addItem(player: Player, item: Item): boolean
	local state = states[player]
	if not state then
		return false
	end
	local ok = InventoryRules.add(state, item)
	if ok then
		commit(player, state, false)
	end
	return ok
end

function InventoryService.hasSpace(player: Player): boolean
	local state = states[player]
	return state ~= nil and InventoryRules.hasSpace(state)
end

-- API pública: tira o item (do inventário ou do equipamento) e o devolve ao chamador.
function InventoryService.removeItem(player: Player, uid: string): Item?
	local state = states[player]
	if not state then
		return nil
	end
	local _item, _cell, slot = InventoryRules.find(state, uid)
	local item = InventoryRules.remove(state, uid)
	if item then
		commit(player, state, slot ~= nil)
	end
	return item
end

-- Só Studio: o Attribute `GrantTestItems` (N) no Workspace rola N itens para cada jogador,
-- para testar equipar antes de o loot existir. É consumido (volta a nil) a cada uso.
local function grantTestItems()
	if workspace:GetAttribute(GRANT_ATTRIBUTE) == nil then
		return
	end
	local count = math.floor(Attributes.read(workspace, InventoryService.SPEC)[GRANT_ATTRIBUTE])
	workspace:SetAttribute(GRANT_ATTRIBUTE, nil)
	local rarities: { string } = {}
	for id in ItemFactory.DEFAULT_DEFS.rarities do
		table.insert(rarities, id)
	end
	table.sort(rarities)
	local rng = Random.new()
	for _, player in Players:GetPlayers() do
		for _ = 1, count do
			local item = ItemFactory.create({
				uid = HttpService:GenerateGUID(false),
				rarity = rarities[rng:NextInteger(1, #rarities)],
				itemLevel = progression.levelOf(player) or 1,
				seed = rng:NextInteger(1, 2 ^ 30),
			})
			if not InventoryService.addItem(player, item) then
				break
			end
		end
	end
end

function InventoryService:init(ctx: Lifecycle.Context)
	net = ctx.net
	getModule = ctx.get
	net.onServer(Remotes.events.EquipItem, onEquip)
	net.onServer(Remotes.events.UnequipItem, onUnequip)
	net.onServer(Remotes.events.MoveItem, onMove)
	net.onServer(Remotes.events.DropItem, onDrop)
end

function InventoryService:start()
	combat = getModule("CombatService")
	playerData = getModule("PlayerDataService")
	progression = getModule("ProgressionService")

	playerData.loaded:connect(onDataLoaded)
	for _, player in Players:GetPlayers() do
		local character = playerData.getCharacter(player)
		if character then
			onDataLoaded(player, character)
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
	if RunService:IsStudio() then
		workspace:GetAttributeChangedSignal(GRANT_ATTRIBUTE):Connect(grantTestItems)
		if workspace:GetAttribute(GRANT_ATTRIBUTE) ~= nil then
			task.defer(grantTestItems)
		end
	end
end

return InventoryService
