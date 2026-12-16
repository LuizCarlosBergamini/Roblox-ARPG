--!strict
-- Desmanchar (inspirado na Rune of Shattering do Last Epoch): o item é destruído e vira de
-- `salvageMinShards` até N shards (N = nº de affixes), cada um de um affix diferente do item.
-- Grátis no MVP (runas são P1) e funciona com potencial zerado: dá uso a item esgotado.
local ItemTypes = require(script.Parent.Parent.Parent.Items.ItemTypes)
local Materials = require(script.Parent.Parent.Parent.Items.Materials)
local ForgeTypes = require(script.Parent.Parent.ForgeTypes)

-- Affixes do item que ainda existem nos dados, na ordem do item.
local function knownAffixes(item: ItemTypes.ItemInstance, ctx: ForgeTypes.ForgeContext): { string }
	local result: { string } = {}
	for _, roll in item.affixes do
		if ctx.defs.affixes[roll.id] and not table.find(result, roll.id) then
			table.insert(result, roll.id)
		end
	end
	return result
end

local Salvage: ForgeTypes.ForgeOp = {
	id = "Salvage",
	usesPotential = false,

	validate = function(item, _request, ctx)
		if #knownAffixes(item, ctx) == 0 then
			return false, "NothingToSalvage"
		end
		return true, nil
	end,

	targetTier = function(_item, _request, _ctx)
		return nil
	end,

	shardCost = function(_item, _request, _ctx)
		return {}
	end,

	forgePoints = function(_item, _request, _ctx)
		return 0
	end,

	apply = function(item, _request, rng, ctx)
		local pool = knownAffixes(item, ctx)
		local low = math.clamp(ctx.config.salvageMinShards, 1, #pool)
		local count = rng:NextInteger(low, #pool)
		local gained: Materials.Amounts = {}
		for _ = 1, count do
			local affixId = table.remove(pool, rng:NextInteger(1, #pool)) :: string
			gained[Materials.shardKey(affixId)] = 1
		end
		return nil, gained
	end,
}

return table.freeze(Salvage)
