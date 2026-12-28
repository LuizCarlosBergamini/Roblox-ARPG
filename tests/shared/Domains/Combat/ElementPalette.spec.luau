--!strict
-- Cores dos efeitos por elemento.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ElementPalette = require(ReplicatedStorage.Shared.Domains.Combat.Data.ElementPalette)

return function(t: any)
	local expect = t.expect

	t.test("every damage type has its own effect color", function()
		local seen: { [string]: string } = {}
		for _, damageType in { "Physical", "Fire", "Ice", "Lightning", "Shadow" } do
			expect.truthy(ElementPalette.MAIN[damageType])
			local hex = ElementPalette.main(damageType):ToHex()
			expect.equal(seen[hex], nil)
			seen[hex] = damageType
		end
	end)

	t.test("a missing or unknown damage type falls back to physical", function()
		local physical = ElementPalette.main("Physical")
		expect.equal(ElementPalette.main(nil), physical)
		expect.equal(ElementPalette.main("Unknown"), physical)
	end)
end
