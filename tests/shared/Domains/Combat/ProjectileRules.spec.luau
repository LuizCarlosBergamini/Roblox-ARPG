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
	t.describe("spiral", function()
		local SPIRAL = { amplitude = 3, wavelength = 16 }

		-- Desvio lateral: zero no início e a cada meia volta, máximo em 1/4 de volta.
		t.test("lateral offset is zero at the start and peaks at a quarter turn", function()
			expect.near(ProjectileRules.lateralOffset(0, SPIRAL), 0)
			expect.near(ProjectileRules.lateralOffset(4, SPIRAL), 3)
			expect.near(ProjectileRules.lateralOffset(8, SPIRAL), 0, 1e-6)
			expect.equal(ProjectileRules.lateralOffset(4, nil), 0)
		end)

		-- Posição: linha da mira + lado esquerdo/direito (perpendicular no plano).
		t.test("positionAt adds the lateral offset perpendicular to the aim", function()
			local position = ProjectileRules.positionAt(Vector3.zero, EAST, 4, SPIRAL)
			expect.near(position.X, 4)
			expect.near(position.Z, 3)
		end)

		-- A espiral acerta um alvo fora da linha reta que o tiro reto erraria.
		t.test("a spiral projectile hits a target the straight one misses", function()
			local off: ProjectileRules.Target = { id = 1, position = Vector3.new(4, 0, 3), radius = 0.5 }
			local straight = ProjectileRules.new(Vector3.zero, EAST, 10, 100, 0.5, 0)
			expect.deepEqual((ProjectileRules.step(straight, 1, { off })), {})
			local spiral = ProjectileRules.new(Vector3.zero, EAST, 10, 100, 0.5, 0, SPIRAL)
			expect.deepEqual((ProjectileRules.step(spiral, 1, { off })), { 1 })
		end)

		-- Espiral degenerada (amplitude 0) é ignorada: igual ao tiro reto.
		t.test("a zero-amplitude spiral behaves like a straight projectile", function()
			local p = ProjectileRules.new(Vector3.zero, EAST, 10, 100, 0.5, 0, { amplitude = 0, wavelength = 16 })
			expect.equal(p.spiral, nil)
		end)
	end)
end
