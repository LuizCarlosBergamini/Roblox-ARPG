--!strict
-- Lado do cliente do inventário: espelho do `Inventory` (snapshot completo), da ficha
-- `CharacterStats` e dos materiais (`Materials`), e os pedidos de equipar/desequipar/mover/jogar fora.
-- O servidor decide; a tela (InventoryPanelController) só desenha e valida antes de pedir.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local Signal = require(ReplicatedStorage.Shared.Core.Signal)
local InventoryRules = require(ReplicatedStorage.Shared.Domains.Items.InventoryRules)
local Materials = require(ReplicatedStorage.Shared.Domains.Items.Materials)

local InventoryController = {
	name = "InventoryController",
	-- O inventário/equipamento mudou (chegou um snapshot novo).
	changed = Signal.new() :: Signal.Signal<>,
	-- A ficha de atributos mudou.
	statsChanged = Signal.new() :: Signal.Signal<>,
	-- Os materiais (shards) mudaram.
	materialsChanged = Signal.new() :: Signal.Signal<>,
	-- (código) — o servidor recusou uma operação (string `inventory.error.<código>`).
	rejected = Signal.new() :: Signal.Signal<string>,
	received = false, -- já chegou o primeiro snapshot?
	-- Espelho somente leitura (substituído a cada snapshot; nunca mexa nele).
	state = InventoryRules.new() :: InventoryRules.State,
	stats = {} :: { [string]: number },
	-- Espelho dos materiais do realm (snapshot `Materials`; somente leitura).
	materials = {} :: Materials.Materials,
}

local ctx: Lifecycle.Context

function InventoryController.equip(uid: string)
	ctx.net.fireServer(Remotes.events.EquipItem, { uid = uid })
end

-- `cell` 0 = primeira célula livre.
function InventoryController.unequip(slot: string, cell: number)
	ctx.net.fireServer(Remotes.events.UnequipItem, { slot = slot, cell = cell })
end

function InventoryController.move(uid: string, cell: number)
	ctx.net.fireServer(Remotes.events.MoveItem, { uid = uid, cell = cell })
end

function InventoryController.drop(uid: string)
	ctx.net.fireServer(Remotes.events.DropItem, { uid = uid })
end

function InventoryController:init(context)
	ctx = context
	ctx.net.onClient(Remotes.events.Inventory, function(payload: Remotes.InventoryPayload)
		InventoryController.received = true
		InventoryController.state = { inventory = payload.inventory, equipment = payload.equipment }
		InventoryController.changed:fire()
	end)
	ctx.net.onClient(Remotes.events.CharacterStats, function(payload: Remotes.CharacterStatsPayload)
		InventoryController.stats = payload :: any
		InventoryController.statsChanged:fire()
	end)
	ctx.net.onClient(Remotes.events.Materials, function(payload: Remotes.MaterialsPayload)
		InventoryController.materials = payload.materials
		InventoryController.materialsChanged:fire()
	end)
	ctx.net.onClient(Remotes.events.InventoryRejected, function(payload: Remotes.InventoryRejectedPayload)
		InventoryController.rejected:fire(payload.code)
	end)
end

function InventoryController:start() end

return InventoryController
