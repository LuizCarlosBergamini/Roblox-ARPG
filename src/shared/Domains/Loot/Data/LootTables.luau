--!strict
-- Tabelas de loot (dados). Valores provisórios: item bom é raro, para dar motivo de continuar jogando.
-- Cada fonte (monstro Normal, Rare, chefe) diz quantos drops rola; a raridade de cada drop sai
-- de `rarityWeights`. O nível do item é o do monstro (LootService, fase D).

-- `Item` (vai para a grade) e `Shard` (shard de affix, vai para os materiais do realm);
-- `Support` fica reservado (§15: suportes talvez dropem).
export type EntryKind = "Item" | "Shard" | "Support"

-- Shards de affix que uma fonte dá, além dos itens: com chance `chance`, `minCount`..`maxCount`
-- drops de 1 shard cada; o affix de cada um sai pelo `weight` dos affixes (Affixes.luau).
export type ShardDropDef = {
	chance: number,
	minCount: number,
	maxCount: number,
}

export type SourceDef = {
	dropChance: number, -- chance (0–1) de dropar alguma coisa
	minCount: number, -- quantos drops, se dropar (inteiros, bordas inclusas)
	maxCount: number,
	minRare: number, -- garante pelo menos esta quantidade de drops Rare
	shards: ShardDropDef?, -- sem o campo, a fonte não dá shards
}

export type RarityWeight = { id: string, weight: number }

-- A chance de Rare cresce com o nível do item; o peso que ela ganha sai do Normal.
export type RareScaling = { perLevel: number, cap: number }

export type LootTablesConfig = {
	sources: { [string]: SourceDef },
	rarityWeights: { RarityWeight }, -- lista ordenada: sorteio determinístico pela seed
	rareScaling: RareScaling?, -- sem o campo, os pesos não mudam com o nível
	entryKinds: { EntryKind },
	-- Espalhamento dos drops ao redor de onde o monstro morreu (LootScatter).
	scatter: { minRadius: number, spacing: number },
}

local sources: { [string]: SourceDef } = {
	Normal = {
		dropChance = 0.25,
		minCount = 1,
		maxCount = 1,
		minRare = 0,
		shards = { chance = 0.15, minCount = 1, maxCount = 1 },
	},
	Rare = {
		dropChance = 1,
		minCount = 1,
		maxCount = 2,
		minRare = 0,
		shards = { chance = 1, minCount = 1, maxCount = 2 },
	},
	Boss = {
		dropChance = 1,
		minCount = 4,
		maxCount = 4,
		minRare = 0, -- sem garantia: ela sozinha daria mais de 1 Rare por partida
		shards = { chance = 1, minCount = 3, maxCount = 5 },
	},
}

-- Baú (mapa gerado): itens a mais nas chances normais, sem Rare garantido.
sources.Chest = {
	dropChance = 1,
	minCount = 2,
	maxCount = 2,
	minRare = 0,
	shards = { chance = 1, minCount = 1, maxCount = 2 },
}

local rarityWeights: { RarityWeight } = {
	{ id = "Normal", weight = 73.9 },
	{ id = "Magic", weight = 25 },
	{ id = "Rare", weight = 1.1 },
}

for _, def in sources do
	if def.shards then
		table.freeze(def.shards)
	end
	table.freeze(def)
end
for _, entry in rarityWeights do
	table.freeze(entry)
end

local config: LootTablesConfig = {
	sources = table.freeze(sources),
	rarityWeights = table.freeze(rarityWeights),
	-- Meta por partida solo de mapa gerado: nível 1 ≈ 1 Rare a cada 3; nível 100 ≈ 5.
	rareScaling = table.freeze({ perLevel = 0.125, cap = 13.5 }),
	entryKinds = table.freeze({ "Item", "Shard" } :: { EntryKind }),
	scatter = table.freeze({ minRadius = 3, spacing = 2.5 }),
}

return table.freeze(config)
