--!strict
-- Posição dos tooltips (selecionado + equipado lado a lado) em volta da célula.
local StarterPlayer = game:GetService("StarterPlayer")
local TooltipLayout = require(StarterPlayer.StarterPlayerScripts.Client.Domains.Items.TooltipLayout)

local SCREEN = Vector2.new(1000, 600)
local TIP = Vector2.new(200, 150)

local function anchor(x: number, y: number): TooltipLayout.Rect
	return { position = Vector2.new(x, y), size = Vector2.new(50, 50) }
end

return function(t: any)
	local expect = t.expect

	-- Compacto só encaixado ao lado da forja e numa janela estreita (a borda exata não é estreita).
	-- Bug: no celular o tooltip do item tocado cobria os botões da forja.
	t.test("the inventory is compact only when docked in a narrow window", function()
		expect.truthy(TooltipLayout.isCompact(true, 357, 440))
		expect.falsy(TooltipLayout.isCompact(true, 440, 440))
		expect.falsy(TooltipLayout.isCompact(true, 665, 440))
		expect.falsy(TooltipLayout.isCompact(false, 357, 440))
	end)

	-- Cabe à direita: começa depois da célula + gap, painéis em fila.
	t.test("places panels in a row to the right when they fit", function()
		local positions = TooltipLayout.place(anchor(100, 100), { TIP, TIP }, SCREEN, 8)
		expect.deepEqual(positions, { Vector2.new(158, 100), Vector2.new(366, 100) })
	end)

	-- Não cabe à direita: vai para a esquerda, terminando antes da célula.
	t.test("flips to the left when the right side is too small", function()
		local positions = TooltipLayout.place(anchor(800, 100), { TIP, TIP }, SCREEN, 8)
		expect.deepEqual(positions, { Vector2.new(384, 100), Vector2.new(592, 100) })
	end)

	-- Não cabe em nenhum lado: encosta na borda direita (ou na esquerda se nem a tela cabe).
	t.test("clamps to the screen when neither side fits", function()
		local positions = TooltipLayout.place(anchor(300, 100), { TIP, TIP }, Vector2.new(600, 600), 8)
		expect.deepEqual(positions[1], Vector2.new(192, 100))
		local tiny = TooltipLayout.place(anchor(10, 0), { TIP, TIP }, Vector2.new(100, 600), 8)
		expect.equal(tiny[1].X, 0)
	end)

	-- Na vertical fica dentro da tela pelo painel mais alto.
	t.test("clamps vertically using the tallest panel", function()
		local positions = TooltipLayout.place(anchor(100, 550), { TIP, Vector2.new(200, 300) }, SCREEN, 8)
		expect.equal(positions[1].Y, 300)
		expect.equal(positions[2].Y, 300)
		expect.equal(TooltipLayout.place(anchor(100, -20), { TIP }, SCREEN, 8)[1].Y, 0)
	end)

	-- Um painel só (nada equipado no slot) e lista vazia.
	t.test("single panel and empty list", function()
		expect.deepEqual(TooltipLayout.place(anchor(100, 100), { TIP }, SCREEN, 8), { Vector2.new(158, 100) })
		expect.deepEqual(TooltipLayout.place(anchor(100, 100), {}, SCREEN, 8), {})
	end)
end
