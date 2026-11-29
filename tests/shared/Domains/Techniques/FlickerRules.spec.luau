--!strict
-- Passo Relâmpago: alvo mais perto da mira no alcance, alvos distintos e posição atrás.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local FlickerRules = require(ReplicatedStorage.Shared.Domains.Techniques.FlickerRules)

local function target(id: number, x: number, z: number): FlickerRules.Target
	return { id = id, position = Vector3.new(x, 0, z), radius = 1 }
end

return function(t: any)
	local expect = t.expect

	-- O mais perto da MIRA (não do jogador) vence.
	t.test("picks the target nearest to the aim point, not to the caster", function()
		local picked = FlickerRules.pickTargets(Vector3.new(20, 0, 0), Vector3.zero, {
			target(1, 5, 0),
			target(2, 18, 0),
		}, 30, 1)
		expect.equal(#picked, 1)
		expect.equal(picked[1].id, 2)
	end)

	-- Fora do alcance não conta; sem ninguém = lista vazia (técnica recusada).
	t.test("targets out of range are ignored and none in range is empty", function()
		local picked = FlickerRules.pickTargets(Vector3.new(50, 0, 0), Vector3.zero, { target(1, 40, 0) }, 30, 1)
		expect.deepEqual(picked, {})
		expect.deepEqual(FlickerRules.pickTargets(Vector3.zero, Vector3.zero, {}, 30, 1), {})
	end)

	-- A borda do alvo dentro do alcance conta (alcance 30, alvo em 31 com raio 1).
	t.test("the target edge within range counts", function()
		local picked = FlickerRules.pickTargets(Vector3.zero, Vector3.zero, { target(1, 31, 0) }, 30, 1)
		expect.equal(#picked, 1)
	end)

	-- Clones pegam alvos distintos, na ordem de proximidade da mira.
	t.test("several picks are distinct while targets last", function()
		local picked = FlickerRules.pickTargets(Vector3.zero, Vector3.zero, {
			target(1, 10, 0),
			target(2, 3, 0),
			target(3, 6, 0),
		}, 30, 3)
		expect.equal(picked[1].id, 2)
		expect.equal(picked[2].id, 3)
		expect.equal(picked[3].id, 1)
	end)

	-- Menos alvos que clones: repete desde o mais perto.
	t.test("fewer targets than picks wraps around", function()
		local picked = FlickerRules.pickTargets(Vector3.zero, Vector3.zero, { target(1, 4, 0), target(2, 8, 0) }, 30, 3)
		expect.equal(picked[3].id, 1)
	end)

	-- Atrás do alvo, visto do lançador, na altura do lançador.
	t.test("behindPosition is past the target on the caster's line", function()
		local spot = FlickerRules.behindPosition(Vector3.new(0, 3, 0), Vector3.new(10, 0, 0), 3, Vector3.zAxis)
		expect.near(spot.X, 13)
		expect.near(spot.Y, 3)
		expect.near(spot.Z, 0)
	end)

	-- Lançador em cima do alvo: usa a direção reserva.
	t.test("behindPosition falls back when the caster is on the target", function()
		local spot = FlickerRules.behindPosition(Vector3.new(5, 0, 5), Vector3.new(5, 0, 5), 2, Vector3.new(0, 0, -1))
		expect.near(spot.Z, 3)
	end)

	-- Bug: reaparecer atrás de um alvo cercado de outros monstros punha o personagem dentro de
	-- um corpo e a física o arremessava. O servidor testa estes pontos em ordem.
	t.test("landingCandidates start behind the target and keep the offset", function()
		local from = Vector3.new(0, 3, 0)
		local targetPos = Vector3.new(10, 0, 0)
		local candidates = FlickerRules.landingCandidates(from, targetPos, 3, Vector3.zAxis)
		expect.equal(#candidates, #FlickerRules.LANDING_ANGLES)
		local behind = FlickerRules.behindPosition(from, targetPos, 3, Vector3.zAxis)
		expect.near((candidates[1] - behind).Magnitude, 0)
		for _, spot in candidates do
			expect.near((Vector3.new(spot.X, 0, spot.Z) - targetPos).Magnitude, 3)
			expect.near(spot.Y, 3)
		end
		-- O último é a frente do alvo (do lado do lançador).
		expect.near(candidates[#candidates].X, 7)
	end)

	t.test("landingCandidates are all distinct", function()
		local candidates = FlickerRules.landingCandidates(Vector3.zero, Vector3.new(0, 0, 8), 2, Vector3.xAxis)
		for i = 1, #candidates do
			for j = i + 1, #candidates do
				expect.truthy((candidates[i] - candidates[j]).Magnitude > 0.1)
			end
		end
	end)
end
