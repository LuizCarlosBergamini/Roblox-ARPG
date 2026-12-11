--!strict
-- Arrastar e soltar do inventário (lógica pura, sem Instances):
--   • `find`: onde o ponteiro soltou — numa célula, num slot de equipamento, numa tela que recebe
--     itens (a forja), dentro de uma janela sem alvo (nada acontece) ou fora de tudo (= jogar no
--     chão, decisão Q16);
--   • `intent`: que pedido mandar ao servidor, já validado com as MESMAS InventoryRules (numa
--     cópia do estado), para a UI recusar na hora com a mesma mensagem do servidor.
-- O servidor continua a autoridade: ele valida de novo cada pedido.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local InventoryRules = require(ReplicatedStorage.Shared.Domains.Items.InventoryRules)
local ItemFactory = require(ReplicatedStorage.Shared.Domains.Items.ItemFactory)
local ItemTypes = require(ReplicatedStorage.Shared.Domains.Items.ItemTypes)

-- Retângulo em pixels de tela (AbsolutePosition/AbsoluteSize).
export type Rect = { position: Vector2, size: Vector2 }

-- De onde o item saiu ou onde ele caiu.
export type Place = { kind: "Cell", cell: number } | { kind: "Slot", slot: string }

export type Target = { place: Place, rect: Rect }

-- Outra tela aberta que recebe o item solto em cima dela (ex.: id "Forge").
export type Receiver = { id: string, rect: Rect }

export type Drop =
	{ kind: "Place", place: Place }
	| { kind: "Receiver", id: string }
	| { kind: "Ground" }
	| { kind: "None" }

export type Intent =
	{ action: "Equip", uid: string }
	| { action: "Unequip", slot: string, cell: number }
	| { action: "Move", uid: string, cell: number }
	| { action: "Drop", uid: string }
	| { action: "Give", uid: string, receiver: string }
	| { action: "None" }
	| { action: "Reject", code: string }

local DropTarget = {}

function DropTarget.contains(rect: Rect, point: Vector2): boolean
	local min = rect.position
	local max = rect.position + rect.size
	return point.X >= min.X and point.X <= max.X and point.Y >= min.Y and point.Y <= max.Y
end

-- Alvos que se sobrepõem (bordas encostadas, layout apertado): vence o de centro mais perto.
-- `windows`: janelas abertas em que soltar fora de um alvo não faz nada (o inventário).
function DropTarget.find(point: Vector2, targets: { Target }, windows: { Rect }, receivers: { Receiver }?): Drop
	local best: Place? = nil
	local bestDistance = math.huge
	for _, target in targets do
		if DropTarget.contains(target.rect, point) then
			local center = target.rect.position + target.rect.size / 2
			local distance = (center - point).Magnitude
			if distance < bestDistance then
				best = target.place
				bestDistance = distance
			end
		end
	end
	if best then
		return { kind = "Place", place = best }
	end
	local open: { Receiver } = receivers or {}
	for _, receiver in open do
		if DropTarget.contains(receiver.rect, point) then
			return { kind = "Receiver", id = receiver.id }
		end
	end
	for _, window in windows do
		if DropTarget.contains(window, point) then
			return { kind = "None" }
		end
	end
	return { kind = "Ground" }
end

function DropTarget.samePlace(a: Place, b: Place): boolean
	if a.kind == "Cell" and b.kind == "Cell" then
		return a.cell == b.cell
	elseif a.kind == "Slot" and b.kind == "Slot" then
		return a.slot == b.slot
	end
	return false
end
local samePlace = DropTarget.samePlace

local function itemAt(state: InventoryRules.State, place: Place): ItemTypes.ItemInstance?
	if place.kind == "Cell" then
		local entry = state.inventory[place.cell]
		return if entry then entry :: ItemTypes.ItemInstance else nil
	end
	return state.equipment[place.slot]
end

local function check(ok: boolean, code: string?, intent: Intent): Intent
	if ok then
		return intent
	end
	return { action = "Reject", code = code or "UnknownItem" }
end

-- Pedido para levar o item de `from` até `drop`. `level` = nível do jogador.
function DropTarget.intent(
	state: InventoryRules.State,
	from: Place,
	drop: Drop,
	level: number,
	defs: ItemTypes.ItemDefs?
): Intent
	local item = itemAt(state, from)
	if not item then
		return { action = "None" }
	end
	if drop.kind == "None" then
		return { action = "None" }
	elseif drop.kind == "Ground" then
		return { action = "Drop", uid = item.uid }
	elseif drop.kind == "Receiver" then
		return { action = "Give", uid = item.uid, receiver = drop.id } -- quem recebe valida o item
	end
	local to = drop.place
	if samePlace(from, to) then
		return { action = "None" }
	end
	local preview = InventoryRules.clone(state)

	if from.kind == "Cell" then
		if to.kind == "Cell" then
			local ok, code = InventoryRules.move(preview, item.uid, to.cell)
			return check(ok, code, { action = "Move", uid = item.uid, cell = to.cell })
		end
		local ok, code = InventoryRules.equip(preview, item.uid, level, to.slot, defs)
		return check(ok, code, { action = "Equip", uid = item.uid })
	end
	if to.kind == "Cell" then
		-- Célula com um item do mesmo slot = trocar (equipar o da célula); senão, desequipar.
		local targetCell = to.cell
		local occupant = itemAt(state, to)
		if occupant and ItemFactory.slotOf(occupant, defs) == from.slot then
			local ok, code = InventoryRules.equip(preview, occupant.uid, level, from.slot, defs)
			return check(ok, code, { action = "Equip", uid = occupant.uid })
		end
		local ok, code = InventoryRules.unequip(preview, from.slot, targetCell)
		return check(ok, code, { action = "Unequip", slot = from.slot, cell = targetCell })
	end
	-- Slot → outro slot: cada base tem um slot só, nunca serve.
	return { action = "Reject", code = "WrongSlot" }
end

-- Arrastar de volta um item que está em outra tela (a forja); `from` = o lugar dele na mochila.
-- Devolve se ele sai de lá e o pedido a mandar. Solto na janela do inventário, volta ao lugar dele;
-- fora das janelas ou na própria tela, fica onde está (errar a mira não joga o item no chão).
function DropTarget.takeBack(
	state: InventoryRules.State,
	from: Place,
	drop: Drop,
	level: number,
	defs: ItemTypes.ItemDefs?
): (boolean, Intent)
	if not itemAt(state, from) or drop.kind == "Ground" or drop.kind == "Receiver" then
		return false, { action = "None" }
	end
	local intent = DropTarget.intent(state, from, drop, level, defs)
	return intent.action ~= "Reject", intent
end

return DropTarget
