--!strict
-- Invariantes dos dados de bases, slots e raridades de item (§9.11: dados também são regra).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ptBR: { [string]: string } = require(ReplicatedStorage.Shared.Core.Strings["pt-BR"]) :: any
local ItemTypes = require(ReplicatedStorage.Shared.Domains.Items.ItemTypes)
local ItemBases = require(ReplicatedStorage.Shared.Domains.Items.Data.ItemBases)
local EquipmentSlots = require(ReplicatedStorage.Shared.Domains.Items.Data.EquipmentSlots)
local Rarities = require(ReplicatedStorage.Shared.Domains.Items.Data.Rarities)

local MODIFIER_KINDS = { "Flat", "Increased", "More" }

local function slotIds(): { string }
	local ids = {}
	for _, slot in EquipmentSlots do
		table.insert(ids, slot.id)
	end
	return ids
end

return function(t: any)
	local expect = t.expect

	t.describe("EquipmentSlots", function()
		-- Os 5 slots do MVP, sem repetição, com nome traduzido e ícone.
		t.test("has the 5 MVP slots with unique ids and strings", function()
			local ids = slotIds()
			expect.deepEqual(ids, { "Weapon", "Helmet", "Chest", "Gloves", "Boots" })
			for _, slot in EquipmentSlots do
				expect.truthy(ptBR[slot.displayNameKey])
				expect.truthy(#slot.iconKey > 0)
			end
		end)
	end)

	t.describe("ItemBases", function()
		local function each(check: (id: string, def: ItemTypes.ItemBaseDef) -> ())
			for id, def in ItemBases do
				local ok, err = pcall(check :: (string, any) -> any, id, def)
				if not ok then
					error(`{id}: {err}`)
				end
			end
		end

		-- id bate com a chave; slot conhecido; nome traduzido; levelReq inteiro ≥ 1.
		t.test("ids, slots, strings and levelReq are valid", function()
			each(function(id, def)
				expect.equal(def.id, id)
				expect.truthy(table.find(slotIds(), def.slot))
				expect.truthy(ptBR[def.displayNameKey])
				expect.truthy(def.levelReq >= 1)
				expect.equal(def.levelReq, math.floor(def.levelReq))
			end)
		end)

		-- Todo slot tem pelo menos 1 base de nível 1 (um personagem novo pode equipar tudo).
		t.test("every slot has a levelReq 1 base", function()
			for _, slot in slotIds() do
				local found = false
				for _, def in ItemBases do
					if def.slot == slot and def.levelReq == 1 then
						found = true
					end
				end
				if not found then
					error(`slot {slot} sem base de nível 1`)
				end
			end
		end)

		-- Exatamente 1 implicit por base, com stat conhecido, tipo válido e texto traduzido.
		t.test("each base has one valid implicit", function()
			each(function(_, def)
				expect.equal(#def.implicits, 1)
				for _, implicit in def.implicits do
					expect.truthy(table.find(ItemTypes.ITEM_STATS, implicit.stat))
					expect.truthy(table.find(MODIFIER_KINDS, implicit.kind))
					expect.equal(type(implicit.value), "number")
					expect.truthy(ptBR[implicit.displayKey])
				end
			end)
		end)
	end)

	t.describe("Rarities", function()
		-- Normal/Magic/Rare do MVP, com os limites decididos (Q3).
		t.test("MVP rarities have the decided affix limits", function()
			expect.equal(Rarities.Normal.maxAffixes, 0)
			expect.equal(Rarities.Magic.minAffixes, 1)
			expect.equal(Rarities.Magic.maxAffixes, 2)
			expect.equal(Rarities.Magic.maxPrefixes, 1)
			expect.equal(Rarities.Magic.maxSuffixes, 1)
			expect.equal(Rarities.Rare.minAffixes, 3)
			expect.equal(Rarities.Rare.maxAffixes, 4)
			expect.equal(Rarities.Rare.maxPrefixes, 2)
			expect.equal(Rarities.Rare.maxSuffixes, 2)
		end)

		-- min ≤ max ≤ prefixos + sufixos (nunca pede mais affixes do que cabem); ordem única.
		t.test("affix counts fit the prefix and suffix caps", function()
			local orders = {}
			for id, def in Rarities do
				expect.equal(def.id, id)
				expect.truthy(ptBR[def.displayNameKey])
				expect.truthy(def.minAffixes >= 0)
				expect.truthy(def.minAffixes <= def.maxAffixes)
				expect.truthy(def.maxAffixes <= def.maxPrefixes + def.maxSuffixes)
				expect.falsy(orders[def.order])
				orders[def.order] = true
			end
		end)
	end)
end
