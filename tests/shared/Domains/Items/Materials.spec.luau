--!strict
-- Materiais de crafting: chaves de shard, somar/gastar atômico e limpeza do save.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local Materials = require(ReplicatedStorage.Shared.Domains.Items.Materials)

local KNOWN = { Life = true, Fire = true }

return function(t: any)
	local expect = t.expect

	t.describe("shard keys", function()
		t.test("round-trip an affix id through its key", function()
			local key = Materials.shardKey("Life")
			expect.equal(key, "AffixShard:Life")
			expect.equal(Materials.affixOfKey(key), "Life")
		end)

		t.test("keys that are not shards have no affix", function()
			expect.equal(Materials.affixOfKey("Rune:Shattering"), nil)
			expect.equal(Materials.affixOfKey("AffixShard:"), nil)
		end)
	end)

	t.describe("add", function()
		t.test("adds to existing and new keys without touching the input", function()
			local before = { a = 2 }
			local after = Materials.add(before, { a = 3, b = 1 })
			expect.deepEqual(after, { a = 5, b = 1 })
			expect.deepEqual(before, { a = 2 })
		end)

		t.test("adding zero leaves no empty key", function()
			expect.deepEqual(Materials.add({}, { a = 0 }), {})
		end)

		t.test("caps at the stack maximum", function()
			local after = Materials.add({ a = Constants.MATERIAL_STACK_MAX - 1 }, { a = 5 })
			expect.equal(after.a, Constants.MATERIAL_STACK_MAX)
		end)

		t.test("rejects negative or fractional amounts", function()
			expect.throws(function()
				Materials.add({}, { a = -1 })
			end)
			expect.throws(function()
				Materials.add({}, { a = 0.5 })
			end)
		end)
	end)

	t.describe("spend", function()
		t.test("spends exactly what is owned and drops the empty key", function()
			expect.deepEqual(Materials.spend({ a = 2, b = 1 }, { a = 2 }), { b = 1 })
		end)

		t.test("is all-or-nothing when something is missing", function()
			local before = { a = 5 }
			expect.equal(Materials.spend(before, { a = 1, b = 1 }), nil)
			expect.deepEqual(before, { a = 5 })
		end)

		t.test("not enough of one key fails", function()
			expect.equal(Materials.spend({ a = 1 }, { a = 2 }), nil)
			expect.falsy(Materials.has({ a = 1 }, { a = 2 }))
		end)

		t.test("an empty cost always succeeds", function()
			expect.deepEqual(Materials.spend({ a = 1 }, {}), { a = 1 })
			expect.truthy(Materials.has({}, {}))
		end)
	end)

	t.describe("sanitize", function()
		t.test("keeps valid shards of known affixes", function()
			local clean, fixes = Materials.sanitize({ ["AffixShard:Life"] = 3 }, KNOWN)
			expect.deepEqual(clean, { ["AffixShard:Life"] = 3 })
			expect.equal(fixes, 0)
		end)

		t.test("drops unknown affixes, unknown kinds and non-numbers", function()
			local clean, fixes = Materials.sanitize({
				["AffixShard:Gone"] = 2,
				["Weird"] = 1,
				[1] = 4,
				["AffixShard:Fire"] = "x",
			}, KNOWN)
			expect.deepEqual(clean, {})
			expect.equal(fixes, 4)
		end)

		t.test("floors fractions, drops negatives and caps huge values", function()
			local clean, fixes = Materials.sanitize({
				["AffixShard:Life"] = 2.7,
				["AffixShard:Fire"] = -3,
			}, KNOWN)
			expect.deepEqual(clean, { ["AffixShard:Life"] = 2 })
			expect.equal(fixes, 2)
			local capped = Materials.sanitize({ ["AffixShard:Life"] = 1e9 }, KNOWN)
			expect.equal(capped["AffixShard:Life"], Constants.MATERIAL_STACK_MAX)
		end)

		t.test("a missing table is empty, a wrong type counts as a fix", function()
			local clean, fixes = Materials.sanitize(nil, KNOWN)
			expect.deepEqual(clean, {})
			expect.equal(fixes, 0)
			local _, wrong = Materials.sanitize("oops", KNOWN)
			expect.equal(wrong, 1)
		end)
	end)
end
