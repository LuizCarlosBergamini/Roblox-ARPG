--!strict
-- Sorteio da raridade e dos mods de um monstro novo. RNG sempre injetado (CLAUDE.md §9.2).
-- Chefes nunca são raros (já têm a própria mecânica).
local MonsterMods = require(script.Parent.Data.MonsterMods)
local MonsterRarity = require(script.Parent.Data.MonsterRarity)
local Monsters = require(script.Parent.Data.Monsters)

export type Roll = { rarity: string, mods: { string } }

-- Ordem fixa dos mods: com a mesma seed, o mesmo resultado em qualquer servidor.
local MOD_IDS: { string } = {}
for id in MonsterMods do
	table.insert(MOD_IDS, id)
end
table.sort(MOD_IDS)

local MonsterRoller = {
	MOD_IDS = table.freeze(MOD_IDS),
}

-- `count` mods distintos (embaralhamento parcial de Fisher–Yates).
function MonsterRoller.rollMods(rng: Random, count: number): { string }
	local pool = table.clone(MOD_IDS)
	local picked: { string } = {}
	for index = 1, math.min(math.max(0, count), #pool) do
		local swap = rng:NextInteger(index, #pool)
		pool[index], pool[swap] = pool[swap], pool[index]
		table.insert(picked, pool[index])
	end
	return picked
end

function MonsterRoller.roll(rng: Random, def: Monsters.MonsterDef, rareChance: number): Roll
	if def.behavior == "Boss" or rareChance <= 0 or rng:NextNumber() >= rareChance then
		return { rarity = MonsterRarity.NORMAL, mods = {} }
	end
	local rare = MonsterRarity.defs[MonsterRarity.RARE]
	return { rarity = MonsterRarity.RARE, mods = MonsterRoller.rollMods(rng, rare.modCount) }
end

return MonsterRoller
