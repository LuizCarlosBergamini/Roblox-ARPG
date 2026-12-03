--!strict
-- Inventário em grade e equipamento: adicionar, mover, equipar, desequipar, remover.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local ptBR: { [string]: string } = require(ReplicatedStorage.Shared.Core.Strings["pt-BR"]) :: any
local ItemTypes = require(ReplicatedStorage.Shared.Domains.Items.ItemTypes)
local InventoryRules = require(ReplicatedStorage.Shared.Domains.Items.InventoryRules)

-- Bases reais: ShortBlade (Weapon, nv 1), FocusStaff (Weapon, nv 3), Bandana (Helmet, nv 1).
local function item(uid: string, baseId: string): ItemTypes.ItemInstance
	return {
		uid = uid,
		baseId = baseId,
		rarity = "Normal",
		itemLevel = 1,
		affixes = {},
		forgePotential = 20,
		seed = 1,
	}
end

local function full(size: number): InventoryRules.State
	local state = InventoryRules.new(size)
	for index = 1, size do
		state.inventory[index] = item(`fill{index}`, "Bandana")
	end
	return state
end

return function(t: any)
	local expect = t.expect

	t.describe("new and add", function()
		-- Começa com INVENTORY_SIZE células vazias e nada equipado.
		t.test("new state has empty cells", function()
			local state = InventoryRules.new()
			expect.equal(#state.inventory, Constants.INVENTORY_SIZE)
			expect.equal(state.inventory[1], false)
			expect.equal(next(state.equipment), nil)
		end)

		-- Vai para a primeira célula livre (mesmo com buraco no meio).
		t.test("adds to the first free cell", function()
			local state = InventoryRules.new(3)
			state.inventory[1] = item("a", "Bandana")
			state.inventory[3] = item("c", "Bandana")
			local ok, err, cell = InventoryRules.add(state, item("b", "Bandana"))
			expect.truthy(ok)
			expect.equal(err, nil)
			expect.equal(cell, 2)
		end)

		-- Cheio: falha e nada muda.
		t.test("adding to a full inventory fails", function()
			local state = full(2)
			local ok, err = InventoryRules.add(state, item("x", "Bandana"))
			expect.falsy(ok)
			expect.equal(err, "InventoryFull")
			expect.falsy(InventoryRules.hasSpace(state))
			expect.equal(InventoryRules.find(state, "x"), nil)
		end)

		-- Mesmo uid duas vezes (dupe) é recusado, inclusive se estiver equipado.
		t.test("a duplicate uid is rejected", function()
			local state = InventoryRules.new(3)
			InventoryRules.add(state, item("a", "Bandana"))
			state.equipment.Weapon = item("w", "ShortBlade")
			expect.equal(select(2, InventoryRules.add(state, item("a", "Bandana"))), "DuplicateUid")
			expect.equal(select(2, InventoryRules.add(state, item("w", "Bandana"))), "DuplicateUid")
		end)
	end)

	t.describe("move", function()
		-- Célula vazia: só move.
		t.test("moves to an empty cell", function()
			local state = InventoryRules.new(3)
			InventoryRules.add(state, item("a", "Bandana"))
			expect.truthy(InventoryRules.move(state, "a", 3))
			expect.equal(state.inventory[1], false)
			expect.equal((state.inventory[3] :: any).uid, "a")
		end)

		-- Célula ocupada: troca os dois.
		t.test("swaps with an occupied cell", function()
			local state = InventoryRules.new(3)
			InventoryRules.add(state, item("a", "Bandana"))
			InventoryRules.add(state, item("b", "Bandana"))
			expect.truthy(InventoryRules.move(state, "a", 2))
			expect.equal((state.inventory[1] :: any).uid, "b")
			expect.equal((state.inventory[2] :: any).uid, "a")
		end)

		-- Célula fora da grade ou fracionária, uid desconhecido e item equipado são recusados.
		t.test("invalid cells, unknown and equipped items are rejected", function()
			local state = InventoryRules.new(3)
			InventoryRules.add(state, item("a", "Bandana"))
			state.equipment.Weapon = item("w", "ShortBlade")
			expect.equal(select(2, InventoryRules.move(state, "a", 0)), "InvalidCell")
			expect.equal(select(2, InventoryRules.move(state, "a", 4)), "InvalidCell")
			expect.equal(select(2, InventoryRules.move(state, "a", 1.5)), "InvalidCell")
			expect.equal(select(2, InventoryRules.move(state, "zzz", 1)), "UnknownItem")
			expect.equal(select(2, InventoryRules.move(state, "w", 2)), "NotInInventory")
			expect.equal((state.inventory[1] :: any).uid, "a")
		end)
	end)

	t.describe("equip", function()
		-- Slot vazio: o item sai da grade e a célula fica livre.
		t.test("equips into an empty slot", function()
			local state = InventoryRules.new(3)
			InventoryRules.add(state, item("w", "ShortBlade"))
			expect.truthy(InventoryRules.equip(state, "w", 1))
			expect.equal(state.equipment.Weapon.uid, "w")
			expect.equal(state.inventory[1], false)
		end)

		-- Slot ocupado: o equipado vai para a célula liberada.
		t.test("swaps the equipped item into the freed cell", function()
			local state = InventoryRules.new(3)
			state.equipment.Weapon = item("old", "ShortBlade")
			InventoryRules.add(state, item("x", "Bandana"))
			InventoryRules.add(state, item("new", "ShortBlade"))
			expect.truthy(InventoryRules.equip(state, "new", 1))
			expect.equal(state.equipment.Weapon.uid, "new")
			expect.equal((state.inventory[2] :: any).uid, "old")
		end)

		-- Abaixo do levelReq da base é recusado; exatamente no levelReq, aceito.
		t.test("equipping below levelReq is rejected", function()
			local state = InventoryRules.new(3)
			InventoryRules.add(state, item("staff", "FocusStaff"))
			local ok, err = InventoryRules.equip(state, "staff", 2)
			expect.falsy(ok)
			expect.equal(err, "LevelTooLow")
			expect.equal(state.equipment.Weapon, nil)
			expect.truthy(InventoryRules.equip(state, "staff", 3))
		end)

		-- Arrastar para o slot errado é recusado; para o slot certo, aceito.
		t.test("equipping into the wrong slot is rejected", function()
			local state = InventoryRules.new(3)
			InventoryRules.add(state, item("helm", "Bandana"))
			expect.equal(select(2, InventoryRules.equip(state, "helm", 10, "Weapon")), "WrongSlot")
			expect.truthy(InventoryRules.equip(state, "helm", 10, "Helmet"))
		end)

		-- uid desconhecido, já equipado ou de base desconhecida.
		t.test("unknown, already equipped and unknown-base items are rejected", function()
			local state = InventoryRules.new(3)
			state.equipment.Weapon = item("w", "ShortBlade")
			InventoryRules.add(state, item("gone", "RemovedBase"))
			expect.equal(select(2, InventoryRules.equip(state, "zzz", 10)), "UnknownItem")
			expect.equal(select(2, InventoryRules.equip(state, "w", 10)), "NotInInventory")
			expect.equal(select(2, InventoryRules.equip(state, "gone", 10)), "UnknownBase")
		end)
	end)

	t.describe("unequip", function()
		-- Sem célula (ou 0): primeira livre; com célula vazia: nela.
		t.test("unequips to the first free or the chosen cell", function()
			local state = InventoryRules.new(3)
			state.equipment.Weapon = item("w", "ShortBlade")
			state.equipment.Helmet = item("h", "Bandana")
			expect.truthy(InventoryRules.unequip(state, "Weapon", 0))
			expect.equal((state.inventory[1] :: any).uid, "w")
			expect.truthy(InventoryRules.unequip(state, "Helmet", 3))
			expect.equal((state.inventory[3] :: any).uid, "h")
			expect.equal(next(state.equipment), nil)
		end)

		-- Inventário cheio: falha e o item continua equipado.
		t.test("unequipping into a full inventory fails", function()
			local state = full(2)
			state.equipment.Weapon = item("w", "ShortBlade")
			local ok, err = InventoryRules.unequip(state, "Weapon")
			expect.falsy(ok)
			expect.equal(err, "InventoryFull")
			expect.equal(state.equipment.Weapon.uid, "w")
		end)

		-- Slot vazio, célula ocupada e célula inválida.
		t.test("empty slot, occupied and invalid cells are rejected", function()
			local state = InventoryRules.new(3)
			InventoryRules.add(state, item("a", "Bandana"))
			state.equipment.Weapon = item("w", "ShortBlade")
			expect.equal(select(2, InventoryRules.unequip(state, "Boots")), "EmptySlot")
			expect.equal(select(2, InventoryRules.unequip(state, "Weapon", 1)), "CellOccupied")
			expect.equal(select(2, InventoryRules.unequip(state, "Weapon", 9)), "InvalidCell")
			expect.equal(state.equipment.Weapon.uid, "w")
		end)
	end)

	t.describe("replace", function()
		t.test("swaps the item in its own cell", function()
			local state = InventoryRules.new(3)
			state.inventory[2] = item("a", "ShortBlade")
			local forged = item("a", "ShortBlade")
			forged.forgePotential = 5
			local ok = InventoryRules.replace(state, "a", forged)
			expect.truthy(ok)
			expect.equal(state.inventory[2], forged)
		end)

		t.test("refuses equipped items, unknown items and a different uid", function()
			local state = InventoryRules.new(3)
			state.inventory[1] = item("a", "ShortBlade")
			state.equipment.Helmet = item("h", "Bandana")
			expect.equal(select(2, InventoryRules.replace(state, "h", item("h", "Bandana"))), "NotInInventory")
			expect.equal(select(2, InventoryRules.replace(state, "zz", item("zz", "Bandana"))), "UnknownItem")
			expect.equal(select(2, InventoryRules.replace(state, "a", item("b", "ShortBlade"))), "UidMismatch")
			expect.equal((state.inventory[1] :: ItemTypes.ItemInstance).uid, "a")
		end)
	end)

	t.describe("remove, find and clone", function()
		-- Remove do inventário ou do equipamento e devolve o item; desconhecido falha.
		t.test("removes from the inventory or the equipment", function()
			local state = InventoryRules.new(3)
			InventoryRules.add(state, item("a", "Bandana"))
			state.equipment.Weapon = item("w", "ShortBlade")
			expect.equal((InventoryRules.remove(state, "a") :: any).uid, "a")
			expect.equal(state.inventory[1], false)
			expect.equal((InventoryRules.remove(state, "w") :: any).uid, "w")
			expect.equal(state.equipment.Weapon, nil)
			local missing, err = InventoryRules.remove(state, "a")
			expect.equal(missing, nil)
			expect.equal(err, "UnknownItem")
		end)

		-- find diz onde o item está.
		t.test("find reports the cell or the slot", function()
			local state = InventoryRules.new(3)
			InventoryRules.add(state, item("a", "Bandana"))
			state.equipment.Weapon = item("w", "ShortBlade")
			local found, cell, slot = InventoryRules.find(state, "a")
			expect.equal((found :: any).uid, "a")
			expect.equal(cell, 1)
			expect.equal(slot, nil)
			local _, cell2, slot2 = InventoryRules.find(state, "w")
			expect.equal(cell2, nil)
			expect.equal(slot2, "Weapon")
		end)

		-- clone permite testar uma operação (preview) sem mexer no original.
		t.test("clone isolates a preview from the original", function()
			local state = InventoryRules.new(3)
			InventoryRules.add(state, item("w", "ShortBlade"))
			local preview = InventoryRules.clone(state)
			expect.truthy(InventoryRules.equip(preview, "w", 1))
			expect.equal(state.equipment.Weapon, nil)
			expect.equal((state.inventory[1] :: any).uid, "w")
		end)
	end)

	-- Todo código de erro tem mensagem para o jogador.
	t.test("every error code has a string", function()
		for _, code in InventoryRules.ERROR_CODES do
			expect.truthy(ptBR[`inventory.error.{code}`])
		end
	end)
end
