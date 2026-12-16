--!strict
-- De qual cartão/técnica é o tooltip dos painéis (lógica pura):
--   • PC: passar o mouse mostra; clicar fixa (some ao clicar de novo);
--   • toque: não existe hover; segurar o dedo no cartão (`hold`) mostra enquanto segura e soltar
--     (`release`) esconde. Tocar rápido não mostra nada: o tooltip nunca cobre botões nem fica preso;
--   • o mouse em cima de outro item vence o fixado/segurado enquanto está lá;
--   • o painel se redesenha e apaga os cartões: o estado guarda só ids, e `prune` solta o que
--     sumiu, para o tooltip nunca apontar para um cartão destruído.
export type State = { hovered: string?, pinned: string?, held: string? }

local TooltipPin = {}

function TooltipPin.new(): State
	return { hovered = nil, pinned = nil, held = nil }
end

function TooltipPin.resolve(state: State): string?
	return state.hovered or state.held or state.pinned
end

function TooltipPin.hover(state: State, id: string?): State
	return { hovered = id, pinned = state.pinned, held = state.held }
end

-- Sair de `id` só limpa o hover se ainda era ele (o MouseLeave do antigo chega depois do Enter do novo).
function TooltipPin.leave(state: State, id: string): State
	if state.hovered ~= id then
		return state
	end
	return { hovered = nil, pinned = state.pinned, held = state.held }
end

function TooltipPin.toggle(state: State, id: string): State
	return { hovered = state.hovered, pinned = if state.pinned == id then nil else id, held = state.held }
end

-- Dedo segurando o cartão `id` (toque longo) / dedo solto.
function TooltipPin.hold(state: State, id: string): State
	return { hovered = state.hovered, pinned = state.pinned, held = id }
end

function TooltipPin.release(state: State): State
	return { hovered = state.hovered, pinned = state.pinned, held = nil }
end

-- O dedo ficou `elapsed` s no cartão, andando `moved` px: mostra? (borda incluída nos dois limites;
-- passar da tolerância é rolagem da lista, não toque longo.)
function TooltipPin.holdDue(elapsed: number, threshold: number, moved: number, tolerance: number): boolean
	return elapsed >= threshold and moved <= tolerance
end

-- `exists[id]` = o cartão ainda está na tela depois do redesenho.
function TooltipPin.prune(state: State, exists: { [string]: boolean }): State
	local hovered, pinned, held = state.hovered, state.pinned, state.held
	return {
		hovered = if hovered and exists[hovered] then hovered else nil,
		pinned = if pinned and exists[pinned] then pinned else nil,
		held = if held and exists[held] then held else nil,
	}
end

return TooltipPin
