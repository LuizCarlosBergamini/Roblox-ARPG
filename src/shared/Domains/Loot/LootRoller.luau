--!strict
-- Sorteia o que um monstro dropa para UM jogador (lógica pura; RNG injetado). Só decide
-- quantidade, tipo e raridade; o item em si sai do ItemFactory com uma seed própria.
local LootTables = require(script.Parent.Data.LootTables)

export type RollParams = {
	sourceKind: string, -- "Normal" | "Rare" | "Boss" (chaves de LootTables.sources)
	itemLevel: number,
}

export type Drop = {
	kind: LootTables.EntryKind,
	rarity: string,
	itemLevel: number,
}

local RARE = "Rare"

local LootRoller = {}

local function pickRarity(weights: { LootTables.RarityWeight }, rng: Random): string
	local total = 0
	for _, entry in weights do
		total += math.max(0, entry.weight)
	end
	local target = rng:NextNumber() * total
	for _, entry in weights do
		target -= math.max(0, entry.weight)
		if target < 0 then
			return entry.id
		end
	end
	return weights[#weights].id
end

-- Fonte desconhecida não dropa nada (nunca erra no meio de uma morte).
function LootRoller.roll(params: RollParams, rng: Random, tables: LootTables.LootTablesConfig?): { Drop }
	local config = tables or LootTables
	local source = config.sources[params.sourceKind]
	local drops: { Drop } = {}
	if not source or rng:NextNumber() >= source.dropChance then
		return drops
	end
	local level = math.max(1, math.floor(params.itemLevel))
	local count = rng:NextInteger(source.minCount, math.max(source.minCount, source.maxCount))
	local rares = 0
	for _ = 1, count do
		local rarity = pickRarity(config.rarityWeights, rng)
		if rarity == RARE then
			rares += 1
		end
		table.insert(drops, { kind = "Item", rarity = rarity, itemLevel = level })
	end
	-- Garantia (ex.: chefe ≥1 Rare): promove os primeiros drops não-Rare, em ordem.
	for _, drop in drops do
		if rares >= source.minRare then
			break
		end
		if drop.rarity ~= RARE then
			drop.rarity = RARE
			rares += 1
		end
	end
	return drops
end

return LootRoller
