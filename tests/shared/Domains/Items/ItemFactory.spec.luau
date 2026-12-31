--!strict
-- Criação de itens (raridade, affixes, tiers por nível, seed) e itens → Modifiers.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local ItemTypes = require(ReplicatedStorage.Shared.Domains.Items.ItemTypes)
local ItemFactory = require(ReplicatedStorage.Shared.Domains.Items.ItemFactory)
local ItemBases = require(ReplicatedStorage.Shared.Domains.Items.Data.ItemBases)
local Rarities = require(ReplicatedStorage.Shared.Domains.Items.Data.Rarities)

-- Dados de teste pequenos e controlados: tiers liberados nos níveis 1, 5 e 10.
local function tiers(): { ItemTypes.AffixTier }
	return {
		{ min = 1, max = 10, levelReq = 1 },
		{ min = 11, max = 20, levelReq = 5 },
		{ min = 21, max = 30, levelReq = 10 },
	}
end

local function affix(id: string, slotType: ItemTypes.AffixSlotType, step: number?): ItemTypes.AffixDef
	return {
		id = id,
		slotType = slotType,
		stat = "Damage",
		kind = "Flat",
		allowedSlots = { "Weapon" },
		weight = 1,
		step = step,
		displayKey = "x",
		tiers = tiers(),
	}
end

local DEFS: ItemTypes.ItemDefs = {
	bases = {
		Low = {
			id = "Low",
			slot = "Weapon",
			displayNameKey = "x",
			levelReq = 1,
			implicits = { { stat = "Armor", kind = "Flat", value = 7, displayKey = "x" } },
		},
		High = {
			id = "High",
			slot = "Weapon",
			displayNameKey = "x",
			levelReq = 5,
			implicits = { { stat = "MaxHealth", kind = "Flat", value = 9, displayKey = "x" } },
		},
	},
	affixes = {
		P1 = affix("P1", "Prefix"),
		P2 = affix("P2", "Prefix"),
		P3 = affix("P3", "Prefix"),
		S1 = affix("S1", "Suffix"),
		S2 = affix("S2", "Suffix"),
		S3 = affix("S3", "Suffix", 1),
	},
	rarities = Rarities,
}

local function make(rarity: string, itemLevel: number, seed: number, defs: ItemTypes.ItemDefs?, baseId: string?)
	return ItemFactory.create(
		{ uid = `uid{seed}`, baseId = baseId, rarity = rarity, itemLevel = itemLevel, seed = seed },
		defs or DEFS
	)
end

local function countTypes(item: ItemTypes.ItemInstance, defs: ItemTypes.ItemDefs): (number, number)
	local prefixes, suffixes = 0, 0
	for _, roll in item.affixes do
		if defs.affixes[roll.id].slotType == "Prefix" then
			prefixes += 1
		else
			suffixes += 1
		end
	end
	return prefixes, suffixes
end

