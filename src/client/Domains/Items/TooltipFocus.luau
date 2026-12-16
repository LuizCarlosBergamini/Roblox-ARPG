--!strict
-- De qual item é o tooltip do inventário (lógica pura):
--   • passar o mouse por um item mostra o tooltip dele; a comparação com o equipado no mesmo
--     slot só aparece segurando Shift (`compareHeld`);
--   • clicar/tocar fixa (seleção): sem mouse em cima de outro item, o tooltip é o do selecionado,
--     sempre com a comparação (no celular não existe hover nem Shift);
--   • com a forja aberta (`pinCompare = false`) clicar um item o põe na forja: a seleção não fixa a
--     comparação; ela só aparece segurando Shift (PC) ou com toque longo no item (celular);
--   • arrastando, o hover é ignorado.
-- `hovered` só deve vir preenchido se há item naquele lugar (o chamador confere).
local DropTarget = require(script.Parent.DropTarget)

type Place = DropTarget.Place

export type Input = {
	hovered: Place?,
	selected: Place?,
	dragging: boolean,
	compareHeld: boolean, -- Shift apertado ou toque longo em andamento
	pinCompare: boolean, -- o item selecionado mostra a comparação sem precisar segurar nada
}

export type Focus = { place: Place, compare: boolean }

local TooltipFocus = {}

function TooltipFocus.resolve(input: Input): Focus?
	local hovered, selected = input.hovered, input.selected
	if hovered and not input.dragging then
		local isSelected = selected ~= nil and DropTarget.samePlace(hovered, selected)
		return { place = hovered, compare = (isSelected and input.pinCompare) or input.compareHeld }
	end
	if selected then
		return { place = selected, compare = input.pinCompare or input.compareHeld }
	end
	return nil
end

-- A comparação por segurar está ligada? Shift apertado (PC) ou um toque longo em andamento: o dedo
-- que disparou o toque longo ainda está no item e não virou arrastar. Derivado do estado do toque a
-- cada desenho (nunca guardado), para um arrastar depois do toque longo desligá-la na hora e nada
-- ficar preso depois de soltar.
function TooltipFocus.compareActive(shiftDown: boolean, press: { longPressed: boolean, dragging: boolean }?): boolean
	return shiftDown or (press ~= nil and press.longPressed and not press.dragging)
end

-- Toque longo: o dedo ficou parado `threshold` segundos num item, sem virar arrastar e sem já ter
-- disparado. `elapsed` vem de quem chama (relógio injetado).
function TooltipFocus.longPressDue(elapsed: number, threshold: number, dragging: boolean, fired: boolean): boolean
	return not dragging and not fired and elapsed >= threshold
end

return TooltipFocus
