--!strict
-- Tabelas de loot (dados). Valores provisórios do MVP (drops generosos para testar o loop).
-- Cada fonte (monstro Normal, Rare, chefe) diz quantos drops rola; a raridade de cada drop sai
-- de `rarityWeights`. O nível do item é o do monstro (LootService, fase D).

-- `Item` é o único tipo de drop hoje; `Support` fica reservado (§15: suportes talvez dropem).
export type EntryKind = "Item" | "Support"

export type SourceDef = {
	dropChance: number, -- chance (0–1) de dropar alguma coisa
	minCount: number, -- quantos drops, se dropar (inteiros, bordas inclusas)
	maxCount: number,
	minRare: number, -- garante pelo menos esta quantidade de drops Rare
}

export type RarityWeight = { id: string, weight: number }

export type LootTablesConfig = {
	sources: { [string]: SourceDef },
	rarityWeights: { RarityWeight }, -- lista ordenada: sorteio determinístico pela seed
	entryKinds: { EntryKind },
	-- Espalhamento dos drops ao redor de onde o monstro morreu (LootScatter).
	scatter: { minRadius: number, spacing: number },
}

local sources: { [string]: SourceDef } = {
	Normal = { dropChance = 0.4, minCount = 1, maxCount = 1, minRare = 0 },
	Rare = { dropChance = 1, minCount = 2, maxCount = 3, minRare = 0 },
	Boss = { dropChance = 1, minCount = 5, maxCount = 5, minRare = 1 },
}

local rarityWeights: { RarityWeight } = {
	{ id = "Normal", weight = 55 },
	{ id = "Magic", weight = 35 },
	{ id = "Rare", weight = 10 },
}

for _, def in sources do
	table.freeze(def)
end
for _, entry in rarityWeights do
	table.freeze(entry)
end

local config: LootTablesConfig = {
	sources = table.freeze(sources),
	rarityWeights = table.freeze(rarityWeights),
	entryKinds = table.freeze({ "Item" } :: { EntryKind }),
	scatter = table.freeze({ minRadius = 3, spacing = 2.5 }),
}

return table.freeze(config)
