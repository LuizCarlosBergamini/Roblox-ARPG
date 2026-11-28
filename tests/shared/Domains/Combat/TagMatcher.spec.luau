--!strict
-- Regras de casamento de tags.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TagMatcher = require(ReplicatedStorage.Shared.Domains.Combat.TagMatcher)
local Types = require(ReplicatedStorage.Shared.Core.Types)

-- Listas literais de teste como {Tag} (o checador não estreita arrays de string sozinho).
local function tags(list: { any }): { Types.Tag }
	return list
end

return function(t: any)
	local expect = t.expect

	-- Sem requisito (nil ou vazio), sempre casa.
	t.test("an empty or nil requirement always matches", function()
		expect.truthy(TagMatcher.hasAll(tags({ "Projectile" }), nil))
		expect.truthy(TagMatcher.hasAll(tags({ "Projectile" }), tags({})))
		expect.truthy(TagMatcher.hasAll(tags({}), tags({})))
	end)

	-- Requisito contido nas tags casa.
	t.test("matches when every required tag is present", function()
		expect.truthy(TagMatcher.hasAll(tags({ "Projectile", "Area", "Energy" }), tags({ "Area", "Projectile" })))
	end)

	-- Basta uma tag faltando para falhar.
	t.test("fails when any required tag is missing", function()
		expect.falsy(TagMatcher.hasAll(tags({ "Projectile" }), tags({ "Projectile", "Area" })))
		expect.falsy(TagMatcher.hasAll(tags({}), tags({ "Melee" })))
	end)
end