return function(t: any)
	local expect = t.expect

	t.describe("create", function()
		-- Normal: nenhum affix; os Modifiers são só o implicit, com a fonte pedida.
		t.test("Normal items have no affixes and only the implicit", function()
			local item = make("Normal", 10, 1, nil, "Low")
			expect.equal(#item.affixes, 0)
			expect.deepEqual(ItemFactory.modifiers(item, "equipment", DEFS), {
				{ stat = "Armor", kind = "Flat", value = 7, source = "equipment" },
			})
		end)

		-- Para cada raridade: quantidade de affixes na faixa, limites de prefixo/sufixo, sem repetir.
		t.test("affix counts and prefix/suffix caps hold per rarity", function()
			for _, rarityId in { "Normal", "Magic", "Rare" } do
				local rarity = Rarities[rarityId]
				for seed = 1, 200 do
					local item = make(rarityId, 10, seed)
					local count = #item.affixes
					if count < rarity.minAffixes or count > rarity.maxAffixes then
						error(`{rarityId} seed {seed}: {count} affixes`)
					end
					local prefixes, suffixes = countTypes(item, DEFS)
					expect.truthy(prefixes <= rarity.maxPrefixes)
					expect.truthy(suffixes <= rarity.maxSuffixes)
					local seen = {}
					for _, roll in item.affixes do
						expect.falsy(seen[roll.id])
						seen[roll.id] = true
					end
				end
			end
		end)

		-- Nível 1: só o tier 1. Nível 4 (logo abaixo do tier 2): ainda só o 1.
		t.test("item level 1 and just below a tier only roll lower tiers", function()
			for seed = 1, 100 do
				for _, roll in make("Rare", 1, seed).affixes do
					expect.equal(roll.tier, 1)
				end
				for _, roll in make("Rare", 4, seed).affixes do
					expect.equal(roll.tier, 1)
				end
			end
		end)

		-- Exatamente no levelReq do tier 2 ele passa a sair (e o 3 ainda não).
		t.test("a tier unlocks exactly at its levelReq", function()
			local sawTier2 = false
			for seed = 1, 100 do
				for _, roll in make("Rare", 5, seed).affixes do
					expect.truthy(roll.tier <= 2)
					if roll.tier == 2 then
						sawTier2 = true
					end
				end
			end
			expect.truthy(sawTier2)
		end)

		-- Tier `dropOnly` nunca sai no sorteio normal, mesmo com nível sobrando.
		t.test("dropOnly tiers are never rolled", function()
			local onlyDef = affix("P1", "Prefix")
			onlyDef.tiers = {
				{ min = 1, max = 2, levelReq = 1 },
				{ min = 3, max = 4, levelReq = 1, dropOnly = true },
			}
			local defs: ItemTypes.ItemDefs = { bases = DEFS.bases, affixes = { P1 = onlyDef }, rarities = Rarities }
			for seed = 1, 50 do
				for _, roll in make("Magic", 50, seed, defs).affixes do
					expect.equal(roll.tier, 1)
				end
			end
		end)

		-- Base sorteada respeita o nível do item; baseId explícito é usado.
		t.test("random bases respect item level and an explicit base is used", function()
			for seed = 1, 50 do
				expect.equal(make("Normal", 1, seed).baseId, "Low")
			end
			local sawHigh = false
			for seed = 1, 50 do
				if make("Normal", 5, seed).baseId == "High" then
					sawHigh = true
				end
			end
			expect.truthy(sawHigh)
			expect.equal(make("Normal", 1, 1, nil, "High").baseId, "High")
		end)

		-- Mesma seed = mesmo item; a seed fica gravada; seeds diferentes variam.
		t.test("the same seed gives the same item", function()
			local a = make("Rare", 10, 42)
			local b = make("Rare", 10, 42)
			expect.deepEqual(a, b)
			expect.equal(a.seed, 42)
			local different = false
			for seed = 1, 20 do
				local other = make("Rare", 10, seed)
				if other.affixes[1].roll ~= a.affixes[1].roll then
					different = true
				end
			end
			expect.truthy(different)
		end)

		-- Potencial de forja inteiro em 15–40 (bordas inclusas).
		t.test("forge potential stays within the configured range", function()
			for seed = 1, 300 do
				local value = make("Magic", 10, seed).forgePotential
				expect.truthy(value >= Constants.FORGE_POTENTIAL_MIN and value <= Constants.FORGE_POTENTIAL_MAX)
				expect.equal(value, math.floor(value))
			end
		end)

		-- Campos do item: uid passado, nível normalizado (≥ 1, inteiro), opcionais vazios.
		t.test("item fields are filled from the params", function()
			local item = make("Magic", 0.5, 7)
			expect.equal(item.uid, "uid7")
			expect.equal(item.rarity, "Magic")
			expect.equal(item.itemLevel, 1)
			expect.equal(item.uniqueId, nil)
			expect.equal(item.sealedAffix, nil)
		end)

		-- Raridade ou base desconhecida é erro de programação: falha alto.
		t.test("unknown rarity or base throws", function()
			expect.throws(function()
				make("Mythic", 1, 1)
			end, "Mythic")
			expect.throws(function()
				make("Normal", 1, 1, nil, "Nope")
			end, "Nope")
		end)

		-- Dados reais: um Rare de qualquer base no nível 1 sai com 3–4 affixes (pool suficiente).
		t.test("real data rolls full Rares for every base at level 1", function()
			for baseId in ItemBases do
				for seed = 1, 30 do
					local item = make("Rare", 1, seed, ItemFactory.DEFAULT_DEFS, baseId)
					if #item.affixes < 3 then
						error(`{baseId} seed {seed}: {#item.affixes} affixes`)
					end
				end
			end
		end)
	end)

	t.describe("modifiers", function()
		-- Valor = lerp(min, max, roll) do tier; o implicit vem antes.
		t.test("affix values are the lerp of the tier", function()
			local item: ItemTypes.ItemInstance = {
				uid = "a",
				baseId = "Low",
				rarity = "Magic",
				itemLevel = 10,
				affixes = { { id = "P1", tier = 2, roll = 0.5 }, { id = "S1", tier = 1, roll = 0 } },
				forgePotential = 20,
				seed = 1,
			}
			local mods = ItemFactory.modifiers(item, "equipment", DEFS)
			expect.equal(#mods, 3)
			expect.equal(mods[1].stat, "Armor")
			expect.near(mods[2].value, 15.5) -- 11 + (20 − 11) × 0.5
			expect.near(mods[3].value, 1)
			expect.equal(mods[2].source, "equipment")
		end)

		-- `step` arredonda; tier e roll fora da faixa são presos aos limites.
		t.test("affixValue rounds to step and clamps tier and roll", function()
			expect.equal(ItemFactory.affixValue(DEFS.affixes.S3, 1, 0.5), 6) -- 5.5 → 6
			expect.equal(ItemFactory.affixValue(DEFS.affixes.P1, 99, 1), 30)
			expect.equal(ItemFactory.affixValue(DEFS.affixes.P1, 0, -1), 1)
			expect.equal(ItemFactory.affixValue(DEFS.affixes.P1, 1, 2), 10)
		end)

		-- Base ou affix desconhecido (save antigo) é ignorado, sem erro.
		t.test("unknown base or affix is ignored", function()
			local item: ItemTypes.ItemInstance = {
				uid = "a",
				baseId = "Gone",
				rarity = "Magic",
				itemLevel = 1,
				affixes = { { id = "Gone", tier = 1, roll = 0 }, { id = "P1", tier = 1, roll = 1 } },
				forgePotential = 20,
				seed = 1,
			}
			local mods = ItemFactory.modifiers(item, "equipment", DEFS)
			expect.equal(#mods, 1)
			expect.equal(mods[1].value, 10)
		end)
	end)

	t.describe("levelReq and slotOf", function()
		-- Vêm da base; base desconhecida dá nil.
		t.test("come from the base", function()
			local item = make("Normal", 5, 1, nil, "High")
			expect.equal(ItemFactory.levelReq(item, DEFS), 5)
			expect.equal(ItemFactory.slotOf(item, DEFS), "Weapon")
			local gone = table.clone(item)
			gone.baseId = "Gone"
			expect.equal(ItemFactory.levelReq(gone, DEFS), nil)
			expect.equal(ItemFactory.slotOf(gone, DEFS), nil)
		end)
	end)

	t.describe("equipmentModifiers", function()
		-- Junta os modifiers de todos os itens equipados, todos com a mesma fonte.
		t.test("merges every equipped item under one source", function()
			local equipment = {
				Weapon = make("Normal", 1, 1, nil, "Low"),
				Helmet = make("Normal", 5, 2, nil, "High"),
			}
			local mods = ItemFactory.equipmentModifiers(equipment, "equipment", DEFS)
			expect.equal(#mods, 2)
			local total = 0
			for _, modifier in mods do
				expect.equal(modifier.source, "equipment")
				total += modifier.value
			end
			expect.equal(total, 16) -- 7 (Low) + 9 (High)
		end)

		-- Sem equipamento: lista vazia (limpa a fonte no stack).
		t.test("is empty without equipment", function()
			expect.equal(#ItemFactory.equipmentModifiers({}, "equipment", DEFS), 0)
		end)
	end)

	t.describe("allowedAffixes", function()
		t.test("lists the affixes of the slot in id order, ignoring item level", function()
			local ids = {}
			for _, def in ItemFactory.allowedAffixes("Weapon", DEFS) do
				table.insert(ids, def.id)
			end
			expect.deepEqual(ids, { "P1", "P2", "P3", "S1", "S2", "S3" })
			expect.equal(#ItemFactory.allowedAffixes("Boots", DEFS), 0)
		end)
	end)

	t.describe("countAffixTypes", function()
		t.test("counts prefixes and suffixes and skips unknown affixes", function()
			local prefixes, suffixes = ItemFactory.countAffixTypes({
				{ id = "P1", tier = 1, roll = 0 },
				{ id = "S1", tier = 1, roll = 0 },
				{ id = "S2", tier = 1, roll = 0 },
				{ id = "Gone", tier = 1, roll = 0 },
			}, DEFS)
			expect.equal(prefixes, 1)
			expect.equal(suffixes, 2)
		end)
	end)

	t.describe("rarityFor", function()
		local function rolls(...: string): { ItemTypes.AffixRoll }
			local result: { ItemTypes.AffixRoll } = {}
			for _, id in { ... } do
				table.insert(result, { id = id, tier = 1, roll = 0 })
			end
			return result
		end

		t.test("goes up to the lowest rarity that holds the affixes", function()
			expect.equal(ItemFactory.rarityFor(rolls("P1"), "Normal", "Rare", DEFS), "Magic")
			expect.equal(ItemFactory.rarityFor(rolls("P1", "S1"), "Magic", "Rare", DEFS), "Magic")
			expect.equal(ItemFactory.rarityFor(rolls("P1", "S1", "S2"), "Magic", "Rare", DEFS), "Rare")
		end)

		t.test("two prefixes need Rare even with only two affixes", function()
			expect.equal(ItemFactory.rarityFor(rolls("P1", "P2"), "Magic", "Rare", DEFS), "Rare")
		end)

		t.test("never goes down", function()
			expect.equal(ItemFactory.rarityFor(rolls("P1"), "Rare", "Rare", DEFS), "Rare")
		end)

		t.test("nothing above the ceiling: no rarity holds three prefixes", function()
			expect.equal(ItemFactory.rarityFor(rolls("P1", "P2", "P3"), "Rare", "Rare", DEFS), nil)
			expect.equal(ItemFactory.rarityFor(rolls("P1", "S1", "S2"), "Magic", "Magic", DEFS), nil)
		end)

		t.test("unknown rarities give nil", function()
			expect.equal(ItemFactory.rarityFor(rolls("P1"), "Mythic", "Rare", DEFS), nil)
			expect.equal(ItemFactory.rarityFor(rolls("P1"), "Normal", "Mythic", DEFS), nil)
		end)
	end)

	t.describe("levelReq", function()
		local function withTiers(baseId: string, affixes: { ItemTypes.AffixRoll }): ItemTypes.ItemInstance
			local item = make("Normal", 1, 1, DEFS, baseId)
			item.affixes = affixes
			return item
		end

		t.test("is the highest of the base and every affix tier", function()
			expect.equal(ItemFactory.levelReq(withTiers("Low", {}), DEFS), 1)
			local mixed = { { id = "P1", tier = 3, roll = 0 }, { id = "S1", tier = 2, roll = 0 } }
			expect.equal(ItemFactory.levelReq(withTiers("Low", mixed), DEFS), 10)
			-- A base manda quando é maior que os tiers.
			expect.equal(ItemFactory.levelReq(withTiers("High", { { id = "P1", tier = 1, roll = 0 } }), DEFS), 5)
		end)

		t.test("clamps unknown tiers, ignores unknown affixes, nil for an unknown base", function()
			expect.equal(ItemFactory.levelReq(withTiers("Low", { { id = "P1", tier = 99, roll = 0 } }), DEFS), 10)
			expect.equal(ItemFactory.levelReq(withTiers("Low", { { id = "Gone", tier = 3, roll = 0 } }), DEFS), 1)
			local item = withTiers("Low", {})
			item.baseId = "Removed"
			expect.equal(ItemFactory.levelReq(item, DEFS), nil)
		end)
	end)

	t.describe("tier weights", function()
		-- Peso 0 nunca sai; o tier mais pesado sai mais.
		t.test("heavier tiers are rolled more often", function()
			local weighted = affix("P1", "Prefix")
			weighted.tiers = {
				{ min = 1, max = 1, levelReq = 1, weight = 9 },
				{ min = 2, max = 2, levelReq = 1, weight = 1 },
				{ min = 3, max = 3, levelReq = 1, weight = 0 },
			}
			local defs: ItemTypes.ItemDefs = { bases = DEFS.bases, affixes = { P1 = weighted }, rarities = Rarities }
			local counts = { 0, 0, 0 }
			for seed = 1, 500 do
				for _, roll in make("Magic", 1, seed, defs, "Low").affixes do
					counts[roll.tier] += 1
				end
			end
			expect.equal(counts[3], 0)
			expect.truthy(counts[1] > counts[2] * 4 and counts[2] > 0)
		end)
	end)
end
