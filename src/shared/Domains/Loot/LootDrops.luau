--!strict
-- Do monstro morto aos ITENS de um jogador (lógica pura; RNG e uid injetados). Cada jogador
-- usa a própria seed: dois jogadores no mesmo monstro recebem sorteios independentes.
local ItemFactory = require(script.Parent.Parent.Items.ItemFactory)
local ItemTypes = require(script.Parent.Parent.Items.ItemTypes)
local LootRoller = require(script.Parent.LootRoller)

local LootDrops = {}

-- Chefe > monstro raro (qualquer raridade que não seja Normal) > normal.
function LootDrops.sourceKind(isBoss: boolean, monsterRarity: string): string
	if isBoss then
		return "Boss"
	elseif monsterRarity ~= "Normal" then
		return "Rare"
	end
	return "Normal"
end

-- `seed` define tudo (quantos itens, raridades, affixes, shards); a seed de cada item fica
-- gravada nele. Os shards são sorteados depois dos itens (mesmos itens com ou sem shards).
function LootDrops.build(
	sourceKind: string,
	itemLevel: number,
	seed: number,
	newUid: () -> string
): ({ ItemTypes.ItemInstance }, { LootRoller.ShardDrop })
	local rng = Random.new(seed)
	local items: { ItemTypes.ItemInstance } = {}
	for _, drop in LootRoller.roll({ sourceKind = sourceKind, itemLevel = itemLevel }, rng) do
		if drop.kind == "Item" then
			table.insert(
				items,
				ItemFactory.create({
					uid = newUid(),
					rarity = drop.rarity,
					itemLevel = drop.itemLevel,
					seed = rng:NextInteger(1, 2 ^ 30),
				})
			)
		end
	end
	return items, LootRoller.rollShards(sourceKind, rng)
end

return LootDrops
