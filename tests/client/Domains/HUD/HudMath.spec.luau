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
end
