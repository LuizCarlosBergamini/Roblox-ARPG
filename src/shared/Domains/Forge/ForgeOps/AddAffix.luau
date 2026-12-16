--!strict
-- Adicionar affix: o affix do shard escolhido entra no T1 com um roll novo. Precisa ser
-- permitido no slot do item, ainda não estar nele e caber numa raridade até a máxima da forja
-- (a raridade sobe sozinha: Normal → Magic → Rare). O nível do item não limita (decisão do MVP).
local ItemFactory = require(script.Parent.Parent.Parent.Items.ItemFactory)
local ItemTypes = require(script.Parent.Parent.Parent.Items.ItemTypes)
local Materials = require(script.Parent.Parent.Parent.Items.Materials)
local ForgeLevel = require(script.Parent.Parent.ForgeLevel)
local ForgeTypes = require(script.Parent.Parent.ForgeTypes)

local NEW_TIER = 1

local function withAffix(item: ItemTypes.ItemInstance, affixId: string, roll: number): { ItemTypes.AffixRoll }
	local affixes = table.clone(item.affixes)
	table.insert(affixes, { id = affixId, tier = NEW_TIER, roll = roll })
	return affixes
end

local AddAffix: ForgeTypes.ForgeOp = {
	id = "AddAffix",
	usesPotential = true,

	validate = function(item, request, ctx)
		local affixId = request.affixId
		if not affixId then
			return false, "MissingAffix"
		end
		local def = ctx.defs.affixes[affixId]
		if not def then
			return false, "UnknownAffix"
		end
		local slot = ItemFactory.slotOf(item, ctx.defs)
		if not slot then
			return false, "UnknownBase"
		end
		if not table.find(def.allowedSlots, slot) then
			return false, "AffixNotAllowed"
		end
		for _, roll in item.affixes do
			if roll.id == affixId then
				return false, "AffixAlreadyPresent"
			end
		end
		local rarity =
			ItemFactory.rarityFor(withAffix(item, affixId, 0), item.rarity, ctx.config.maxForgeRarity, ctx.defs)
		if not rarity then
			return false, "NoAffixSlot"
		end
		return true, nil
	end,

	targetTier = function(_item, _request, _ctx)
		return NEW_TIER
	end,

	shardCost = function(_item, request, ctx)
		return { [Materials.shardKey(request.affixId :: string)] = ctx.config.shardsPerCraft }
	end,

	forgePoints = function(_item, _request, ctx)
		return ForgeLevel.tierPoints(NEW_TIER, ctx.config)
	end,

	apply = function(item, request, rng, ctx)
		local affixes = withAffix(item, request.affixId :: string, rng:NextNumber())
		local result = table.clone(item)
		result.affixes = affixes
		result.rarity = ItemFactory.rarityFor(affixes, item.rarity, ctx.config.maxForgeRarity, ctx.defs) :: string
		return result, {}
	end,
}

return table.freeze(AddAffix)
