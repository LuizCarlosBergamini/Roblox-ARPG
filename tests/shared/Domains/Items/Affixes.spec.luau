--!strict
-- Invariantes dos dados de affixes (§9.11).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ptBR: { [string]: string } = require(ReplicatedStorage.Shared.Core.Strings["pt-BR"]) :: any
local ItemTypes = require(ReplicatedStorage.Shared.Domains.Items.ItemTypes)
local Affixes = require(ReplicatedStorage.Shared.Domains.Items.Data.Affixes)
local EquipmentSlots = require(ReplicatedStorage.Shared.Domains.Items.Data.EquipmentSlots)
local Rarities = require(ReplicatedStorage.Shared.Domains.Items.Data.Rarities)

local MODIFIER_KINDS = { "Flat", "Increased", "More" }

return function(t: any)
	local expect = t.expect

	local function each(check: (id: string, def: ItemTypes.AffixDef) -> ())
		for id, def in Affixes do
			local ok, err = pcall(check :: (string, any) -> any, id, def)
			if not ok then
				error(`{id}: {err}`)
			end
		end
	end

	local function isSlot(id: string): boolean
		for _, slot in EquipmentSlots do
			if slot.id == id then
				return true
			end
		end
		return false
	end

	-- Por volta de 20 affixes no MVP.
	t.test("there are at least 15 affixes", function()
		local count = 0
		for _ in Affixes do
			count += 1
		end
		expect.truthy(count >= 15)
	end)

	-- id bate com a chave (ids únicos); tipo, stat, kind e slots conhecidos; texto traduzido.
	t.test("ids, types, stats, slots and strings are valid", function()
		each(function(id, def)
			expect.equal(def.id, id)
			expect.truthy(table.find(ItemTypes.AFFIX_SLOT_TYPES, def.slotType))
			expect.truthy(table.find(ItemTypes.ITEM_STATS, def.stat))
			expect.truthy(table.find(MODIFIER_KINDS, def.kind))
			expect.truthy(#def.allowedSlots > 0)
			for _, slot in def.allowedSlots do
				expect.truthy(isSlot(slot))
			end
			expect.truthy(def.weight > 0)
			expect.truthy(def.step == nil or (def.step :: number) > 0)
			expect.truthy(ptBR[def.displayKey])
			-- Nome curto (shards, forja).
			expect.truthy(ptBR[`affixName.{id}`])
		end)
	end)

	-- 5 tiers de drop; min ≤ max; min, max e levelReq sobem estritamente de tier em tier;
	-- o tier 1 sai no nível 1 (todo affix pode rolar desde o começo).
	t.test("tiers ascend in min, max and levelReq", function()
		each(function(_, def)
			local dropTiers = 0
			for index, tier in def.tiers do
				if not tier.dropOnly then
					dropTiers += 1
				end
				expect.truthy(tier.min <= tier.max)
				if index > 1 then
					local previous = def.tiers[index - 1]
					expect.truthy(tier.min > previous.min)
					expect.truthy(tier.max > previous.max)
					expect.truthy(tier.levelReq > previous.levelReq)
				end
			end
			expect.equal(dropTiers, 5)
			expect.equal(def.tiers[1].levelReq, 1)
		end)
	end)

	-- Com `step`, os limites dos tiers caem na grade (arredondar nunca sai da faixa).
	t.test("tier bounds are multiples of step", function()
		each(function(_, def)
			local step = def.step
			if step then
				for _, tier in def.tiers do
					expect.near(math.floor(tier.min / step + 0.5) * step, tier.min, 1e-9)
					expect.near(math.floor(tier.max / step + 0.5) * step, tier.max, 1e-9)
				end
			end
		end)
	end)

	-- Todo slot tem prefixos e sufixos suficientes para o Rare mais cheio (2 + 2) no nível 1.
	t.test("each slot has enough prefixes and suffixes for a Rare", function()
		for _, slot in EquipmentSlots do
			local prefixes, suffixes = 0, 0
			for _, def in Affixes do
				if table.find(def.allowedSlots, slot.id) and def.tiers[1].levelReq <= 1 then
					if def.slotType == "Prefix" then
						prefixes += 1
					else
						suffixes += 1
					end
				end
			end
			expect.falsy(
				prefixes < Rarities.Rare.maxPrefixes or suffixes < Rarities.Rare.maxSuffixes,
				`slot {slot.id}: {prefixes} prefixos, {suffixes} sufixos`
			)
		end
	end)
end
