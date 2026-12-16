--!strict
-- Subir affix: o affix escolhido sobe 1 tier, com um roll novo dentro do tier novo. Para no
-- `maxForgeTier` (e no último tier do affix); tiers `dropOnly` (6–7) nunca são alcançados.
local ItemTypes = require(script.Parent.Parent.Parent.Items.ItemTypes)
local Materials = require(script.Parent.Parent.Parent.Items.Materials)
local ForgeLevel = require(script.Parent.Parent.ForgeLevel)
local ForgeTypes = require(script.Parent.Parent.ForgeTypes)

local function target(item: ItemTypes.ItemInstance, request: ForgeTypes.ForgeRequest): ItemTypes.AffixRoll?
	local index = request.affixIndex
	if not index or index ~= math.floor(index) then
		return nil
	end
	return item.affixes[index]
end

local UpgradeAffix: ForgeTypes.ForgeOp = {
	id = "UpgradeAffix",
	usesPotential = true,

	validate = function(item, request, ctx)
		local roll = target(item, request)
		if not roll then
			return false, "InvalidAffixIndex"
		end
		local def = ctx.defs.affixes[roll.id]
		if not def then
			return false, "UnknownAffix"
		end
		local nextTier = roll.tier + 1
		local next = def.tiers[nextTier]
		if nextTier > ctx.config.maxForgeTier or not next or next.dropOnly then
			return false, "MaxTier"
		end
		return true, nil
	end,

	targetTier = function(item, request, _ctx)
		local roll = target(item, request)
		return if roll then roll.tier + 1 else nil
	end,

	shardCost = function(item, request, ctx)
		local roll = target(item, request) :: ItemTypes.AffixRoll
		return { [Materials.shardKey(roll.id)] = ctx.config.shardsPerCraft }
	end,

	-- Subir T3 → T4 acrescenta a diferença entre os pontos dos dois tiers.
	forgePoints = function(item, request, ctx)
		local roll = target(item, request)
		if not roll then
			return 0
		end
		local points = ForgeLevel.tierPoints(roll.tier + 1, ctx.config) - ForgeLevel.tierPoints(roll.tier, ctx.config)
		return math.max(0, points)
	end,

	apply = function(item, request, rng, _ctx)
		local index = request.affixIndex :: number
		local roll = item.affixes[index]
		local affixes = table.clone(item.affixes)
		affixes[index] = { id = roll.id, tier = roll.tier + 1, roll = rng:NextNumber() }
		local result = table.clone(item)
		result.affixes = affixes
		return result, {}
	end,
}

return table.freeze(UpgradeAffix)
