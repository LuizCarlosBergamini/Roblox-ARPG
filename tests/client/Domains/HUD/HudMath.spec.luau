--!strict
-- Véu de recarga: encolhe com a fração, do jeito escolhido no Studio (Vertical / Shrink).
local StarterPlayer = game:GetService("StarterPlayer")
local HudMath = require(StarterPlayer.StarterPlayerScripts.Client.Domains.HUD.HudMath)

return function(t: any)
	local expect = t.expect
	local FULL = UDim2.new(1, 12, 1, 20) -- véu que compensa o UIPadding do botão de toque

	t.test("Vertical keeps the width and scales only the height", function()
		local size = HudMath.cooldownSize(FULL, 0.5, "Vertical")
		expect.equal(size.X, FULL.X)
		expect.near(size.Y.Scale, 0.5)
		expect.near(size.Y.Offset, 10)
	end)

	-- Bug: o botão redondo do toque com o véu do PC (só altura) virava uma faixa torta.
	t.test("Shrink scales width and height together, offsets included", function()
		local size = HudMath.cooldownSize(FULL, 0.25, "Shrink")
		expect.near(size.X.Scale, 0.25)
		expect.near(size.X.Offset, 3)
		expect.near(size.Y.Scale, 0.25)
		expect.near(size.Y.Offset, 5)
	end)

	t.test("full and empty fractions give the full size and zero", function()
		expect.equal(HudMath.cooldownSize(FULL, 1, "Shrink"), FULL)
		local empty = HudMath.cooldownSize(FULL, 0, "Shrink")
		expect.near(empty.X.Scale + empty.X.Offset + empty.Y.Scale + empty.Y.Offset, 0)
	end)

	t.test("fractions outside 0..1 are clamped", function()
		expect.equal(HudMath.cooldownSize(FULL, 3, "Vertical"), FULL)
		expect.near(HudMath.cooldownSize(FULL, -1, "Vertical").Y.Offset, 0)
	end)

	t.test("every fill mode is listed for the Studio attribute", function()
		expect.truthy(table.find(HudMath.COOLDOWN_FILLS, "Vertical"))
		expect.truthy(table.find(HudMath.COOLDOWN_FILLS, "Shrink"))
	end)

	-- Sem barra de técnicas (zona segura), vida/energia/XP descem para o lugar dela.
	t.test("bottomOffset accounts for the anchor point", function()
		local position = UDim2.new(0.5, 0, 1, -100)
		local size = UDim2.fromOffset(360, 20)
		expect.near(HudMath.bottomOffset(position, size, 1), -100)
		expect.near(HudMath.bottomOffset(position, size, 0.5), -90)
		expect.near(HudMath.bottomOffset(position, size, 0), -80)
	end)

	t.test("the lowest bar drops exactly to the technique bar's bottom edge", function()
		expect.near(HudMath.dropWithoutBar(-16, { -146, -122, -100 }), 84)
		expect.near(HudMath.dropWithoutBar(-16, { -16 }), 0)
	end)

	t.test("bars never move up, and no bars means no drop", function()
		expect.near(HudMath.dropWithoutBar(-16, { -100, -4 }), 0)
		expect.near(HudMath.dropWithoutBar(-16, {}), 0)
	end)

	t.test("only the PC layout without the technique bar is dropped", function()
		local pc = UDim2.new(0.5, 0, 1, -100)
		local touch = UDim2.fromOffset(196, 66)
		expect.equal(HudMath.layoutPosition(pc, touch, false, true, 84), pc)
		expect.equal(HudMath.layoutPosition(pc, touch, false, false, 84), UDim2.new(0.5, 0, 1, -16))
		-- No toque a barra também não aparece, mas a posição é a do toque.
		expect.equal(HudMath.layoutPosition(pc, touch, true, false, 84), touch)
	end)
end
