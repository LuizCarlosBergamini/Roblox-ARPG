--!strict
-- Onde desenhar o tooltip do item selecionado e o do item equipado (comparação lado a lado,
-- decisão Q18). Conta pura em pixels de tela: os painéis ficam em fila à direita da célula; se
-- não couberem, à esquerda; se nem assim, encostados na borda. Na vertical, alinhados ao topo
-- da célula e presos dentro da tela.
local TooltipLayout = {}

-- Inventário encaixado ao lado da forja numa tela estreita (celular): some a coluna de atributos,
-- a mochila ocupa o espaço e não há tooltip (ele cobriria os botões da forja, que já mostra o item).
function TooltipLayout.isCompact(docked: boolean, windowWidth: number, compactWidth: number): boolean
	return docked and windowWidth < compactWidth
end

export type Rect = { position: Vector2, size: Vector2 }

-- `sizes`: tamanho de cada painel, na ordem em que aparecem (selecionado, depois equipado).
-- Devolve a posição (canto superior esquerdo) de cada um.
function TooltipLayout.place(anchor: Rect, sizes: { Vector2 }, screen: Vector2, gap: number): { Vector2 }
	local total = 0
	local tallest = 0
	for index, size in sizes do
		total += size.X + (if index > 1 then gap else 0)
		tallest = math.max(tallest, size.Y)
	end

	local right = anchor.position.X + anchor.size.X + gap
	local left = anchor.position.X - gap - total
	local x: number
	if right + total <= screen.X then
		x = right
	elseif left >= 0 then
		x = left
	else
		x = math.max(0, screen.X - total)
	end
	local y = math.clamp(anchor.position.Y, 0, math.max(0, screen.Y - tallest))

	local positions: { Vector2 } = {}
	for _, size in sizes do
		table.insert(positions, Vector2.new(x, y))
		x += size.X + gap
	end
	return positions
end

return TooltipLayout
