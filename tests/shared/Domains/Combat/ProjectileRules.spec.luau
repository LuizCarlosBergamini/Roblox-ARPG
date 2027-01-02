--!strict
-- Regras do projétil: andar, alcance, ordem de acerto, perfuração, parede, sem acerto duplo.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ProjectileRules = require(ReplicatedStorage.Shared.Domains.Combat.ProjectileRules)

local EAST = Vector3.new(1, 0, 0)

local function target(id: number, x: number): ProjectileRules.Target
	return { id = id, position = Vector3.new(x, 0, 0), radius = 1 }
end

return function(t: any)
	local expect = t.expect

	-- Anda speed × dt sem alvos.
	t.test("travels speed times dt", function()
		local p = ProjectileRules.new(Vector3.zero, EAST, 10, 100, 0.5, 0)
		local hits, finished = ProjectileRules.step(p, 0.5, {})
		expect.equal(#hits, 0)
		expect.falsy(finished)
		expect.near(p.position.X, 5)
		expect.near(p.traveled, 5)
	end)

	-- Para exatamente no alcance.
	t.test("stops exactly at its range", function()
		local p = ProjectileRules.new(Vector3.zero, EAST, 10, 12, 0.5, 0)
		ProjectileRules.step(p, 1, {})
		local _, finished = ProjectileRules.step(p, 1, {})
		expect.truthy(finished)
		expect.near(p.position.X, 12)
	end)

	-- Acerta o mais próximo primeiro e para nele (pierce 0).
	t.test("hits the nearest first and stops there with pierce 0", function()
		local p = ProjectileRules.new(Vector3.zero, EAST, 100, 100, 0.5, 0)
		local hits, finished = ProjectileRules.step(p, 1, { target(2, 30), target(1, 10) })
		expect.deepEqual(hits, { 1 })
		expect.truthy(finished)
		expect.near(p.position.X, 8.5)
	end)

	-- Pierce 1 acerta dois e para no segundo.
	t.test("pierce 1 hits two targets", function()
		local p = ProjectileRules.new(Vector3.zero, EAST, 100, 100, 0.5, 1)
		local hits, finished = ProjectileRules.step(p, 1, { target(1, 10), target(2, 30), target(3, 50) })
		expect.deepEqual(hits, { 1, 2 })
		expect.truthy(finished)
	end)

	-- Nunca acerta o mesmo alvo duas vezes.
	t.test("never hits the same target twice", function()
		local p = ProjectileRules.new(Vector3.zero, EAST, 10, 100, 0.5, 5)
		local first = ProjectileRules.step(p, 1, { target(1, 10) })
		local second = ProjectileRules.step(p, 1, { target(1, 10) })
		expect.deepEqual(first, { 1 })
		expect.equal(#second, 0)
	end)

	-- Parede para o projétil e protege alvos atrás dela.
	t.test("a wall stops it and blocks targets behind it", function()
		local p = ProjectileRules.new(Vector3.zero, EAST, 100, 100, 0.5, 0)
		local hits, finished = ProjectileRules.step(p, 1, { target(1, 30) }, 20)
		expect.equal(#hits, 0)
		expect.truthy(finished)
		expect.near(p.position.X, 20)
	end)

	-- Pierce fracionado/negativo é tratado como inteiro ≥ 0.
	t.test("pierce is floored and never negative", function()
		expect.equal(ProjectileRules.new(Vector3.zero, EAST, 1, 1, 1, 1.9).pierceLeft, 1)
		expect.equal(ProjectileRules.new(Vector3.zero, EAST, 1, 1, 1, -3).pierceLeft, 0)
	end)
	-- Órbita (suporte Espiral): gira em torno do lançador em vez de viajar.
	t.describe("orbit", function()
		-- 1 volta por segundo, raio 6, 2,5 s de vida (os valores do Corte Vendaval).
		local ORBIT: ProjectileRules.Orbit = { radius = 6, angularSpeed = 2 * math.pi, duration = 2.5 }
		local function orbiting(pierce: number?): ProjectileRules.Projectile
			return ProjectileRules.new(Vector3.zero, EAST, 90, 55, 0.5, pierce or 0, ORBIT)
		end

		-- A lâmina nasce `radius` à frente do centro, na mira.
		t.test("a blade starts one radius ahead of the center, on the aim", function()
			local p = orbiting()
			expect.near(p.position.X, 6)
			expect.near(p.position.Z, 0)
		end)

		-- A posição só depende do centro, da direção inicial e do tempo: um quarto de volta = 90°.
		t.test("orbitPosition turns around the center over time", function()
			local quarter = ProjectileRules.orbitPosition(Vector3.zero, EAST, ORBIT, 0.25)
			expect.near(quarter.X, 0, 1e-6)
			expect.near(math.abs(quarter.Z), 6)
			local full = ProjectileRules.orbitPosition(Vector3.zero, EAST, ORBIT, 1)
			-- 6 × sen(2π) em precisão simples já passa de 1e-6.
			expect.near(full.X, 6, 1e-5)
			expect.near(full.Z, 0, 1e-5)
		end)

		-- O centro anda junto com o lançador: o raio ao centro se mantém.
		t.test("the ring follows a moving center at a constant radius", function()
			local p = orbiting()
			local center = Vector3.zero
			for _ = 1, 10 do
				center += Vector3.new(1, 0, 0)
				ProjectileRules.step(p, 0.05, {}, nil, center)
				expect.near((p.position - center).Magnitude, 6, 1e-6)
			end
		end)

		-- Acaba exatamente na duração, sem andar além do alcance de uma técnica reta.
		t.test("ends exactly at its duration", function()
			local p = orbiting()
			local _, finished = ProjectileRules.step(p, 2.4, {}, nil, Vector3.zero)
			expect.falsy(finished)
			_, finished = ProjectileRules.step(p, 0.1, {}, nil, Vector3.zero)
			expect.truthy(finished)
			expect.near(p.elapsed, 2.5, 1e-6)
			-- Depois de acabar, passos extras não passam da duração.
			ProjectileRules.step(p, 1, {}, nil, Vector3.zero)
			expect.near(p.elapsed, 2.5, 1e-6)
		end)

		-- Um passo grande (a lâmina dá várias voltas num quadro) não atravessa o alvo.
		t.test("a long step sweeps the whole arc and hits a target on the ring", function()
			local p = orbiting()
			local onRing: ProjectileRules.Target = { id = 1, position = Vector3.new(-6, 0, 0), radius = 0.5 }
			expect.deepEqual((ProjectileRules.step(p, 0.5, { onRing }, nil, Vector3.zero)), { 1 })
		end)

		-- Alvo longe do anel (dentro ou fora do raio) não é acertado.
		t.test("targets away from the ring are not hit", function()
			local p = orbiting()
			local inside: ProjectileRules.Target = { id = 1, position = Vector3.new(2, 0, 0), radius = 0.5 }
			local outside: ProjectileRules.Target = { id = 2, position = Vector3.new(12, 0, 0), radius = 0.5 }
			local hits, _ = ProjectileRules.step(p, 1, { inside, outside }, nil, Vector3.zero)
			expect.equal(#hits, 0)
		end)

		-- Perfuração: sem ela a lâmina some no primeiro acerto; com ela atravessa alvos distintos.
		t.test("pierce counts distinct targets and a target is hit once per blade", function()
			local a: ProjectileRules.Target = { id = 1, position = Vector3.new(6, 0, 0), radius = 0.5 }
			local b: ProjectileRules.Target = { id = 2, position = Vector3.new(-6, 0, 0), radius = 0.5 }
			local single = orbiting(0)
			local hits, finished = ProjectileRules.step(single, 0.2, { a, b }, nil, Vector3.zero)
			expect.deepEqual(hits, { 1 })
			expect.truthy(finished)

			local piercing = orbiting(1)
			local first, over = ProjectileRules.step(piercing, 0.6, { a, b }, nil, Vector3.zero)
			expect.deepEqual(first, { 1, 2 })
			expect.truthy(over)

			local again = orbiting(5)
			expect.deepEqual((ProjectileRules.step(again, 0.2, { a }, nil, Vector3.zero)), { 1 })
			-- Uma volta depois passa de novo pelo mesmo alvo e não acerta duas vezes.
			expect.equal(#(ProjectileRules.step(again, 1, { a }, nil, Vector3.zero)), 0)
		end)

		-- A órbita ignora a parede do raycast reto: nextDelta é zero e a distância de parede não vale.
		t.test("walls do not stop an orbit", function()
			local p = orbiting()
			expect.equal(ProjectileRules.nextDelta(p, 0.1), Vector3.zero)
			local _, finished = ProjectileRules.step(p, 0.1, {}, 0, Vector3.zero)
			expect.falsy(finished)
		end)

		-- Sem centro novo, a órbita fica onde estava (cliente sem o modelo do lançador).
		t.test("without a new center the ring stays around the last one", function()
			local p = ProjectileRules.new(Vector3.new(10, 0, 0), EAST, 90, 55, 0.5, 0, ORBIT)
			ProjectileRules.step(p, 0.3, {})
			expect.near((p.position - Vector3.new(10, 0, 0)).Magnitude, 6, 1e-6)
		end)

		-- Órbita degenerada (raio, duração ou giro zero) é ignorada: vira projétil reto.
		t.test("a degenerate orbit behaves like a straight projectile", function()
			for _, bad in
				{
					{ radius = 0, angularSpeed = 6, duration = 2 },
					{ radius = 6, angularSpeed = 0, duration = 2 },
					{ radius = 6, angularSpeed = 6, duration = 0 },
				}
			do
				local p = ProjectileRules.new(Vector3.zero, EAST, 10, 100, 0.5, 0, bad)
				expect.equal(p.orbit, nil)
				expect.near(p.position.X, 0)
			end
		end)
	end)
end
