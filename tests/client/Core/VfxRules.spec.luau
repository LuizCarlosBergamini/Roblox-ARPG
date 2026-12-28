--!strict
-- Efeitos pintados: degraus do traço, estágio que falta, nível de detalhe e teto do pool.
local StarterPlayer = game:GetService("StarterPlayer")
local VfxRules = require(StarterPlayer.StarterPlayerScripts.Client.Core.VfxRules)

return function(t: any)
	local expect = t.expect
	local KEYS: { VfxRules.Key } = {
		{ at = 1, stage = 1, alpha = 1, white = 0.8 },
		{ at = 3, stage = 2, alpha = 1, white = 0 },
		{ at = 7, stage = 0, alpha = 0, white = 0 },
	}

	t.test("a stroke is hidden before its first key and after its last", function()
		expect.equal(VfxRules.strokeAt(KEYS, 0.99).stage, 0)
		expect.equal(VfxRules.strokeAt(KEYS, -5).stage, 0)
		expect.equal(VfxRules.strokeAt(KEYS, 7).stage, 0)
		expect.equal(VfxRules.strokeAt(KEYS, 100).stage, 0)
		expect.equal(VfxRules.strokeAt({}, 1).stage, 0)
	end)

	t.test("a stroke holds each key until exactly the next one", function()
		expect.equal(VfxRules.strokeAt(KEYS, 1).stage, 1)
		expect.equal(VfxRules.strokeAt(KEYS, 2.99).stage, 1)
		expect.equal(VfxRules.strokeAt(KEYS, 3).stage, 2)
		expect.equal(VfxRules.endsAt(KEYS), 7)
		expect.equal(VfxRules.endsAt({}), 0)
	end)

	t.test("a missing stage falls to the next more worn one, then to the most worn left", function()
		expect.equal(VfxRules.nearestStage({ [1] = true, [2] = true, [3] = true }, 2), 2)
		expect.equal(VfxRules.nearestStage({ [2] = true, [3] = true }, 1), 2)
		expect.equal(VfxRules.nearestStage({ [2] = true }, 3), 2)
		expect.equal(VfxRules.nearestStage({}, 1), nil)
	end)

	t.test("easeOut is clamped and a zero duration is already done", function()
		expect.equal(VfxRules.easeOut(-1, 5, 3), 0)
		expect.equal(VfxRules.easeOut(5, 5, 3), 1)
		expect.equal(VfxRules.easeOut(50, 5, 3), 1)
		expect.equal(VfxRules.easeOut(0, 0, 3), 1)
		expect.truthy(VfxRules.easeOut(1, 5, 3) > 0.2)
	end)

	t.test("touch or low graphics gets the reduced effect; automatic quality does not", function()
		expect.equal(VfxRules.detail(false, 0), "Full")
		expect.equal(VfxRules.detail(false, VfxRules.LOW_QUALITY), "Reduced")
		expect.equal(VfxRules.detail(false, VfxRules.LOW_QUALITY + 1), "Full")
		expect.equal(VfxRules.detail(true, 21), "Reduced")
	end)

	t.test("a full pool gives up the oldest effect, and only when full", function()
		expect.equal(VfxRules.recycleIndex({}, 2), nil)
		expect.equal(VfxRules.recycleIndex({ 5 }, 2), nil)
		expect.equal(VfxRules.recycleIndex({ 5, 3 }, 2), 2)
		expect.equal(VfxRules.recycleIndex({ 5, 7, 9 }, 2), 1)
		expect.equal(VfxRules.recycleIndex({}, 0), nil) -- teto inválido ainda deixa um efeito
	end)

	t.test("rows become frozen keys and missing numbers count as zero", function()
		local list = VfxRules.keys({ { 0, 1, 1, 0.8 }, { 4, 0 } })
		expect.equal(#list, 2)
		expect.equal(list[1].white, 0.8)
		expect.equal(list[2].alpha, 0)
		expect.truthy(table.isfrozen(list) and table.isfrozen(list[1]))
		expect.equal(#VfxRules.keys({}), 0)
	end)

	t.test("a looped stroke repeats its keys and stays hidden before it starts", function()
		local list = VfxRules.keys({ { 0, 1, 1 }, { 2, 2, 1 } })
		expect.equal(VfxRules.loopAt(list, 1, 4).stage, 1)
		expect.equal(VfxRules.loopAt(list, 3, 4).stage, 2)
		expect.equal(VfxRules.loopAt(list, 4, 4).stage, 1)
		expect.equal(VfxRules.loopAt(list, -1, 4).stage, 0)
		expect.equal(VfxRules.loopAt(list, 9, 0).stage, 2) -- período inválido não divide por zero
	end)

	t.test("a cycle restarts at the period and the phase shifts it", function()
		expect.near(VfxRules.cycle(0, 10, 0), 0, 1e-6)
		expect.near(VfxRules.cycle(5, 10, 0), 0.5, 1e-6)
		expect.near(VfxRules.cycle(10, 10, 0), 0, 1e-6)
		expect.near(VfxRules.cycle(5, 10, 0.75), 0.25, 1e-6)
		expect.equal(VfxRules.cycle(5, 0, 0.5), 0)
	end)

	t.test("a strip runs along the direction and turns its face to the camera", function()
		for _, toCamera in { Vector3.new(0, 1, 0), Vector3.new(3, 4, 1), Vector3.new(0, 0, 5) } do
			local direction = Vector3.new(0, 0, 2)
			local cframe = VfxRules.stripFacing(Vector3.new(1, 2, 3), direction, toCamera)
			expect.near((cframe.ZVector - direction.Unit).Magnitude, 0, 1e-5)
			expect.near((cframe.Position - Vector3.new(1, 2, 3)).Magnitude, 0, 1e-5)
			expect.near(cframe.XVector:Cross(cframe.YVector):Dot(cframe.ZVector), 1, 1e-5)
			-- a face (eixo X) fica no plano da direção com a câmera; o lado (Y), perpendicular a ele
			expect.near(cframe.YVector:Dot(toCamera), 0, 1e-5)
		end
		local up = VfxRules.stripFacing(Vector3.zero, Vector3.yAxis, Vector3.yAxis)
		expect.near(up.ZVector.Y, 1, 1e-5) -- reta para cima com a câmera em cima: ainda é um CFrame válido
	end)
end
