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
	t.describe("hasAny (support compatibility)", function()
		-- Sem requisito (nil ou vazio), qualquer técnica casa — até uma sem tags.
		t.test("an empty or nil anyOf matches every technique", function()
			expect.truthy(TagMatcher.hasAny(tags({ "Beam" }), nil))
			expect.truthy(TagMatcher.hasAny(tags({ "Beam" }), tags({})))
			expect.truthy(TagMatcher.hasAny(tags({}), tags({})))
		end)

		-- Uma única tag em comum basta.
		t.test("matches when any listed tag is present", function()
			expect.truthy(TagMatcher.hasAny(tags({ "Energy", "Beam" }), tags({ "Projectile", "Beam" })))
		end)

		-- Nenhuma tag em comum falha.
		t.test("fails when no listed tag is present", function()
			expect.falsy(TagMatcher.hasAny(tags({ "Melee", "Area" }), tags({ "Projectile", "Beam" })))
			expect.falsy(TagMatcher.hasAny(tags({}), tags({ "Projectile" })))
		end)

		-- Tag excluída vence, mesmo com requisito vazio ou casando.
		t.test("an excluded tag always fails", function()
			expect.falsy(TagMatcher.hasAny(tags({ "Minion" }), tags({}), tags({ "Minion" })))
			expect.falsy(TagMatcher.hasAny(tags({ "Beam", "Minion" }), tags({ "Beam" }), tags({ "Minion" })))
			expect.truthy(TagMatcher.hasAny(tags({ "Beam" }), tags({ "Beam" }), tags({ "Minion" })))
		end)
	end)
end
