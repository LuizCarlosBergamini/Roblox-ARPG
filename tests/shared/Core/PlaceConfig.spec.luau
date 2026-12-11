--!strict
-- O que cada place declara: monstros e zona segura.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PlaceConfig = require(ReplicatedStorage.Shared.Core.PlaceConfig)

return function(t: any)
	local expect = t.expect

	-- Place que não declara nada é um place de combate.
	t.test("an undeclared place has monsters and allows techniques", function()
		expect.deepEqual(PlaceConfig.fromAttributes({}), { hasMonsters = true, allowsTechniques = true })
	end)

	t.test("each attribute is read on its own", function()
		expect.deepEqual(
			PlaceConfig.fromAttributes({ AllowsTechniques = false }),
			{ hasMonsters = true, allowsTechniques = false }
		)
		expect.deepEqual(
			PlaceConfig.fromAttributes({ HasMonsters = false, AllowsTechniques = true }),
			{ hasMonsters = false, allowsTechniques = true }
		)
	end)

	-- Tipo errado vale o padrão; não transforma um ato em zona segura.
	t.test("a wrong type falls back to the default", function()
		expect.truthy(PlaceConfig.fromAttributes({ AllowsTechniques = 0 }).allowsTechniques)
		expect.truthy(PlaceConfig.fromAttributes({ AllowsTechniques = "false" }).allowsTechniques)
	end)
end
