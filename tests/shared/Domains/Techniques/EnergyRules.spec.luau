--!strict
-- Regras de energia: regeneração com teto e gasto.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local EnergyRules = require(ReplicatedStorage.Shared.Domains.Techniques.EnergyRules)

return function(t: any)
	local expect = t.expect

	-- Regenera rate × dt.
	t.test("regenerates rate times dt", function()
		expect.near(EnergyRules.regen(10, 100, 12, 0.5), 16)
	end)

	-- Nunca passa do máximo.
	t.test("regen caps at max", function()
		expect.equal(EnergyRules.regen(95, 100, 12, 1), 100)
		expect.equal(EnergyRules.regen(100, 100, 12, 1), 100)
	end)

	-- dt zero ou negativo não muda nada.
	t.test("zero or negative dt changes nothing", function()
		expect.equal(EnergyRules.regen(40, 100, 12, 0), 40)
		expect.equal(EnergyRules.regen(40, 100, 12, -1), 40)
	end)

	-- Gastar sem energia suficiente falha e não muda nada.
	t.test("spend fails without changing anything when short", function()
		local ok, energy = EnergyRules.spend(5, 8)
		expect.falsy(ok)
		expect.equal(energy, 5)
	end)

	-- Gastar exatamente o que tem deixa zero.
	t.test("spending exactly the remaining energy leaves zero", function()
		local ok, energy = EnergyRules.spend(8, 8)
		expect.truthy(ok)
		expect.equal(energy, 0)
	end)

	-- Custo zero sempre funciona; custo negativo nunca dá energia.
	t.test("cost zero always works and negative cost never adds energy", function()
		local ok, energy = EnergyRules.spend(0, 0)
		expect.truthy(ok)
		expect.equal(energy, 0)
		local _, after = EnergyRules.spend(10, -5)
		expect.equal(after, 10)
	end)

	t.describe("shouldSend", function()
		-- Bug: com a energia parada no servidor nada era reenviado, e um gasto só previsto pelo cliente
		-- (recusado, ou pacote perdido) nunca era corrigido.
		t.test("unchanged energy is resent at the keyframe", function()
			expect.falsy(EnergyRules.shouldSend(100, 100, 0.99, 1))
			expect.truthy(EnergyRules.shouldSend(100, 100, 1, 1))
		end)

		-- Mudou, ou nunca foi mandada: já.
		t.test("changed or never sent energy is sent right away", function()
			expect.truthy(EnergyRules.shouldSend(99, 100, 0, 1))
			expect.truthy(EnergyRules.shouldSend(100, nil, 0, 1))
		end)
	end)
end
