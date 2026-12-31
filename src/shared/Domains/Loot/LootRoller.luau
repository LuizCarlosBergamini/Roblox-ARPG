--!strict
-- Sorteia o que um monstro dropa para UM jogador (lógica pura; RNG injetado). Só decide
-- quantidade, tipo e raridade; o item em si sai do ItemFactory com uma seed própria.
-- Shards de affix são sorteados à parte (`rollShards`), depois dos itens, na mesma seed.
local Affixes = require(script.Parent.Parent.Items.Data.Affixes)
local ItemTypes = require(script.Parent.Parent.Items.ItemTypes)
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

-- 1 shard do affix `affixId` (stack no chão; `amount` > 1 fica possível pelos dados).
export type ShardDrop = {
	affixId: string,
	amount: number,
}

local RARE = "Rare"
local NORMAL = "Normal"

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

-- Pesos de raridade neste nível de item: Rare ganha `perLevel` por nível acima do 1 até o teto,
-- tirando o mesmo tanto do Normal (o total não muda).
function LootRoller.rarityWeights(itemLevel: number, tables: LootTables.LootTablesConfig?): { LootTables.RarityWeight }
	local config = tables or LootTables
	local scaling = config.rareScaling
	if not scaling then
		return config.rarityWeights
	end
	local base, normal = 0, 0
	for _, entry in config.rarityWeights do
		if entry.id == RARE then
			base = entry.weight
		elseif entry.id == NORMAL then
			normal = entry.weight
		end
	end
	local grown = math.min(base + scaling.perLevel * math.max(0, itemLevel - 1), math.max(base, scaling.cap))
	local gain = math.min(grown - base, normal)
	local result: { LootTables.RarityWeight } = {}
	for _, entry in config.rarityWeights do
		local change = if entry.id == RARE then gain elseif entry.id == NORMAL then -gain else 0
		table.insert(result, { id = entry.id, weight = entry.weight + change })
	end
	return result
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
	local weights = LootRoller.rarityWeights(level, config)
	local rares = 0
	for _ = 1, count do
		local rarity = pickRarity(weights, rng)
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

-- Affixes em ordem de id (sorteio determinístico pela seed), só os de peso > 0.
local function affixPool(affixes: { [string]: ItemTypes.AffixDef }): { ItemTypes.AffixDef }
	local pool: { ItemTypes.AffixDef } = {}
	for _, def in affixes do
		if def.weight > 0 then
			table.insert(pool, def)
		end
	end
	table.sort(pool, function(a, b)
		return a.id < b.id
	end)
	return pool
end

local function pickAffix(pool: { ItemTypes.AffixDef }, total: number, rng: Random): string
	local target = rng:NextNumber() * total
	for _, def in pool do
		target -= def.weight
		if target < 0 then
			return def.id
		end
	end
	return pool[#pool].id
end

-- Shards da fonte: com `shards.chance`, `minCount`..`maxCount` drops de 1 shard, affix pelo
-- peso. Fonte desconhecida, sem `shards` ou sem affixes não dá nada. O nível não importa: a
-- forja não limita o tier pelo nível do item.
function LootRoller.rollShards(
	sourceKind: string,
	rng: Random,
	tables: LootTables.LootTablesConfig?,
	affixes: { [string]: ItemTypes.AffixDef }?
): { ShardDrop }
	local config = tables or LootTables
	local source = config.sources[sourceKind]
	local def = source and source.shards
	local drops: { ShardDrop } = {}
	if not def or rng:NextNumber() >= def.chance then
		return drops
	end
	local pool = affixPool(affixes or Affixes)
	local total = 0
	for _, affix in pool do
		total += affix.weight
	end
	if total <= 0 then
		return drops
	end
	local count = rng:NextInteger(def.minCount, math.max(def.minCount, def.maxCount))
	for _ = 1, count do
		table.insert(drops, { affixId = pickAffix(pool, total, rng), amount = 1 })
	end
	return drops
end

return LootRoller
