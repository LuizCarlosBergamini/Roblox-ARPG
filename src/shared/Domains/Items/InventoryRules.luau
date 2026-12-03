--!strict
-- Regras do inventário e do equipamento (lógica pura). O servidor aplica cada intenção por
-- aqui; a UI usa as mesmas funções para validar um arrastar antes de enviar.
-- Cada operação valida tudo antes de mexer: em erro, o estado fica intacto (atômica).
-- As operações MUDAM o estado recebido; quem quer só testar (preview) usa `clone` antes.
local Constants = require(script.Parent.Parent.Parent.Core.Constants)
local ItemTypes = require(script.Parent.ItemTypes)
local ItemFactory = require(script.Parent.ItemFactory)

type Item = ItemTypes.ItemInstance

-- Lista densa de células (`false` = vazia; mesmo formato do save) + item por slot.
export type State = {
	inventory: { Item | false },
	equipment: { [ItemTypes.SlotId]: Item },
}

export type ErrorCode =
	"InventoryFull"
	| "DuplicateUid"
	| "UnknownItem"
	| "NotInInventory"
	| "InvalidCell"
	| "CellOccupied"
	| "UnknownBase"
	| "WrongSlot"
	| "LevelTooLow"
	| "EmptySlot"
	| "UidMismatch"

local ERROR_CODES: { ErrorCode } = table.freeze({
	"InventoryFull",
	"DuplicateUid",
	"UnknownItem",
	"NotInInventory",
	"InvalidCell",
	"CellOccupied",
	"UnknownBase",
	"WrongSlot",
	"LevelTooLow",
	"EmptySlot",
	"UidMismatch",
} :: { ErrorCode })

local InventoryRules = {}

InventoryRules.ERROR_CODES = ERROR_CODES

function InventoryRules.new(size: number?): State
	local inventory: { Item | false } = {}
	for index = 1, size or Constants.INVENTORY_SIZE do
		inventory[index] = false
	end
	return { inventory = inventory, equipment = {} }
end

-- Cópia rasa das listas (os itens são compartilhados; nenhuma operação muda um item).
function InventoryRules.clone(state: State): State
	return { inventory = table.clone(state.inventory), equipment = table.clone(state.equipment) }
end

-- Onde está o item: (item, célula) no inventário ou (item, nil, slot) equipado.
function InventoryRules.find(state: State, uid: string): (Item?, number?, ItemTypes.SlotId?)
	for cell, entry in state.inventory do
		if entry then
			-- O checador refina `Item | false` truthy como `Item | true`; a célula só guarda Item.
			local item = entry :: Item
			if item.uid == uid then
				return item, cell, nil
			end
		end
	end
	for slot, item in state.equipment do
		if item.uid == uid then
			return item, nil, slot
		end
	end
	return nil, nil, nil
end

function InventoryRules.firstFree(state: State): number?
	for cell, item in state.inventory do
		if not item then
			return cell
		end
	end
	return nil
end

function InventoryRules.hasSpace(state: State): boolean
	return InventoryRules.firstFree(state) ~= nil
end

local function validCell(state: State, cell: number): boolean
	return cell == math.floor(cell) and cell >= 1 and cell <= #state.inventory
end

-- Põe o item na primeira célula livre. Devolve a célula usada.
function InventoryRules.add(state: State, item: Item): (boolean, ErrorCode?, number?)
	if InventoryRules.find(state, item.uid) then
		return false, "DuplicateUid", nil
	end
	local cell = InventoryRules.firstFree(state)
	if not cell then
		return false, "InventoryFull", nil
	end
	state.inventory[cell] = item
	return true, nil, cell
end

-- Move um item do inventário para outra célula; se ela estiver ocupada, troca os dois.
function InventoryRules.move(state: State, uid: string, cell: number): (boolean, ErrorCode?)
	local item, from = InventoryRules.find(state, uid)
	if not item then
		return false, "UnknownItem"
	end
	if not from then
		return false, "NotInInventory"
	end
	if not validCell(state, cell) then
		return false, "InvalidCell"
	end
	state.inventory[from], state.inventory[cell] = state.inventory[cell], item
	return true, nil
end

-- Equipa um item do inventário. `slot` (opcional) é o slot alvo de um arrastar e precisa ser o
-- slot da base. O item que estava equipado vai para a célula liberada.
function InventoryRules.equip(
	state: State,
	uid: string,
	level: number,
	slot: ItemTypes.SlotId?,
	defs: ItemTypes.ItemDefs?
): (boolean, ErrorCode?)
	local item, cell = InventoryRules.find(state, uid)
	if not item then
		return false, "UnknownItem"
	end
	if not cell then
		return false, "NotInInventory"
	end
	local itemSlot = ItemFactory.slotOf(item, defs)
	local levelReq = ItemFactory.levelReq(item, defs)
	if not itemSlot or not levelReq then
		return false, "UnknownBase"
	end
	if slot ~= nil and slot ~= itemSlot then
		return false, "WrongSlot"
	end
	if level < levelReq then
		return false, "LevelTooLow"
	end
	local previous = state.equipment[itemSlot]
	state.equipment[itemSlot] = item
	state.inventory[cell] = previous or false
	return true, nil
end

-- Tira o item do slot para `cell` (nil ou 0 = primeira livre). Célula ocupada é recusada.
function InventoryRules.unequip(state: State, slot: ItemTypes.SlotId, cell: number?): (boolean, ErrorCode?)
	local item = state.equipment[slot]
	if not item then
		return false, "EmptySlot"
	end
	local target: number
	if cell == nil or cell == 0 then
		local free = InventoryRules.firstFree(state)
		if not free then
			return false, "InventoryFull"
		end
		target = free
	else
		if not validCell(state, cell) then
			return false, "InvalidCell"
		end
		if state.inventory[cell] then
			return false, "CellOccupied"
		end
		target = cell
	end
	state.equipment[slot] = nil
	state.inventory[target] = item
	return true, nil
end

-- Troca o item de uma célula do inventário pela versão nova dele (forja: mesmo uid, mesma
-- célula). Item equipado não é trocado: a forja só mexe no que está no inventário.
function InventoryRules.replace(state: State, uid: string, item: Item): (boolean, ErrorCode?)
	if item.uid ~= uid then
		return false, "UidMismatch"
	end
	local current, cell = InventoryRules.find(state, uid)
	if not current then
		return false, "UnknownItem"
	end
	if not cell then
		return false, "NotInInventory"
	end
	state.inventory[cell] = item
	return true, nil
end

-- Tira o item de onde estiver (inventário ou equipamento) e o devolve (ex.: jogar no chão).
function InventoryRules.remove(state: State, uid: string): (Item?, ErrorCode?)
	local item, cell, slot = InventoryRules.find(state, uid)
	if not item then
		return nil, "UnknownItem"
	end
	if cell then
		state.inventory[cell] = false
	elseif slot then
		state.equipment[slot] = nil
	end
	return item, nil
end

return InventoryRules
