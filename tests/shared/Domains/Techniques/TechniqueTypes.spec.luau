--!strict
-- Instância nova de técnica do jogador (separada da TechniqueDef, §3).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TechniqueTypes = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueTypes)

return function(t: any)
	local expect = t.expect

	-- Nível 1, XP 0, N slots de suporte vazios, sem nós.
	t.test("newInstance starts at level 1 with empty support slots and no nodes", function()
		local instance = TechniqueTypes.newInstance("GaleSlash", 3)
		expect.equal(instance.techniqueId, "GaleSlash")
		expect.equal(instance.level, 1)
		expect.equal(instance.xp, 0)
		expect.equal(#instance.supportSlots, 3)
		for _, slot in instance.supportSlots do
			expect.equal(slot, false)
		end
		expect.equal(#instance.allocatedNodes, 0)
	end)

	-- Zero slots é válido (o número vem da instância, nunca fixo).
	t.test("zero support slots is allowed", function()
		expect.equal(#TechniqueTypes.newInstance("GaleSlash", 0).supportSlots, 0)
	end)

	-- A barra tem 5 slots (§2.2).
	t.test("the bar has 5 slots", function()
		expect.equal(TechniqueTypes.BAR_SIZE, 5)
	end)
end
