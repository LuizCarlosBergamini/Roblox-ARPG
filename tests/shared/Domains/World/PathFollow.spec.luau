--!strict
-- Seguir caminho sem Humanoid e quando recalcular.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PathFollow = require(ReplicatedStorage.Shared.Domains.World.PathFollow)

local function v(x: number, z: number): Vector3
	return Vector3.new(x, 0, z)
end

return function(t: any)
	local expect = t.expect
	local WAYPOINTS = { v(0, 0), v(10, 0), v(10, 10) }

	t.describe("advance", function()
		-- Pula todos os pontos já alcançados de uma vez (borda incluída).
		t.test("skips every reached waypoint, edge included", function()
			expect.equal(PathFollow.advance(WAYPOINTS, 1, v(0, 0), 2), 2)
			expect.equal(PathFollow.advance({ v(0, 0), v(1, 0), v(10, 0) }, 1, v(0.5, 0), 2), 3)
			expect.equal(PathFollow.advance(WAYPOINTS, 2, v(8, 0), 2), 3)
			expect.equal(PathFollow.advance(WAYPOINTS, 2, v(7.9, 0), 2), 2)
		end)

		-- Fim do caminho = #waypoints + 1; lista vazia já começa no fim.
		t.test("returns count + 1 at the end and for an empty list", function()
			expect.equal(PathFollow.advance(WAYPOINTS, 3, v(10, 9), 2), 4)
			expect.equal(PathFollow.advance({}, 1, v(0, 0), 2), 1)
		end)

		-- Índice inválido (0) é tratado como 1; altura não conta.
		t.test("clamps index to 1 and ignores height", function()
			expect.equal(PathFollow.advance(WAYPOINTS, 0, Vector3.new(50, 50, 50), 2), 1)
			expect.equal(PathFollow.advance(WAYPOINTS, 1, Vector3.new(0, 40, 0), 2), 2)
		end)
	end)

	t.describe("usesPath", function()
		-- Bug: voltando para casa, o monstro ficava preso contra uma parede de frente.
		t.test("returning home uses a path only when a wall is in the way", function()
			expect.truthy(PathFollow.usesPath("ReturnHome", false))
			expect.falsy(PathFollow.usesPath("ReturnHome", true))
		end)

		t.test("chasing without sight always uses a path, other actions never do", function()
			expect.truthy(PathFollow.usesPath("PathTo", false))
			expect.truthy(PathFollow.usesPath("PathTo", true))
			for _, kind in { "Idle", "MoveTo", "Hold", "BeginWindup", "Strike" } do
				expect.falsy(PathFollow.usesPath(kind, false))
			end
		end)
	end)

	t.describe("needsRepath", function()
		-- Nunca antes do intervalo, nem quando o caminho falhou (sem enxurrada de pedidos).
		t.test("never before the interval, even without a path", function()
			expect.falsy(PathFollow.needsRepath(false, true, 10, 10.5, 1, nil, v(0, 0), 2))
			expect.truthy(PathFollow.needsRepath(false, true, 10, 11, 1, nil, v(0, 0), 2))
		end)

		-- Primeira vez (computedAt = -inf): calcula já.
		t.test("first request computes immediately", function()
			expect.truthy(PathFollow.needsRepath(false, false, -math.huge, 0, 1, nil, v(0, 0), 2))
		end)

		-- Com caminho em andamento: só se o alvo andou mais que `reach`.
		t.test("with an active path only when the goal moved beyond reach", function()
			expect.falsy(PathFollow.needsRepath(true, false, 0, 5, 1, v(0, 0), v(2, 0), 2))
			expect.truthy(PathFollow.needsRepath(true, false, 0, 5, 1, v(0, 0), v(2.01, 0), 2))
		end)

		-- Caminho acabado: recalcula depois do intervalo.
		t.test("finished path recomputes after the interval", function()
			expect.truthy(PathFollow.needsRepath(true, true, 0, 1, 1, v(0, 0), v(0, 0), 2))
		end)
	end)
end
