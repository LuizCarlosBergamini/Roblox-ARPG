--!strict
-- Regras de casamento de tags.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TagMatcher = require(ReplicatedStorage.Shared.Domains.Combat.TagMatcher)

return function(t: any)
	local expect = t.expect

	-- Sem requisito (nil ou vazio), sempre casa.
	t.test("an empty or nil requirement always matches", function()
		expect.truthy(TagMatcher.hasAll({ "Projectile" }, nil))
		expect.truthy(TagMatcher.hasAll({ "Projectile" }, {}))
		expect.truthy(TagMatcher.hasAll({}, {}))
	end)

	-- Requisito contido nas tags casa.
	t.test("matches when every required tag is present", function()
		expect.truthy(TagMatcher.hasAll({ "Projectile", "Area", "Energy" }, { "Area", "Projectile" }))
	end)

	-- Basta uma tag faltando para falhar.
	t.test("fails when any required tag is missing", function()
		expect.falsy(TagMatcher.hasAll({ "Projectile" }, { "Projectile", "Area" }))
		expect.falsy(TagMatcher.hasAll({}, { "Melee" }))
	end)
end
