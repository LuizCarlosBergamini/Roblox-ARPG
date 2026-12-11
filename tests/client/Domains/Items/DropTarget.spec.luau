--!strict
-- Arrastar e soltar: qual alvo o ponteiro acertou e qual pedido mandar (validado localmente
-- com as mesmas InventoryRules do servidor).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local ItemTypes = require(ReplicatedStorage.Shared.Domains.Items.ItemTypes)
local InventoryRules = require(ReplicatedStorage.Shared.Domains.Items.InventoryRules)
local DropTarget = require(StarterPlayer.StarterPlayerScripts.Client.Domains.Items.DropTarget)

local function rect(x: number, y: number, w: number, h: number): DropTarget.Rect
	return { position = Vector2.new(x, y), size = Vector2.new(w, h) }
end

local WINDOW = rect(0, 0, 500, 300)
local TARGETS: { DropTarget.Target } = {
	{ place = { kind = "Cell", cell = 1 }, rect = rect(100, 100, 50, 50) },
	{ place = { kind = "Cell", cell = 2 }, rect = rect(150, 100, 50, 50) }, -- encosta na 1
	{ place = { kind = "Slot", slot = "Weapon" }, rect = rect(10, 10, 60, 60) },
}

-- Bases reais: ShortBlade/FocusStaff (Weapon, nv 1/3), Bandana (Helmet, nv 1).
local function item(uid: string, baseId: string): ItemTypes.ItemInstance
	return { uid = uid, baseId = baseId, rarity = "Normal", itemLevel = 1, affixes = {}, forgePotential = 20, seed = 1 }
end

local function cell(n: number): DropTarget.Place
	return { kind = "Cell", cell = n }
end

local function slot(id: string): DropTarget.Place
	return { kind = "Slot", slot = id }
end

local function at(place: DropTarget.Place): DropTarget.Drop
	return { kind = "Place", place = place }
end

-- Célula 1: lâmina; 2: cajado (nv 3); 3: bandana; 4: vazia; arma equipada: outra lâmina.
local function state(): InventoryRules.State
	local s = InventoryRules.new(6)
	s.inventory[1] = item("blade", "ShortBlade")
	s.inventory[2] = item("staff", "FocusStaff")
	s.inventory[3] = item("band", "Bandana")
	s.equipment.Weapon = item("worn", "ShortBlade")
	return s
end

