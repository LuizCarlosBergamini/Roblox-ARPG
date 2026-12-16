--!strict
-- Nível de forja de um item = soma dos pontos de tier dos affixes dele (Data/ForgeConfig.tierPoints).
-- Uma forja nunca pode deixar essa soma acima do nível do personagem (ForgeRules.validate). O valor é
-- calculado, nunca guardado: o save não muda e rebalancear os pontos vale para itens antigos.
-- Fica fora do ForgeRules porque as operações (ForgeOps) também precisam dele.
local ItemTypes = require(script.Parent.Parent.Items.ItemTypes)
local ForgeTypes = require(script.Parent.ForgeTypes)

local ForgeLevel = {}

-- Pontos de um affix no `tier` (1 = o primeiro). Tier fora da tabela usa a ponta mais próxima.
function ForgeLevel.tierPoints(tier: number, config: ForgeTypes.ForgeConfig): number
	local points = config.tierPoints
	return points[math.clamp(math.floor(tier), 1, #points)]
end

-- Soma dos pontos de todos os affixes do item.
function ForgeLevel.of(item: ItemTypes.ItemInstance, config: ForgeTypes.ForgeConfig): number
	local total = 0
	for _, roll in item.affixes do
		total += ForgeLevel.tierPoints(roll.tier, config)
	end
	return total
end

return table.freeze(ForgeLevel)
