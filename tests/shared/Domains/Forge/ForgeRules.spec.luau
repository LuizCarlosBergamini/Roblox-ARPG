--!strict
-- Forja: adicionar e subir affix (regras, custo de potencial, raridade, seed), prévia de custo
-- e lista de shards compatíveis. Desmanchar fica em ForgeOps/Salvage.spec.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ItemTypes = require(ReplicatedStorage.Shared.Domains.Items.ItemTypes)
local Materials = require(ReplicatedStorage.Shared.Domains.Items.Materials)
local Rarities = require(ReplicatedStorage.Shared.Domains.Items.Data.Rarities)
local ForgeRules = require(ReplicatedStorage.Shared.Domains.Forge.ForgeRules)
local ForgeTypes = require(ReplicatedStorage.Shared.Domains.Forge.ForgeTypes)

-- 5 tiers normais + 2 só de drop (6–7).
local function tiers(): { ItemTypes.AffixTier }
	local result: { ItemTypes.AffixTier } = {}
	for index = 1, 7 do
		table.insert(result, {
			min = index * 10,
			max = index * 10 + 9,
			levelReq = 1,
			dropOnly = if index > 5 then true else nil,
		})
	end
	return result
end

local function affix(id: string, slotType: ItemTypes.AffixSlotType, slots: { string }): ItemTypes.AffixDef
	return {
		id = id,
		slotType = slotType,
		stat = "Damage",
		kind = "Flat",
		allowedSlots = slots,
		weight = 1,
		displayKey = "x",
		tiers = tiers(),
	}
end

local DEFS: ItemTypes.ItemDefs = {
	bases = {
		Sword = { id = "Sword", slot = "Weapon", displayNameKey = "x", levelReq = 1, implicits = {} },
	},
	affixes = {
		P1 = affix("P1", "Prefix", { "Weapon" }),
		P2 = affix("P2", "Prefix", { "Weapon" }),
		P3 = affix("P3", "Prefix", { "Weapon" }),
		S1 = affix("S1", "Suffix", { "Weapon" }),
		S2 = affix("S2", "Suffix", { "Weapon" }),
		HelmOnly = affix("HelmOnly", "Prefix", { "Helmet" }),
	},
	rarities = Rarities,
}

local CONFIG: ForgeTypes.ForgeConfig = {
	costByTargetTier = {
		{ min = 1, max = 1 },
		{ min = 2, max = 2 },
		{ min = 1, max = 3 },
		{ min = 4, max = 4 },
		{ min = 5, max = 9 },
	},
	tierPoints = { 0, 2, 5, 9, 14, 20, 27 },
	maxForgeTier = 5,
	shardsPerCraft = 1,
	maxForgeRarity = "Rare",
	salvageMinShards = 1,
}

local CTX: ForgeTypes.ForgeContext = { defs = DEFS, config = CONFIG, characterLevel = math.huge }

local function item(rarity: string, affixes: { ItemTypes.AffixRoll }, potential: number?): ItemTypes.ItemInstance
	return {
		uid = "u1",
		baseId = "Sword",
		rarity = rarity,
		itemLevel = 1,
		affixes = affixes,
		forgePotential = potential or 20,
		seed = 7,
	}
end

local function shards(...: string): Materials.Materials
	local result: Materials.Materials = {}
	for _, id in { ... } do
		result[Materials.shardKey(id)] = 5
	end
	return result
end

local function add(affixId: string): ForgeTypes.ForgeRequest
	return { op = "AddAffix", affixId = affixId }
end

local function upgrade(index: number): ForgeTypes.ForgeRequest
	return { op = "UpgradeAffix", affixIndex = index }
end

local function outcomeOf(ok: boolean, result: any): ForgeTypes.ForgeOutcome
	assert(ok, `craft recusado: {tostring(result)}`)
	return result
end

