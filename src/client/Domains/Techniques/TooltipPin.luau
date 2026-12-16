--!strict
-- De qual cartão/técnica é o tooltip dos painéis (lógica pura):
--   • PC: passar o mouse mostra; clicar fixa (some ao clicar de novo);
--   • toque: não existe hover, tocar fixa e tocar de novo solta;
--   • o mouse em cima de outro item vence o fixado enquanto está lá;
--   • o painel se redesenha e apaga os cartões: o estado guarda só ids, e `prune` solta o que
--     sumiu, para o tooltip nunca apontar para um cartão destruído.
export type State = { hovered: string?, pinned: string? }

local TooltipPin = {}

function TooltipPin.new(): State
	return { hovered = nil, pinned = nil }
end

function TooltipPin.resolve(state: State): string?
	return state.hovered or state.pinned
end

function TooltipPin.hover(state: State, id: string?): State
	return { hovered = id, pinned = state.pinned }
end

-- Sair de `id` só limpa o hover se ainda era ele (o MouseLeave do antigo chega depois do Enter do novo).
function TooltipPin.leave(state: State, id: string): State
	if state.hovered ~= id then
		return state
	end
	return { hovered = nil, pinned = state.pinned }
end

function TooltipPin.toggle(state: State, id: string): State
	return { hovered = state.hovered, pinned = if state.pinned == id then nil else id }
end

-- `exists[id]` = o cartão ainda está na tela depois do redesenho.
function TooltipPin.prune(state: State, exists: { [string]: boolean }): State
	local hovered, pinned = state.hovered, state.pinned
	return {
		hovered = if hovered and exists[hovered] then hovered else nil,
		pinned = if pinned and exists[pinned] then pinned else nil,
	}
end

return TooltipPin
