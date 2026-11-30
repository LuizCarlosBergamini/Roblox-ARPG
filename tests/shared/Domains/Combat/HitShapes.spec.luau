--!strict
-- Geometria de acerto (no plano XZ).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HitShapes = require(ReplicatedStorage.Shared.Domains.Combat.HitShapes)

return function(t: any)
	local expect = t.expect

	t.describe("inSphere", function()
		-- Borda conta como acerto; logo fora erra.
		t.test("the edge counts, just outside misses", function()
			expect.truthy(HitShapes.inSphere(Vector3.zero, 5, Vector3.new(5, 0, 0)))
			expect.falsy(HitShapes.inSphere(Vector3.zero, 5, Vector3.new(5.01, 0, 0)))
		end)

		-- O raio do alvo soma.
		t.test("the target's own radius is added", function()
			expect.truthy(HitShapes.inSphere(Vector3.zero, 5, Vector3.new(6.5, 0, 0), 1.5))
		end)

		-- Altura é ignorada (jogo visto de cima).
		t.test("height is ignored", function()
			expect.truthy(HitShapes.inSphere(Vector3.zero, 5, Vector3.new(3, 40, 0)))
		end)
	end)

	t.describe("inSegment", function()
		local A, B = Vector3.zero, Vector3.new(10, 0, 0)

		-- Ao lado do meio da faixa: borda (meia-largura + raio do alvo) incluída.
		t.test("the side edge counts, just outside misses", function()
			expect.truthy(HitShapes.inSegment(A, B, 2, Vector3.new(5, 0, 2)))
			expect.falsy(HitShapes.inSegment(A, B, 2, Vector3.new(5, 0, 2.01)))
			expect.truthy(HitShapes.inSegment(A, B, 2, Vector3.new(5, 0, 3), 1))
		end)

		-- Pontas arredondadas: além do fim conta a distância até a ponta.
		t.test("the ends are rounded", function()
			expect.truthy(HitShapes.inSegment(A, B, 2, Vector3.new(12, 0, 0)))
			expect.falsy(HitShapes.inSegment(A, B, 2, Vector3.new(11.5, 0, 1.5)))
			expect.falsy(HitShapes.inSegment(A, B, 2, Vector3.new(-2.01, 0, 0)))
		end)

		-- Comprimento zero vira um círculo; altura é ignorada.
		t.test("a zero-length segment is a circle and height is ignored", function()
			expect.truthy(HitShapes.inSegment(A, A, 2, Vector3.new(0, 30, 2)))
			expect.falsy(HitShapes.inSegment(A, A, 2, Vector3.new(0, 0, 2.01)))
		end)
	end)

	t.describe("segmentHitsSphere", function()
		-- Segmento que atravessa: fração do primeiro contato.
		t.test("a passing segment returns the first contact fraction", function()
			local t0 = HitShapes.segmentHitsSphere(Vector3.new(-10, 0, 0), Vector3.new(10, 0, 0), Vector3.zero, 2)
			expect.near(t0 :: number, 0.4)
		end)

		-- Segmento que só encosta (tangente).
		t.test("a tangent segment touches", function()
			expect.truthy(HitShapes.segmentHitsSphere(Vector3.new(-10, 0, 2), Vector3.new(10, 0, 2), Vector3.zero, 2))
		end)

		-- Segmento que passa longe, ou que para antes.
		t.test("a missing or short segment returns nil", function()
			expect.equal(
				HitShapes.segmentHitsSphere(Vector3.new(-10, 0, 3), Vector3.new(10, 0, 3), Vector3.zero, 2),
				nil
			)
			expect.equal(
				HitShapes.segmentHitsSphere(Vector3.new(-10, 0, 0), Vector3.new(-5, 0, 0), Vector3.zero, 2),
				nil
			)
		end)

		-- Começando dentro: contato imediato.
		t.test("starting inside returns 0", function()
			expect.equal(HitShapes.segmentHitsSphere(Vector3.new(1, 0, 0), Vector3.new(10, 0, 0), Vector3.zero, 2), 0)
		end)

		-- Segmento de comprimento zero fora da esfera não acerta.
		t.test("a zero-length segment outside misses", function()
			expect.equal(HitShapes.segmentHitsSphere(Vector3.new(5, 0, 0), Vector3.new(5, 0, 0), Vector3.zero, 2), nil)
		end)
	end)
end