return function(t: any)
	local expect = t.expect

	t.describe("find", function()
		-- Ponto dentro de uma célula ou slot acha o alvo.
		t.test("point inside a cell or slot finds it", function()
			expect.deepEqual(DropTarget.find(Vector2.new(120, 120), TARGETS, { WINDOW }), at(cell(1)))
			expect.deepEqual(DropTarget.find(Vector2.new(40, 40), TARGETS, { WINDOW }), at(slot("Weapon")))
		end)

		-- Borda inclusiva: o canto exato ainda conta.
		t.test("edges are inclusive", function()
			expect.deepEqual(DropTarget.find(Vector2.new(100, 100), TARGETS, { WINDOW }), at(cell(1)))
			expect.deepEqual(DropTarget.find(Vector2.new(70, 70), TARGETS, { WINDOW }), at(slot("Weapon")))
		end)

		-- Na borda comum de dois alvos vence o centro mais perto.
		t.test("overlap picks the closest center", function()
			expect.deepEqual(DropTarget.find(Vector2.new(150, 110), TARGETS, { WINDOW }), at(cell(1)))
			expect.deepEqual(DropTarget.find(Vector2.new(150, 110.5), TARGETS, { WINDOW }).kind, "Place")
			expect.deepEqual(DropTarget.find(Vector2.new(151, 125), TARGETS, { WINDOW }), at(cell(2)))
		end)

		-- Dentro da janela sem alvo: nada; fora da janela: chão.
		t.test("inside window without target is None, outside is Ground", function()
			expect.equal(DropTarget.find(Vector2.new(400, 250), TARGETS, { WINDOW }).kind, "None")
			expect.equal(DropTarget.find(Vector2.new(501, 10), TARGETS, { WINDOW }).kind, "Ground")
			expect.equal(DropTarget.find(Vector2.new(-1, -1), {}, { WINDOW }).kind, "Ground")
		end)

		-- Bug: com a forja aberta ao lado, soltar um item em cima dela o jogava no chão.
		t.test("dropping on another open window is None, outside all of them is Ground", function()
			local forge: DropTarget.Rect = { position = Vector2.new(600, 0), size = Vector2.new(300, 300) }
			local onForge = Vector2.new(700, 100)
			expect.equal(DropTarget.find(onForge, TARGETS, { WINDOW, forge }).kind, "None")
			expect.equal(DropTarget.find(onForge, TARGETS, { WINDOW }).kind, "Ground")
			expect.equal(DropTarget.find(Vector2.new(950, 100), TARGETS, { WINDOW, forge }).kind, "Ground")
			-- Uma célula continua vencendo a janela.
			expect.deepEqual(DropTarget.find(Vector2.new(120, 120), TARGETS, { forge, WINDOW }), at(cell(1)))
		end)
	end)

	-- Soltar um item na forja o abre nela, como clicar nele.
	t.describe("receivers", function()
		local FORGE: DropTarget.Receiver = { id = "Forge", rect = rect(600, 0, 300, 300) }

		t.test("dropping on a receiver window finds it, edges included", function()
			local onForge: DropTarget.Drop = { kind = "Receiver", id = "Forge" }
			expect.deepEqual(DropTarget.find(Vector2.new(700, 100), TARGETS, { WINDOW }, { FORGE }), onForge)
			expect.deepEqual(DropTarget.find(Vector2.new(600, 0), TARGETS, { WINDOW }, { FORGE }), onForge)
		end)

		t.test("outside the receiver the old rules still apply", function()
			expect.equal(DropTarget.find(Vector2.new(950, 100), TARGETS, { WINDOW }, { FORGE }).kind, "Ground")
			expect.equal(DropTarget.find(Vector2.new(400, 250), TARGETS, { WINDOW }, { FORGE }).kind, "None")
			expect.equal(DropTarget.find(Vector2.new(700, 100), TARGETS, { WINDOW }, {}).kind, "Ground")
		end)

		t.test("a cell still wins over a receiver on top of it", function()
			local cover: DropTarget.Receiver = { id = "Forge", rect = WINDOW }
			expect.deepEqual(DropTarget.find(Vector2.new(120, 120), TARGETS, { WINDOW }, { cover }), at(cell(1)))
		end)

		t.test("the intent gives the item to the receiver, from the bag or equipped", function()
			local drop: DropTarget.Drop = { kind = "Receiver", id = "Forge" }
			expect.deepEqual(
				DropTarget.intent(state(), cell(1), drop, 1),
				{ action = "Give", uid = "blade", receiver = "Forge" }
			)
			expect.deepEqual(
				DropTarget.intent(state(), slot("Weapon"), drop, 1),
				{ action = "Give", uid = "worn", receiver = "Forge" }
			)
			expect.deepEqual(DropTarget.intent(state(), cell(4), drop, 1), { action = "None" })
		end)
	end)

	-- Arrastar da forja de volta: a lâmina está na célula 1 (aparece vaga) e aberta na forja.
	t.describe("takeBack", function()
		local function take(drop: DropTarget.Drop, from: DropTarget.Place?, level: number?): any
			local taken, intent = DropTarget.takeBack(state(), from or cell(1), drop, level or 1)
			return { taken = taken, intent = intent }
		end

		t.test("its own cell or the inventory window returns it without a request", function()
			expect.deepEqual(take(at(cell(1))), { taken = true, intent = { action = "None" } })
			expect.deepEqual(take({ kind = "None" }), { taken = true, intent = { action = "None" } })
		end)

		t.test("another cell moves it there, empty or occupied", function()
			expect.deepEqual(take(at(cell(4))), { taken = true, intent = { action = "Move", uid = "blade", cell = 4 } })
			expect.deepEqual(take(at(cell(3))), { taken = true, intent = { action = "Move", uid = "blade", cell = 3 } })
		end)

		t.test("its equipment slot equips it", function()
			expect.deepEqual(take(at(slot("Weapon"))), { taken = true, intent = { action = "Equip", uid = "blade" } })
		end)

		t.test("a refused slot keeps it on the forge", function()
			expect.deepEqual(
				take(at(slot("Helmet"))),
				{ taken = false, intent = { action = "Reject", code = "WrongSlot" } }
			)
			expect.deepEqual(
				take(at(slot("Weapon")), cell(2)),
				{ taken = false, intent = { action = "Reject", code = "LevelTooLow" } }
			)
		end)

		-- Errar a mira nunca joga no chão o item que está sendo forjado.
		t.test("outside the windows or on the forge it stays", function()
			expect.deepEqual(take({ kind = "Ground" }), { taken = false, intent = { action = "None" } })
			expect.deepEqual(take({ kind = "Receiver", id = "Forge" }), { taken = false, intent = { action = "None" } })
		end)

		t.test("an empty source does nothing", function()
			expect.deepEqual(take(at(cell(1)), cell(4)), { taken = false, intent = { action = "None" } })
		end)
	end)

	t.describe("intent", function()
		-- Célula → célula (vazia ou ocupada) = mover (o servidor troca se ocupada).
		t.test("cell to cell moves", function()
			expect.deepEqual(
				DropTarget.intent(state(), cell(1), at(cell(4)), 1),
				{ action = "Move", uid = "blade", cell = 4 }
			)
			expect.deepEqual(
				DropTarget.intent(state(), cell(1), at(cell(3)), 1),
				{ action = "Move", uid = "blade", cell = 3 }
			)
		end)

		-- Soltar no mesmo lugar, dentro da janela sem alvo ou de uma célula vazia: nada.
		t.test("same place, no target or empty source do nothing", function()
			expect.deepEqual(DropTarget.intent(state(), cell(1), at(cell(1)), 1), { action = "None" })
			expect.deepEqual(DropTarget.intent(state(), cell(1), { kind = "None" }, 1), { action = "None" })
			expect.deepEqual(DropTarget.intent(state(), cell(4), at(cell(1)), 1), { action = "None" })
			expect.deepEqual(DropTarget.intent(state(), slot("Helmet"), at(cell(4)), 1), { action = "None" })
		end)

		-- Fora da janela = jogar no chão (de célula ou de slot).
		t.test("ground drops the item", function()
			expect.deepEqual(
				DropTarget.intent(state(), cell(3), { kind = "Ground" }, 1),
				{ action = "Drop", uid = "band" }
			)
			expect.deepEqual(
				DropTarget.intent(state(), slot("Weapon"), { kind = "Ground" }, 1),
				{ action = "Drop", uid = "worn" }
			)
		end)

		-- Célula → slot certo equipa; slot errado e nível baixo são recusados na hora.
		t.test("cell to slot equips or rejects", function()
			expect.deepEqual(
				DropTarget.intent(state(), cell(1), at(slot("Weapon")), 1),
				{ action = "Equip", uid = "blade" }
			)
			expect.deepEqual(
				DropTarget.intent(state(), cell(3), at(slot("Weapon")), 1),
				{ action = "Reject", code = "WrongSlot" }
			)
			expect.deepEqual(
				DropTarget.intent(state(), cell(2), at(slot("Weapon")), 2),
				{ action = "Reject", code = "LevelTooLow" }
			)
			expect.deepEqual(
				DropTarget.intent(state(), cell(2), at(slot("Weapon")), 3),
				{ action = "Equip", uid = "staff" }
			)
		end)

		-- Slot → célula vazia desequipa nela; ocupada por item do mesmo slot = troca (equipa o
		-- da célula); ocupada por outro tipo = recusa.
		t.test("slot to cell unequips, swaps or rejects", function()
			expect.deepEqual(
				DropTarget.intent(state(), slot("Weapon"), at(cell(4)), 1),
				{ action = "Unequip", slot = "Weapon", cell = 4 }
			)
			expect.deepEqual(
				DropTarget.intent(state(), slot("Weapon"), at(cell(1)), 1),
				{ action = "Equip", uid = "blade" }
			)
			expect.deepEqual(
				DropTarget.intent(state(), slot("Weapon"), at(cell(2)), 1),
				{ action = "Reject", code = "LevelTooLow" }
			)
			expect.deepEqual(
				DropTarget.intent(state(), slot("Weapon"), at(cell(3)), 1),
				{ action = "Reject", code = "CellOccupied" }
			)
		end)

		-- Slot → outro slot nunca serve.
		t.test("slot to another slot is rejected", function()
			expect.deepEqual(
				DropTarget.intent(state(), slot("Weapon"), at(slot("Helmet")), 1),
				{ action = "Reject", code = "WrongSlot" }
			)
		end)

		-- A validação é numa cópia: o estado da UI não muda.
		t.test("does not mutate the state", function()
			local s = state()
			DropTarget.intent(s, cell(1), at(slot("Weapon")), 1)
			expect.equal((s.inventory[1] :: any).uid, "blade")
			expect.equal(s.equipment.Weapon.uid, "worn")
		end)
	end)
end
