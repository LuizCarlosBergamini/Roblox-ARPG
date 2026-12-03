--!strict
-- De qual item é o tooltip: hover mostra, clique fixa, Shift compara no hover.
local StarterPlayer = game:GetService("StarterPlayer")
local DropTarget = require(StarterPlayer.StarterPlayerScripts.Client.Domains.Items.DropTarget)
local TooltipFocus = require(StarterPlayer.StarterPlayerScripts.Client.Domains.Items.TooltipFocus)

local CELL_3: DropTarget.Place = { kind = "Cell", cell = 3 }
local CELL_7: DropTarget.Place = { kind = "Cell", cell = 7 }
local WEAPON: DropTarget.Place = { kind = "Slot", slot = "Weapon" }

local function input(hovered: DropTarget.Place?, selected: DropTarget.Place?, dragging: boolean, shift: boolean)
	return { hovered = hovered, selected = selected, dragging = dragging, compareHeld = shift }
end

return function(t: any)
	local expect = t.expect

	t.test("nothing hovered or selected shows no tooltip", function()
		expect.equal(TooltipFocus.resolve(input(nil, nil, false, false)), nil)
		expect.equal(TooltipFocus.resolve(input(nil, nil, false, true)), nil)
	end)

	t.test("hover shows the hovered item without comparison", function()
		expect.deepEqual(TooltipFocus.resolve(input(CELL_3, nil, false, false)), { place = CELL_3, compare = false })
	end)

	t.test("holding Shift compares the hovered item", function()
		expect.deepEqual(TooltipFocus.resolve(input(CELL_3, nil, false, true)), { place = CELL_3, compare = true })
	end)

	-- Hover vence a seleção enquanto o mouse está em cima de outro item.
	t.test("hover over another item wins over the selection", function()
		expect.deepEqual(TooltipFocus.resolve(input(CELL_7, CELL_3, false, false)), { place = CELL_7, compare = false })
	end)

	-- O item selecionado já está fixado: compara mesmo sem Shift.
	t.test("hovering the selected item keeps its comparison", function()
		expect.deepEqual(TooltipFocus.resolve(input(CELL_3, CELL_3, false, false)), { place = CELL_3, compare = true })
	end)

	-- Sem hover (mouse fora, ou celular): o selecionado, sempre com comparação.
	t.test("selection alone always compares", function()
		expect.deepEqual(TooltipFocus.resolve(input(nil, WEAPON, false, false)), { place = WEAPON, compare = true })
	end)

	t.test("dragging ignores hover", function()
		expect.deepEqual(TooltipFocus.resolve(input(CELL_7, CELL_3, true, false)), { place = CELL_3, compare = true })
		expect.equal(TooltipFocus.resolve(input(CELL_7, nil, true, true)), nil)
	end)

	-- Mesmo número em célula e slot são lugares diferentes.
	t.test("samePlace tells cells and slots apart", function()
		expect.truthy(DropTarget.samePlace(CELL_3, { kind = "Cell", cell = 3 }))
		expect.falsy(DropTarget.samePlace(CELL_3, CELL_7))
		expect.falsy(DropTarget.samePlace(CELL_3, WEAPON))
		expect.truthy(DropTarget.samePlace(WEAPON, { kind = "Slot", slot = "Weapon" }))
	end)
end