return function(t: any)
	local expect = t.expect

	t.describe("validate", function()
		t.test("an unknown op is refused", function()
			local ok, code = ForgeRules.validate(item("Normal", {}), { op = "Nope" }, {}, CTX)
			expect.falsy(ok)
			expect.equal(code, "UnknownOp")
		end)

		t.test("crafting needs forge potential above zero", function()
			local ok, code = ForgeRules.validate(item("Normal", {}, 0), add("P1"), shards("P1"), CTX)
			expect.falsy(ok)
			expect.equal(code, "NoPotential")
		end)

		t.test("crafting needs a shard of the affix", function()
			local ok, code = ForgeRules.validate(item("Normal", {}), add("P1"), shards("P2"), CTX)
			expect.falsy(ok)
			expect.equal(code, "NotEnoughShards")
		end)
	end)

	t.describe("AddAffix", function()
		t.test("needs an affix id that exists and fits the item slot", function()
			local base = item("Normal", {})
			expect.equal(select(2, ForgeRules.validate(base, { op = "AddAffix" }, {}, CTX)), "MissingAffix")
			expect.equal(select(2, ForgeRules.validate(base, add("Ghost"), shards("Ghost"), CTX)), "UnknownAffix")
			expect.equal(
				select(2, ForgeRules.validate(base, add("HelmOnly"), shards("HelmOnly"), CTX)),
				"AffixNotAllowed"
			)
		end)

		t.test("the same affix cannot be added twice", function()
			local magic = item("Magic", { { id = "P1", tier = 1, roll = 0.5 } })
			expect.equal(select(2, ForgeRules.validate(magic, add("P1"), shards("P1"), CTX)), "AffixAlreadyPresent")
		end)

		t.test("adds at tier 1 and a Normal item becomes Magic", function()
			local ok, result = ForgeRules.apply(item("Normal", {}), add("P1"), shards("P1"), Random.new(1), CTX)
			local outcome = outcomeOf(ok, result)
			local crafted = outcome.item :: ItemTypes.ItemInstance
			expect.equal(#crafted.affixes, 1)
			expect.equal(crafted.affixes[1].id, "P1")
			expect.equal(crafted.affixes[1].tier, 1)
			expect.truthy(crafted.affixes[1].roll >= 0 and crafted.affixes[1].roll <= 1)
			expect.equal(crafted.rarity, "Magic")
		end)

		t.test("a second prefix on a Magic item makes it Rare", function()
			local magic = item("Magic", { { id = "P1", tier = 2, roll = 0.5 } })
			local outcome = outcomeOf(ForgeRules.apply(magic, add("P2"), shards("P2"), Random.new(1), CTX))
			expect.equal((outcome.item :: ItemTypes.ItemInstance).rarity, "Rare")
		end)

		t.test("a suffix on a Magic item with one prefix stays Magic", function()
			local magic = item("Magic", { { id = "P1", tier = 2, roll = 0.5 } })
			local outcome = outcomeOf(ForgeRules.apply(magic, add("S1"), shards("S1"), Random.new(1), CTX))
			expect.equal((outcome.item :: ItemTypes.ItemInstance).rarity, "Magic")
		end)

		t.test("refused when the prefix slots of the highest forge rarity are full", function()
			local rare = item("Rare", {
				{ id = "P1", tier = 1, roll = 0 },
				{ id = "P2", tier = 1, roll = 0 },
				{ id = "S1", tier = 1, roll = 0 },
			})
			expect.equal(select(2, ForgeRules.validate(rare, add("P3"), shards("P3"), CTX)), "NoAffixSlot")
			expect.truthy(ForgeRules.validate(rare, add("S2"), shards("S2"), CTX))
		end)

		t.test("spends one shard of the affix and never touches the input", function()
			local base = item("Normal", {})
			local materials = shards("P1")
			local outcome = outcomeOf(ForgeRules.apply(base, add("P1"), materials, Random.new(3), CTX))
			expect.deepEqual(outcome.spent, { [Materials.shardKey("P1")] = 1 })
			expect.equal(outcome.materials[Materials.shardKey("P1")], 4)
			expect.equal(materials[Materials.shardKey("P1")], 5)
			expect.equal(#base.affixes, 0)
			expect.equal(base.forgePotential, 20)
		end)
	end)

	t.describe("UpgradeAffix", function()
		t.test("needs a valid affix index", function()
			local magic = item("Magic", { { id = "P1", tier = 1, roll = 0 } })
			for _, index in { 0, 2, 1.5 } do
				expect.equal(
					select(2, ForgeRules.validate(magic, upgrade(index), shards("P1"), CTX)),
					"InvalidAffixIndex"
				)
			end
		end)

		t.test("raises one tier with a fresh roll and spends that affix's shard", function()
			local magic = item("Magic", { { id = "S1", tier = 2, roll = 0.123 } })
			local outcome = outcomeOf(ForgeRules.apply(magic, upgrade(1), shards("S1"), Random.new(9), CTX))
			local roll = (outcome.item :: ItemTypes.ItemInstance).affixes[1]
			expect.equal(roll.id, "S1")
			expect.equal(roll.tier, 3)
			expect.truthy(roll.roll ~= 0.123)
			expect.deepEqual(outcome.spent, { [Materials.shardKey("S1")] = 1 })
		end)

		t.test("stops at tier 5 and never reaches drop-only tiers", function()
			local atMax = item("Magic", { { id = "P1", tier = 5, roll = 0 } })
			expect.equal(select(2, ForgeRules.validate(atMax, upgrade(1), shards("P1"), CTX)), "MaxTier")
			local dropTier = item("Magic", { { id = "P1", tier = 6, roll = 0 } })
			expect.equal(select(2, ForgeRules.validate(dropTier, upgrade(1), shards("P1"), CTX)), "MaxTier")
			local four = item("Magic", { { id = "P1", tier = 4, roll = 0 } })
			expect.truthy(ForgeRules.validate(four, upgrade(1), shards("P1"), CTX))
		end)
	end)

	t.describe("forge potential", function()
		t.test("the cost is drawn from the range of the target tier", function()
			for seed = 1, 30 do
				local magic = item("Magic", { { id = "P1", tier = 4, roll = 0 } }, 40)
				local outcome = outcomeOf(ForgeRules.apply(magic, upgrade(1), shards("P1"), Random.new(seed), CTX))
				expect.truthy(outcome.potentialCost >= 5 and outcome.potentialCost <= 9)
				expect.equal((outcome.item :: ItemTypes.ItemInstance).forgePotential, 40 - outcome.potentialCost)
			end
		end)

		t.test("the last craft can spend more than is left but potential never goes negative", function()
			local magic = item("Magic", { { id = "P1", tier = 4, roll = 0 } }, 2)
			local outcome = outcomeOf(ForgeRules.apply(magic, upgrade(1), shards("P1"), Random.new(1), CTX))
			expect.equal(outcome.potentialCost, 2)
			expect.equal((outcome.item :: ItemTypes.ItemInstance).forgePotential, 0)
		end)

		t.test("the same seed gives the same craft", function()
			local magic = item("Magic", { { id = "P1", tier = 2, roll = 0 } }, 30)
			local a = outcomeOf(ForgeRules.apply(magic, upgrade(1), shards("P1"), Random.new(42), CTX))
			local b = outcomeOf(ForgeRules.apply(magic, upgrade(1), shards("P1"), Random.new(42), CTX))
			expect.deepEqual(a, b)
		end)
	end)

	t.describe("costRange", function()
		t.test("previews the range of the target tier", function()
			expect.deepEqual(ForgeRules.costRange(item("Normal", {}), add("P1"), CTX), { min = 1, max = 1 })
			local magic = item("Magic", { { id = "P1", tier = 2, roll = 0 } })
			expect.deepEqual(ForgeRules.costRange(magic, upgrade(1), CTX), { min = 1, max = 3 })
		end)

		t.test("is capped by the potential the item has", function()
			local magic = item("Magic", { { id = "P1", tier = 4, roll = 0 } }, 6)
			expect.deepEqual(ForgeRules.costRange(magic, upgrade(1), CTX), { min = 5, max = 6 })
		end)

		t.test("ops without potential cost and unknown ops have no range", function()
			expect.equal(ForgeRules.costRange(item("Magic", {}), { op = "Salvage" }, CTX), nil)
			expect.equal(ForgeRules.costRange(item("Magic", {}), { op = "Nope" }, CTX), nil)
		end)
	end)

	t.describe("compatibleShards", function()
		t.test("lists affixes allowed in the slot, not on the item and with room, prefixes first", function()
			local magic = item("Magic", { { id = "P1", tier = 1, roll = 0 } })
			local list = ForgeRules.compatibleShards(magic, shards("P2", "S2"), CTX)
			local ids = {}
			for _, entry in list do
				table.insert(ids, `{entry.affixId}:{entry.count}`)
			end
			-- Magic com 1 prefixo: outro prefixo o faria Rare (ainda cabe); HelmOnly não é de arma.
			expect.deepEqual(ids, { "P2:5", "P3:0", "S1:0", "S2:5" })
		end)

		t.test("a full item has no compatible shards", function()
			local full = item("Rare", {
				{ id = "P1", tier = 1, roll = 0 },
				{ id = "P2", tier = 1, roll = 0 },
				{ id = "S1", tier = 1, roll = 0 },
				{ id = "S2", tier = 1, roll = 0 },
			})
			expect.deepEqual(ForgeRules.compatibleShards(full, shards("P3"), CTX), {})
		end)
	end)

	-- Nível de forja = soma dos pontos de tier (CONFIG.tierPoints: T1 0, T2 2, T3 5, T4 9, T5 14).
	t.describe("forge level", function()
		local function at(level: number): ForgeTypes.ForgeContext
			return { defs = DEFS, config = CONFIG, characterLevel = level }
		end

		t.test("the forge level of an item is the sum of its tier points", function()
			expect.equal(ForgeRules.forgeLevel(item("Normal", {}), CONFIG), 0)
			local rare = item("Rare", {
				{ id = "P1", tier = 1, roll = 0.5 },
				{ id = "P2", tier = 3, roll = 0.5 },
				{ id = "S1", tier = 5, roll = 0.5 },
			})
			expect.equal(ForgeRules.forgeLevel(rare, CONFIG), 0 + 5 + 14)
		end)

		-- Quatro affixes T5 valem 56 (o exemplo do plano).
		t.test("four tier 5 affixes need character level 56", function()
			local full = item("Rare", {
				{ id = "P1", tier = 5, roll = 0.5 },
				{ id = "P2", tier = 5, roll = 0.5 },
				{ id = "S1", tier = 5, roll = 0.5 },
				{ id = "S2", tier = 5, roll = 0.5 },
			})
			expect.equal(ForgeRules.forgeLevel(full, CONFIG), 56)
		end)

		t.test("tiers past the table use the last entry; tier 0 the first", function()
			expect.equal(ForgeRules.forgeLevel(item("Rare", { { id = "P1", tier = 99, roll = 0 } }), CONFIG), 27)
			expect.equal(ForgeRules.forgeLevel(item("Rare", { { id = "P1", tier = 0, roll = 0 } }), CONFIG), 0)
		end)

		-- Subir T1 -> T2 custa 2 pontos: com 1 de nível de personagem não dá; com 2 dá (borda inclusa).
		t.test("an upgrade that would pass the character level is refused, the edge is allowed", function()
			local magic = item("Magic", { { id = "P1", tier = 1, roll = 0.5 } })
			local shard = shards("P1")
			local ok, code = ForgeRules.validate(magic, upgrade(1), shard, at(1))
			expect.falsy(ok)
			expect.equal(code, "ForgeLevelTooHigh")
			expect.truthy((ForgeRules.validate(magic, upgrade(1), shard, at(2))))
			expect.truthy((ForgeRules.validate(magic, upgrade(1), shard, at(30))))
		end)

		-- A soma conta todos os affixes: T3 + T3 (10) sobe para T3 + T4 (14).
		t.test("the whole item counts, not only the affix being upgraded", function()
			local rare = item("Rare", {
				{ id = "P1", tier = 3, roll = 0.5 },
				{ id = "S1", tier = 3, roll = 0.5 },
			})
			expect.equal(ForgeRules.levelNeeded(rare, upgrade(1), at(99)), 14)
			expect.equal(select(2, ForgeRules.validate(rare, upgrade(1), shards("P1"), at(13))), "ForgeLevelTooHigh")
			expect.truthy((ForgeRules.validate(rare, upgrade(1), shards("P1"), at(14))))
		end)

		-- Item que já passa do nível (nível do personagem caiu ou item dropou assim) não sobe mais.
		t.test("an item already above the level cannot be upgraded", function()
			local strong = item("Magic", { { id = "P1", tier = 4, roll = 0.5 } })
			expect.equal(select(2, ForgeRules.validate(strong, upgrade(1), shards("P1"), at(5))), "ForgeLevelTooHigh")
		end)

		-- Adicionar entra no T1 (0 pontos) e desmanchar tira pontos: nunca barrados pelo nível, nem
		-- em item acima do limite ("continua funcionando").
		t.test("adding at tier 1 and salvaging are never blocked by level", function()
			local strong = item("Magic", { { id = "P1", tier = 4, roll = 0.5 } })
			expect.equal(ForgeRules.levelNeeded(strong, add("S1"), at(1)), nil)
			expect.truthy((ForgeRules.validate(strong, add("S1"), shards("S1"), at(1))))
			expect.equal(ForgeRules.levelNeeded(strong, { op = "Salvage" }, at(1)), nil)
			expect.truthy((ForgeRules.validate(strong, { op = "Salvage" }, {}, at(1))))
		end)

		t.test("levelNeeded is nil for an unknown op or an invalid index", function()
			local magic = item("Magic", { { id = "P1", tier = 1, roll = 0.5 } })
			expect.equal(ForgeRules.levelNeeded(magic, { op = "Nope" }, at(5)), nil)
			expect.equal(ForgeRules.levelNeeded(magic, upgrade(9), at(5)), nil)
		end)

		-- apply respeita o limite e não gasta nada ao recusar.
		t.test("apply refuses a level-blocked craft without spending anything", function()
			local magic = item("Magic", { { id = "P1", tier = 1, roll = 0.5 } })
			local materials = shards("P1")
			local ok, result = ForgeRules.apply(magic, upgrade(1), materials, Random.new(1), at(1))
			expect.falsy(ok)
			expect.equal(result, "ForgeLevelTooHigh")
			expect.equal(materials[Materials.shardKey("P1")], 5)
			local allowed = outcomeOf(ForgeRules.apply(magic, upgrade(1), materials, Random.new(1), at(2)))
			expect.equal((allowed.item :: ItemTypes.ItemInstance).affixes[1].tier, 2)
		end)

		-- O servidor usa o contexto do nível do jogador; o padrão (sem nível) é só para prévia.
		t.test("contextFor carries the character level, the default context has no limit", function()
			expect.equal(ForgeRules.contextFor(7).characterLevel, 7)
			expect.equal(ForgeRules.DEFAULT_CONTEXT.characterLevel, math.huge)
		end)
	end)
end
