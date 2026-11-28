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
end
