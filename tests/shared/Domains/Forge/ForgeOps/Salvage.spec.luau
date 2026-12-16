--!strict
-- Desmanchar: destrói o item e dá 1..N shards, cada um de um affix diferente do item.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ItemTypes = require(ReplicatedStorage.Shared.Domains.Items.ItemTypes)
local Materials = require(ReplicatedStorage.Shared.Domains.Items.Materials)
local Rarities = require(ReplicatedStorage.Shared.Domains.Items.Data.Rarities)
local ForgeConfig = require(ReplicatedStorage.Shared.Domains.Forge.Data.ForgeConfig)
local ForgeRules = require(ReplicatedStorage.Shared.Domains.Forge.ForgeRules)
local ForgeTypes = require(ReplicatedStorage.Shared.Domains.Forge.ForgeTypes)

local function affix(id: string, slotType: ItemTypes.AffixSlotType): ItemTypes.AffixDef
	return {
		id = id,
		slotType = slotType,
		stat = "Damage",
		kind = "Flat",
		allowedSlots = { "Weapon" },
		weight = 1,
		displayKey = "x",
		tiers = { { min = 1, max = 2, levelReq = 1 } },
	}
end

local CTX: ForgeTypes.ForgeContext = {
	defs = {
		bases = { Sword = { id = "Sword", slot = "Weapon", displayNameKey = "x", levelReq = 1, implicits = {} } },
		affixes = { A = affix("A", "Prefix"), B = affix("B", "Prefix"), C = affix("C", "Suffix") },
		rarities = Rarities,
	},
	config = ForgeConfig,
	characterLevel = math.huge,
}

local SALVAGE: ForgeTypes.ForgeRequest = { op = "Salvage" }

local function item(ids: { string }, potential: number?): ItemTypes.ItemInstance
	local affixes: { ItemTypes.AffixRoll } = {}
	for _, id in ids do
		table.insert(affixes, { id = id, tier = 1, roll = 0.5 })
	end
	return {
		uid = "u",
		baseId = "Sword",
		rarity = if #ids == 0 then "Normal" elseif #ids <= 2 then "Magic" else "Rare",
		itemLevel = 1,
		affixes = affixes,
		forgePotential = potential or 10,
		seed = 1,
	}
end

local function total(amounts: Materials.Amounts): number
	local sum = 0
	for _, amount in amounts do
		sum += amount
	end
	return sum
end

return function(t: any)
	local expect = t.expect

	t.test("a Normal item has nothing to salvage", function()
		local ok, code = ForgeRules.validate(item({}), SALVAGE, {}, CTX)
		expect.falsy(ok)
		expect.equal(code, "NothingToSalvage")
	end)

	t.test("affixes no longer in the data do not count", function()
		local ok, code = ForgeRules.validate(item({ "Gone" }), SALVAGE, {}, CTX)
		expect.falsy(ok)
		expect.equal(code, "NothingToSalvage")
	end)

	t.test("destroys the item, costs nothing and works with zero potential", function()
		local ok, result = ForgeRules.apply(item({ "A" }, 0), SALVAGE, {}, Random.new(1), CTX)
		expect.truthy(ok)
		local outcome = result :: ForgeTypes.ForgeOutcome
		expect.equal(outcome.item, nil)
		expect.equal(outcome.potentialCost, 0)
		expect.deepEqual(outcome.spent, {})
		expect.deepEqual(outcome.gained, { [Materials.shardKey("A")] = 1 })
	end)

	t.test("gives between 1 and N shards, all from different affixes of the item", function()
		local seenCounts: { [number]: boolean } = {}
		for seed = 1, 60 do
			local ok, result = ForgeRules.apply(item({ "A", "B", "C" }), SALVAGE, {}, Random.new(seed), CTX)
			expect.truthy(ok)
			local gained = (result :: ForgeTypes.ForgeOutcome).gained
			local count = total(gained)
			expect.truthy(count >= 1 and count <= 3)
			for key, amount in gained do
				expect.equal(amount, 1)
				expect.truthy(table.find({ "A", "B", "C" }, Materials.affixOfKey(key) or "") ~= nil)
			end
			seenCounts[count] = true
		end
		-- Em 60 seeds as três quantidades aparecem (o sorteio cobre a faixa toda).
		expect.truthy(seenCounts[1] and seenCounts[2] and seenCounts[3])
	end)

	t.test("adds the shards to the materials it was given", function()
		local ok, result =
			ForgeRules.apply(item({ "A" }), SALVAGE, { [Materials.shardKey("A")] = 2 }, Random.new(1), CTX)
		expect.truthy(ok)
		expect.equal((result :: ForgeTypes.ForgeOutcome).materials[Materials.shardKey("A")], 3)
	end)

	t.test("the same seed gives the same shards", function()
		local _, a = ForgeRules.apply(item({ "A", "B", "C" }), SALVAGE, {}, Random.new(5), CTX)
		local _, b = ForgeRules.apply(item({ "A", "B", "C" }), SALVAGE, {}, Random.new(5), CTX)
		expect.deepEqual(a, b)
	end)
end
