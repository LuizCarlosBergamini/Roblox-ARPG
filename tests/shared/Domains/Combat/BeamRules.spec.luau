--!strict
-- Feixe: leque de direções, giro (espiral), faixa de acerto, parede e acerto único.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local BeamRules = require(ReplicatedStorage.Shared.Domains.Combat.BeamRules)

local EAST = Vector3.new(1, 0, 0)

local function target(id: number, x: number, z: number): BeamRules.Target
	return { id = id, position = Vector3.new(x, 0, z), radius = 1 }
end

return function(t: any)
	local expect = t.expect

	t.describe("directions", function()
		-- Um feixe: a própria mira.
		t.test("one beam points along the aim", function()
			local dirs = BeamRules.directions(EAST, 1, 20)
			expect.equal(#dirs, 1)
			expect.near(dirs[1].X, 1)
		end)

		-- Três feixes: centro na mira, laterais simétricos a ±spread.
		t.test("three beams fan symmetrically around the aim", function()
			local dirs = BeamRules.directions(EAST, 3, 90)
			expect.equal(#dirs, 3)
			expect.near(dirs[2].X, 1)
			expect.near(math.abs(dirs[1].Z), 1)
			expect.near(dirs[1].Z, -dirs[3].Z)
		end)

		-- Contagem inválida vira 1.
		t.test("a count below one becomes one beam", function()
			expect.equal(#BeamRules.directions(EAST, 0, 10), 1)
		end)
	end)

	t.describe("sweepDirection", function()
		-- Sem giro, a direção não muda.
		t.test("zero sweep keeps the base direction", function()
			expect.near(BeamRules.sweepDirection(EAST, 0.2, 0.4, 0).X, 1)
		end)

		-- Metade da janela de um giro de 180°: 90°.
		t.test("half the window of a 180 degree sweep is a quarter turn", function()
			local dir = BeamRules.sweepDirection(EAST, 0.2, 0.4, 180)
			expect.near(dir.X, 0, 1e-5)
			expect.near(math.abs(dir.Z), 1, 1e-5)
		end)

		-- Depois do fim, fica na ponta do giro.
		t.test("after the window it stays at the end of the sweep", function()
			local dir = BeamRules.sweepDirection(EAST, 5, 0.4, 180)
			expect.near(dir.X, -1, 1e-5)
		end)
	end)

	t.describe("widthAt", function()
		t.test("goes from the first width to the last over the window and stays there", function()
			expect.near(BeamRules.widthAt(3, 6, 0, 0.4), 3)
			expect.near(BeamRules.widthAt(3, 6, 0.2, 0.4), 4.5)
			expect.near(BeamRules.widthAt(3, 6, 0.4, 0.4), 6)
			expect.near(BeamRules.widthAt(3, 6, 9, 0.4), 6)
			expect.near(BeamRules.widthAt(3, 6, -1, 0.4), 3)
		end)
		t.test("equal widths never change; a zero window is already at the end; never negative", function()
			expect.near(BeamRules.widthAt(3, 3, 0.2, 0.4), 3)
			expect.near(BeamRules.widthAt(3, 6, 0, 0), 6)
			expect.near(BeamRules.widthAt(3, -6, 0.4, 0.4), 0)
		end)
	end)

	t.describe("hitsAt", function()
		local function beam(widthEnd: number, sweepDegrees: number?): BeamRules.Beam
			return {
				origin = Vector3.zero,
				direction = EAST,
				length = 50,
				width = 3,
				widthEnd = widthEnd,
				duration = 0.4,
				sweepDegrees = sweepDegrees or 0,
			}
		end

		-- Meia largura 1,5 → 3; com o raio 1 do alvo, alcança o lado de 2,5 a 4 studs.
		t.test("a target at the side is reached only late in the window, and once", function()
			local hit = {}
			local targets = { target(1, 40, 0), target(2, 40, 3.5), target(3, 40, 4.1) }
			expect.deepEqual(BeamRules.hitsAt(beam(6), 0, targets, nil, hit), { 1 })
			expect.deepEqual(BeamRules.hitsAt(beam(6), 0.2, targets, nil, hit), {})
			expect.deepEqual(BeamRules.hitsAt(beam(6), 0.3, targets, nil, hit), { 2 })
			expect.deepEqual(BeamRules.hitsAt(beam(6), 0.4, targets, nil, hit), {})
		end)
		t.test("a beam that does not widen never reaches it", function()
			expect.deepEqual(BeamRules.hitsAt(beam(3), 0.4, { target(1, 40, 3.5) }, nil, {}), {})
		end)
		-- Espiral + largura que cresce: no meio da volta de 180° o feixe aponta para ±Z, já com 4,5.
		t.test("widens while it sweeps", function()
			local side = BeamRules.sweepDirection(EAST, 0.2, 0.4, 180) * 40
			local targets = { target(1, side.X + 3.2, side.Z) }
			expect.deepEqual(BeamRules.hitsAt(beam(3, 180), 0.2, targets, nil, {}), {})
			expect.deepEqual(BeamRules.hitsAt(beam(6, 180), 0.2, targets, nil, {}), { 1 })
		end)
		t.test("a wall still cuts it", function()
			expect.deepEqual(BeamRules.hitsAt(beam(6), 0.4, { target(1, 40, 0) }, 10, {}), {})
		end)
	end)

	t.describe("hits", function()
		-- Dentro da faixa acerta; fora dela, não; atrás da origem, não.
		t.test("hits targets inside the strip only", function()
			local hit = {}
			local ids = BeamRules.hits(Vector3.zero, EAST, 50, 2, {
				target(1, 20, 1.9), -- borda: meia largura 1 + raio 1
				target(2, 20, 2.5),
				target(3, -5, 0),
			}, nil, hit)
			expect.deepEqual(ids, { 1 })
		end)

		-- Além do comprimento, não acerta.
		t.test("targets beyond the length are missed", function()
			expect.deepEqual(BeamRules.hits(Vector3.zero, EAST, 10, 2, { target(1, 15, 0) }, nil, {}), {})
		end)

		-- Parede corta o feixe.
		t.test("a wall cuts the beam short", function()
			local targets = { target(1, 5, 0), target(2, 30, 0) }
			expect.deepEqual(BeamRules.hits(Vector3.zero, EAST, 50, 2, targets, 10, {}), { 1 })
		end)

		-- Cada alvo é acertado uma vez por disparo, mesmo em várias checagens.
		t.test("a target is hit once per firing", function()
			local hit = {}
			local targets = { target(1, 5, 0) }
			expect.deepEqual(BeamRules.hits(Vector3.zero, EAST, 50, 2, targets, nil, hit), { 1 })
			expect.deepEqual(BeamRules.hits(Vector3.zero, EAST, 50, 2, targets, nil, hit), {})
		end)
	end)
end
