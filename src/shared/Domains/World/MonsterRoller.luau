--!strict
-- Sorteio da raridade e dos mods de um monstro novo. RNG sempre injetado (CLAUDE.md §9.2).
-- Chefes nunca são raros (já têm a própria mecânica).
local MonsterMods = require(script.Parent.Data.MonsterMods)
local MonsterRarity = require(script.Parent.Data.MonsterRarity)
local Monsters = require(script.Parent.Data.Monsters)

export type Roll = { rarity: string, mods: { string } }

-- Ordem fixa dos mods: com a mesma seed, o mesmo resultado em qualquer servidor. Os comuns vão para
-- `MOD_IDS`; os elementais (grupo "Elemental") ficam à parte, no máximo um por monstro.
local MOD_IDS: { string } = {}
local ELEMENTAL_IDS: { string } = {}
for id, def in MonsterMods do
	table.insert(if def.group == "Elemental" then ELEMENTAL_IDS else MOD_IDS, id)
end
table.sort(MOD_IDS)
table.sort(ELEMENTAL_IDS)

local MonsterRoller = {
	MOD_IDS = table.freeze(MOD_IDS),
	ELEMENTAL_IDS = table.freeze(ELEMENTAL_IDS),
}

-- `count` mods distintos (embaralhamento parcial de Fisher–Yates). Com chance `elementalChance` (0..1),
-- UM deles é elemental e ocupa uma das vagas; os outros saem dos mods comuns.
function MonsterRoller.rollMods(rng: Random, count: number, elementalChance: number?): { string }
	local slots = math.max(0, count)
	local picked: { string } = {}
	local chance = elementalChance or 0
	if slots >= 1 and chance > 0 and #ELEMENTAL_IDS > 0 and rng:NextNumber() < chance then
		table.insert(picked, ELEMENTAL_IDS[rng:NextInteger(1, #ELEMENTAL_IDS)])
		slots -= 1
	end
	local pool = table.clone(MOD_IDS)
	for index = 1, math.min(slots, #pool) do
		local swap = rng:NextInteger(index, #pool)
		pool[index], pool[swap] = pool[swap], pool[index]
		table.insert(picked, pool[index])
	end
	return picked
end

function MonsterRoller.roll(rng: Random, def: Monsters.MonsterDef, rareChance: number, elementalChance: number?): Roll
	if def.behavior == "Boss" or rareChance <= 0 or rng:NextNumber() >= rareChance then
		return { rarity = MonsterRarity.NORMAL, mods = {} }
	end
	local rare = MonsterRarity.defs[MonsterRarity.RARE]
	return { rarity = MonsterRarity.RARE, mods = MonsterRoller.rollMods(rng, rare.modCount, elementalChance) }
end

return MonsterRoller
