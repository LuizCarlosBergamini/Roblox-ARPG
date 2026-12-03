--!strict
-- De qual item é o tooltip do inventário (lógica pura):
--   • passar o mouse por um item mostra o tooltip dele; a comparação com o equipado no mesmo
--     slot só aparece segurando Shift (`compareHeld`);
--   • clicar/tocar fixa (seleção): sem mouse em cima de outro item, o tooltip é o do selecionado,
--     sempre com a comparação (no celular não existe hover nem Shift);
--   • arrastando, o hover é ignorado.
-- `hovered` só deve vir preenchido se há item naquele lugar (o chamador confere).
local DropTarget = require(script.Parent.DropTarget)

type Place = DropTarget.Place

export type Input = {
	hovered: Place?,
	selected: Place?,
	dragging: boolean,
	compareHeld: boolean,
}

export type Focus = { place: Place, compare: boolean }

local TooltipFocus = {}

function TooltipFocus.resolve(input: Input): Focus?
	local hovered, selected = input.hovered, input.selected
	if hovered and not input.dragging then
		local isSelected = selected ~= nil and DropTarget.samePlace(hovered, selected)
		return { place = hovered, compare = isSelected or input.compareHeld }
	end
	if selected then
		return { place = selected, compare = true }
	end
	return nil
end

return TooltipFocus
