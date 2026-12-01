--!strict
-- Raridades de item (dados). Quantos affixes cada uma rola e os limites de prefixo/sufixo.
-- Exalted e Unique (P1/§3) entram como novas linhas. Pesos de drop ficam em Loot/Data/LootTables.
local ItemTypes = require(script.Parent.Parent.ItemTypes)

local Rarities: { [string]: ItemTypes.RarityDef } = {
	Normal = {
		id = "Normal",
		displayNameKey = "item.rarity.Normal",
		order = 1,
		minAffixes = 0,
		maxAffixes = 0,
		maxPrefixes = 0,
		maxSuffixes = 0,
	},
	Magic = {
		id = "Magic",
		displayNameKey = "item.rarity.Magic",
		order = 2,
		minAffixes = 1,
		maxAffixes = 2,
		maxPrefixes = 1,
		maxSuffixes = 1,
	},
	Rare = {
		id = "Rare",
		displayNameKey = "item.rarity.Rare",
		order = 3,
		minAffixes = 3,
		maxAffixes = 4,
		maxPrefixes = 2,
		maxSuffixes = 2,
	},
}

for _, def in Rarities do
	table.freeze(def)
end

return table.freeze(Rarities)
